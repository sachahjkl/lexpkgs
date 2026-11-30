// The exports of the module of miniaudio 0.11.21 (src/md/c_packages.md): the
// linear resampler and the volume and clipping functions of miniaudio over
// interleaved signed 16-bit samples, the sample format of the sound rings of
// modus. The resampler takes its memory from a heap of the arena that the
// caller lends, and frees it before the call returns.
//
// miniaudio is one header. This file compiles its implementation, so the
// exports can call ma_apply_volume_unclipped_s16, which miniaudio keeps
// static.
#include "lexpkgs_glue.h"
#include "miniaudio_conf.h"
#define MINIAUDIO_IMPLEMENTATION
#include "miniaudio.h"

// The number of each export in miniaudio.manifest, from 1: the operation of
// its error record.
enum Miniaudio_Export {
  MINIAUDIO_EXPORT_RESAMPLE = 1,
  MINIAUDIO_EXPORT_MIX = 2,
};

// Format property: a sound ring of modus carries 1 to 8 interleaved channels.
#define MINIAUDIO_CHANNELS_MINIMUM 1
#define MINIAUDIO_CHANNELS_MAXIMUM 8

// Plan value: the rates of the sound rings of modus, from the telephone rate
// to the highest rate of studio audio. miniaudio itself takes any rate above
// 0 (MA_MIN_SAMPLE_RATE and MA_MAX_SAMPLE_RATE only name its standard rates).
#define MINIAUDIO_RATE_MINIMUM 8000
#define MINIAUDIO_RATE_MAXIMUM 192000

// Format property: one sample is a signed 16-bit integer.
#define MINIAUDIO_SAMPLE_BYTES 2

// Computed: ma_linear_resampler_get_expected_output_frame_count multiplies the
// count of input frames by the output rate in 64 bits, so a count of frames
// above this bound can overflow.
#define MINIAUDIO_RESAMPLE_FRAMES_MAXIMUM (UINT64_MAX / MINIAUDIO_RATE_MAXIMUM)

// Format property: the fixed-point volume of miniaudio is an ma_int16 in units
// of 1/256 (ma_float_to_fixed_16): 256 is a gain of 1, and 32767 is the
// largest gain, near 128.
#define MINIAUDIO_GAIN_MAXIMUM 32767

// Inline capacity: the 32-bit sums of one step of the mix, on the stack.
#define MINIAUDIO_MIX_STEP_SAMPLES 1024

// The allocation callbacks of miniaudio over the heap of the call.
static void *miniaudio_glue_allocate(size_t size, void *heap) {
  return modus_heap_allocate((Modus_Heap *)heap, size);
}

static void *miniaudio_glue_reallocate(void *address, size_t size, void *heap) {
  return modus_heap_resize((Modus_Heap *)heap, address, size);
}

static void miniaudio_glue_free(void *address, void *heap) {
  if (address)
    modus_heap_release((Modus_Heap *)heap, address);
}

static Modus_Answer miniaudio_refuse_place(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                           Glue_Place place) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_ADDRESS,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)place.capacity, 0, 0);
}

static Modus_Answer miniaudio_refuse_range(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                           int64_t value, int64_t minimum, int64_t maximum) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                     MODUS_ERROR_UNIT_NONE, argument, value, value < minimum ? minimum : maximum, 0);
}

static Modus_Answer miniaudio_refuse_multiple(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                              uint64_t value, uint64_t unit) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_NOT_MULTIPLE,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)value, (int64_t)unit, (int64_t)(value % unit));
}

static Modus_Answer miniaudio_refuse_arena(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                           Glue_Place arena, ma_result result) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_FULL,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)arena.count, 0, (int64_t)result);
}

// The refusal of a result of miniaudio: memory that the arena did not give,
// or a call that miniaudio refuses as a whole.
static Modus_Answer miniaudio_refuse_result(Modus_Error_Record *error, int64_t operation, int64_t arena_argument,
                                            Glue_Place arena, ma_result result) {
  if (result == MA_OUT_OF_MEMORY)
    return miniaudio_refuse_arena(error, operation, arena_argument, arena, result);
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_VALUE,
                     MODUS_ERROR_UNIT_NONE, 0, 0, 0, (int64_t)result);
}

// The checks of a place of samples: whole frames, at an address of a sample.
// at is the first byte that the export reads or writes.
static int miniaudio_frames_check(Modus_Answer *answer, Modus_Error_Record *error, int64_t operation,
                                  int64_t argument, uint64_t count, uint64_t at, uint64_t frame_bytes) {
  if (count % frame_bytes != 0) {
    *answer = miniaudio_refuse_multiple(error, operation, argument, count, frame_bytes);
    return 0;
  }
  if (at % MINIAUDIO_SAMPLE_BYTES != 0) {
    *answer = miniaudio_refuse_multiple(error, operation, argument, at, MINIAUDIO_SAMPLE_BYTES);
    return 0;
  }
  return 1;
}

Modus_Answer miniaudio_resample(const Glue_Place *source_place, Glue_Place *destination_place, int64_t channels,
                                int64_t source_rate, int64_t destination_rate, Glue_Place *arena_place,
                                Modus_Error_Record *error) {
  const int64_t operation = MINIAUDIO_EXPORT_RESAMPLE;
  Glue_Place source = glue_place_read(source_place);
  Glue_Place destination = glue_place_read(destination_place);
  Glue_Place arena = glue_place_read(arena_place);
  if (!glue_place_valid(source))
    return miniaudio_refuse_place(error, operation, 1, source);
  if (!glue_place_valid(destination))
    return miniaudio_refuse_place(error, operation, 2, destination);
  if (channels < MINIAUDIO_CHANNELS_MINIMUM || channels > MINIAUDIO_CHANNELS_MAXIMUM)
    return miniaudio_refuse_range(error, operation, 3, channels, MINIAUDIO_CHANNELS_MINIMUM,
                                  MINIAUDIO_CHANNELS_MAXIMUM);
  if (source_rate < MINIAUDIO_RATE_MINIMUM || source_rate > MINIAUDIO_RATE_MAXIMUM)
    return miniaudio_refuse_range(error, operation, 4, source_rate, MINIAUDIO_RATE_MINIMUM, MINIAUDIO_RATE_MAXIMUM);
  if (destination_rate < MINIAUDIO_RATE_MINIMUM || destination_rate > MINIAUDIO_RATE_MAXIMUM)
    return miniaudio_refuse_range(error, operation, 5, destination_rate, MINIAUDIO_RATE_MINIMUM,
                                  MINIAUDIO_RATE_MAXIMUM);
  if (source.count == 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  uint64_t frame_bytes = (uint64_t)channels * MINIAUDIO_SAMPLE_BYTES;
  Modus_Answer answer;
  if (!miniaudio_frames_check(&answer, error, operation, 1, source.count, source.address, frame_bytes))
    return answer;
  if (!miniaudio_frames_check(&answer, error, operation, 2, 0, destination.address + destination.count, frame_bytes))
    return answer;
  uint64_t source_frames = source.count / frame_bytes;
  if (source_frames > MINIAUDIO_RESAMPLE_FRAMES_MAXIMUM)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                       MODUS_ERROR_UNIT_FRAMES, 1, (int64_t)source_frames, (int64_t)MINIAUDIO_RESAMPLE_FRAMES_MAXIMUM,
                       0);

  Modus_Heap heap;
  if (!glue_heap_open(&heap, arena))
    return miniaudio_refuse_arena(error, operation, 6, arena, MA_OUT_OF_MEMORY);
  ma_allocation_callbacks callbacks = {&heap, miniaudio_glue_allocate, miniaudio_glue_reallocate,
                                       miniaudio_glue_free};
  ma_linear_resampler_config config = ma_linear_resampler_config_init(ma_format_s16, (ma_uint32)channels,
                                                                      (ma_uint32)source_rate,
                                                                      (ma_uint32)destination_rate);
  ma_linear_resampler resampler;
  ma_result result = ma_linear_resampler_init(&config, &callbacks, &resampler);
  if (result != MA_SUCCESS) {
    answer = miniaudio_refuse_result(error, operation, 6, arena, result);
    glue_heap_close(&heap);
    return answer;
  }
  // The frames that miniaudio gives for the whole input: the output must hold
  // them all, because a call keeps no resampler for a next call.
  ma_uint64 expected_frames = 0;
  result = ma_linear_resampler_get_expected_output_frame_count(&resampler, source_frames, &expected_frames);
  uint64_t room = glue_append_room(destination);
  uint64_t needed = expected_frames * frame_bytes;
  if (result != MA_SUCCESS) {
    answer = miniaudio_refuse_result(error, operation, 6, arena, result);
  } else if (room < needed) {
    answer = glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                         MODUS_ERROR_UNIT_BYTES, 2, (int64_t)room, (int64_t)needed, 0);
  } else {
    ma_uint64 frames_in = source_frames;
    ma_uint64 frames_out = expected_frames;
    result = ma_linear_resampler_process_pcm_frames(&resampler, (const void *)(uintptr_t)source.address, &frames_in,
                                                    glue_append_at(destination), &frames_out);
    if (result != MA_SUCCESS) {
      answer = miniaudio_refuse_result(error, operation, 6, arena, result);
    } else {
      uint64_t written = frames_out * frame_bytes;
      glue_append_count(destination_place, destination, written);
      answer = glue_success((int64_t)written);
    }
  }
  ma_linear_resampler_uninit(&resampler, &callbacks);
  glue_heap_close(&heap);
  return answer;
}

Modus_Answer miniaudio_mix(const Glue_Place *source_place, Glue_Place *destination_place, int64_t channels,
                           int64_t gain, Modus_Error_Record *error) {
  const int64_t operation = MINIAUDIO_EXPORT_MIX;
  Glue_Place source = glue_place_read(source_place);
  Glue_Place destination = glue_place_read(destination_place);
  if (!glue_place_valid(source))
    return miniaudio_refuse_place(error, operation, 1, source);
  if (!glue_place_valid(destination))
    return miniaudio_refuse_place(error, operation, 2, destination);
  if (channels < MINIAUDIO_CHANNELS_MINIMUM || channels > MINIAUDIO_CHANNELS_MAXIMUM)
    return miniaudio_refuse_range(error, operation, 3, channels, MINIAUDIO_CHANNELS_MINIMUM,
                                  MINIAUDIO_CHANNELS_MAXIMUM);
  if (gain < 0 || gain > MINIAUDIO_GAIN_MAXIMUM)
    return miniaudio_refuse_range(error, operation, 4, gain, 0, MINIAUDIO_GAIN_MAXIMUM);
  if (source.count == 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  uint64_t frame_bytes = (uint64_t)channels * MINIAUDIO_SAMPLE_BYTES;
  Modus_Answer answer;
  if (!miniaudio_frames_check(&answer, error, operation, 1, source.count, source.address, frame_bytes))
    return answer;
  if (!miniaudio_frames_check(&answer, error, operation, 2, destination.count, destination.address, frame_bytes))
    return answer;
  uint64_t frames = source.count / frame_bytes;
  if (destination.count != source.count)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_VALUE,
                       MODUS_ERROR_UNIT_FRAMES, 2, (int64_t)(destination.count / frame_bytes), (int64_t)frames, 0);

  // The sum of each sample in 32 bits, with the volume of miniaudio on the
  // source, then the clip of miniaudio to 16 bits. miniaudio has no function
  // that adds two buffers of s16 samples: ma_mix_pcm_frames_f32 adds f32
  // samples, and its conversion back to s16 multiplies by 32767 and loses
  // one step on many samples.
  const ma_int16 *source_samples = (const ma_int16 *)(uintptr_t)source.address;
  ma_int16 *destination_samples = (ma_int16 *)(uintptr_t)destination.address;
  uint64_t samples = frames * (uint64_t)channels;
  ma_int32 sums[MINIAUDIO_MIX_STEP_SAMPLES];
  for (uint64_t first = 0; first < samples; first += MINIAUDIO_MIX_STEP_SAMPLES) {
    uint64_t step = samples - first < MINIAUDIO_MIX_STEP_SAMPLES ? samples - first : MINIAUDIO_MIX_STEP_SAMPLES;
    for (uint64_t index = 0; index < step; index += 1)
      sums[index] = (ma_int32)destination_samples[first + index] +
                    ma_apply_volume_unclipped_s16(source_samples[first + index], (ma_int16)gain);
    ma_clip_samples_s16(destination_samples + first, sums, step);
  }
  return glue_success((int64_t)frames);
}

int64_t miniaudio_version_number(void) {
  return (int64_t)MA_VERSION_MAJOR * 10000 + (int64_t)MA_VERSION_MINOR * 100 + (int64_t)MA_VERSION_REVISION;
}
