//! Beep background worker.
//!
//! Runs continuously (even when the foreground app is closed) and fires the
//! chime at the top of every hour. It reads the user's chosen style and the
//! "quiet hours" preference from persistent storage, which is shared with the
//! foreground app. The worker is only running while the chime is enabled (the
//! app launches/kills it), so there is no separate enabled check here.

const pbl = @import("pebble");

// Persistent storage keys — must match `src/main.zig`.
const KEY_STYLE: u32 = 2;
const KEY_NIGHT: u32 = 3;

/// True when `hour` falls inside the overnight quiet window (22:00–06:59).
fn isQuietHour(hour: i32) bool {
    return hour >= 22 or hour < 7;
}

fn onTick(tick_time: ?*pbl.tm, _: pbl.TimeUnits) callconv(.c) void {
    const t = tick_time orelse return;

    // Only chime on the exact top of the hour.
    if (t.tm_min != 0) return;

    const night = if (pbl.persist_exists(KEY_NIGHT)) pbl.persist_read_bool(KEY_NIGHT) else true;
    if (night and isQuietHour(t.tm_hour)) return;

    const style = if (pbl.persist_exists(KEY_STYLE)) pbl.persist_read_int(KEY_STYLE) else pbl.Style.double;

    const h = @mod(t.tm_hour, 12);
    const hour12: u32 = if (h == 0) 12 else @intCast(h);

    pbl.playChime(style, hour12);
}

export fn main() c_int {
    pbl.app_log(pbl.APP_LOG_LEVEL_INFO, "worker.zig", @intCast(@src().line), "worker started");
    // Minute ticks are cheap; the handler returns immediately except at :00.
    pbl.tick_timer_service_subscribe(pbl.MINUTE_UNIT, onTick);
    pbl.worker_event_loop();
    return 0;
}
