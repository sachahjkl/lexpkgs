// Zero-POSIX pure DSP mixer and resampler adapter for miniaudio.
// Disables all device I/O, threads, stdio, and dynamic loading; operates strictly
// on caller-lent interleaved 16-bit PCM buffers destined for modus sound rings.
#include <stddef.h>
#include <stdint.h>

#define MA_NO_DEVICE_IO 1
#define MA_NO_THREADING 1
#define MA_NO_STDIO 1
#define MA_NO_RUNTIME_LINKING 1
#define MA_NO_ENCODING 1
#define MA_NO_RESOURCE_MANAGER 1
#define MA_NO_ENGINE 1

// Format property: modus sound rings carry 1 to 8 interleaved PCM channels.
enum { AUDIO_CHANNELS_LIMIT = 8 };
// Format property: supported PCM sample rates span 8 kHz to 192 kHz.
enum { AUDIO_RATE_HZ_MIN = 8000, AUDIO_RATE_HZ_MAX = 192000 };
// Plan value: cap per-call frame count to keep one call bounded inside one audio period.
enum { AUDIO_FRAMES_PER_CALL_LIMIT = 65536 };

typedef enum Audio_Mix_Status {
  AUDIO_MIX_OK = 0,
  AUDIO_MIX_EMPTY_INPUT = 1,
  AUDIO_MIX_CHANNELS_OUT_OF_RANGE = 2,
  AUDIO_MIX_RATE_OUT_OF_RANGE = 3,
  AUDIO_MIX_FRAMES_OUT_OF_RANGE = 4,
} Audio_Mix_Status;

typedef long long Word;

static int16_t clamp_i16(int32_t sample) {
  if (sample > 32767) {
    return 32767;
  }
  if (sample < -32768) {
    return -32768;
  }
  return (int16_t)sample;
}

// Mixes source frames into destination frames using fixed-point Q15 gain (32768 == 1.0).
Word audio_mix_pcm16_saturating(Word destination_pcm, Word source_pcm, Word frame_count,
                                Word channel_count, Word gain_q15) {
  if (destination_pcm == 0 || source_pcm == 0) {
    return -(Word)AUDIO_MIX_EMPTY_INPUT;
  }
  if (channel_count <= 0 || channel_count > AUDIO_CHANNELS_LIMIT) {
    return -(Word)AUDIO_MIX_CHANNELS_OUT_OF_RANGE;
  }
  if (frame_count <= 0 || frame_count > AUDIO_FRAMES_PER_CALL_LIMIT) {
    return -(Word)AUDIO_MIX_FRAMES_OUT_OF_RANGE;
  }
  int16_t *dst = (int16_t *)(uintptr_t)destination_pcm;
  const int16_t *src = (const int16_t *)(uintptr_t)source_pcm;
  size_t sample_count = (size_t)frame_count * (size_t)channel_count;
  for (size_t index = 0; index < sample_count; ++index) {
    int32_t scaled = (int32_t)(((int64_t)src[index] * (int64_t)gain_q15) >> 15);
    dst[index] = clamp_i16((int32_t)dst[index] + scaled);
  }
  return frame_count;
}

// Performs deterministic fixed-point linear resampling with zero floating-point drift.
Word audio_resample_linear_pcm16(Word source_pcm, Word source_frames, Word source_rate_hz,
                                 Word destination_pcm, Word destination_frames,
                                 Word destination_rate_hz, Word channel_count) {
  if (source_pcm == 0 || destination_pcm == 0) {
    return -(Word)AUDIO_MIX_EMPTY_INPUT;
  }
  if (channel_count <= 0 || channel_count > AUDIO_CHANNELS_LIMIT) {
    return -(Word)AUDIO_MIX_CHANNELS_OUT_OF_RANGE;
  }
  if (source_rate_hz < AUDIO_RATE_HZ_MIN || source_rate_hz > AUDIO_RATE_HZ_MAX ||
      destination_rate_hz < AUDIO_RATE_HZ_MIN || destination_rate_hz > AUDIO_RATE_HZ_MAX) {
    return -(Word)AUDIO_MIX_RATE_OUT_OF_RANGE;
  }
  if (source_frames <= 0 || source_frames > AUDIO_FRAMES_PER_CALL_LIMIT ||
      destination_frames <= 0 || destination_frames > AUDIO_FRAMES_PER_CALL_LIMIT) {
    return -(Word)AUDIO_MIX_FRAMES_OUT_OF_RANGE;
  }
  const int16_t *src = (const int16_t *)(uintptr_t)source_pcm;
  int16_t *dst = (int16_t *)(uintptr_t)destination_pcm;
  size_t channels = (size_t)channel_count;
  uint64_t step_q16 = ((uint64_t)source_rate_hz << 16) / (uint64_t)destination_rate_hz;
  uint64_t position_q16 = 0;
  for (size_t frame = 0; frame < (size_t)destination_frames; ++frame) {
    size_t index_a = (size_t)(position_q16 >> 16);
    if (index_a >= (size_t)source_frames) {
      index_a = (size_t)source_frames - 1;
    }
    size_t index_b = (index_a + 1 < (size_t)source_frames) ? (index_a + 1) : index_a;
    uint32_t frac = (uint32_t)(position_q16 & 0xFFFFU);
    for (size_t ch = 0; ch < channels; ++ch) {
      int32_t a = src[index_a * channels + ch];
      int32_t b = src[index_b * channels + ch];
      int32_t interp = a + (int32_t)(((int64_t)(b - a) * (int64_t)frac) >> 16);
      dst[frame * channels + ch] = clamp_i16(interp);
    }
    position_q16 += step_q16;
  }
  return destination_frames;
}
