// AVFrames stay on the decode thread until both eyes are ready. The render
// thread can hold a pair across repeated frames, seeks and preroll handoffs.
#include "backend.h"
#include <libavformat/avformat.h>
#include <libavcodec/avcodec.h>
#include <libavutil/hwcontext.h>
#include <libavutil/opt.h>
#include <libswscale/swscale.h>
#include <stdatomic.h>
#include <pthread.h>
#include <math.h>
#include <limits.h>

typedef struct {
    AVFormatContext *file;
    AVCodecContext *decoder;
    AVPacket *packet;
    AVFrame *decoded;
    struct SwsContext *convert;
    AVStream *stream;
    AVRational step;
    uint64_t next, stop, side;
    int eye;
    bool proxy, draining, hardware;
} Track;

typedef struct {
    Resource base;
    Track tracks[2];
} Reader;
static _Atomic uint64_t serial;
static pthread_once_t logs = PTHREAD_ONCE_INIT;
static void init_logging(void) {
    if (!verbose())
        av_log_set_level(AV_LOG_ERROR);
}

static void close_track(Track *t) {
    av_packet_free(&t->packet);
    av_frame_free(&t->decoded);
    avcodec_free_context(&t->decoder);
    avformat_close_input(&t->file);
    sws_freeContext(t->convert);
    t->convert = NULL;
}
static void close_reader(void *ptr) {
    Reader *reader = ptr;
    for (int i = 0; i < 2; i++)
        close_track(&reader->tracks[i]);
    free(reader);
}
static void close_sample(void *ptr) {
    Sample *s = ptr;
    av_frame_free(&s->image);
    free(s);
}
static enum AVPixelFormat cuda_format(AVCodecContext *ctx, const enum AVPixelFormat *formats) {
    (void)ctx;
    for (; *formats != AV_PIX_FMT_NONE; formats++)
        if (*formats == AV_PIX_FMT_CUDA)
            return *formats;
    return AV_PIX_FMT_NONE;
}

// Multiple lenses, transitions and preroll share one CUDA context. Each
// codec still owns its decode surfaces and a reference to the device.
static pthread_once_t cuda_once = PTHREAD_ONCE_INIT;
static AVBufferRef *cuda_device;
static void close_cuda(void) {
    av_buffer_unref(&cuda_device);
}
static void init_cuda(void) {
    if (av_hwdevice_ctx_create(&cuda_device, AV_HWDEVICE_TYPE_CUDA, NULL, NULL, 0) >= 0)
        atexit(close_cuda);
}

static bool start_decoder(Track *t, bool cuda) {
    const AVCodec *codec = avcodec_find_decoder(t->stream->codecpar->codec_id);
    avcodec_free_context(&t->decoder);
    if (!codec || !(t->decoder = avcodec_alloc_context3(codec)))
        return false;
    AVCodecContext *d = t->decoder;
    if (avcodec_parameters_to_context(d, t->stream->codecpar) < 0)
        return false;
    d->pkt_timebase = t->stream->time_base;
    d->thread_count = cuda ? 1 : 0;
    if (cuda) {
        d->get_format = cuda_format;
        pthread_once(&cuda_once, init_cuda);
        if (!cuda_device || !(d->hw_device_ctx = av_buffer_ref(cuda_device)))
            return false;
    }
    if (avcodec_open2(d, codec, NULL) < 0)
        return false;
    t->hardware = cuda;
    t->draining = false;
    av_packet_unref(t->packet);
    av_frame_unref(t->decoded);
    if (t->next || avio_tell(t->file->pb) > 0) {
        int64_t pos = av_rescale_q(t->next, t->step, t->stream->time_base);
        if (av_seek_frame(t->file, t->stream->index, pos, AVSEEK_FLAG_BACKWARD) < 0)
            return false;
    }
    if (verbose())
        fprintf(stderr, "Bosmo lens %d: %s %s\n", t->eye, cuda ? "NVDEC" : "CPU", codec->name);
    return true;
}

Reader *bosmo_open(const char *path, uint64_t side, uint64_t num, uint64_t den, uint64_t first,
                   uint64_t count, bool proxy) {
    pthread_once(&logs, init_logging);
    if (!num || !den || num > INT_MAX || den > INT_MAX || !count || count > 2000000 || first > 2000000)
        return NULL;
    Reader *r = calloc(1, sizeof(*r));
    if (!r)
        return NULL;
    r->base.destroy = close_reader;
    // Independent demux cursors avoid unbounded packet queues for interleaved tracks.
    for (int i = 0; i < (proxy ? 1 : 2); i++) {
        Track *t = &r->tracks[i];
        t->step = (AVRational){den, num};
        t->next = first;
        t->stop = first + count;
        t->proxy = proxy;
        t->side = side;
        t->eye = i;
        AVDictionary *options = NULL;
        av_dict_set(&options, "protocol_whitelist", "file", 0);
        int status = avformat_open_input(&t->file, path, av_find_input_format("mov"), &options);
        av_dict_free(&options);
        if (status < 0 || avformat_find_stream_info(t->file, NULL) < 0)
            goto fail;
        int videos = 0;
        for (unsigned j = 0; j < t->file->nb_streams; j++) {
            AVStream *s = t->file->streams[j];
            if (s->codecpar->codec_type == AVMEDIA_TYPE_VIDEO &&
                !(s->disposition & AV_DISPOSITION_ATTACHED_PIC) && videos++ == i)
                t->stream = s;
            else
                s->discard = AVDISCARD_ALL;
        }
        if (!t->stream || videos != (proxy ? 1 : 2))
            goto fail;
        t->packet = av_packet_alloc();
        t->decoded = av_frame_alloc();
        if (!t->decoded || !t->packet)
            goto fail;
        bool cuda = bosmo_nvidia();
        if (!start_decoder(t, cuda) && !(cuda && bosmo_auto() && start_decoder(t, false)))
            goto fail;
    }
    return r;
fail:
    close_reader(r);
    return NULL;
}
Track *bosmo_track(Reader *r, uint64_t eye) {
    return &r->tracks[eye];
}

static bool receive(Track *t) {
    for (;;) {
        int ret = avcodec_receive_frame(t->decoder, t->decoded);
        if (ret == 0)
            return true;
        if (ret != AVERROR(EAGAIN) || t->draining)
            return false;
        do {
            av_packet_unref(t->packet);
            ret = av_read_frame(t->file, t->packet);
        } while (ret >= 0 && t->packet->stream_index != t->stream->index);
        if (ret < 0 && ret != AVERROR_EOF)
            return false;
        t->draining = ret == AVERROR_EOF;
        if (avcodec_send_packet(t->decoder, t->draining ? NULL : t->packet) < 0)
            return false;
    }
}

static Sample *read_frame(Track *t) {
    AVFrame *src = t->decoded;
    for (;;) {
        if (!receive(t) || src->best_effort_timestamp == AV_NOPTS_VALUE)
            return NULL;
        double index = src->best_effort_timestamp * av_q2d(t->stream->time_base) / av_q2d(t->step);
        if (index < t->next - 0.01)
            continue;
        if (fabs(index - t->next) > 0.01)
            return NULL;
        break;
    }
    int w = src->width, h = src->height;
    if (w < 16 || h < 16 || w > 16384 || h > 8192 || ((w | h) & 1) ||
        (t->proxy ? w != 2 * h || h < 64 : w != h || (uint64_t)w != t->side))
        return NULL;
    Sample *s = calloc(1, sizeof(*s));
    if (!s)
        return NULL;
    s->base.destroy = close_sample;
    s->image = av_frame_alloc();
    if (!s->image)
        goto fail;
    enum AVPixelFormat fmt = t->proxy ? AV_PIX_FMT_NV12 : AV_PIX_FMT_P010LE;
    if (t->hardware) {
        if (src->format != AV_PIX_FMT_CUDA || av_hwframe_transfer_data(s->image, src, 0) < 0)
            goto fail;
        if (s->image->format != fmt) {
            av_frame_unref(src);
            av_frame_move_ref(src, s->image);
        }
    }
    if (!s->image->data[0]) {
        if (src->format == fmt)
            av_frame_move_ref(s->image, src);
        else {
            t->convert =
                sws_getCachedContext(t->convert, w, h, src->format, w, h, fmt, SWS_POINT, NULL, NULL, NULL);
            s->image->width = w;
            s->image->height = h;
            s->image->format = fmt;
            if (!t->convert || av_frame_get_buffer(s->image, 32) < 0 ||
                sws_scale(t->convert, (const uint8_t *const *)src->data, src->linesize, 0, h, s->image->data,
                          s->image->linesize) != h)
                goto fail;
        }
    }
    s->index = t->next++;
    s->serial = ++serial;
    return s;
fail:
    close_sample(s);
    return NULL;
}
Sample *bosmo_next(Track *t) {
    if (t->next >= t->stop)
        return NULL;
    Sample *s = read_frame(t);
    if (!s && t->hardware && bosmo_auto()) {
        fprintf(stderr, "Bosmo: retrying lens %d on CPU at frame %lu\n", t->eye, t->next);
        if (start_decoder(t, false))
            s = read_frame(t);
    }
    return s;
}

typedef struct {
    Resource base;
    AVFormatContext *file;
    AVCodecContext *codec;
    AVStream *stream;
    AVFrame *frame;
    AVPacket *packet;
    Buffer *surface;
    struct SwsContext *convert;
    uint64_t next;
} Writer;

static void close_writer(void *ptr) {
    Writer *w = ptr;
    av_packet_free(&w->packet);
    av_frame_free(&w->frame);
    avcodec_free_context(&w->codec);
    sws_freeContext(w->convert);
    bosmo_release(w->surface);
    if (w->file) {
        avio_closep(&w->file->pb);
        avformat_free_context(w->file);
    }
    free(w);
}

static bool encoder(Writer *w, int width, int height, AVRational rate, bool nvenc, uint64_t quality, bool h264) {
    const AVCodec *codec = avcodec_find_encoder_by_name(h264 ? (nvenc ? "h264_nvenc" : "libx264")
                                                             : (nvenc ? "hevc_nvenc" : "libx265"));
    avcodec_free_context(&w->codec);
    if (!codec || !(w->codec = avcodec_alloc_context3(codec)))
        return false;
    AVCodecContext *c = w->codec;
    c->width = width;
    c->height = height;
    c->framerate = rate;
    c->time_base = av_inv_q(rate);
    c->pix_fmt = h264 ? (nvenc ? AV_PIX_FMT_NV12 : AV_PIX_FMT_YUV420P)
                      : (nvenc ? AV_PIX_FMT_P010LE : AV_PIX_FMT_YUV420P10LE);
    c->color_range = AVCOL_RANGE_MPEG;
    c->color_primaries = AVCOL_PRI_BT709;
    c->color_trc = AVCOL_TRC_BT709;
    c->colorspace = AVCOL_SPC_BT709;
    c->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
    c->gop_size = lrint(2 * av_q2d(rate));
    c->codec_tag = h264 ? MKTAG('a', 'v', 'c', '1') : MKTAG('h', 'v', 'c', '1');
    av_opt_set(c->priv_data, "profile", h264 ? "high" : "main10", 0);
    av_opt_set(c->priv_data, "preset", nvenc ? "p5" : "fast", 0);
    if (nvenc) {
        double bits = quality == 0 ? 0.16 : quality == 2 ? 0.50 : 0.33;
        c->bit_rate = av_clip64(width * height * av_q2d(rate) * bits, 6000000, 240000000);
    } else {
        av_opt_set(c->priv_data, "crf", quality == 0 ? "23" : quality == 2 ? "14" : "17", 0);
        if (!h264)
            av_opt_set(c->priv_data, "x265-params", "log-level=error", 0);
    }
    if (avcodec_open2(c, codec, NULL) < 0)
        return false;
    if (verbose())
        fprintf(stderr, "Bosmo encoder: %s\n", codec->name);
    return true;
}

Writer *bosmo_writer(const char *path, uint64_t width, uint64_t height, uint64_t num, uint64_t den,
                     uint64_t quality, bool h264) {
    pthread_once(&logs, init_logging);
    if (!num || !den || num > INT_MAX || den > INT_MAX || !width || !height || width > 8192 ||
        height > 8192 || ((width | height) & 1))
        return NULL;
    Writer *w = calloc(1, sizeof(*w));
    if (!w)
        return NULL;
    w->base.destroy = close_writer;
    AVRational rate = {num, den};
    bool nvenc = bosmo_nvidia();
    if (!encoder(w, width, height, rate, nvenc, quality, h264) &&
        !(nvenc && bosmo_auto() && encoder(w, width, height, rate, false, quality, h264)))
        goto fail;
    if (avformat_alloc_output_context2(&w->file, NULL, "mp4", path) < 0)
        goto fail;
    w->stream = avformat_new_stream(w->file, NULL);
    if (!w->stream || avcodec_parameters_from_context(w->stream->codecpar, w->codec) < 0)
        goto fail;
    w->stream->time_base = (AVRational){1, num};
    w->stream->avg_frame_rate = rate;
    av_opt_set_int(w->file->priv_data, "movie_timescale", num, 0);
    if (avio_open(&w->file->pb, path, AVIO_FLAG_WRITE) < 0 || avformat_write_header(w->file, NULL) < 0)
        goto fail;
    w->surface = bosmo_buffer(width * height * 3);
    w->frame = av_frame_alloc();
    w->packet = av_packet_alloc();
    if (!w->frame || !w->packet || !w->surface)
        goto fail;
    w->frame->format = w->codec->pix_fmt;
    w->frame->width = width;
    w->frame->height = height;
    if (av_frame_get_buffer(w->frame, 32) < 0)
        goto fail;
    if (w->codec->pix_fmt != AV_PIX_FMT_P010LE) {
        w->convert = sws_getContext(width, height, AV_PIX_FMT_P010LE, width, height, w->codec->pix_fmt,
                                    SWS_POINT, NULL, NULL, NULL);
        if (!w->convert)
            goto fail;
    }
    return w;
fail:
    close_writer(w);
    return NULL;
}

Buffer *bosmo_surface(Writer *w) {
    return w->surface;
}

static bool send_frame(Writer *w, AVFrame *frame) {
    if (avcodec_send_frame(w->codec, frame) < 0)
        return false;
    for (;;) {
        AVPacket *p = w->packet;
        int status = avcodec_receive_packet(w->codec, p);
        if (status < 0)
            return status == (frame ? AVERROR(EAGAIN) : AVERROR_EOF);
        p->stream_index = w->stream->index;
        p->duration = 1;
        av_packet_rescale_ts(p, w->codec->time_base, w->stream->time_base);
        if (av_interleaved_write_frame(w->file, p) < 0)
            return false;
    }
}
bool bosmo_append(Writer *w, uint64_t index) {
    AVFrame *f = w->frame;
    if (index != w->next || av_frame_make_writable(f) < 0)
        return false;
    int pitch = 2 * f->width;
    const uint8_t *source[] = {w->surface->data, w->surface->data + pitch * f->height, NULL, NULL};
    int stride[] = {pitch, pitch, 0, 0};
    if (w->convert) {
        if (sws_scale(w->convert, source, stride, 0, f->height, f->data, f->linesize) != f->height)
            return false;
    } else {
        for (int i = 0; i < 2; i++)
            for (int j = 0; j < (f->height >> i); j++)
                memcpy(f->data[i] + f->linesize[i] * j, source[i] + pitch * j, pitch);
    }
    f->pts = w->next++;
    f->duration = 1;
    return send_frame(w, f);
}
bool bosmo_flush(Writer *w, uint64_t count) {
    return count == w->next && send_frame(w, NULL) && av_write_trailer(w->file) >= 0 && !w->file->pb->error;
}
