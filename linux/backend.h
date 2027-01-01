// Handles crossing Blood's FFI own their payload unless explicitly borrowed.
#pragma once
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <stdbool.h>
#include <libavutil/frame.h>

typedef struct {
    void (*destroy)(void *);
} Resource;
void bosmo_release(void *ptr);

typedef struct {
    Resource base;
    size_t size;
    unsigned texture;
    uint8_t *data;
} Buffer;
Buffer *bosmo_buffer(size_t size);

typedef struct {
    Resource base;
    AVFrame *image;
    uint64_t index, serial;
} Sample;

bool bosmo_nvidia(void);
bool bosmo_auto(void);
static inline bool verbose(void) {
    return getenv("BOSMO_VERBOSE") != NULL;
}
