#include "CRTAudio.h"
#include <stdatomic.h>
#include <stdlib.h>

struct gl_ring {
    float *samples;
    gl_block_info *blocks;
    uint32_t sample_capacity;
    uint32_t block_capacity;
    _Atomic uint64_t sample_head, sample_tail; /* monotonic counters */
    _Atomic uint64_t block_head, block_tail;
    _Atomic uint64_t overruns;
    int64_t produced; /* producer only */
};

gl_ring *gl_ring_create(uint32_t sample_capacity, uint32_t block_capacity) {
    if (sample_capacity == 0 || block_capacity == 0) return NULL;
    gl_ring *r = calloc(1, sizeof(*r));
    if (!r) return NULL;
    r->samples = calloc(sample_capacity, sizeof(float));
    r->blocks = calloc(block_capacity, sizeof(gl_block_info));
    if (!r->samples || !r->blocks) { gl_ring_destroy(r); return NULL; }
    r->sample_capacity = sample_capacity;
    r->block_capacity = block_capacity;
    return r;
}

void gl_ring_destroy(gl_ring *r) {
    if (!r) return;
    free(r->samples);
    free(r->blocks);
    free(r);
}

int gl_ring_write(gl_ring *r, const float *source, uint32_t stride, uint32_t frames, uint64_t host_time) {
    if (frames == 0) return 1;
    uint64_t sh = atomic_load_explicit(&r->sample_head, memory_order_relaxed);
    uint64_t st = atomic_load_explicit(&r->sample_tail, memory_order_acquire);
    uint64_t bh = atomic_load_explicit(&r->block_head, memory_order_relaxed);
    uint64_t bt = atomic_load_explicit(&r->block_tail, memory_order_acquire);
    int64_t index = r->produced;
    r->produced += frames;
    if (frames > r->sample_capacity - (sh - st) || bh - bt >= r->block_capacity) {
        atomic_fetch_add_explicit(&r->overruns, 1, memory_order_relaxed);
        return 0;
    }
    for (uint32_t i = 0; i < frames; i++) {
        r->samples[(sh + i) % r->sample_capacity] = source[(size_t)i * stride];
    }
    gl_block_info *b = &r->blocks[bh % r->block_capacity];
    b->host_time = host_time;
    b->sample_index = index;
    b->frames = frames;
    atomic_store_explicit(&r->sample_head, sh + frames, memory_order_release);
    atomic_store_explicit(&r->block_head, bh + 1, memory_order_release);
    return 1;
}

int32_t gl_ring_read(gl_ring *r, float *destination, uint32_t max_frames, gl_block_info *info) {
    uint64_t bt = atomic_load_explicit(&r->block_tail, memory_order_relaxed);
    uint64_t bh = atomic_load_explicit(&r->block_head, memory_order_acquire);
    if (bt == bh) return 0;
    gl_block_info b = r->blocks[bt % r->block_capacity];
    uint64_t st = atomic_load_explicit(&r->sample_tail, memory_order_relaxed);
    int32_t result = -1;
    if (b.frames <= max_frames) {
        for (uint32_t i = 0; i < b.frames; i++) {
            destination[i] = r->samples[(st + i) % r->sample_capacity];
        }
        if (info) *info = b;
        result = (int32_t)b.frames;
    }
    atomic_store_explicit(&r->sample_tail, st + b.frames, memory_order_release);
    atomic_store_explicit(&r->block_tail, bt + 1, memory_order_release);
    return result;
}

uint64_t gl_ring_overruns(const gl_ring *r) {
    return atomic_load_explicit(&((gl_ring *)r)->overruns, memory_order_relaxed);
}
