// Headless OpenGL compute. One process-wide context, independent of the
// editor's Wayland/Vulkan surface. Preroll may transfer a renderer between
// threads, so detach the context before handing the lock to another thread.
#define GL_GLEXT_PROTOTYPES
#include <GL/glcorearb.h>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <pthread.h>
#include <math.h>
#include "backend.h"

static const char common[] = {
#embed "common.glsl" suffix(, )
    0};
static const char geometry[] = {
#embed "geometry.glsl" suffix(, )
    0};
static const char color[] = {
#embed "color.glsl" suffix(, )
    0};
static const char projection[] = {
#embed "projection.glsl" suffix(, )
    0};
static const char flow[] = {
#embed "flow.glsl" suffix(, )
    0};
static const char seams[] = {
#embed "seams.glsl" suffix(, )
    0};
static const char embed[] = {
#embed "embed.glsl" suffix(, )
    0};
static const char registration[] = {
#embed "register.glsl" suffix(, )
    0};

static EGLDisplay display;
static EGLContext context;
static pthread_once_t once = PTHREAD_ONCE_INIT;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static bool nvidia, automatic;
static GLuint view, grade, passes[8], review, tracking, match;
static char renderer_name[256];
static Resource device;

static bool select_device(EGLDeviceEXT d, bool cuda) {
    EGLDisplay candidate = eglGetPlatformDisplay(EGL_PLATFORM_DEVICE_EXT, d, NULL);
    if (!candidate || !eglInitialize(candidate, NULL, NULL))
        return false;
    const EGLint opts[] = {EGL_CONTEXT_MAJOR_VERSION, 4, EGL_CONTEXT_MINOR_VERSION, 3, EGL_NONE};
    EGLContext ctx = eglCreateContext(candidate, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, opts);
    if (ctx && eglMakeCurrent(candidate, NULL, NULL, ctx)) {
        display = candidate;
        context = ctx;
        nvidia = cuda;
        snprintf(renderer_name, sizeof(renderer_name), "%s", glGetString(GL_RENDERER));
        if (verbose())
            fprintf(stderr, "Bosmo compute: %s\n", renderer_name);
        eglMakeCurrent(display, NULL, NULL, EGL_NO_CONTEXT);
        return true;
    }
    if (ctx)
        eglDestroyContext(candidate, ctx);
    eglTerminate(candidate);
    return false;
}

static void init(void) {
    const char *mode = getenv("BOSMO_BACKEND");
    if (!mode || !*mode)
        mode = "auto";
    automatic = !strcmp(mode, "auto");
    PFNEGLQUERYDEVICESEXTPROC query = (void *)eglGetProcAddress("eglQueryDevicesEXT");
    PFNEGLQUERYDEVICESTRINGEXTPROC string = (void *)eglGetProcAddress("eglQueryDeviceStringEXT");
    EGLDeviceEXT devices[32];
    EGLint count = 0;
    if (query && string && eglBindAPI(EGL_OPENGL_API) && query(32, devices, &count)) {
        // Do not rely on enumeration order on hybrid desktops.
        // A generic GPU request prefers another adapter on hybrid machines.
        enum { NVIDIA, OTHER_GPU, SOFTWARE };
        int order[] = {NVIDIA, OTHER_GPU, SOFTWARE};
        int passes = 0;
        if (automatic)
            passes = 3;
        else if (!strcmp(mode, "nvidia"))
            passes = 1;
        else if (!strcmp(mode, "gpu")) {
            order[0] = OTHER_GPU;
            order[1] = NVIDIA;
            passes = 2;
        } else if (!strcmp(mode, "cpu")) {
            order[0] = SOFTWARE;
            passes = 1;
        }
        for (int pass = 0; pass < passes; pass++) {
            for (int i = 0; i < count; i++) {
                const char *ext = string(devices[i], EGL_EXTENSIONS);
                if (!ext)
                    continue;
                bool cuda = strstr(ext, "EGL_NV_device_cuda") != NULL;
                bool cpu = strstr(ext, "EGL_MESA_device_software") != NULL;
                if ((cuda ? NVIDIA : cpu ? SOFTWARE : OTHER_GPU) != order[pass])
                    continue;
                if (select_device(devices[i], cuda))
                    return;
            }
        }
    }
    fprintf(stderr,
            "Bosmo: cannot select '%s' (BOSMO_BACKEND=auto|nvidia|gpu|cpu, requires EGL and OpenGL 4.3)\n",
            mode);
}
Resource *bosmo_device(void) {
    pthread_once(&once, init);
    return context ? &device : NULL;
}
bool bosmo_nvidia(void) {
    return bosmo_device() && nvidia;
}
bool bosmo_auto(void) {
    pthread_once(&once, init);
    return automatic;
}

static bool enter(void) {
    if (!bosmo_device())
        return false;
    pthread_mutex_lock(&lock);
    if (eglBindAPI(EGL_OPENGL_API) && eglMakeCurrent(display, NULL, NULL, context))
        return true;
    pthread_mutex_unlock(&lock);
    return false;
}
static bool leave(bool success) {
    GLenum err;
    while ((err = glGetError()) != GL_NO_ERROR) {
        fprintf(stderr, "Bosmo OpenGL error 0x%x\n", err);
        success = false;
    }
    eglMakeCurrent(display, NULL, NULL, EGL_NO_CONTEXT);
    pthread_mutex_unlock(&lock);
    return success;
}

static bool program(GLuint *id, const char *defines, const char *a, const char *b, const char *c) {
    if (*id)
        return true;
    GLuint shader = glCreateShader(GL_COMPUTE_SHADER);
    const char *parts[] = {common, defines, a, b, c};
    glShaderSource(shader, 5, parts, NULL);
    glCompileShader(shader);
    GLint ok;
    char log[4096];
    glGetShaderiv(shader, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        glGetShaderInfoLog(shader, sizeof(log), NULL, log);
        fprintf(stderr, "Bosmo shader %s: %s\n", defines, log);
        glDeleteShader(shader);
        return false;
    }
    GLuint result = glCreateProgram();
    glAttachShader(result, shader);
    glLinkProgram(result);
    glDeleteShader(shader);
    glGetProgramiv(result, GL_LINK_STATUS, &ok);
    if (!ok) {
        glGetProgramInfoLog(result, sizeof(log), NULL, log);
        fprintf(stderr, "Bosmo link: %s\n", log);
        glDeleteProgram(result);
        return false;
    }
    *id = result;
    return true;
}

static bool compile_view(bool with_flow) {
    if (!program(&view, "", geometry, color, projection))
        return false;
    if (with_flow) {
        for (int i = 0; i < 8; i++) {
            char pass[32];
            snprintf(pass, sizeof(pass), "#define PASS %d\n", i);
            if (!program(&passes[i], pass, geometry, flow, ""))
                return false;
        }
    }
    return true;
}
bool bosmo_backend(void) {
    if (!enter())
        return false;
    bool ok = compile_view(true) && program(&grade, "#define BUILD_GRADE\n", color, "", "") &&
              program(&review, "", geometry, seams, "") && program(&tracking, "", geometry, embed, "") &&
              program(&match, "", registration, "", "");
    if (!leave(ok))
        return false;
    printf("Compute: %s\nDecode/encode preference: %s\n", renderer_name,
           nvidia ? "NVDEC / hevc_nvenc" : "FFmpeg CPU / libx265");
    return true;
}

void bosmo_release(void *ptr) {
    Resource *r = ptr;
    if (r && r->destroy)
        r->destroy(ptr);
}
static void free_buffer(void *ptr) {
    Buffer *b = ptr;
    if (b->texture && enter()) {
        glDeleteTextures(1, &b->texture);
        leave(true);
    }
    free(b->data);
    free(b);
}
Buffer *bosmo_buffer(size_t size) {
    if (!size || size > 1024 * 1024 * 1024)
        return NULL;
    Buffer *b = calloc(1, sizeof(*b));
    if (!b)
        return NULL;
    b->base.destroy = free_buffer;
    b->size = size;
    b->data = calloc(1, size);
    if (!b->data) {
        free(b);
        return NULL;
    }
    return b;
}
void *bosmo_bytes(Buffer *b) {
    return b->data;
}

static void bind_buffer(GLuint buffer, int binding, size_t size, const void *data) {
    glBindBufferBase(GL_SHADER_STORAGE_BUFFER, binding, buffer);
    if (size)
        glBufferData(GL_SHADER_STORAGE_BUFFER, size, data, GL_DYNAMIC_COPY);
}
static void readback(GLuint buffer, size_t size, void *dst) {
    glMemoryBarrier(GL_BUFFER_UPDATE_BARRIER_BIT);
    glBindBuffer(GL_SHADER_STORAGE_BUFFER, buffer);
    glGetBufferSubData(GL_SHADER_STORAGE_BUFFER, 0, size, dst);
}
static void run(GLuint x, GLuint y) {
    glDispatchCompute(x, y, 1);
    glMemoryBarrier(GL_SHADER_STORAGE_BARRIER_BIT | GL_SHADER_IMAGE_ACCESS_BARRIER_BIT);
}

typedef struct {
    Resource base;
    GLuint textures[4], buffers[7];
    uint64_t serial[2];
    size_t size;
    bool flow, compiled;
} Renderer;
enum { PARAMS, OUTPUT, SOURCE, TABLE, RING, MASK, MODEL };

static void free_renderer(void *ptr) {
    Renderer *r = ptr;
    if (enter()) {
        glDeleteBuffers(7, r->buffers);
        glDeleteTextures(4, r->textures);
        leave(true);
    }
    free(r);
}
bool bosmo_regrade(Renderer *r, const float *params, size_t n) {
    if (n != 124 || !enter())
        return false;
    if (!program(&grade, "#define BUILD_GRADE\n", color, "", ""))
        return leave(false);
    glUseProgram(grade);
    bind_buffer(r->buffers[PARAMS], 2, 4 * n, params);
    bind_buffer(r->buffers[SOURCE], 3, 0, NULL);
    bind_buffer(r->buffers[TABLE], 1, r->compiled ? 0 : 65 * 65 * 65 * 16, NULL);
    run((65 * 65 * 65 + 127) / 128, 1);
    r->compiled = true;
    return leave(true);
}
Renderer *bosmo_renderer(const float *values, size_t count, const float *params, size_t n, bool with_flow) {
    if (!count || !enter())
        return NULL;
    Renderer *r = calloc(1, sizeof(*r));
    if (!r || !compile_view(with_flow)) {
        free(r);
        leave(false);
        return NULL;
    }
    r->base.destroy = free_renderer;
    r->flow = with_flow;
    glGenBuffers(7, r->buffers);
    glGenTextures(4, r->textures);
    bind_buffer(r->buffers[SOURCE], 3, 4 * count, values);
    bind_buffer(r->buffers[RING], 4, 1024 * (65 * 8 + 6 * 16 + 37 * 4), NULL);
    if (!leave(true) || (n && !bosmo_regrade(r, params, n))) {
        free_renderer(r);
        return NULL;
    }
    return r;
}

static bool upload(Renderer *r, const Sample *s, int eye) {
    const AVFrame *f = s->image;
    bool byte = f->format == AV_PIX_FMT_NV12;
    if (!byte && f->format != AV_PIX_FMT_P010LE)
        return false;
    for (int plane = 0; plane < 2; plane++) {
        int slot = 2 * eye + plane;
        glActiveTexture(GL_TEXTURE0 + slot);
        glBindTexture(GL_TEXTURE_2D, r->textures[slot]);
        if (s->serial == r->serial[eye])
            continue;
        if (f->linesize[plane] < f->width * (byte ? 1 : 2))
            return false;
        glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
        glPixelStorei(GL_UNPACK_ROW_LENGTH, f->linesize[plane] / ((byte ? 1 : 2) << plane));
        int format = plane ? GL_RG : GL_RED;
        int internal = plane ? (byte ? GL_RG8 : GL_RG16) : (byte ? GL_R8 : GL_R16);
        if (!r->serial[eye]) {
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
            glTexStorage2D(GL_TEXTURE_2D, 1, internal, f->width >> plane, f->height >> plane);
        }
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, f->width >> plane, f->height >> plane, format,
                        byte ? GL_UNSIGNED_BYTE : GL_UNSIGNED_SHORT, f->data[plane]);
    }
    r->serial[eye] = s->serial;
    return true;
}

static void solve(bool history) {
    const GLuint groups[] = {1040, 1024, 1024, 1024, 1024, 1024, 1024, 2048, 32};
    for (int k = 0; k < 9; k++) {
        GLuint id = passes[k <= 6 ? k : k - 1];
        glUseProgram(id);
        if (k == 3)
            glUniform1f(glGetUniformLocation(id, "history"), history ? 1 : 0);
        if (k == 6 || k == 7)
            glUniform1f(glGetUniformLocation(id, "level"), k == 6 ? 0 : history ? 2 : 1);
        run(groups[k], 1);
    }
}

bool bosmo_draw(Renderer *r, Sample *left, Sample *right, uint64_t frame, const float *p, size_t n,
                uint32_t flags, Buffer *layer, Buffer *mask, const float *title, size_t nt,
                Buffer *display_buffer, uint8_t *pixels, size_t size, uint64_t w, uint64_t h) {
    if (n < 108 || n > 128 || (p[107] != 0 && n < 120) || left->index != frame || right->index != frame ||
        left->image->width != p[2] || right->image->width != p[2] || !enter())
        return false;
    if (!upload(r, left, 0) || !upload(r, right, 1))
        return leave(false);
    bind_buffer(r->buffers[PARAMS], 2, n * 4, p);
    bind_buffer(r->buffers[RING], 4, 0, NULL);
    if (r->flow && !(flags & 2))
        solve(flags & 1);
    if (flags & 4)
        return leave(r->flow);
    bool measure = w == 4096 && h == 1;
    if (!measure && (!w || !h || w > 8192 || h > 8192 || (w | h) & 1 || w != p[0] || h != p[1]))
        return leave(false);
    size_t bytes = measure ? w * 16 : w * h * (p[3] ? 4 : 3);
    if ((size && size != bytes) || (display_buffer && display_buffer->size != bytes))
        return leave(false);
    // The portrait monitor alternates a full preview and a smaller panorama.
    // Reuse the larger allocation for both dispatches.
    bind_buffer(r->buffers[OUTPUT], 1, r->size >= bytes ? 0 : bytes, NULL);
    if (r->size < bytes)
        r->size = bytes;
    if (measure) {
        if (!r->flow || !program(&review, "", geometry, seams, ""))
            return leave(false);
        glUseProgram(review);
        run(64, 1);
    } else {
        if (layer && p[104] != 0) {
            if (layer->size != w * h * 8)
                return leave(false);
            if (!layer->texture) {
                if (p[104] != 1)
                    return leave(false);
                glGenTextures(1, &layer->texture);
                glActiveTexture(GL_TEXTURE4);
                glBindTexture(GL_TEXTURE_2D, layer->texture);
                glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA16F, w, h);
            }
            glBindImageTexture(0, layer->texture, 0, GL_FALSE, 0, GL_READ_WRITE, GL_RGBA16F);
        }
        glUseProgram(view);
        glUniform1i(glGetUniformLocation(view, "sequence"), layer != NULL);
        glUniform1i(glGetUniformLocation(view, "flow"), r->flow);
        glUniform1i(glGetUniformLocation(view, "compiled"), r->compiled);
        bind_buffer(r->buffers[r->compiled ? TABLE : SOURCE], 3, 0, NULL);
        if (mask && nt == 5) {
            bind_buffer(r->buffers[MASK], 7, mask->size, mask->data);
            glUniform4fv(glGetUniformLocation(view, "title"), 1, title);
            glUniform1i(glGetUniformLocation(view, "yellow"), title[4] != 0);
        } else
            glUniform4f(glGetUniformLocation(view, "title"), 0, 0, 0, 0);
        run((w + 15) / 16, (h + 7) / 8);
        if (layer && p[104] == 1)
            return leave(true);
    }
    if (!display_buffer && !size)
        return leave(false);
    readback(r->buffers[OUTPUT], bytes, display_buffer ? display_buffer->data : pixels);
    if (display_buffer && size)
        memcpy(pixels, display_buffer->data, bytes);
    return leave(true);
}

bool bosmo_histogram(Buffer *image, Buffer *bins, uint64_t x, uint64_t y, uint64_t w, uint64_t h,
                     uint64_t pitch) {
    if (!pitch || pitch > 8192 || x >= pitch || w > pitch - x || y > 8192 || h > 8192 ||
        (y + h) * pitch * 4 > image->size || bins->size != 1037 * 4)
        return false;
    memset(bins->data, 0, bins->size);
    uint32_t *out = (uint32_t *)bins->data;
    for (size_t j = y; j < y + h; j++)
        for (size_t i = x; i < x + w; i++) {
            uint8_t *p = image->data + 4 * (j * pitch + i);
            if (p[3] != 255)
                continue;
            out[(2126 * p[0] + 7152 * p[1] + 722 * p[2] + 5000) / 10000]++;
            int flags = 0;
            for (int k = 0; k < 3; k++) {
                out[256 * (k + 1) + p[k]]++;
                flags += (p[k] == 0) + 4 * (p[k] == 255);
            }
            if (flags)
                out[1024 + flags]++;
        }
    return true;
}

bool bosmo_register(Buffer *image, const uint8_t *frame, size_t n, const float *tiles, size_t count,
                    float *result, size_t capacity, uint64_t w, uint64_t h, uint64_t scale) {
    if (w < 48 || h < 48 || w > 8192 || h > 8192 || !scale || scale > 3 ||
        w * h * scale * scale * 4 != image->size || n < w * h || count > capacity / 4 || count > 65535)
        return false;
    size_t cols = (w - 40) / 12 + 1;
    for (size_t i = 0; i < count; i++)
        if (!(tiles[i] >= 0 && tiles[i] < cols * ((h - 40) / 12 + 1)))
            return false;
    float *gray = malloc(w * h * 4);
    if (!gray)
        return false;
    for (size_t j = 0; j < h; j++)
        for (size_t i = 0; i < w; i++) {
            float sum = 0;
            for (size_t y = 0; y < scale; y++)
                for (size_t x = 0; x < scale; x++) {
                    uint8_t *p = image->data + 4 * ((j * scale + y) * w * scale + i * scale + x);
                    sum += p[0] * 0.2126f + p[1] * 0.7152f + p[2] * 0.0722f;
                }
            gray[j * w + i] = sum / (scale * scale);
        }
    if (!enter()) {
        free(gray);
        return false;
    }
    if (!program(&match, "", registration, "", "")) {
        free(gray);
        return leave(false);
    }
    GLuint buffers[4];
    glGenBuffers(4, buffers);
    bind_buffer(buffers[0], 0, w * h, frame);
    bind_buffer(buffers[1], 1, w * h * 4, gray);
    free(gray);
    // p is an array of vec4 and the last tile group may be partial.
    size_t rounded = (count + 3) & ~(size_t)3;
    bind_buffer(buffers[2], 2, rounded * 4, NULL);
    glBufferSubData(GL_SHADER_STORAGE_BUFFER, 0, count * 4, tiles);
    bind_buffer(buffers[3], 3, count * 16, NULL);
    glUseProgram(match);
    glUniform1ui(glGetUniformLocation(match, "width"), w);
    glUniform1ui(glGetUniformLocation(match, "cols"), cols);
    run(count, 1);
    readback(buffers[3], count * 16, result);
    glDeleteBuffers(4, buffers);
    return leave(true);
}

bool bosmo_embed(Buffer *model, Sample *a, Sample *b, uint64_t frame, const float *params, size_t n,
                 float *result, size_t count) {
    if (n != 68 || a->index != frame || b->index != frame || model->size != 40928 ||
        count != (params[64] > 0 ? 231 * 48 : 25 * 24) || !enter())
        return false;
    if (!program(&tracking, "", geometry, embed, ""))
        return leave(false);
    Renderer r = {0};
    glGenTextures(4, r.textures);
    glGenBuffers(7, r.buffers);
    bool ok = upload(&r, a, 0) && upload(&r, b, 1);
    if (ok) {
        bind_buffer(r.buffers[MODEL], 0, model->size, model->data);
        bind_buffer(r.buffers[OUTPUT], 1, count * 4, NULL);
        bind_buffer(r.buffers[PARAMS], 2, n * 4, params);
        glUseProgram(tracking);
        run(params[64] > 0 ? 231 : 25, 1);
        readback(r.buffers[OUTPUT], count * 4, result);
    }
    glDeleteBuffers(7, r.buffers);
    glDeleteTextures(4, r.textures);
    return leave(ok);
}
