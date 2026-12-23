#include "CRTAudio.h"

#ifdef __APPLE__
/* Real-time thread. Only arithmetic and the lock-free ring: no allocation,
 * locks, logging, Swift/Objective-C runtime or UI. */
OSStatus gl_capture_ioproc(AudioObjectID device, const AudioTimeStamp *now,
                           const AudioBufferList *input, const AudioTimeStamp *input_time,
                           AudioBufferList *output, const AudioTimeStamp *output_time,
                           void *client) {
    (void)device; (void)output; (void)output_time;
    gl_capture *capture = client;
    if (!capture || !input) return noErr;
    uint64_t host = (input_time->mFlags & kAudioTimeStampHostTimeValid)
        ? input_time->mHostTime : now->mHostTime;
    uint32_t channel = capture->channel;
    for (UInt32 i = 0; i < input->mNumberBuffers; i++) {
        const AudioBuffer *buffer = &input->mBuffers[i];
        uint32_t channels = buffer->mNumberChannels;
        if (channel >= channels) { channel -= channels; continue; }
        if (!buffer->mData) return noErr;
        uint32_t frames = buffer->mDataByteSize / (channels * (uint32_t)sizeof(float));
        gl_ring_write(capture->ring, (const float *)buffer->mData + channel, channels, frames, host);
        return noErr;
    }
    return noErr;
}
#endif
