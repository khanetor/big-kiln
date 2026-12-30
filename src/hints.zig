//! Works out the next useful step, shown to the player as a hint and an arrow.
const std = @import("std");
const game = @import("root.zig");
const World = game.World;
const Vec2 = game.Vec2;
const Item = game.Item;
const Pad = game.Pad;

pub const Hint = struct { text: [:0]const u8, pos: Vec2 };

pub fn next(w: *const World) Hint {
    const p = &w.player;
    const warm = w.isWarm(p.pos);
    if (w.fuel > 0 and !warm and p.warmth < 16 + 1.2 * w.wayBack(p.pos)) return .{ .text = "You are freezing! Get back to the light", .pos = nearestHeat(w) };
    if (p.count > 0 and p.still > 0 and near(w, game.drop_pos) and w.levelOf(.warehouse) > 0) return .{ .text = "Unload at the warehouse", .pos = game.drop_pos };

    const storm_soon = w.stormIn() < w.warning();
    const low: f32 = if (storm_soon) 0.75 else 0.45;
    // Keep feeding while already at the kiln, so a visit is worth the walk.
    const feeding = p.pos.len() < game.kiln_feed_radius and p.held(.log) > 0 and w.heat() < 0.92;
    if (w.heat() < low or feeding) {
        const text = if (storm_soon) "Blizzard! Stoke the kiln with logs" else "The kiln is fading! Feed it logs";
        if (p.held(.log) > 0) return .{ .text = text, .pos = game.ringToward(p.pos) };
        if (p.count < w.capacity()) {
            if (w.stock.get(.log) > 0) return .{ .text = "The kiln is fading! Take logs from the warehouse", .pos = game.pilePos(.log) };
            if (w.nearestNode(p.pos, .log, 200)) |n| return .{ .text = "The kiln is fading! Chop wood", .pos = w.nodes[n].pos };
        }
    }
    if (nearestBroken(w)) |pad| return .{ .text = mendText(pad.kind), .pos = mendSpot(w, pad) };
    // Leaving at the same warmth that sends you back would bounce the hint at the edge of the light.
    if (warm and p.warmth < 88) return .{ .text = "Warm up before you head out", .pos = p.pos };

    const hint = plan(w);
    if (w.stormIn() < 5 and !w.isWarm(hint.pos))
        return .{ .text = "Stay in the light until the blizzard passes", .pos = if (warm) p.pos else nearestHeat(w) };
    return hint;
}

fn plan(w: *const World) Hint {
    const p = &w.player;
    const pot = w.stations[game.kettle];
    const kettle_level = w.working(.kettle);
    const short = w.foodShort();
    const manual_batch = kettle_level == 1 and pot.canWork(w.batchSize(pot)) and (p.held(.root) == 0 or !near(w, pot.inPos()));
    if (manual_batch and (short or pot.out < w.appetite()) and !attended(w, game.kettle))
        return .{ .text = "Cook soup before nightfall", .pos = pot.benchPos() };
    if (kettle_level > 0 and short and !manual_batch) return bring(w, .root, 5, pot.inPos(), "Bring the roots to the kettle");
    const clear = !w.isNight() and w.stormIn() > 14;
    const room_for_folk = w.rescued() < @max(3, w.beds());
    if (clear and room_for_folk) if (nearestFrozen(w, true)) |pos| {
        return .{ .text = "Someone is frozen! Stand close to thaw them", .pos = pos };
    };
    if (clear and w.kiln().level >= 3) for (w.sites) |site| {
        if (!site.open() and w.canReach(site.pos)) return .{ .text = "Something glints in the snow. Dig it up", .pos = site.pos };
    };
    const pad = goal(w) orelse {
        if (w.last_storm) return .{ .text = "Hold out! Mend what breaks and feed the kiln", .pos = p.pos };
        if (w.rescued() < w.folk.len) return .{ .text = "Wait for daylight to rescue the last folk", .pos = p.pos };
        return .{ .text = "The settlement is safe. Enjoy the fire", .pos = p.pos };
    };
    // Hand over whatever is already on your back before fetching the rest.
    for (game.items) |i| {
        if (pad.need(i) > 0 and p.held(i) > 0) return bring(w, i, pad.need(i), pad.pos, buildText(pad.kind));
    }
    for (game.items) |i| {
        if (pad.need(i) > 0) return bring(w, i, pad.need(i), pad.pos, buildText(pad.kind));
    }
    return .{ .text = buildText(pad.kind), .pos = pad.pos };
}

/// The next step towards getting `amount` of an item to a place.
fn bring(w: *const World, item: Item, amount: usize, to: Vec2, text: [:0]const u8) Hint {
    const p = &w.player;
    const held = p.held(item);
    const full = p.count >= w.capacity();
    if (held > 0) {
        const there: Hint = .{ .text = text, .pos = to };
        if (near(w, to) or full or held >= amount) return there;
        const source = ready(w, item, 1);
        const topping_up = source != null and near(w, source.?);
        if (!topping_up and !(item.raw() and source == null)) return there;
    }
    if (full) return if (w.levelOf(.warehouse) > 0)
        .{ .text = "Your pack is full. Unload at the warehouse", .pos = game.drop_pos }
    else
        .{ .text = "Your pack is full. Burn some logs", .pos = game.ringToward(p.pos) };
    return obtain(w, item, amount - held);
}

fn obtain(w: *const World, item: Item, amount: usize) Hint {
    const p = &w.player;
    if (ready(w, item, amount)) |pos| return .{ .text = takeText(item), .pos = pos };
    if (item.raw()) {
        const n = w.nearestNode(p.pos, item, 200) orelse return .{ .text = "Wait for things to grow back", .pos = p.pos };
        return .{ .text = gatherText(item), .pos = w.nodes[n].pos };
    }
    for (w.stations, 0..) |s, i| {
        if (s.makes != item) continue;
        const manual = w.working(s.kind) == 1;
        if (s.canWork(w.batchSize(s)) and manual and !attended(w, i) and (s.in >= amount or s.in >= 6 or s.benchPos().dist(p.pos) < 1.4 or p.held(s.takes) == 0 and s.in >= 3)) {
            return .{ .text = benchText(item), .pos = s.benchPos() };
        }
        if (s.in >= game.tray_cap - 1) return .{ .text = "Wait for the next batch", .pos = s.outPos() };
        return bring(w, s.takes, @max(1, @min(amount, game.tray_cap - s.in)), s.inPos(), carryText(item));
    }
    return .{ .text = "Keep the kiln burning", .pos = p.pos };
}

/// Where to pick an item up, once enough has piled up to be worth the walk.
fn ready(w: *const World, item: Item, amount: usize) ?Vec2 {
    const stored = if (w.levelOf(.warehouse) > 0) w.stock.get(item) else 0;
    var pos = game.pilePos(item);
    var total: usize = stored;
    var idle = true;
    for (w.stations) |s| {
        if (s.makes != item) continue;
        total += s.out;
        idle = s.in == 0;
        if (s.out > stored) pos = s.outPos();
    }
    if (total == 0) return null;
    const room = w.capacity() -| w.player.count;
    return if (idle or total >= @min(amount, room)) pos else null;
}

fn attended(w: *const World, station: usize) bool {
    for (w.folk) |f| if (!f.frozen and f.job == .craft and f.target == station) return true;
    return false;
}

/// What to build next: what survival needs, then whatever unlocks the next kiln level.
fn goal(w: *const World) ?Pad {
    const short_of_beds = w.beds() <= w.rescued() and (w.rescued() < w.folk.len or w.beds() < w.rescued());
    for (w.pads) |p| {
        if (p.built() or !w.padVisible(p) or w.missing(p) != null) continue;
        switch (p.kind) {
            .warehouse, .sawmill, .kettle, .pack => return p,
            .hut => if (short_of_beds) return p,
            .infirmary => if (w.sick() > 0) return p,
            else => {},
        }
    }
    // Folk too far out in the cold need a lantern near them, or a warmer cloak on you.
    if (w.kiln().level >= 3 and nearestFrozen(w, true) == null) if (nearestFrozen(w, false)) |lost| {
        var best: ?Pad = null;
        for (w.pads) |p| {
            if (p.kind != .lantern or p.built() or !w.padVisible(p) or w.missing(p) != null or !w.canReach(p.pos)) continue;
            if (p.pos.dist(lost) < 16 and (best == null or p.pos.dist(lost) < best.?.pos.dist(lost))) best = p;
        }
        if (best) |p| return p;
        for (w.pads) |p| if (p.kind == .cloak and !p.done() and w.padVisible(p) and w.missing(p) == null) return p;
    };
    if (w.kiln().done()) return null;
    return resolve(w, w.kiln().*, 0);
}

fn resolve(w: *const World, pad: Pad, depth: u8) Pad {
    const need = w.missing(pad) orelse return pad;
    if (depth > 6) return pad;
    for (w.pads) |p| {
        if (p.kind == need.kind and !p.done() and w.padVisible(p)) return resolve(w, p, depth + 1);
    }
    return pad;
}

fn near(w: *const World, pos: Vec2) bool {
    return pos.dist(w.player.pos) < game.pad_radius;
}

fn nearestFrozen(w: *const World, reachable: bool) ?Vec2 {
    var best: ?Vec2 = null;
    var best_d: f32 = 1000;
    for (w.folk) |f| {
        const d = f.pos.dist(w.player.pos);
        if (!f.frozen or d >= best_d or (reachable and !w.canReach(f.pos))) continue;
        best = f.pos;
        best_d = d;
    }
    return best;
}

/// The kiln comes first; after that, whatever is closest and can be reached.
fn nearestBroken(w: *const World) ?Pad {
    if (w.kiln().broken > 0) return w.kiln().*;
    var best: ?Pad = null;
    for (w.pads) |p| {
        if (p.broken <= 0 or !w.canReach(p.pos)) continue;
        if (best == null or p.pos.dist(w.player.pos) < best.?.pos.dist(w.player.pos)) best = p;
    }
    return best;
}

/// A spot beside the damage, on the side the player comes from.
fn mendSpot(w: *const World, pad: Pad) Vec2 {
    const spot = game.footprint(pad) orelse game.Circle{ .pos = .{}, .radius = 3 };
    const p = w.player.pos;
    if (spot.pos.dist(p) < spot.radius + 1.5) return p;
    return spot.pos.add(p.sub(spot.pos).norm().mul(spot.radius + 1));
}

fn nearestHeat(w: *const World) Vec2 {
    const pos = w.player.pos;
    var best = game.ringToward(pos);
    var best_d = pos.len() - w.kilnRadius();
    for (w.pads) |p| {
        const d = p.pos.dist(pos) - game.lantern_radius;
        if (p.kind == .lantern and p.works() and d < best_d) {
            best = p.pos.add(.{ .x = 1.5 });
            best_d = d;
        }
    }
    return best;
}

fn gatherText(i: Item) [:0]const u8 {
    return switch (i) {
        .log => "Chop wood",
        .rock => "Mine rock",
        else => "Dig up roots",
    };
}

fn takeText(i: Item) [:0]const u8 {
    return switch (i) {
        .log => "Take logs from the warehouse",
        .rock => "Take rock from the warehouse",
        .root => "Take roots from the warehouse",
        .plank => "Collect the finished planks",
        .block => "Collect the finished blocks",
        .soup => "Soup is served at nightfall",
    };
}

fn carryText(makes: Item) [:0]const u8 {
    return switch (makes) {
        .plank => "Carry logs to the sawmill",
        .block => "Carry rock to the mason",
        else => "Carry roots to the kettle",
    };
}

fn benchText(makes: Item) [:0]const u8 {
    return switch (makes) {
        .plank => "Work the saw to cut planks",
        .block => "Work the mason's bench to cut blocks",
        else => "Stir the kettle to cook soup",
    };
}

fn mendText(kind: game.PadKind) [:0]const u8 {
    return switch (kind) {
        .kiln => "The kiln cracked! Mend it before the fuel is gone",
        .hut => "A hut roof tore open! Mend it",
        .lantern => "A lantern blew out! Relight it",
        .infirmary => "The infirmary is damaged! Mend it",
        .rope_saw, .rope_mason, .rope_food => "A ropeway iced up! Free it",
        else => "A station froze up! Mend it",
    };
}

fn buildText(kind: game.PadKind) [:0]const u8 {
    return switch (kind) {
        .kiln => "Carry materials to the kiln upgrade",
        .warehouse => "Supply the warehouse. It stores everything",
        .sawmill => "Supply the sawmill. It turns logs into planks",
        .mason => "Supply the mason. It cuts rock into blocks",
        .kettle => "Supply the kettle. It cooks roots into soup",
        .hut => "Supply a hut. Folk without beds fall ill",
        .infirmary => "Supply the infirmary. It heals the sick",
        .rope_saw, .rope_mason, .rope_food => "Supply the ropeway. It hauls goods for you",
        .lantern => "Supply a lantern post",
        .pack => "Supply a bigger pack",
        .axe => "Supply a sharper axe",
        .cloak => "Supply a warmer cloak",
    };
}
