const std = @import("std");
const rl = @import("raylib");
const game = @import("whiteout_survival");
const art = @import("scene.zig");
const V = rl.Vector2;
const C = rl.Color;

const panel = art.rgb(52, 62, 104);
const panel_light = art.rgb(72, 86, 138);
const groove = art.rgb(33, 38, 68);
const quiet = art.rgb(188, 204, 236);
const danger = art.rgb(255, 92, 84);
const log_color = art.rgb(232, 158, 90);

pub const Mode = enum { intro, play, pause, end };
const Align = enum { left, center, right };

pub const Hud = struct {
    font: rl.Font,

    pub fn init() !Hud {
        var font = try rl.loadFontFromMemory(".ttf", @embedFile("assets/TitanOne-Regular.ttf"), 72, null);
        rl.genTextureMipmaps(&font.texture);
        rl.setTextureFilter(font.texture, .trilinear);
        return .{ .font = font };
    }

    pub fn deinit(h: Hud) void {
        rl.unloadFont(h.font);
    }

    pub fn draw(h: Hud, w: *const game.World, camera: rl.Camera3D, mode: Mode, time: f32) void {
        const sw: f32 = @floatFromInt(rl.getScreenWidth());
        const sh: f32 = @floatFromInt(rl.getScreenHeight());
        weather(sw, sh, time, w.darkness());
        if (mode != .intro) {
            frost(w, sw, sh);
            h.labels(w, camera, sw, sh);
            h.overhead(w, camera, time);
            h.pointer(w, camera, sw, sh, time);
            h.dayCard(w);
            h.stores(w, sw, time);
            h.kilnCard(w, sw);
            h.hint(w, sw, sh);
        }
        if (mode != .play) h.dialog(w, mode, sw, sh);
    }

    fn dayCard(h: Hud, w: *const game.World) void {
        var buf: [64]u8 = undefined;
        card(14, 14, 196, 172);
        h.text(line(&buf, "DAY {d}", .{w.day()}), 30, 24, 24, art.snow, .left);
        const night = w.isNight();
        h.text(if (night) "NIGHT" else "DAY", 194, 28, 17, if (night) art.ice else art.amber, .right);
        const cycle = @mod(w.time, game.day_len + game.night_len);
        const passed = if (night) (cycle - game.day_len) / game.night_len else cycle / game.day_len;
        bar(30, 54, 164, 12, 1 - passed, if (night) art.ice else art.amber);
        for (std.enums.values(game.Job), 0..) |job, i| {
            const y = 74 + @as(f32, @floatFromInt(i)) * 21;
            rl.drawCircleV(.{ .x = 38, .y = y + 9 }, 8, art.ink);
            rl.drawCircleV(.{ .x = 38, .y = y + 9 }, 6, art.jobColor(job));
            h.text(switch (job) {
                .rest => "Resting",
                .chop => "Chopping",
                .mine => "Mining",
                .stoke => "Stoking",
                .build => "Building",
            }, 54, y, 16, quiet, .left);
            h.text(line(&buf, "{d}", .{w.workers(job)}), 194, y, 16, art.snow, .right);
        }
    }

    /// The pack and both piles, always at the top centre.
    fn stores(h: Hud, w: *const game.World, sw: f32, time: f32) void {
        var buf: [64]u8 = undefined;
        const x = sw / 2 - 215;
        const is_full = w.player.count >= w.capacity();
        const pulse = if (is_full) 0.5 + 0.5 * @sin(time * 9) else 0;
        h.pill(x, "PACK", line(&buf, "{d}/{d}", .{ w.player.count, w.capacity() }), if (is_full) rl.colorLerp(danger, art.amber, pulse) else art.teal, ratio(w.player.count, w.capacity()));
        h.pill(x + 148, "LOGS", line(&buf, "{d}", .{w.stock[0]}), log_color, @as(f32, @floatFromInt(w.stock[0])) / game.stock_cap);
        h.pill(x + 296, "STONE", line(&buf, "{d}", .{w.stock[1]}), art.ice, @as(f32, @floatFromInt(w.stock[1])) / game.stock_cap);
    }

    fn pill(h: Hud, x: f32, name: [:0]const u8, value: [:0]const u8, color: C, fill: f32) void {
        card(x, 14, 136, 54);
        h.text(name, x + 14, 23, 14, quiet, .left);
        h.text(value, x + 122, 20, 19, art.snow, .right);
        bar(x + 14, 46, 108, 12, fill, color);
    }

    fn kilnCard(h: Hud, w: *const game.World, sw: f32) void {
        var buf: [64]u8 = undefined;
        const x = sw - 224;
        const fuel = w.fuel / w.maxFuel();
        card(x, 14, 210, 134);
        h.text(line(&buf, "KILN  LV {d}", .{w.kiln().level}), x + 16, 24, 19, art.snow, .left);
        h.text(line(&buf, "{d}%", .{percent(fuel)}), sw - 30, 26, 17, if (fuel < 0.25) danger else art.amber, .right);
        bar(x + 16, 50, 178, 14, fuel, if (fuel < 0.25) danger else art.amber);
        h.text("WARMTH", x + 16, 72, 16, art.snow, .left);
        h.text(line(&buf, "{d} C", .{@as(i32, @intFromFloat(w.temperature()))}), sw - 30, 72, 16, art.ice, .right);
        bar(x + 16, 95, 178, 14, w.player.warmth / 100, if (w.player.warmth < 35) danger else art.ice);
        h.text(line(&buf, "FOLK {d}/{d}", .{ w.rescued(), w.folk.len }), x + 16, 117, 16, art.teal, .left);
        h.text(line(&buf, "BEDS {d}", .{w.beds()}), sw - 30, 117, 16, if (w.beds() < w.rescued()) danger else quiet, .right);
    }

    fn hint(h: Hud, w: *const game.World, sw: f32, sh: f32) void {
        const fainted = w.fainted > 0;
        const message = if (fainted) "You passed out in the cold and lost your load" else w.objective().text;
        const wide = @max(330, h.width(message, 21) + 48);
        card(sw / 2 - wide / 2, sh - 78, wide, 62);
        h.text(message, sw / 2, sh - 68, 21, if (fainted) danger else art.snow, .center);
        h.text("Move WASD     Pause P     Sound M", sw / 2, sh - 41, 14, quiet, .center);
    }

    /// Load and warmth right above the player, where you are already looking.
    fn overhead(h: Hud, w: *const game.World, camera: rl.Camera3D, time: f32) void {
        const p = &w.player;
        const stack = @as(f32, @floatFromInt(p.count)) * 0.29 + 1.6;
        const at = project(p.pos, @max(4.1, stack + 0.6), camera);
        const is_full = p.count >= w.capacity();
        var y = at.y - 26;
        if (p.warmth < 60) {
            bar(at.x - 44, y + 20, 88, 11, p.warmth / 100, if (p.warmth < 35) danger else art.ice);
            y -= 4;
        }
        if (p.count == 0) return;
        var buf: [32]u8 = undefined;
        bar(at.x - 44, y, 88, 17, ratio(p.count, w.capacity()), if (is_full) danger else art.teal);
        h.text(line(&buf, "{d}/{d}", .{ p.count, w.capacity() }), at.x, y + 1, 15, art.snow, .center);
        if (is_full) h.text("FULL!", at.x, y - 31, 26 + 4 * @sin(time * 9), art.amber, .center);
    }

    fn pointer(h: Hud, w: *const game.World, camera: rl.Camera3D, sw: f32, sh: f32, time: f32) void {
        _ = h;
        const goal = w.objective().pos;
        if (goal.dist(w.player.pos) < 1.5) return;
        const target = project(goal, 3.4, camera);
        const pin: V = .{ .x = std.math.clamp(target.x, 40, sw - 40), .y = std.math.clamp(target.y, 200, sh - 110) };
        const offscreen = pin.distance(target) > 2;
        const dir = if (offscreen) target.subtract(pin).normalize() else V{ .x = 0, .y = 1 };
        const tip = pin.add(dir.scale(6 * @sin(time * 6)));
        arrow(tip, dir, 25, art.ink);
        arrow(tip.subtract(dir.scale(0.5)), dir, 18, art.amber);
    }

    fn labels(h: Hud, w: *const game.World, camera: rl.Camera3D, sw: f32, sh: f32) void {
        var buf: [64]u8 = undefined;
        for (w.pads) |p| {
            if (!w.padVisible(p) or p.done()) continue;
            const at = project(p.pos, 0.2, camera);
            if (!inside(at, sw, sh)) continue;
            h.text(if (p.level > 0) line(&buf, "{s} {d}", .{ padName(p.kind), p.level + 1 }) else padName(p.kind), at.x, at.y - 23, 17, art.snow, .center);
            const wood = p.cost(.wood) > 0;
            const stone = p.cost(.stone) > 0;
            if (wood) h.price(at.x - @as(f32, if (stone) 29 else 0), at.y + 6, p.need(.wood), log_color);
            if (stone) h.price(at.x + 29, at.y + 6, p.need(.stone), art.ice);
        }
        const drop = project(game.drop_pos, 0.2, camera);
        if (inside(drop, sw, sh)) h.text("DROP OFF", drop.x, drop.y - 10, 17, art.snow, .center);
        for (w.folk) |f| {
            if (!f.frozen or f.thaw == 0) continue;
            const at = project(f.pos, 3.9, camera);
            bar(at.x - 34, at.y, 68, 14, f.thaw / game.thaw_time, art.amber);
        }
    }

    /// What is still missing, counting down to zero.
    fn price(h: Hud, x: f32, y: f32, left: u16, color: C) void {
        var buf: [16]u8 = undefined;
        rl.drawRectangleRounded(.{ .x = x - 27, .y = y - 1, .width = 54, .height = 23 }, 0.5, 6, art.ink);
        rl.drawCircleV(.{ .x = x - 15, .y = y + 10.5 }, 7, color);
        h.text(line(&buf, "{d}", .{left}), x + 8, y + 2, 16, art.snow, .center);
    }

    fn dialog(h: Hud, w: *const game.World, mode: Mode, sw: f32, sh: f32) void {
        rl.drawRectangleV(.{ .x = 0, .y = 0 }, .{ .x = sw, .y = sh }, rl.fade(art.ink, 0.55));
        const x = sw / 2;
        const y = sh / 2;
        card(x - 310, y - 185, 620, 370);
        const end = mode == .end;
        const won = w.phase == .won;
        h.text(if (mode == .pause) "Paused" else if (!end) game.title else if (won) "Settlement saved!" else "The fire went out", x, y - 160, 54, if (end and !won) danger else art.amber, .center);
        if (end) {
            var buf: [96]u8 = undefined;
            h.text(line(&buf, "Day {d}     Folk {d}/{d}     Kiln {d}/{d}", .{ w.day(), w.rescued(), w.folk.len, w.kiln().level, game.max_kiln_level }), x, y - 62, 24, art.snow, .center);
            h.text(if (won) "Everyone made it home, and they can run it without you." else "Keep logs coming to the kiln, especially at night.", x, y - 10, 20, quiet, .center);
        } else for ([_][:0]const u8{
            "Walk up to trees and rocks to gather.",
            "Feed the kiln. Its heat turns snow into meadow.",
            "Thaw frozen folk and they get to work right away.",
            "Stand on a platform to build. The yard builds for you.",
        }, 0..) |tip, i| h.text(tip, x, y - 78 + @as(f32, @floatFromInt(i)) * 33, 21, art.snow, .center);
        if (!end) h.text("WASD move     Wheel zoom     P pause     M sound", x, y + 72, 17, quiet, .center);
        h.text(if (mode == .intro) "ENTER to start" else if (mode == .pause) "ENTER to resume" else if (won) "ENTER to keep going     R for a new map" else "ENTER to try again", x, y + 122, 27, art.teal, .center);
    }

    fn width(h: Hud, str: [:0]const u8, size: f32) f32 {
        return rl.measureTextEx(h.font, str, size, 0.5).x;
    }

    fn text(h: Hud, str: [:0]const u8, x: f32, y: f32, size: f32, color: C, side: Align) void {
        const left = x - h.width(str, size) * @as(f32, switch (side) {
            .left => 0,
            .center => 0.5,
            .right => 1,
        });
        const edge = @max(1.2, size * 0.075);
        for ([_][2]f32{ .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, 1.6 }, .{ 0, 1.9 }, .{ 1, 1.6 } }) |d| {
            rl.drawTextEx(h.font, str, .{ .x = left + d[0] * edge, .y = y + d[1] * edge }, size, 0.5, art.ink);
        }
        rl.drawTextEx(h.font, str, .{ .x = left, .y = y }, size, 0.5, color);
    }
};

fn padName(kind: game.PadKind) [:0]const u8 {
    return switch (kind) {
        .kiln => "KILN",
        .hut => "HUT",
        .lodge => "LODGE",
        .quarry => "QUARRY",
        .yard => "YARD",
        .kettle => "SOUP",
        .lantern => "LANTERN",
        .pack => "PACK",
        .axe => "AXE",
        .cloak => "CLOAK",
    };
}

fn arrow(p: V, dir: V, r: f32, c: C) void {
    const side: V = .{ .x = dir.y, .y = -dir.x };
    const base = p.subtract(dir.scale(r * 0.75));
    rl.drawTriangle(p.add(dir.scale(r * 0.8)), base.add(side.scale(r * 0.85)), base.subtract(side.scale(r * 0.85)), c);
}

/// The screen edge ices over as the player gets cold.
fn frost(w: *const game.World, sw: f32, sh: f32) void {
    const cold = std.math.clamp((60 - w.player.warmth) / 60, 0, 1);
    if (cold == 0) return;
    const on = rl.fade(art.ice, 0.75 * cold);
    const off = rl.fade(art.ice, 0);
    const deep = 60 + 140 * cold;
    rl.drawRectangleGradientEx(.{ .x = 0, .y = 0, .width = deep, .height = sh }, on, on, off, off);
    rl.drawRectangleGradientEx(.{ .x = sw - deep, .y = 0, .width = deep, .height = sh }, off, off, on, on);
    rl.drawRectangleGradientEx(.{ .x = 0, .y = 0, .width = sw, .height = deep }, on, off, off, on);
    rl.drawRectangleGradientEx(.{ .x = 0, .y = sh - deep, .width = sw, .height = deep }, off, on, on, off);
}

fn weather(sw: f32, sh: f32, time: f32, dark: f32) void {
    var rng: std.Random.DefaultPrng = .init(17);
    const r = rng.random();
    for (0..110) |_| {
        const a = r.float(f32);
        const speed = 18 + 50 * r.float(f32);
        const x = @mod(a * sw + time * speed, sw);
        const y = @mod(r.float(f32) * sh + time * speed * 0.8, sh);
        rl.drawCircleV(.{ .x = x, .y = y }, 1 + a * 2, rl.fade(art.snow, 0.35 + dark * 0.2));
    }
}

fn project(pos: game.Vec2, h: f32, cam: rl.Camera3D) V {
    return rl.getWorldToScreen(art.v3(pos, h), cam);
}

fn inside(p: V, sw: f32, sh: f32) bool {
    if (p.y < 96 or p.y > sh - 96 or p.x < 30 or p.x > sw - 30) return false;
    return p.y > 215 or (p.x > 250 and p.x < sw - 265);
}

fn card(x: f32, y: f32, w: f32, h: f32) void {
    const round = 24 / @min(w, h);
    rl.drawRectangleRounded(.{ .x = x - 3, .y = y - 2, .width = w + 6, .height = h + 8 }, round, 8, art.ink);
    rl.drawRectangleRounded(.{ .x = x, .y = y, .width = w, .height = h }, round, 8, panel_light);
    rl.drawRectangleRounded(.{ .x = x, .y = y + 4, .width = w, .height = h - 4 }, round, 8, panel);
}

fn bar(x: f32, y: f32, w: f32, h: f32, part: f32, color: C) void {
    rl.drawRectangleRounded(.{ .x = x - 2, .y = y - 2, .width = w + 4, .height = h + 4 }, 1, 8, art.ink);
    rl.drawRectangleRounded(.{ .x = x, .y = y, .width = w, .height = h }, 1, 8, groove);
    const fill = w * std.math.clamp(part, 0, 1);
    if (fill < 1) return;
    rl.drawRectangleRounded(.{ .x = x, .y = y, .width = fill, .height = h }, 1, 8, color);
    rl.drawRectangleRounded(.{ .x = x + 3, .y = y + 2, .width = @max(0, fill - 6), .height = h * 0.3 }, 1, 6, rl.fade(art.snow, 0.45));
}

fn line(buf: []u8, comptime fmt: []const u8, args: anytype) [:0]const u8 {
    return std.mem.printSentinel(buf, fmt, args, 0) catch unreachable;
}

fn ratio(a: usize, b: usize) f32 {
    return @as(f32, @floatFromInt(a)) / @as(f32, @floatFromInt(b));
}

fn percent(v: f32) u32 {
    return @intFromFloat(std.math.clamp(v, 0, 1) * 100);
}
