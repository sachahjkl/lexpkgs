#+build !freestanding
// The test of the module of miniaudio: the refusals first, then a sine and a
// constant signal through the linear resampler of miniaudio, and the mix of
// known signals with a gain and the clip to 16 bits.
package lexpkgs_tests

import "core:math"
import "core:testing"
import "modus:contract/call_outcome"
import "modus:contract/errors"
import module "modus:contract/module"

Miniaudio_Exports :: struct {
	resample:       proc "c" (source: ^module.Table_Place, destination: ^module.Table_Place, channels: i64, source_rate: i64, destination_rate: i64, arena: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	mix:            proc "c" (source: ^module.Table_Place, destination: ^module.Table_Place, channels: i64, gain: i64, error: ^errors.Error_Record) -> Answer,
	version_number: proc "c" () -> i64,
}

miniaudio_exports :: proc(loaded: Loaded_Module) -> Miniaudio_Exports {
	return {
		resample = auto_cast export_of(loaded, "miniaudio_resample"),
		mix = auto_cast export_of(loaded, "miniaudio_mix"),
		version_number = auto_cast export_of(loaded, "miniaudio_version_number"),
	}
}

// Plan value: the arena of one resampler of 8 channels, with room to spare.
MINIAUDIO_TEST_ARENA_BYTES :: 64 << 10

// The gain of 1 in the fixed-point unit of miniaudio_mix (1/256).
MINIAUDIO_TEST_GAIN_UNITY :: 256

// Plan value: the frames at the start of an output that the test does not
// measure. The low-pass filter of order 4 of the resampler starts from
// silence, so its first outputs rise to the signal.
MINIAUDIO_TEST_SETTLE_FRAMES :: 200

miniaudio_bytes_of :: proc(samples: []i16) -> []u8 {
	return ([^]u8)(raw_data(samples))[:len(samples) * size_of(i16)]
}

miniaudio_samples_of :: proc(bytes: []u8) -> []i16 {
	return ([^]i16)(raw_data(bytes))[:len(bytes) / size_of(i16)]
}

// The count of output frames that ma_linear_resampler_get_expected_output_frame_count
// gives for a new resampler: miniaudio divides both rates by their greatest
// common divisor, starts its time at one whole input frame, and adds one frame
// when the input holds the frame after the last whole output.
miniaudio_expected_frames :: proc(input_frames: u64, source_rate: u64, destination_rate: u64) -> u64 {
	divisor := source_rate
	other := destination_rate
	for other != 0 {
		divisor, other = other, divisor % other
	}
	rate_in := source_rate / divisor
	rate_out := destination_rate / divisor
	output := input_frames * rate_out / rate_in
	needed := 1 + output * (rate_in / rate_out) + output * (rate_in % rate_out) / rate_out
	if needed <= input_frames {
		output += 1
	}
	return output
}

miniaudio_resample_samples :: proc(exports: Miniaudio_Exports, source: []i16, channels: i64, source_rate: i64, destination_rate: i64, arena: []u8) -> (destination: []i16, answer: Answer, error: errors.Error_Record) {
	frames := u64(len(source)) / u64(channels)
	capacity := miniaudio_expected_frames(frames, u64(source_rate), u64(destination_rate)) * u64(channels)
	destination = make([]i16, capacity, context.temp_allocator)
	source_place := place_read(miniaudio_bytes_of(source))
	destination_place := place_append(miniaudio_bytes_of(destination))
	arena_place := place_read(arena)
	answer = exports.resample(&source_place, &destination_place, channels, source_rate, destination_rate, &arena_place, &error)
	destination = destination[:destination_place.count / size_of(i16)]
	return
}

// A sine of one channel, with the amplitude in steps of 16 bits.
miniaudio_sine :: proc(frames: int, frequency: f64, rate: f64, amplitude: f64) -> []i16 {
	samples := make([]i16, frames, context.temp_allocator)
	for &sample, index in samples {
		sample = i16(math.round(amplitude * math.sin(2 * math.PI * frequency * f64(index) / rate)))
	}
	return samples
}

// The frequency of a signal from the first and the last rising zero crossing
// after the settle frames, each found by a linear interpolation between two
// samples.
miniaudio_measured_frequency :: proc(samples: []i16, rate: f64) -> (frequency: f64, crossings: int) {
	first, last := -1.0, -1.0
	for index in MINIAUDIO_TEST_SETTLE_FRAMES ..< len(samples) - 1 {
		before, after := f64(samples[index]), f64(samples[index + 1])
		if before < 0 && after >= 0 {
			at := f64(index) + before / (before - after)
			if first < 0 {
				first = at
			}
			last = at
			crossings += 1
		}
	}
	if crossings < 2 {
		return 0, crossings
	}
	return f64(crossings - 1) * rate / (last - first), crossings
}

miniaudio_peak :: proc(samples: []i16) -> int {
	peak := 0
	for sample in samples[MINIAUDIO_TEST_SETTLE_FRAMES:] {
		peak = max(peak, abs(int(sample)))
	}
	return peak
}

@(test)
miniaudio_builds_freestanding :: proc(t: ^testing.T) {
	expect_freestanding(t, .Miniaudio)
}

@(test)
miniaudio_refuses_bad_arguments :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Miniaudio)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := miniaudio_exports(loaded)
	resample := export_number(loaded, "miniaudio_resample")
	mix := export_number(loaded, "miniaudio_mix")
	arena := make([]u8, MINIAUDIO_TEST_ARENA_BYTES)
	defer delete(arena)
	source := make([]i16, 64, context.temp_allocator)
	for &sample, index in source {
		sample = i16(index * 100)
	}
	source_bytes := miniaudio_bytes_of(source)
	output := make([]u8, 4096, context.temp_allocator)
	arena_place := place_read(arena)
	error: errors.Error_Record

	// An empty input.
	source_place := place_read(source_bytes[:0])
	output_place := place_append(output)
	answer := exports.resample(&source_place, &output_place, 2, 44100, 48000, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Empty, 1, resample)

	// A count of bytes that is not whole frames of 2 channels.
	source_place = place_read(source_bytes[:6])
	answer = exports.resample(&source_place, &output_place, 2, 44100, 48000, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Not_Multiple, 1, resample)
	testing.expect_value(t, error.value, 6)
	testing.expect_value(t, error.limit, 4)
	testing.expect_value(t, error.found, 2)

	// Samples at an odd address.
	source_place = place_read(source_bytes[1:9])
	answer = exports.resample(&source_place, &output_place, 2, 44100, 48000, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Not_Multiple, 1, resample)
	testing.expect_value(t, error.limit, 2)
	testing.expect_value(t, error.found, 1)

	// Channels and rates out of range.
	source_place = place_read(source_bytes)
	answer = exports.resample(&source_place, &output_place, 0, 44100, 48000, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 3, resample)
	testing.expect_value(t, error.limit, 1)
	answer = exports.resample(&source_place, &output_place, 9, 44100, 48000, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 3, resample)
	testing.expect_value(t, error.value, 9)
	testing.expect_value(t, error.limit, 8)
	answer = exports.resample(&source_place, &output_place, 2, 7999, 48000, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 4, resample)
	testing.expect_value(t, error.limit, 8000)
	answer = exports.resample(&source_place, &output_place, 2, 44100, 192001, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 5, resample)
	testing.expect_value(t, error.limit, 192000)

	// An output too small: no byte is written, and the record names the bytes
	// of the frames that miniaudio gives.
	needed := i64(miniaudio_expected_frames(32, 44100, 48000) * 4)
	small_output := place_append(output[:needed - 4])
	answer = exports.resample(&source_place, &small_output, 2, 44100, 48000, &arena_place, &error)
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 2, resample)
	testing.expect_value(t, error.value, needed - 4)
	testing.expect_value(t, error.limit, needed)
	testing.expect_value(t, small_output.count, 0)

	// An arena of no byte, and an arena too small for the resampler.
	empty_arena := place_read(arena[:0])
	answer = exports.resample(&source_place, &output_place, 2, 44100, 48000, &empty_arena, &error)
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 6, resample)
	small_arena := place_read(arena[:128])
	answer = exports.resample(&source_place, &output_place, 2, 44100, 48000, &small_arena, &error)
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 6, resample)
	testing.expect_value(t, error.value, 128)
	testing.expect_value(t, output_place.count, 0)

	// A place with no address and a capacity names no memory.
	no_memory := module.Table_Place{0, 0, 16}
	answer = exports.resample(&source_place, &no_memory, 2, 44100, 48000, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 2, resample)

	// The mix: an empty source, a gain out of range, a destination that is not
	// whole frames, and two different frame counts.
	destination := make([]i16, 64, context.temp_allocator)
	destination_bytes := miniaudio_bytes_of(destination)
	destination_place := place_read(destination_bytes)
	source_place = place_read(source_bytes[:0])
	answer = exports.mix(&source_place, &destination_place, 2, MINIAUDIO_TEST_GAIN_UNITY, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Empty, 1, mix)
	source_place = place_read(source_bytes)
	answer = exports.mix(&source_place, &destination_place, 2, -1, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 4, mix)
	testing.expect_value(t, error.limit, 0)
	answer = exports.mix(&source_place, &destination_place, 2, 32768, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 4, mix)
	testing.expect_value(t, error.limit, 32767)
	answer = exports.mix(&source_place, &destination_place, 9, MINIAUDIO_TEST_GAIN_UNITY, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 3, mix)
	odd_destination := place_read(destination_bytes[:10])
	answer = exports.mix(&source_place, &odd_destination, 2, MINIAUDIO_TEST_GAIN_UNITY, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Not_Multiple, 2, mix)
	short_destination := place_read(destination_bytes[:64])
	answer = exports.mix(&source_place, &short_destination, 2, MINIAUDIO_TEST_GAIN_UNITY, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Value, 2, mix)
	testing.expect_value(t, errors.Unit(error.unit), errors.Unit.Frames)
	testing.expect_value(t, error.value, 16)
	testing.expect_value(t, error.limit, 32)
	for sample in destination {
		testing.expect_value(t, sample, 0)
	}
}

@(test)
miniaudio_resamples_real_signals :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Miniaudio)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := miniaudio_exports(loaded)
	testing.expect_value(t, exports.version_number(), i64(1121))
	arena := make([]u8, MINIAUDIO_TEST_ARENA_BYTES)
	defer delete(arena)

	// One second of a sine of 1 kHz at 44100 Hz, to 48000 Hz and back.
	AMPLITUDE :: 16000.0
	sine := miniaudio_sine(44100, 1000, 44100, AMPLITUDE)
	up, answer, error := miniaudio_resample_samples(exports, sine, 1, 44100, 48000, arena)
	if !testing.expectf(t, answer.outcome == .Succeeded, "44100 Hz to 48000 Hz: %v %v", answer, error) {
		return
	}
	testing.expect_value(t, len(up), int(miniaudio_expected_frames(44100, 44100, 48000)))
	testing.expect_value(t, len(up), 48000)
	testing.expect_value(t, answer.value, i64(len(up) * size_of(i16)))
	down, down_answer, down_error := miniaudio_resample_samples(exports, up, 1, 48000, 44100, arena)
	if !testing.expectf(t, down_answer.outcome == .Succeeded, "48000 Hz to 44100 Hz: %v %v", down_answer, down_error) {
		return
	}
	testing.expect_value(t, len(down), int(miniaudio_expected_frames(48000, 48000, 44100)))
	testing.expect_value(t, len(down), 44100)

	// The frequency stays 1 kHz within 0.5 Hz: the interpolated crossings of
	// a clean sine over one second give it to a few hundredths of a hertz.
	// The peak stays within 2% of the amplitude: the low-pass filter of the
	// resampler cuts at 22050 Hz, far above 1 kHz.
	Measured :: struct {
		name:    string,
		samples: []i16,
		rate:    f64,
	}
	for measured in ([?]Measured{{"input", sine, 44100}, {"at 48000 Hz", up, 48000}, {"back at 44100 Hz", down, 44100}}) {
		frequency, crossings := miniaudio_measured_frequency(measured.samples, measured.rate)
		testing.expectf(t, abs(frequency - 1000) < 0.5, "%s: the frequency is %.3f Hz over %d crossings", measured.name, frequency, crossings)
		peak := miniaudio_peak(measured.samples)
		testing.expectf(t, abs(f64(peak) - AMPLITUDE) < AMPLITUDE * 0.02, "%s: the peak is %d", measured.name, peak)
	}

	// A count of frames that the rates do not divide: the count of miniaudio.
	odd, odd_answer, _ := miniaudio_resample_samples(exports, sine[:1001], 1, 44100, 48000, arena)
	testing.expect_value(t, odd_answer.outcome, call_outcome.Call_Outcome.Succeeded)
	testing.expect_value(t, len(odd), int(miniaudio_expected_frames(1001, 44100, 48000)))

	// A constant signal of 2 channels stays constant after the settle frames:
	// in each channel, the samples differ by 3 steps at most, because the
	// fixed-point filter and the interpolation round each output frame on its
	// own. The level of the
	// output is the level of the input times the gain at 0 Hz of the low-pass
	// filter. On 16-bit samples, miniaudio gives the filter fixed-point
	// coefficients, so that gain departs from 1 when the cutoff is far below
	// the rate of the filter: 2 steps of 20000 between 44100 Hz and 48000 Hz,
	// and 2% (400 steps of 20000) between 8000 Hz and 192000 Hz, a cutoff 24
	// times below the rate.
	Constant_Case :: struct {
		source_rate:      i64,
		destination_rate: i64,
		level_steps:      int,
	}
	constant := make([]i16, 2 * 19200, context.temp_allocator)
	for index in 0 ..< len(constant) / 2 {
		constant[2 * index] = 10000
		constant[2 * index + 1] = -20000
	}
	for item in ([?]Constant_Case{{44100, 48000, 2}, {48000, 44100, 2}, {8000, 192000, 400}, {192000, 8000, 400}}) {
		frames := u64(len(constant) / 2)
		result, result_answer, result_error := miniaudio_resample_samples(exports, constant, 2, item.source_rate, item.destination_rate, arena)
		if !testing.expectf(t, result_answer.outcome == .Succeeded, "%v: %v %v", item, result_answer, result_error) {
			continue
		}
		result_frames := len(result) / 2
		testing.expect_value(t, u64(result_frames), miniaudio_expected_frames(frames, u64(item.source_rate), u64(item.destination_rate)))
		settle := MINIAUDIO_TEST_SETTLE_FRAMES * int(max(1, item.destination_rate / item.source_rate))
		if !testing.expectf(t, result_frames > 2 * settle, "%v: %d frames", item, result_frames) {
			continue
		}
		for channel in 0 ..< 2 {
			lowest, highest := 32767, -32768
			for index in settle ..< result_frames {
				lowest = min(lowest, int(result[2 * index + channel]))
				highest = max(highest, int(result[2 * index + channel]))
			}
			level := int(constant[channel])
			testing.expectf(t, highest - lowest <= 3, "%v channel %d: the samples go from %d to %d", item, channel, lowest, highest)
			testing.expectf(t, abs(lowest - level) <= item.level_steps && abs(highest - level) <= item.level_steps, "%v channel %d: the level %d..%d is far from %d", item, channel, lowest, highest, level)
		}
	}
}

@(test)
miniaudio_mixes_known_signals :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Miniaudio)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := miniaudio_exports(loaded)

	// More samples than one step of the mix in the module (1024).
	FRAMES :: 3000
	first := miniaudio_sine(2 * FRAMES, 440, 48000, 9000)
	second := miniaudio_sine(2 * FRAMES, 1000, 48000, 7000)
	gains := [?]i64{MINIAUDIO_TEST_GAIN_UNITY, MINIAUDIO_TEST_GAIN_UNITY / 2, 3 * MINIAUDIO_TEST_GAIN_UNITY / 2, 0}
	for gain in gains {
		destination := make([]i16, len(second), context.temp_allocator)
		copy(destination, second)
		source_place := place_read(miniaudio_bytes_of(first))
		destination_place := place_read(miniaudio_bytes_of(destination))
		error: errors.Error_Record
		answer := exports.mix(&source_place, &destination_place, 2, gain, &error)
		if !testing.expectf(t, answer.outcome == .Succeeded && answer.value == FRAMES, "gain %d: %v %v", gain, answer, error) {
			continue
		}
		// The volume of miniaudio on 16-bit samples: (sample * gain) >> 8, an
		// arithmetic shift. No sum here passes 16 bits.
		wrong := 0
		for index in 0 ..< len(destination) {
			expected := i32(second[index]) + ((i32(first[index]) * i32(gain)) >> 8)
			if i32(destination[index]) != expected {
				wrong += 1
			}
		}
		testing.expectf(t, wrong == 0, "gain %d: %d samples differ from the sum", gain, wrong)
	}

	// The clip of miniaudio: sums above 32767 and below -32768 stop there.
	source := []i16{10000, -10000, 20000, -20000, 32767, -32768, 100, -100}
	destination := []i16{30000, -30000, 20000, -20000, 32767, -32768, 32700, -32700}
	expected := []i16{32767, -32768, 32767, -32768, 32767, -32768, 32767, -32768}
	source_place := place_read(miniaudio_bytes_of(source))
	destination_place := place_read(miniaudio_bytes_of(destination))
	error: errors.Error_Record
	answer := exports.mix(&source_place, &destination_place, 1, MINIAUDIO_TEST_GAIN_UNITY, &error)
	testing.expect_value(t, answer.outcome, call_outcome.Call_Outcome.Succeeded)
	testing.expect_value(t, answer.value, i64(len(source)))
	for index in 0 ..< len(expected) {
		testing.expectf(t, destination[index] == expected[index], "sample %d: %d, expected %d", index, destination[index], expected[index])
	}

	// A large gain clips too: 20000 times 4 is far above 32767.
	loud := []i16{20000, -20000, 1000, -1000}
	quiet := []i16{0, 0, 0, 0}
	source_place = place_read(miniaudio_bytes_of(loud))
	destination_place = place_read(miniaudio_bytes_of(quiet))
	answer = exports.mix(&source_place, &destination_place, 2, 4 * MINIAUDIO_TEST_GAIN_UNITY, &error)
	testing.expect_value(t, answer.outcome, call_outcome.Call_Outcome.Succeeded)
	testing.expect_value(t, answer.value, 2)
	testing.expect_value(t, quiet[0], 32767)
	testing.expect_value(t, quiet[1], -32768)
	testing.expect_value(t, quiet[2], 4000)
	testing.expect_value(t, quiet[3], -4000)
}
