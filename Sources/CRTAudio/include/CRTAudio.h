#ifndef CRTAUDIO_H
#define CRTAUDIO_H

#include <stdint.h>
#ifdef __APPLE__
#include <CoreAudio/CoreAudio.h>
#endif

/* Single-producer / single-consumer ring of mono float audio blocks.
 * The producer side never allocates, locks or calls into any runtime. */
typedef struct gl_ring gl_ring;

typedef struct {
    uint64_t host_time;     /* host clock units of the first sample */
    int64_t  sample_index;  /* running index of the first sample, dropped blocks included */
    uint32_t frames;
} gl_block_info;

gl_ring *gl_ring_create(uint32_t sample_capacity, uint32_t block_capacity);
void gl_ring_destroy(gl_ring *ring);

/* Producer. Copies `frames` samples taking one every `stride` floats.
 * Returns 1 on success, 0 if the block was dropped because the ring is full. */
int gl_ring_write(gl_ring *ring, const float *source, uint32_t stride, uint32_t frames, uint64_t host_time);

/* Consumer. Returns the frame count of the next block (copied into destination),
 * 0 if empty, or -1 if the block did not fit and was discarded. */
int32_t gl_ring_read(gl_ring *ring, float *destination, uint32_t max_frames, gl_block_info *info);

uint64_t gl_ring_overruns(const gl_ring *ring);

#ifdef __APPLE__
/* IOProc context: fill before starting the device, do not mutate while running. */
typedef struct {
    gl_ring *ring;
    uint32_t channel; /* zero-based across all input streams */
} gl_capture;

/* Nullability must match AudioDeviceIOProc for Swift to accept the pointer. */
#pragma clang assume_nonnull begin
OSStatus gl_capture_ioproc(AudioObjectID device, const AudioTimeStamp *now,
                           const AudioBufferList *input, const AudioTimeStamp *input_time,
                           AudioBufferList *output, const AudioTimeStamp *output_time,
                           void * _Nullable client);
#pragma clang assume_nonnull end
#endif

#endif
