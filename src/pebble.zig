//! Minimal, hand-written Zig bindings to the Pebble C API.
//!
//! There is no `@cImport` and no C source anywhere in this project — every
//! symbol the app and worker need is declared here as a plain `extern`, using
//! the C ABI. The real implementations live in `libpebble.a` and are resolved
//! by the Pebble SDK's linker step (see `wscript`).
//!
//! Struct layouts, enum values and signatures below were taken verbatim from
//! the emery (= Pebble Time 2 / "obelix") SDK headers `pebble.h` /
//! `pebble_worker.h`, so the hand-rolled ABI matches the firmware exactly.

// ───────────────────────────── Opaque handles ─────────────────────────────

pub const Window = opaque {};
pub const Layer = opaque {};
pub const TextLayer = opaque {};

/// `GFont` is an opaque pointer (`FontInfo *`) on the C side.
pub const GFont = ?*anyopaque;
/// `ClickRecognizerRef` is an opaque pointer.
pub const ClickRecognizerRef = ?*anyopaque;

// ───────────────────────────── Geometry / color ───────────────────────────

pub const GPoint = extern struct { x: i16, y: i16 };
pub const GSize = extern struct { w: i16, h: i16 };
pub const GRect = extern struct { origin: GPoint, size: GSize };

pub fn rect(x: i16, y: i16, w: i16, h: i16) GRect {
    return .{ .origin = .{ .x = x, .y = y }, .size = .{ .w = w, .h = h } };
}

/// `GColor8`: a 1-byte ARGB value (2 bits each: a<<6 | r<<4 | g<<2 | b).
pub const GColor = extern struct { argb: u8 };

pub const GColorBlack = GColor{ .argb = 0b11000000 };
pub const GColorWhite = GColor{ .argb = 0b11111111 };
pub const GColorClear = GColor{ .argb = 0b00000000 };
pub const GColorGreen = GColor{ .argb = 0b11001100 };
pub const GColorRed = GColor{ .argb = 0b11110000 };
pub const GColorYellow = GColor{ .argb = 0b11111100 };

// ───────────────────────────── Enums (C ABI = int) ────────────────────────

pub const TimeUnits = c_int;
pub const SECOND_UNIT: TimeUnits = 1 << 0;
pub const MINUTE_UNIT: TimeUnits = 1 << 1;
pub const HOUR_UNIT: TimeUnits = 1 << 2;
pub const DAY_UNIT: TimeUnits = 1 << 3;

pub const ButtonId = c_int;
pub const BUTTON_ID_BACK: ButtonId = 0;
pub const BUTTON_ID_UP: ButtonId = 1;
pub const BUTTON_ID_SELECT: ButtonId = 2;
pub const BUTTON_ID_DOWN: ButtonId = 3;

pub const GTextAlignment = c_int;
pub const GTextAlignmentLeft: GTextAlignment = 0;
pub const GTextAlignmentCenter: GTextAlignment = 1;
pub const GTextAlignmentRight: GTextAlignment = 2;

pub const AppLogLevel = u8;
pub const APP_LOG_LEVEL_INFO: AppLogLevel = 100;

// ───────────────────────────── Time (libc subset) ─────────────────────────

// The emery SDK builds with `-Dtime_t=long`; `long` is 32-bit on this target.
pub const time_t = c_long;

pub const TZ_LEN = 6;
pub const tm = extern struct {
    tm_sec: c_int,
    tm_min: c_int,
    tm_hour: c_int,
    tm_mday: c_int,
    tm_mon: c_int,
    tm_year: c_int,
    tm_wday: c_int,
    tm_yday: c_int,
    tm_isdst: c_int,
    tm_gmtoff: c_int,
    tm_zone: [TZ_LEN]u8,
};

pub extern fn time(tloc: ?*time_t) time_t;
pub extern fn localtime(timep: *const time_t) ?*tm;
pub extern fn strftime(s: [*c]u8, maxsize: usize, format: [*c]const u8, tm_p: ?*const tm) c_int;
pub extern fn clock_is_24h_style() bool;

// ───────────────────────────── Callback types ─────────────────────────────

pub const TickHandler = ?*const fn (tick_time: ?*tm, units_changed: TimeUnits) callconv(.c) void;
pub const ClickHandler = ?*const fn (recognizer: ClickRecognizerRef, context: ?*anyopaque) callconv(.c) void;
pub const ClickConfigProvider = ?*const fn (context: ?*anyopaque) callconv(.c) void;

// ───────────────────────────── App lifecycle / logging ────────────────────

pub extern fn app_event_loop() void;
pub extern fn tick_timer_service_subscribe(tick_units: TimeUnits, handler: TickHandler) void;
pub extern fn tick_timer_service_unsubscribe() void;
pub extern fn app_log(level: AppLogLevel, src_filename: [*c]const u8, src_line: c_int, fmt: [*c]const u8, ...) void;

// ───────────────────────────── Windows / layers ───────────────────────────

pub extern fn window_create() ?*Window;
pub extern fn window_destroy(window: ?*Window) void;
pub extern fn window_stack_push(window: ?*Window, animated: bool) void;
pub extern fn window_get_root_layer(window: ?*Window) ?*Layer;
pub extern fn window_set_background_color(window: ?*Window, background_color: GColor) void;
pub extern fn window_set_click_config_provider(window: ?*Window, provider: ClickConfigProvider) void;
pub extern fn window_single_click_subscribe(button_id: ButtonId, handler: ClickHandler) void;
pub extern fn window_long_click_subscribe(button_id: ButtonId, delay_ms: u16, down_handler: ClickHandler, up_handler: ClickHandler) void;

pub extern fn layer_get_bounds(layer: ?*const Layer) GRect;
pub extern fn layer_add_child(parent: ?*Layer, child: ?*Layer) void;

pub extern fn text_layer_create(frame: GRect) ?*TextLayer;
pub extern fn text_layer_destroy(text_layer: ?*TextLayer) void;
pub extern fn text_layer_set_text(text_layer: ?*TextLayer, text: [*c]const u8) void;
pub extern fn text_layer_set_font(text_layer: ?*TextLayer, font: GFont) void;
pub extern fn text_layer_set_text_color(text_layer: ?*TextLayer, color: GColor) void;
pub extern fn text_layer_set_background_color(text_layer: ?*TextLayer, color: GColor) void;
pub extern fn text_layer_set_text_alignment(text_layer: ?*TextLayer, alignment: GTextAlignment) void;
pub extern fn text_layer_get_layer(text_layer: ?*TextLayer) ?*Layer;

pub extern fn fonts_get_system_font(font_key: [*c]const u8) GFont;

// ───────────────────────────── Speaker ────────────────────────────────────
//
// The Pebble Time 2 has a real speaker. `speaker_*` are intentionally absent
// from `pebble_worker.h`, but the symbols live in the shared `libpebble.a`, so
// declaring them by hand works for both the app and the background worker.

pub const SpeakerWaveform = u8;
pub const SpeakerWaveformSine: SpeakerWaveform = 0;
pub const SpeakerWaveformSquare: SpeakerWaveform = 1;
pub const SpeakerWaveformTriangle: SpeakerWaveform = 2;
pub const SpeakerWaveformSawtooth: SpeakerWaveform = 3;

/// One note in a melody. `midi_note` 0 is a rest; 60 = C4. `velocity` 0 means
/// "use the playback volume". Matches the (packed) C `SpeakerNote` layout.
pub const SpeakerNote = extern struct {
    midi_note: u8,
    waveform: u8,
    duration_ms: u16,
    velocity: u8,
    reserved: u8 = 0,
};

pub const SpeakerStatus = c_int;

pub extern fn speaker_play_notes(notes: [*c]const SpeakerNote, num_notes: u32, volume: u8) bool;
pub extern fn speaker_play_tone(frequency_hz: u16, duration_ms: u32, volume: u8, waveform: SpeakerWaveform) bool;
pub extern fn speaker_set_volume(volume: u8) void;
pub extern fn speaker_stop() void;
pub extern fn speaker_get_status() SpeakerStatus;

// ───────────────────────────── Persistent storage ─────────────────────────
// Shared between the foreground app and its background worker (same UUID).

pub extern fn persist_exists(key: u32) bool;
pub extern fn persist_read_bool(key: u32) bool;
pub extern fn persist_read_int(key: u32) i32;
pub extern fn persist_write_bool(key: u32, value: bool) c_int;
pub extern fn persist_write_int(key: u32, value: i32) c_int;

// ───────────────────────────── Background worker ──────────────────────────

pub const AppWorkerResult = c_int;
pub const APP_WORKER_RESULT_SUCCESS: AppWorkerResult = 0;

pub extern fn app_worker_is_running() bool;
pub extern fn app_worker_launch() AppWorkerResult;
pub extern fn app_worker_kill() AppWorkerResult;
pub extern fn worker_event_loop() void;

// ─────────────────────────── Shared chime logic ───────────────────────────
//
// Kept here so the foreground "Test" action and the background worker play
// byte-for-byte identical beeps. A Casio F-91W's hourly signal is a short,
// high (~2 kHz) square-wave piezo beep, so we use a square wave at MIDI note
// 96 (≈2093 Hz). Note/rest durations are in milliseconds.

pub const Style = struct {
    pub const single: i32 = 0;
    pub const double: i32 = 1; // Casio "beep-beep"
    pub const triple: i32 = 2;
    pub const strike: i32 = 3; // one beep per hour (12-hour clock)
};

const VOLUME: u8 = 100;
// Casio piezo beeps sit around ~4 kHz. MIDI note 108 = C8 ≈ 4186 Hz; step by
// ±1 (semitone) to fine-tune: 107≈3951 Hz, 109≈4435 Hz.
const BEEP_MIDI: u8 = 108;
const WAVE = SpeakerWaveformSquare;

fn note(midi: u8, dur: u16) SpeakerNote {
    return .{ .midi_note = midi, .waveform = WAVE, .duration_ms = dur, .velocity = 0 };
}

const beep_single = [_]SpeakerNote{note(BEEP_MIDI, 220)};
const beep_double = [_]SpeakerNote{ note(BEEP_MIDI, 160), note(0, 90), note(BEEP_MIDI, 160) };
const beep_triple = [_]SpeakerNote{ note(BEEP_MIDI, 130), note(0, 80), note(BEEP_MIDI, 130), note(0, 80), note(BEEP_MIDI, 130) };
var strike_buf: [25]SpeakerNote = undefined;

/// Beep the chime for `style`. For `Style.strike`, beep `hour12` times.
pub fn playChime(style: i32, hour12: u32) void {
    const ok = switch (style) {
        Style.single => speaker_play_notes(&beep_single, beep_single.len, VOLUME),
        Style.triple => speaker_play_notes(&beep_triple, beep_triple.len, VOLUME),
        Style.strike => blk: {
            const count: u32 = if (hour12 == 0 or hour12 > 12) 12 else hour12;
            var k: usize = 0;
            var i: u32 = 0;
            while (i < count) : (i += 1) {
                strike_buf[k] = note(BEEP_MIDI, 130);
                k += 1;
                if (i + 1 < count) {
                    strike_buf[k] = note(0, 200); // gap between strikes
                    k += 1;
                }
            }
            break :blk speaker_play_notes(&strike_buf, @intCast(k), VOLUME);
        },
        else => speaker_play_notes(&beep_double, beep_double.len, VOLUME),
    };

    app_log(APP_LOG_LEVEL_INFO, "pebble.zig", @intCast(@src().line), "chime style=%d hour=%d started=%d", @as(c_int, style), @as(c_int, @intCast(hour12)), @as(c_int, @intFromBool(ok)));
}
