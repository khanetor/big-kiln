const std = @import("std");
const rl = @import("raylib");
const game = @import("whiteout_survival");
const art = @import("scene.zig");
const V = rl.Vector2;
const C = rl.Color;
const quiet = art.rgb(172, 201, 219);
const danger = art.rgb(255, 129, 116);

pub const Mode = enum { intro, play, pause, end };

pub fn draw(w: *const game.World, camera: rl.Camera3D, mode: Mode, time: f32) void {
    const sw = rl.getScreenWidth();
    const sh = rl.getScreenHeight();
    weather(sw, sh, time, w.darkness());
    if (mode != .intro) {
        labels(w, camera, sw, sh);
        header(w, sw);
        guide(w, camera, sw, sh, time);
    }
    if (mode != .play) dialog(w, mode, sw, sh);
}

fn header(w: *const game.World, sw: i32) void {
    var buf: [96]u8 = undefined;
    card(18, 16, 236, 102);
    rl.drawText("CINDERWICK", 32, 28, 25, art.snow);
    rl.drawText(line(&buf, "DAY {d}  /  {s}", .{ w.day(), if (w.isNight()) "NIGHT" else "DAYLIGHT" }), 32, 60, 17, if (w.isNight()) art.ice else art.amber);
    const cycle = @mod(w.time, game.day_len + game.night_len);
    const left = (if (w.isNight()) game.day_len + game.night_len else game.day_len) - cycle;
    rl.drawText(line(&buf, "{d}s until {s}", .{ @as(u32, @intFromFloat(@ceil(left))), if (w.isNight()) "dawn" else "nightfall" }), 32, 88, 16, quiet);

    const x = sw - 260;
    card(x, 16, 242, 133);
    rl.drawText(line(&buf, "KILN  {d}/{d}", .{ w.kiln().level, game.max_kiln_level }), x + 14, 30, 17, art.snow);
    const fuel = w.fuel / w.maxFuel();
    right(line(&buf, "{d}% FUEL", .{percent(fuel)}), sw - 32, 30, 16, if (fuel < 0.25) danger else art.amber);
    bar(x + 14, 53, 214, fuel, if (fuel < 0.25) danger else art.amber);
    rl.drawText(line(&buf, "WARMTH  {d}%", .{percent(w.player.warmth / 100)}), x + 14, 72, 16, art.snow);
    right(line(&buf, "{d} C", .{@as(i32, @intFromFloat(w.temperature()))}), sw - 32, 72, 16, art.ice);
    bar(x + 14, 93, 214, w.player.warmth / 100, if (w.player.warmth < 35) danger else art.ice);
    rl.drawText(line(&buf, "FOLK  {d}/{d}     BEDS  {d}", .{ w.rescued(), w.folk.len, w.beds() }), x + 14, 119, 16, art.teal);
}

fn guide(w: *const game.World, camera: rl.Camera3D, sw: i32, sh: i32, time: f32) void {
    const inv = w.player.load[0..w.player.count];
    const logs = std.mem.count(game.Resource, inv, &.{.wood});
    const objective = w.objective();
    var buf: [96]u8 = undefined;
    card(18, sh - 98, 195, 80);
    rl.drawText(line(&buf, "PACK  {d}/{d}", .{ inv.len, w.capacity() }), 32, sh - 86, 19, art.snow);
    bar(32, sh - 60, 167, f(inv.len) / f(w.capacity()), art.teal);
    rl.drawText(line(&buf, "LOGS {d}   STONE {d}", .{ logs, inv.len - logs }), 32, sh - 43, 16, quiet);

    const box_x = 225;
    const box_w = @min(546, sw - box_x - 18);
    card(box_x, sh - 98, box_w, 80);
    const fainted = w.fainted > 0;
    rl.drawText(if (fainted) "COLD EXPOSURE" else "NEXT STEP", box_x + 14, sh - 85, 15, if (fainted) danger else art.amber);
    rl.drawText(if (fainted) "You passed out and lost your load" else objective.text, box_x + 14, sh - 63, if (box_w < 500) 18 else 21, art.snow);
    rl.drawText("WASD / Arrows to move    P / Esc to pause", box_x + 14, sh - 36, 15, quiet);

    const target = project(objective.pos, 2.6, camera);
    const pin: V = .{ .x = std.math.clamp(target.x, 31, fi(sw - 31)), .y = std.math.clamp(target.y, 158, fi(sh - 119)) };
    const offscreen = pin.distance(target) > 2;
    const point = pin.add(.{ .x = 0, .y = if (offscreen) 0 else @sin(time * 5) * 3 });
    const dir = if (offscreen) target.subtract(pin).normalize() else V{ .x = 0, .y = 1 };
    const side: V = .{ .x = dir.y, .y = -dir.x };
    arrow(point, dir, side, 13, art.ink);
    arrow(point, dir, side, 9, art.amber);
}

fn arrow(p: V, dir: V, side: V, r: f32, c: C) void {
    const base = p.subtract(dir.scale(r * 0.7));
    rl.drawTriangle(p.add(dir.scale(r)), base.add(side.scale(r * 0.83)), base.subtract(side.scale(r * 0.83)), c);
}

fn labels(w: *const game.World, camera: rl.Camera3D, sw: i32, sh: i32) void {
    var buf: [96]u8 = undefined;
    for (w.pads) |p| {
        if (!w.padVisible(p) or p.done()) continue;
        const screen = project(p.pos.add(.{ .y = 0.87 }), 0.2, camera);
        if (!inside(screen, sw, sh)) continue;
        if (p.cost(.stone) == 0) {
            tag(line(&buf, "{s}  {d}/{d} logs", .{ padName(p.kind), p.paid[0], p.cost(.wood) }), screen, art.amber);
        } else {
            tag(line(&buf, "{s}  {d}/{d} logs  {d}/{d} stone", .{ padName(p.kind), p.paid[0], p.cost(.wood), p.paid[1], p.cost(.stone) }), screen, art.amber);
        }
    }
    if (w.player.pos.dist(.{}) < 12) {
        const p = project(.{}, 5.5, camera);
        if (inside(p, sw, sh)) tag(if (w.fuel <= 0) "KILN OUT  /  ADD WOOD" else "KILN  /  FEED LOGS", p, art.amber);
    }
    if (w.player.pos.dist(game.drop_pos) < 14) {
        const p = project(game.drop_pos, 0.24, camera);
        if (inside(p, sw, sh)) tag("DEPOT  /  UNLOAD", p, art.teal);
    }
    for ([_]game.Resource{ .wood, .stone }) |r| {
        const p = project(game.pilePos(r), 1.73, camera);
        if (!inside(p, sw, sh) or w.player.pos.dist(game.pilePos(r)) > 12) continue;
        tag(line(&buf, "{d} {s}", .{ w.stock[@backingInt(r)], if (r == .wood) "LOGS" else "STONE" }), p, quiet);
    }
    for (w.folk) |person| {
        if (!person.frozen) continue;
        const p = project(person.pos, 3.5, camera);
        if (!inside(p, sw, sh)) continue;
        tag("FROZEN", p, art.ice);
        if (person.thaw > 0) bar(px(p.x) - 30, px(p.y) + 6, 60, person.thaw / game.thaw_time, art.amber);
    }
}

fn padName(kind: game.PadKind) [:0]const u8 {
    return switch (kind) {
        .kiln => "UPGRADE KILN",
        .hut => "HUT",
        .lodge => "LODGE",
        .quarry => "QUARRY",
        .yard => "YARD",
        .kettle => "SOUP KETTLE",
        .lantern => "LANTERN",
        .pack => "PACK",
        .axe => "AXE",
        .cloak => "CLOAK",
    };
}

fn dialog(w: *const game.World, mode: Mode, sw: i32, sh: i32) void {
    rl.drawRectangle(0, 0, sw, sh, rl.fade(art.ink, 0.61));
    const x = @divTrunc(sw, 2);
    const y = @divTrunc(sh, 2);
    card(x - 309, y - 174, 618, 348);
    const end = mode == .end;
    const won = w.phase == .won;
    var buf: [96]u8 = undefined;
    center(if (mode == .pause) "TAKE A BREATH" else if (!end) "A WINTER SETTLEMENT" else if (won) "SETTLEMENT SAVED" else "THE FIRE WENT OUT", x, y - 146, 17, art.amber);
    center(if (end and !won) "Lost to the cold" else game.title, x, y - 111, 56, art.snow);
    if (end) {
        center(line(&buf, "Day {d}    |    Folk {d}/{d}    |    Kiln {d}/{d}", .{ w.day(), w.rescued(), w.folk.len, w.kiln().level, game.max_kiln_level }), x, y - 26, 21, quiet);
        center(if (won) "Everyone made it home." else "Keep logs coming to the kiln, especially at night.", x, y + 19, 20, art.snow);
    } else {
        center("Walk up to trees and rocks to gather automatically.", x, y - 23, 20, art.snow);
        center("Stand near the kiln to fuel it and on pads to build.", x, y + 5, 20, art.snow);
        center("Thaw nine people and raise the kiln to level five.", x, y + 33, 20, art.snow);
        center("WASD / Arrows: Move    Mouse wheel: Zoom", x, y + 77, 17, quiet);
    }
    center(if (mode == .intro) "ENTER  /  START" else if (end) "R  /  PLAY AGAIN" else "ENTER  /  RESUME", x, y + 124, 23, art.teal);
}

fn weather(sw: i32, sh: i32, time: f32, dark: f32) void {
    var rng: std.Random.DefaultPrng = .init(17);
    const r = rng.random();
    for (0..115) |_| {
        const a = r.float(f32);
        const b = r.float(f32);
        const speed = 14 + 44 * r.float(f32);
        const x = @mod(a * fi(sw) + time * speed, fi(sw));
        const y = @mod(b * fi(sh) + time * speed * 0.55, fi(sh));
        rl.drawCircleV(.{ .x = x, .y = y }, 0.65 + a * 1.2, rl.fade(art.snow, 0.29 + dark * 0.16 + a * 0.25));
    }
}

fn project(pos: game.Vec2, h: f32, cam: rl.Camera3D) V {
    return rl.getWorldToScreen(art.v3(pos, h), cam);
}

fn inside(p: V, sw: i32, sh: i32) bool {
    return p.x > 35 and p.x < fi(sw - 35) and p.y > 32 and p.y < fi(sh - 114) and
        !(p.y < 156 and (p.x < 260 or p.x > fi(sw - 267)));
}

fn tag(text: [:0]const u8, p: V, color: C) void {
    const size = 15;
    const width = rl.measureText(text, size) + 14;
    const x = px(p.x) - @divTrunc(width, 2);
    const y = px(p.y) - 18;
    rl.drawRectangleRounded(rect(x, y, width, 22), 0.35, 4, rl.fade(art.ink, 0.93));
    rl.drawText(text, x + 7, y + 4, size, color);
}

fn card(x: i32, y: i32, width: i32, height: i32) void {
    const r = rect(x, y, width, height);
    rl.drawRectangleRounded(r, 0.16, 8, rl.fade(art.ink, 0.96));
    rl.drawRectangleRoundedLinesEx(r, 0.16, 8, 2, art.rgb(55, 85, 104));
}

fn bar(x: i32, y: i32, width: i32, fraction: f32, color: C) void {
    rl.drawRectangleRounded(rect(x, y, width, 8), 0.7, 4, art.rgb(49, 70, 91));
    const fill = px(fi(width) * std.math.clamp(fraction, 0, 1));
    if (fill > 0) rl.drawRectangleRounded(rect(x, y, fill, 8), 0.7, 4, color);
}

fn center(text: [:0]const u8, x: i32, y: i32, size: i32, color: C) void {
    rl.drawText(text, x - @divTrunc(rl.measureText(text, size), 2), y, size, color);
}

fn right(text: [:0]const u8, x: i32, y: i32, size: i32, color: C) void {
    rl.drawText(text, x - rl.measureText(text, size), y, size, color);
}

fn line(buf: []u8, comptime fmt: []const u8, args: anytype) [:0]const u8 {
    return std.mem.printSentinel(buf, fmt, args, 0) catch unreachable;
}

fn percent(v: f32) u32 {
    return @intFromFloat(std.math.clamp(v, 0, 1) * 100);
}

fn rect(x: i32, y: i32, w: i32, h: i32) rl.Rectangle {
    return .{ .x = fi(x), .y = fi(y), .width = fi(w), .height = fi(h) };
}

fn px(x: f32) i32 {
    return @intFromFloat(x);
}

fn fi(x: i32) f32 {
    return @floatFromInt(x);
}

fn f(x: usize) f32 {
    return @floatFromInt(x);
}
