#define _GNU_SOURCE
#include "backend.h"
#include <mpv/client.h>
#include <pango/pangocairo.h>
#include <math.h>
#include <fcntl.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>
#include <errno.h>

typedef struct {
    Resource base;
    mpv_handle *player;
    double paused_at;
} Audio;
static void close_audio(void *ptr) {
    Audio *a = ptr;
    if (a->player)
        mpv_terminate_destroy(a->player);
    free(a);
}
static double property(Audio *a, const char *key) {
    double result = 0;
    mpv_get_property(a->player, key, MPV_FORMAT_DOUBLE, &result);
    return result;
}

// time-pos can still refer to the previous frame until mpv finishes a seek.
static bool wait_for_restart(mpv_handle *p, int64_t timeout_us) {
    int64_t deadline = mpv_get_time_us(p) + timeout_us;
    for (;;) {
        int64_t remaining = deadline - mpv_get_time_us(p);
        if (remaining <= 0)
            return false;
        switch (mpv_wait_event(p, remaining / 1e6)->event_id) {
        case MPV_EVENT_PLAYBACK_RESTART:
            return true;
        case MPV_EVENT_NONE:
        case MPV_EVENT_END_FILE:
        case MPV_EVENT_SHUTDOWN:
            return false;
        default:
            break;
        }
    }
}

Audio *bosmo_audio(const char *path) {
    Audio *a = calloc(1, sizeof(*a));
    if (!a)
        return NULL;
    a->base.destroy = close_audio;
    mpv_handle *p = a->player = mpv_create();
    if (!p)
        goto fail;
    mpv_set_option_string(p, "config", "no");
    mpv_set_option_string(p, "vid", "no");
    mpv_set_option_string(p, "pause", "yes");
    mpv_set_option_string(p, "keep-open", "yes");
    mpv_set_option_string(p, "audio-display", "no");
    const char *args[] = {"loadfile", path, NULL};
    if (mpv_initialize(p) < 0 || mpv_command(p, args) < 0)
        goto fail;
    if (wait_for_restart(p, 5000000)) {
        a->paused_at = property(a, "time-pos");
        return a;
    }
fail:
    close_audio(a);
    return NULL;
}
bool bosmo_playing(Audio *a) {
    int paused = 1;
    return mpv_get_property(a->player, "pause", MPV_FORMAT_FLAG, &paused) >= 0 && !paused;
}
bool bosmo_resume(Audio *a) {
    return mpv_set_property_string(a->player, "pause", "no") >= 0;
}
void bosmo_pause(Audio *a) {
    if (mpv_set_property_string(a->player, "pause", "yes") >= 0)
        a->paused_at = property(a, "time-pos");
}
double bosmo_duration(Audio *a) {
    return property(a, "duration");
}
double bosmo_position(Audio *a) {
    return bosmo_playing(a) ? property(a, "time-pos") : a->paused_at;
}
void bosmo_seek(Audio *a, double s) {
    while (mpv_wait_event(a->player, 0)->event_id != MPV_EVENT_NONE) {
    }
    if (mpv_set_property(a->player, "time-pos", MPV_FORMAT_DOUBLE, &s) >= 0) {
        wait_for_restart(a->player, 200000);
        a->paused_at = property(a, "time-pos");
    }
}
void bosmo_volume(Audio *a, float gain) {
    double percent = 100.0 * gain;
    mpv_set_property(a->player, "volume", MPV_FORMAT_DOUBLE, &percent);
}

// Pass dialog arguments directly. A path or title never becomes shell code.
int64_t bosmo_dialog(uint64_t kind, const char *value, char *out, size_t capacity) {
    char *args[12] = {"zenity", "--title=Bosmo"};
    char *initial = NULL;
    if (kind == 3 || kind == 4) {
        args[2] = "--entry";
        args[3] = kind == 4 ? "--text=Range name" : "--text=Caption text";
        if (asprintf(&initial, "--entry-text=%s", value) < 0)
            return -1;
        args[4] = initial;
    } else {
        args[2] = "--file-selection";
        int i = 3;
        if (*value) {
            if (asprintf(&initial, "--filename=%s/", value) < 0)
                return -1;
            args[i++] = initial;
        }
        if (kind == 0)
            args[i++] = "--directory";
        if (kind == 2) {
            args[i++] = "--multiple";
            args[i++] = "--separator=\x1f";
        }
    }
    int pipes[2];
    if (pipe2(pipes, O_CLOEXEC) < 0) {
        free(initial);
        return -1;
    }
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, pipes[1], STDOUT_FILENO);
    pid_t pid;
    int status = posix_spawnp(&pid, "zenity", &actions, NULL, args, environ);
    posix_spawn_file_actions_destroy(&actions);
    free(initial);
    close(pipes[1]);
    if (status) {
        close(pipes[0]);
        errno = status;
        perror("Bosmo requires zenity");
        return -1;
    }
    size_t n = 0;
    while (n < capacity) {
        ssize_t got = read(pipes[0], out + n, capacity - n);
        if (got < 0 && errno == EINTR)
            continue;
        if (got <= 0)
            break;
        n += got;
    }
    close(pipes[0]);
    while (waitpid(pid, &status, 0) < 0)
        if (errno != EINTR)
            return -1;
    if (!WIFEXITED(status) || n == capacity)
        return -1;
    if (WEXITSTATUS(status))
        return WEXITSTATUS(status) == 1 ? 0 : -1;
    if (n && out[n - 1] == '\n')
        n--;
    return n;
}

Buffer *bosmo_raster(const char *text, const char *font, double size, uint64_t width, uint64_t height,
                     uint64_t *pw, uint64_t *ph) {
    PangoContext *context = pango_font_map_create_context(pango_cairo_font_map_get_default());
    PangoLayout *layout = pango_layout_new(context);
    PangoFontDescription *desc = pango_font_description_from_string(font);
    pango_layout_set_alignment(layout, PANGO_ALIGN_CENTER);
    pango_layout_set_wrap(layout, PANGO_WRAP_WORD_CHAR);
    pango_layout_set_text(layout, text, -1);
    Buffer *image = NULL;
    for (; size >= 3; size *= 0.85) {
        pango_font_description_set_absolute_size(desc, size * PANGO_SCALE);
        pango_layout_set_font_description(layout, desc);
        pango_layout_set_width(layout, width * 0.84 * PANGO_SCALE);
        int w, h;
        pango_layout_get_pixel_size(layout, &w, &h);
        *pw = ((size_t)ceil(w + size) + 3) & ~(size_t)3;
        *ph = ((size_t)ceil(h + 0.48 * size) + 1) & ~(size_t)1;
        if (*pw > width || *ph > height * 4 / 5)
            continue;
        image = bosmo_buffer((*pw) * (*ph));
        if (!image)
            break;
        cairo_surface_t *surface =
            cairo_image_surface_create_for_data(image->data, CAIRO_FORMAT_A8, *pw, *ph, *pw);
        cairo_t *cr = cairo_create(surface);
        cairo_set_source_rgba(cr, 1, 1, 1, 1);
        cairo_paint(cr);
        cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
        cairo_move_to(cr, ((double)*pw - pango_layout_get_width(layout) / (double)PANGO_SCALE) / 2.0,
                      (*ph - h) / 2.0);
        pango_cairo_show_layout(cr, layout);
        cairo_destroy(cr);
        cairo_surface_destroy(surface);
        break;
    }
    pango_font_description_free(desc);
    g_object_unref(layout);
    g_object_unref(context);
    return image;
}
