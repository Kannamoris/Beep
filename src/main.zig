//! Beep — a Casio-style hourly chime for the Pebble Time 2 (obelix / emery).
//!
//! This is the foreground configuration app. The actual hourly chiming is done
//! by the background worker (`worker_src/worker.zig`) so it keeps working after
//! you leave this screen. Here you turn the chime on/off, pick a style, and
//! toggle the overnight quiet window.
//!
//! Controls:  SELECT = on/off · UP = style · DOWN = quiet hours · hold SELECT = test

const pbl = @import("pebble");

// Persistent storage keys (shared with the worker).
const KEY_ENABLED: u32 = 1;
const KEY_STYLE: u32 = 2;
const KEY_NIGHT: u32 = 3;

// Cached settings.
var enabled: bool = true;
var style: i32 = pbl.Style.double;
var night: bool = true; // quiet 22:00–06:59 by default

// UI state.
var s_window: ?*pbl.Window = null;
var s_title: ?*pbl.TextLayer = null;
var s_status: ?*pbl.TextLayer = null;
var s_style: ?*pbl.TextLayer = null;
var s_night: ?*pbl.TextLayer = null;
var s_clock: ?*pbl.TextLayer = null;
var s_hint: ?*pbl.TextLayer = null;

var clock_buf: [8]u8 = undefined;

// ───────────────────────────── Settings ───────────────────────────────────

fn loadSettings() void {
    if (!pbl.persist_exists(KEY_ENABLED)) {
        // First run: write the defaults so the worker sees them too.
        saveSettings();
        return;
    }
    enabled = pbl.persist_read_bool(KEY_ENABLED);
    style = pbl.persist_read_int(KEY_STYLE);
    night = pbl.persist_read_bool(KEY_NIGHT);
}

fn saveSettings() void {
    _ = pbl.persist_write_bool(KEY_ENABLED, enabled);
    _ = pbl.persist_write_int(KEY_STYLE, style);
    _ = pbl.persist_write_bool(KEY_NIGHT, night);
}

/// Make the worker's running state match `enabled`.
fn syncWorker() void {
    const running = pbl.app_worker_is_running();
    if (enabled and !running) {
        _ = pbl.app_worker_launch();
    } else if (!enabled and running) {
        _ = pbl.app_worker_kill();
    }
}

fn currentHour12() u32 {
    const now = pbl.time(null);
    const t = pbl.localtime(&now) orelse return 12;
    const h = @mod(t.tm_hour, 12);
    return if (h == 0) 12 else @intCast(h);
}

fn styleName(s: i32) [*c]const u8 {
    return switch (s) {
        pbl.Style.single => "Style: Single",
        pbl.Style.triple => "Style: Triple",
        pbl.Style.strike => "Style: Strike hour",
        else => "Style: Double",
    };
}

// ───────────────────────────── Rendering ──────────────────────────────────

fn render() void {
    // Clock (HH:MM, honouring the watch's 12/24h setting).
    const now = pbl.time(null);
    const t = pbl.localtime(&now);
    const fmt: [*c]const u8 = if (pbl.clock_is_24h_style()) "%H:%M" else "%I:%M";
    _ = pbl.strftime(&clock_buf, clock_buf.len, fmt, t);
    pbl.text_layer_set_text(s_clock, &clock_buf);

    pbl.text_layer_set_text(s_status, if (enabled) "CHIME ON" else "CHIME OFF");
    pbl.text_layer_set_text_color(s_status, if (enabled) pbl.GColorGreen else pbl.GColorRed);

    pbl.text_layer_set_text(s_style, styleName(style));
    pbl.text_layer_set_text(s_night, if (night) "Quiet 10pm-7am" else "Chimes all night");
}

// ───────────────────────────── Buttons ────────────────────────────────────

fn onSelect(_: pbl.ClickRecognizerRef, _: ?*anyopaque) callconv(.c) void {
    enabled = !enabled;
    saveSettings();
    syncWorker();
    if (enabled) {
        pbl.playChime(style, currentHour12()); // confirmation beep
    } else {
        pbl.speaker_stop();
    }
    render();
}

fn onUp(_: pbl.ClickRecognizerRef, _: ?*anyopaque) callconv(.c) void {
    style = @mod(style + 1, 4);
    saveSettings();
    render();
}

fn onDown(_: pbl.ClickRecognizerRef, _: ?*anyopaque) callconv(.c) void {
    night = !night;
    saveSettings();
    render();
}

fn onSelectLong(_: pbl.ClickRecognizerRef, _: ?*anyopaque) callconv(.c) void {
    pbl.playChime(style, currentHour12());
}

fn clickConfig(_: ?*anyopaque) callconv(.c) void {
    pbl.window_single_click_subscribe(pbl.BUTTON_ID_SELECT, onSelect);
    pbl.window_single_click_subscribe(pbl.BUTTON_ID_UP, onUp);
    pbl.window_single_click_subscribe(pbl.BUTTON_ID_DOWN, onDown);
    pbl.window_long_click_subscribe(pbl.BUTTON_ID_SELECT, 500, onSelectLong, null);
}

// ───────────────────────────── Tick (live clock) ──────────────────────────

fn onTick(_: ?*pbl.tm, _: pbl.TimeUnits) callconv(.c) void {
    render();
}

// ───────────────────────────── Window lifecycle ───────────────────────────

fn addLabel(root: ?*pbl.Layer, frame: pbl.GRect, font_key: [*c]const u8) ?*pbl.TextLayer {
    const tl = pbl.text_layer_create(frame);
    pbl.text_layer_set_background_color(tl, pbl.GColorClear);
    pbl.text_layer_set_text_color(tl, pbl.GColorWhite);
    pbl.text_layer_set_text_alignment(tl, pbl.GTextAlignmentCenter);
    pbl.text_layer_set_font(tl, pbl.fonts_get_system_font(font_key));
    pbl.layer_add_child(root, pbl.text_layer_get_layer(tl));
    return tl;
}

fn windowLoad() void {
    const root = pbl.window_get_root_layer(s_window);
    const b = pbl.layer_get_bounds(root);
    const w = b.size.w;

    s_title = addLabel(root, pbl.rect(0, 4, w, 34), "RESOURCE_ID_GOTHIC_28_BOLD");
    pbl.text_layer_set_text(s_title, "BEEP");

    s_status = addLabel(root, pbl.rect(0, 52, w, 40), "RESOURCE_ID_GOTHIC_28_BOLD");
    s_style = addLabel(root, pbl.rect(0, 100, w, 28), "RESOURCE_ID_GOTHIC_24");
    s_night = addLabel(root, pbl.rect(0, 130, w, 24), "RESOURCE_ID_GOTHIC_18");
    s_clock = addLabel(root, pbl.rect(0, 160, w, 30), "RESOURCE_ID_GOTHIC_24_BOLD");

    s_hint = addLabel(root, pbl.rect(4, 196, w - 8, 30), "RESOURCE_ID_GOTHIC_14");
    pbl.text_layer_set_text(s_hint, "SEL on/off  UP style  DN quiet");
}

fn init() void {
    loadSettings();
    syncWorker();

    s_window = pbl.window_create();
    pbl.window_set_background_color(s_window, pbl.GColorBlack);
    pbl.window_set_click_config_provider(s_window, clickConfig);
    windowLoad();
    pbl.window_stack_push(s_window, true);

    render();
    pbl.tick_timer_service_subscribe(pbl.MINUTE_UNIT, onTick);
}

fn deinit() void {
    pbl.tick_timer_service_unsubscribe();
    pbl.text_layer_destroy(s_title);
    pbl.text_layer_destroy(s_status);
    pbl.text_layer_destroy(s_style);
    pbl.text_layer_destroy(s_night);
    pbl.text_layer_destroy(s_clock);
    pbl.text_layer_destroy(s_hint);
    pbl.window_destroy(s_window);
}

export fn main() c_int {
    init();
    pbl.app_event_loop();
    deinit();
    return 0;
}
