const std = @import("std");
const rl = @import("raylib");
const game = @import("big_kiln");
const art = @import("scene.zig");
const V = rl.Vector2;
const C = rl.Color;

const panel = art.rgb(52, 62, 104);
const panel_light = art.rgb(72, 86, 138);
const groove = art.rgb(33, 38, 68);
const quiet = art.rgb(188, 204, 236);
const danger = art.rgb(255, 92, 84);
const purple = art.rgb(204, 140, 255);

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

    pub fn draw(h: Hud, w: *const game.World, camera: rl.Camera3D, mode: Mode, time: f32, audio_ready: bool) void {
        const sw: f32 = @floatFromInt(rl.getScreenWidth());
        const sh: f32 = @floatFromInt(rl.getScreenHeight());
        weather(sw, sh, time, w.darkness(), w.fury(), w.storm);
        if (mode != .intro) {
            frost(w, sw, sh);
            h.labels(w, camera, sw, sh);
            h.overhead(w, camera, time);
            const objective = w.objective();
            pointer(objective.pos, w.player.pos, camera, sw, sh, time);
            h.dayCard(w);
            h.stores(w, sw, time);
            h.kilnCard(w, sw);
            h.hint(w, objective.text, sw, sh, audio_ready);
            h.alerts(w, sw, time);
        }
        if (mode != .play) h.dialog(w, mode, sw, sh, audio_ready) else if (w.dilemma) |d| h.council(d, sw, sh);
    }

    fn dayCard(h: Hud, w: *const game.World) void {
        var buf: [64]u8 = undefined;
        card(14, 14, 196, 238);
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
                .gather => "Gathering",
                .haul => "Hauling",
                .craft => "Crafting",
                .stoke => "Stoking",
                .mend => "Mending",
                .sick => "Sick",
            }, 54, y, 16, quiet, .left);
            const count = if (job == .sick) w.sick() else w.workers(job);
            h.text(line(&buf, "{d}", .{count}), 194, y, 16, if (job == .sick and count > 0) danger else art.snow, .right);
        }
        if (w.stormIn() > 0) h.text(line(&buf, "Blizzard in {d}s", .{seconds(w.stormIn())}), 112, 229, 16, art.ice, .center);
    }

    /// The pack and everything in store, always at the top centre.
    fn stores(h: Hud, w: *const game.World, sw: f32, time: f32) void {
        var buf: [64]u8 = undefined;
        const is_full = w.player.count >= w.capacity();
        const pulse = if (is_full) 0.5 + 0.5 * @sin(time * 9) else 0;
        card(224, 14, 122, 50);
        h.text("PACK", 236, 21, 14, quiet, .left);
        h.text(line(&buf, "{d}/{d}", .{ w.player.count, w.capacity() }), 334, 19, 17, art.snow, .right);
        bar(236, 43, 98, 11, ratio(w.player.count, w.capacity()), if (is_full) rl.colorLerp(danger, art.amber, pulse) else art.teal);

        const step = (sw - 238 - 354) / 6;
        for (game.items, 0..) |item, i| {
            const x = 354 + step * @as(f32, @floatFromInt(i));
            card(x, 14, step - 8, 50);
            rl.drawCircleV(.{ .x = x + 14, .y = 28 }, 7, art.ink);
            rl.drawCircleV(.{ .x = x + 14, .y = 28 }, 5, art.itemColor(item));
            h.text(switch (item) {
                .log => "LOGS",
                .rock => "ROCK",
                .root => "ROOTS",
                .plank => "PLANKS",
                .block => "BLOCKS",
                .soup => "SOUP",
            }, x + 24, 21, 13, quiet, .left);
            // Finished goods still waiting at a station count too.
            var count = w.stock.get(item);
            for (w.stations) |s| {
                if (s.makes == item) count += s.out;
            }
            const hungry = item == .soup and count < w.appetite();
            const value = if (item == .soup) line(&buf, "{d} of {d}", .{ count, w.appetite() }) else line(&buf, "{d}", .{count});
            h.text(value, x + (step - 8) / 2, 39, 19, if (hungry) danger else art.snow, .center);
        }
    }

    fn kilnCard(h: Hud, w: *const game.World, sw: f32) void {
        var buf: [64]u8 = undefined;
        const x = sw - 224;
        const fuel = w.fuel / w.maxFuel();
        card(x, 14, 210, 176);
        h.text(line(&buf, "KILN  LV {d}", .{w.kiln().level}), x + 16, 24, 19, art.snow, .left);
        h.text(line(&buf, "{d}%", .{percent(fuel)}), sw - 30, 26, 17, if (fuel < 0.25) danger else art.amber, .right);
        bar(x + 16, 50, 178, 14, fuel, if (fuel < 0.25) danger else art.amber);
        h.text("WARMTH", x + 16, 72, 16, art.snow, .left);
        h.text(line(&buf, "{d} C", .{@as(i32, @intFromFloat(w.temperature()))}), sw - 30, 72, 16, art.ice, .right);
        bar(x + 16, 95, 178, 14, w.player.warmth / 100, if (w.player.warmth < 35) danger else art.ice);
        h.text("SPIRIT", x + 16, 117, 16, art.snow, .left);
        h.text(line(&buf, "{d}", .{@as(u32, @intFromFloat(w.spirit))}), sw - 30, 117, 16, if (w.spirit < 25) danger else purple, .right);
        bar(x + 16, 139, 178, 14, w.spirit / 100, if (w.spirit < 25) danger else purple);
        h.text(line(&buf, "FOLK {d}/{d}", .{ w.rescued(), w.folk.len }), x + 16, 161, 16, art.teal, .left);
        h.text(line(&buf, "BEDS {d}", .{w.beds()}), sw - 30, 161, 16, if (w.beds() < w.rescued()) danger else quiet, .right);
    }

    /// Blizzard countdown and the latest announcement.
    fn alerts(h: Hud, w: *const game.World, sw: f32, time: f32) void {
        var buf: [128]u8 = undefined;
        const raging = w.stormIn() <= 0;
        if (raging or w.stormIn() < w.warning()) {
            const message = line(&buf, "{s} {s} {d}s", .{ w.storm.name(), if (raging) "- ends in" else "- hits in", seconds(if (raging) w.stormLeft() else w.stormIn()) });
            h.text(message, sw / 2, 78, 27 + 1.5 * @sin(time * 6), if (raging) art.ice else art.amber, .center);
        }
        const until_supper = game.day_len - @mod(w.time, game.day_len + game.night_len);
        const short = w.appetite() -| w.stations[game.kettle].out;
        if (until_supper > 0 and until_supper <= 20 and short > 0)
            h.text(line(&buf, "Supper in {d}s: {d} bowls short", .{ seconds(until_supper), short }), sw / 2, 145, 19, art.amber, .center);
        if (w.news == .none or w.news_age > 6) return;
        const bad = switch (w.news) {
            .fed, .healed, .storm_over, .mended, .relic, .decided => false,
            else => true,
        };
        h.text(switch (w.news) {
            .none => "",
            .storm_coming, .storm_here => w.storm.advice(),
            .storm_over => "The blizzard has passed. Spirits lift",
            .last_storm => "The last and longest blizzard is coming. Survive it to win",
            .fed => "Everyone had soup tonight",
            .hungry => "Not enough soup. Hungry folk work slowly",
            .no_beds => "Someone fell ill sleeping outside. Build more huts",
            .ill => "Someone fell ill from hunger or cold",
            .healed => "Someone has recovered",
            .refrozen => "Someone froze over again",
            .spirit_low => "The folk are losing heart. Feed, house and warm them",
            .broken => line(&buf, "{s} damaged! Stand beside it to mend", .{padName(w.broke)}),
            .mended => line(&buf, "{s} mended", .{padName(w.broke)}),
            .relic => line(&buf, "Found {s}! {s}", .{ w.found.name(), w.found.gift() }),
            .decided => "The village has chosen. The new rule is in effect",
        }, sw / 2, 116, 21, if (bad) danger else art.teal, .center);
    }

    fn hint(h: Hud, w: *const game.World, objective_text: [:0]const u8, sw: f32, sh: f32, audio_ready: bool) void {
        const fainted = w.fainted > 0;
        const message = if (fainted) "You passed out in the cold and lost your load" else objective_text;
        const wide = @max(390, h.width(message, 21) + 48);
        card(sw / 2 - wide / 2, sh - 78, wide, 62);
        h.text(message, sw / 2, sh - 68, 21, if (fainted) danger else art.snow, .center);
        h.text(if (audio_ready) "Move WASD     Pause P     Sound M     Fullscreen F" else "Move WASD     Pause P     Audio unavailable     Fullscreen F", sw / 2, sh - 41, 14, quiet, .center);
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

    fn pointer(goal: game.Vec2, player_pos: game.Vec2, camera: rl.Camera3D, sw: f32, sh: f32, time: f32) void {
        if (goal.dist(player_pos) < 1.5) return;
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
            if (p.broken > 0) {
                const spot = game.footprint(p) orelse game.Circle{ .pos = .{}, .radius = 3 };
                const marker = project(spot.pos, if (p.kind == .kiln) 6 else 3.8, camera);
                if (inside(marker, sw, sh)) {
                    h.text("MEND", marker.x, marker.y - 21, 19, danger, .center);
                    bar(marker.x - 30, marker.y, 60, 8, 1 - p.broken / game.mend_time, art.amber);
                }
                continue;
            }
            if (!w.padVisible(p) or p.done()) continue;
            const at = project(p.pos, 0.2, camera);
            if (!inside(at, sw, sh)) continue;
            const missing = w.missing(p);
            h.text(if (p.level > 0) line(&buf, "{s} {d}", .{ padName(p.kind), p.level + 1 }) else padName(p.kind), at.x, at.y - 23, 17, if (missing == null) art.snow else quiet, .center);
            if (missing) |need| {
                const message = if (need.kind == .hut and need.level > 1)
                    line(&buf, "NEEDS {d} HUTS", .{need.level})
                else if (need.level > 1)
                    line(&buf, "NEEDS {s} {d}", .{ padName(need.kind), need.level })
                else
                    line(&buf, "NEEDS {s}", .{padName(need.kind)});
                h.text(message, at.x, at.y + 3, 14, danger, .center);
                continue;
            }
            var kinds: f32 = 0;
            for (game.items) |i| {
                if (p.cost().get(i) > 0) kinds += 1;
            }
            var x = at.x - (kinds - 1) * 29;
            for (game.items) |i| {
                if (p.cost().get(i) == 0) continue;
                h.price(x, at.y + 6, p.need(i), art.itemColor(i));
                x += 58;
            }
        }
        for (w.stations) |s| {
            if (w.levelOf(s.kind) == 0) continue;
            h.trayLabel(project(s.inPos(), 1.4, camera), "IN", s.in, sw, sh);
            h.trayLabel(project(s.outPos(), 1.4, camera), if (s.makes == .soup) "SOUP" else "OUT", s.out, sw, sh);
        }
        if (w.levelOf(.warehouse) > 0) {
            const drop = project(game.drop_pos, 0.2, camera);
            if (inside(drop, sw, sh)) h.text("DROP OFF", drop.x, drop.y - 10, 17, art.snow, .center);
        }
        for (w.folk) |f| {
            const at = project(f.pos, 3.9, camera);
            if (!inside(at, sw, sh) or f.pos.dist(w.player.pos) > (if (f.frozen) @as(f32, 12) else 3)) continue;
            h.text(line(&buf, "{s} - {s}", .{ f.name(), f.skill.name() }), at.x, at.y - 20, 16, if (f.frozen) art.ice else art.teal, .center);
            if (f.frozen and f.thaw > 0) bar(at.x - 34, at.y, 68, 10, f.thaw / game.thaw_time, art.amber);
            if (!f.frozen) h.text(f.skill.gift(), at.x, at.y - 2, 13, quiet, .center);
        }
        for (w.sites) |site| {
            if (site.open()) continue;
            const at = project(site.pos, 1.9, camera);
            if (!inside(at, sw, sh)) continue;
            h.text("BURIED RELIC", at.x, at.y - 14, 16, art.amber, .center);
            if (site.dug > 0) bar(at.x - 30, at.y + 4, 60, 8, site.dug / game.dig_time, art.amber);
        }
    }

    fn trayLabel(h: Hud, at: V, name: [:0]const u8, n: u16, sw: f32, sh: f32) void {
        if (!inside(at, sw, sh)) return;
        var buf: [32]u8 = undefined;
        h.text(line(&buf, "{s} {d}", .{ name, n }), at.x, at.y - 16, 15, if (n >= game.tray_cap) art.amber else art.snow, .center);
    }

    /// What is still missing, counting down to zero.
    fn price(h: Hud, x: f32, y: f32, left: u16, color: C) void {
        var buf: [16]u8 = undefined;
        rl.drawRectangleRounded(.{ .x = x - 27, .y = y - 1, .width = 54, .height = 23 }, 0.5, 6, art.ink);
        rl.drawCircleV(.{ .x = x - 15, .y = y + 10.5 }, 7, color);
        h.text(line(&buf, "{d}", .{left}), x + 8, y + 2, 16, art.snow, .center);
    }

    fn council(h: Hud, dilemma: game.content.Dilemma, sw: f32, sh: f32) void {
        rl.drawRectangleV(.{ .x = 0, .y = 0 }, .{ .x = sw, .y = sh }, rl.fade(art.ink, 0.65));
        const x = sw / 2;
        const y = sh / 2;
        card(x - 445, y - 137, 890, 274);
        h.text("Village council", x, y - 116, 38, art.amber, .center);
        h.text(dilemma.ask, x, y - 60, 22, art.snow, .center);
        var buf: [64]u8 = undefined;
        for (dilemma.options, 0..) |rule, i| {
            const cx = x - 214 + 428 * @as(f32, @floatFromInt(i));
            card(cx - 205, y - 20, 410, 111);
            h.text(line(&buf, "[{d}] {s}", .{ i + 1, rule.name() }), cx, y - 10, 24, art.snow, .center);
            h.text(rule.boon(), cx, y + 29, 16, art.teal, .center);
            h.text(rule.price(), cx, y + 54, 16, danger, .center);
        }
        h.text("Press 1 or 2. Your choice lasts for this run.", x, y + 106, 17, quiet, .center);
    }

    fn dialog(h: Hud, w: *const game.World, mode: Mode, sw: f32, sh: f32, audio_ready: bool) void {
        rl.drawRectangleV(.{ .x = 0, .y = 0 }, .{ .x = sw, .y = sh }, rl.fade(art.ink, 0.55));
        const x = sw / 2;
        const y = sh / 2;
        card(x - 310, y - 185, 620, 370);
        const end = mode == .end;
        const won = w.phase == .won;
        h.text(if (mode == .pause) "Paused" else if (!end) game.title else if (won) "Settlement saved!" else if (w.defeat == .cold) "The cold won" else "The folk gave up", x, y - 160, 54, if (end and !won) danger else art.amber, .center);
        if (end) {
            var buf: [96]u8 = undefined;
            h.text(line(&buf, "Day {d}     Folk {d}/{d}     Kiln {d}/{d}", .{ w.day(), w.rescued(), w.folk.len, w.kiln().level, game.max_kiln_level }), x, y - 62, 24, art.snow, .center);
            h.text(if (won) "You outlasted the last blizzard with everyone alive." else if (w.defeat == .cold) "Keep logs coming to the kiln, and never stray far without it." else "Spirit ran out. Soup, beds and a warm kiln keep it up.", x, y - 10, 20, quiet, .center);
        } else if (mode == .intro) {
            const land = w.valley.profile();
            var buf: [64]u8 = undefined;
            h.text(line(&buf, "<   {s}   >", .{land.name}), x, y - 80, 33, art.teal, .center);
            h.text(land.blurb, x, y - 35, 19, art.snow, .center);
            h.text("Left / Right to choose a valley", x, y + 4, 17, quiet, .center);
            h.text("Rescue every villager and survive the last blizzard.", x, y + 38, 18, art.snow, .center);
        } else if (w.asked > 0) {
            h.text("Council rules in effect", x, y - 91, 23, art.teal, .center);
            var rules = w.rules.iterator();
            var i: usize = 0;
            while (rules.next()) |rule| : (i += 1) {
                h.text(rule.name(), x - 137 + 274 * @as(f32, @floatFromInt(i % 2)), y - 49 + 31 * @as(f32, @floatFromInt(i / 2)), 19, art.snow, .center);
            }
        } else for ([_][:0]const u8{
            "Cut logs into planks before building with them.",
            "Carry goods from store to station to building site.",
            "Folk need heat, soup every night, and a bed.",
            "Blizzards are coming. Survive the last one to win.",
        }, 0..) |tip, i| h.text(tip, x, y - 78 + @as(f32, @floatFromInt(i)) * 33, 21, art.snow, .center);
        if (!end) h.text(if (audio_ready) "WASD move     Wheel zoom     P pause     M sound     F fullscreen" else "WASD move     Wheel zoom     P pause     Audio unavailable     F fullscreen", x, y + 72, 17, quiet, .center);
        h.text(if (mode == .intro) "ENTER to start" else if (mode == .pause) "ENTER to resume     Q to quit" else if (won) "ENTER to keep going     R for a new map" else "ENTER to choose a new map", x, y + 122, 27, art.teal, .center);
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
        .warehouse => "WAREHOUSE",
        .sawmill => "SAWMILL",
        .mason => "MASON",
        .kettle => "KETTLE",
        .infirmary => "INFIRMARY",
        .rope_saw => "LOG ROPEWAY",
        .rope_mason => "ROCK ROPEWAY",
        .rope_food => "ROOT ROPEWAY",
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

fn weather(sw: f32, sh: f32, time: f32, dark: f32, fury: f32, storm: game.Storm) void {
    const snowing = storm == .snowfall;
    const freezing = storm == .freeze;
    const haze = if (freezing) art.ice else art.rgb(214, 232, 255);
    if (fury > 0) rl.drawRectangleV(.{ .x = 0, .y = 0 }, .{ .x = sw, .y = sh }, rl.fade(haze, 0.34 * fury));
    const extra: f32 = if (snowing) 650 else if (freezing) 170 else 520;
    var rng: std.Random.DefaultPrng = .init(17);
    const r = rng.random();
    for (0..110 + @as(usize, @intFromFloat(extra * fury))) |i| {
        const a = r.float(f32);
        const streak = i >= 110 and !snowing and !freezing;
        const gale: f32 = if (streak) 14 else 1;
        const speed = (18 + 50 * r.float(f32)) * gale;
        const x = @mod(a * sw + time * speed, sw);
        const y = @mod(r.float(f32) * sh + time * speed * (if (i < 110) @as(f32, 0.8) else 0.35), sh);
        const color = rl.fade(art.snow, 0.35 + dark * 0.2);
        if (streak) rl.drawLineEx(.{ .x = x, .y = y }, .{ .x = x + 16 + a * 18, .y = y + 7 }, 1.5 + a * 2, color) else rl.drawCircleV(.{ .x = x, .y = y }, 1 + a * 2, color);
    }
}

fn project(pos: game.Vec2, h: f32, cam: rl.Camera3D) V {
    return rl.getWorldToScreen(art.v3(pos, h), cam);
}

fn inside(p: V, sw: f32, sh: f32) bool {
    if (p.y < 96 or p.y > sh - 96 or p.x < 30 or p.x > sw - 30) return false;
    return p.y > 255 or (p.x > 250 and p.x < sw - 265);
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

fn seconds(v: f32) u32 {
    return @intFromFloat(@ceil(@max(0, v)));
}

fn percent(v: f32) u32 {
    return @intFromFloat(std.math.clamp(v, 0, 1) * 100);
}
