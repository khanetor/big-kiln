const std = @import("std");

pub const title = "Cinderwick";
pub const world_half: f32 = 58;
pub const day_len: f32 = 60;
pub const night_len: f32 = 30;
pub const max_kiln_level = 5;
pub const thaw_time: f32 = 2;
pub const pad_radius: f32 = 1.7;
pub const max_load = 32;

const kiln_feed_radius: f32 = 4.2;
const log_fuel: f32 = 8;
const transfer_period: f32 = 0.07;
const folk_load = 3;

pub const Vec2 = struct {
    x: f32 = 0,
    y: f32 = 0,

    pub fn add(a: Vec2, b: Vec2) Vec2 {
        return .{ .x = a.x + b.x, .y = a.y + b.y };
    }
    pub fn sub(a: Vec2, b: Vec2) Vec2 {
        return .{ .x = a.x - b.x, .y = a.y - b.y };
    }
    pub fn mul(a: Vec2, s: f32) Vec2 {
        return .{ .x = a.x * s, .y = a.y * s };
    }
    pub fn len(a: Vec2) f32 {
        return @sqrt(a.x * a.x + a.y * a.y);
    }
    pub fn dist(a: Vec2, b: Vec2) f32 {
        return a.sub(b).len();
    }
    pub fn norm(a: Vec2) Vec2 {
        const l = a.len();
        return if (l < 0.0001) .{} else a.mul(1 / l);
    }
};

pub const Resource = enum { wood, stone };

pub const Node = struct {
    pos: Vec2,
    kind: Resource,
    size: f32,
    hp: f32,
    respawn: f32 = 0,
    shake: f32 = 0,

    pub fn alive(n: Node) bool {
        return n.hp > 0;
    }
};

pub const PadKind = enum { kiln, hut, lodge, quarry, kettle, lantern, pack, axe, cloak };

pub const Pad = struct {
    kind: PadKind,
    pos: Vec2,
    /// Kiln level at which the pad appears.
    unlock: u8,
    wood: u16,
    stone: u16,
    paid: [2]u16 = .{ 0, 0 },
    level: u8 = 0,
    max_level: u8 = 1,
    age: f32 = 0,

    pub fn cost(p: Pad, r: Resource) u16 {
        const base = if (r == .wood) p.wood else p.stone;
        return base * (@as(u16, p.level) + 1);
    }
    pub fn need(p: Pad, r: Resource) u16 {
        return p.cost(r) - p.paid[@backingInt(r)];
    }
    pub fn done(p: Pad) bool {
        return p.level >= p.max_level;
    }
    pub fn built(p: Pad) bool {
        return p.level > 0;
    }
};

pub const Job = enum { none, cutter, miner, stoker };

pub const Folk = struct {
    pos: Vec2,
    tint: u8,
    frozen: bool = true,
    thaw: f32 = 0,
    chill: f32 = 0,
    job: Job = .none,
    target: ?usize = null,
    timer: f32 = 0,
    carrying: u8 = 0,
    kind: Resource = .wood,
    yaw: f32 = 0,
    walk: f32 = 0,
    working: bool = false,
};

pub const Player = struct {
    pos: Vec2 = .{ .x = 0, .y = 7 },
    yaw: f32 = 0,
    walk: f32 = 0,
    warmth: f32 = 100,
    load: [max_load]Resource = undefined,
    count: usize = 0,
    swing: f32 = 0,
    working: bool = false,
};

/// Purely visual: an item arcing from one place to another.
pub const Flight = struct {
    kind: Resource,
    from: Vec2,
    from_h: f32,
    to: Vec2,
    to_h: f32,
    t: f32 = 1,
};

pub const Phase = enum { playing, lost, won };

pub const drop_pos: Vec2 = .{ .x = 8, .y = 13 };
pub const wood_pile: Vec2 = .{ .x = 4, .y = 8 };
pub const stone_pile: Vec2 = .{ .x = 12, .y = 8 };

const pads_init = [_]Pad{
    .{ .kind = .kiln, .pos = .{ .x = 6.6, .y = 1.5 }, .unlock = 1, .wood = 10, .stone = 0, .level = 1, .max_level = max_kiln_level },
    .{ .kind = .hut, .pos = .{ .x = -8, .y = -3 }, .unlock = 1, .wood = 8, .stone = 0 },
    .{ .kind = .lodge, .pos = .{ .x = 9, .y = -3 }, .unlock = 2, .wood = 14, .stone = 0 },
    .{ .kind = .pack, .pos = .{ .x = -6, .y = 7 }, .unlock = 2, .wood = 8, .stone = 0, .max_level = 4 },
    .{ .kind = .axe, .pos = .{ .x = -10, .y = 5 }, .unlock = 2, .wood = 6, .stone = 4, .max_level = 4 },
    .{ .kind = .hut, .pos = .{ .x = -13, .y = -1 }, .unlock = 3, .wood = 16, .stone = 6 },
    .{ .kind = .quarry, .pos = .{ .x = 14, .y = 1 }, .unlock = 3, .wood = 18, .stone = 8 },
    .{ .kind = .lantern, .pos = .{ .x = 30, .y = 8 }, .unlock = 2, .wood = 8, .stone = 4 },
    .{ .kind = .cloak, .pos = .{ .x = -10, .y = 10 }, .unlock = 3, .wood = 8, .stone = 8, .max_level = 3 },
    .{ .kind = .lantern, .pos = .{ .x = -31, .y = -14 }, .unlock = 3, .wood = 12, .stone = 8 },
    .{ .kind = .kettle, .pos = .{ .x = 7, .y = -10 }, .unlock = 4, .wood = 20, .stone = 20 },
    .{ .kind = .hut, .pos = .{ .x = -9, .y = -10 }, .unlock = 4, .wood = 24, .stone = 14 },
    .{ .kind = .lantern, .pos = .{ .x = 6, .y = -38 }, .unlock = 4, .wood = 16, .stone = 16 },
};

const folk_init = [_]Vec2{
    .{ .x = -14, .y = 12 }, .{ .x = 16, .y = -12 },  .{ .x = 3, .y = 21 },
    .{ .x = 28, .y = 12 },  .{ .x = -29, .y = -9 },  .{ .x = -26, .y = 22 },
    .{ .x = 10, .y = -40 }, .{ .x = -36, .y = -18 }, .{ .x = 36, .y = 4 },
};

const tree_count = 150;
const rock_count = 34;

pub const World = struct {
    rng: std.Random.DefaultPrng,
    player: Player = .{},
    nodes: [tree_count + rock_count]Node = undefined,
    pads: [pads_init.len]Pad = pads_init,
    folk: [folk_init.len]Folk = undefined,
    flights: [64]Flight = @splat(.{ .kind = .wood, .from = .{}, .from_h = 0, .to = .{}, .to_h = 0 }),
    next_flight: usize = 0,
    stock: [2]u32 = .{ 0, 0 },
    fuel: f32 = 45,
    time: f32 = 0,
    transfer: f32 = 0,
    phase: Phase = .playing,
    fainted: f32 = 0,

    pub fn init(seed: u64) World {
        var w: World = .{ .rng = .init(seed) };
        const r = w.rng.random();
        for (&w.folk, folk_init, 0..) |*f, pos, i| f.* = .{ .pos = pos, .tint = @intCast(i) };
        for (&w.nodes, 0..) |*n, i| {
            const kind: Resource = if (i < tree_count) .wood else .stone;
            const near: f32 = if (kind == .wood) 13 else 17;
            const size = 0.8 + 0.5 * r.float(f32);
            n.* = .{ .kind = kind, .size = size, .hp = nodeHp(kind), .pos = w.freeSpot(i, near) };
        }
        return w;
    }

    fn freeSpot(w: *World, placed: usize, near: f32) Vec2 {
        const r = w.rng.random();
        var pos: Vec2 = undefined;
        for (0..200) |_| {
            // Squaring the random radius share clusters nodes towards the camp.
            const share = r.float(f32);
            const radius = near + (world_half - 4 - near) * share * (0.5 + 0.5 * share);
            const angle = r.float(f32) * std.math.tau;
            pos = .{ .x = @cos(angle) * radius, .y = @sin(angle) * radius };
            if (w.spotIsClear(pos, placed)) break;
        }
        return pos;
    }

    fn spotIsClear(w: *const World, pos: Vec2, placed: usize) bool {
        for (w.nodes[0..placed]) |n| if (n.pos.dist(pos) < 2.4) return false;
        for (w.pads) |p| if (p.pos.dist(pos) < 5) return false;
        for (w.folk) |f| if (f.pos.dist(pos) < 3) return false;
        return pos.dist(drop_pos) > 7;
    }

    pub fn kiln(w: *const World) *const Pad {
        return &w.pads[0];
    }

    pub fn maxFuel(w: *const World) f32 {
        return 80 + 30 * @as(f32, @floatFromInt(w.kiln().level));
    }

    pub fn isNight(w: *const World) bool {
        return @mod(w.time, day_len + night_len) >= day_len;
    }

    pub fn day(w: *const World) u32 {
        return @as(u32, @intFromFloat(w.time / (day_len + night_len))) + 1;
    }

    /// 0 at midday, 1 deep in the night, with a smooth dusk and dawn.
    pub fn darkness(w: *const World) f32 {
        const t = @mod(w.time, day_len + night_len);
        const ramp = 6;
        if (t < ramp and w.time > day_len) return 1 - t / ramp;
        return std.math.clamp((t - day_len + ramp) / ramp, 0, 1);
    }

    pub fn kilnRadius(w: *const World) f32 {
        if (w.fuel <= 0) return 0;
        const base = 9 + 5.5 * @as(f32, @floatFromInt(w.kiln().level));
        return base * (0.5 + 0.5 * w.fuel / w.maxFuel()) * (1 - 0.15 * w.darkness());
    }

    pub const lantern_radius: f32 = 9;

    pub fn isWarm(w: *const World, pos: Vec2) bool {
        if (pos.len() < w.kilnRadius()) return true;
        for (w.pads) |p| {
            if (p.kind == .lantern and p.built() and p.pos.dist(pos) < lantern_radius) return true;
        }
        return false;
    }

    /// Air temperature at the player in Celsius, for the HUD.
    pub fn temperature(w: *const World) f32 {
        const cold = -28 - 22 * w.darkness();
        const r = w.kilnRadius();
        const d = w.player.pos.len();
        if (d < r) return 22 - (22 + 4) * d / r;
        return if (w.isWarm(w.player.pos)) 6 else cold;
    }

    pub fn padVisible(w: *const World, p: Pad) bool {
        return p.unlock <= w.kiln().level;
    }

    pub fn levelOf(w: *const World, kind: PadKind) u8 {
        var n: u8 = 0;
        for (w.pads) |p| {
            if (p.kind == kind) n += p.level;
        }
        return n;
    }

    pub fn capacity(w: *const World) usize {
        return 8 + 6 * @as(usize, w.levelOf(.pack));
    }

    pub fn beds(w: *const World) usize {
        return 3 * @as(usize, w.levelOf(.hut));
    }

    pub fn rescued(w: *const World) usize {
        var n: usize = 0;
        for (w.folk) |f| n += @intFromBool(!f.frozen);
        return n;
    }

    pub fn update(w: *World, move: Vec2, dt: f32) void {
        for (&w.flights) |*f| f.t = @min(1, f.t + dt * 3.2);
        for (&w.pads) |*p| p.age += dt;
        w.fainted = @max(0, w.fainted - dt);
        if (w.phase != .playing) return;

        w.time += dt;
        const level: f32 = @floatFromInt(w.kiln().level);
        w.fuel = @max(0, w.fuel - dt * (0.5 + 0.12 * level) * (1 + w.darkness()));

        w.updateNodes(dt);
        w.updatePlayer(move, dt);
        for (&w.folk) |*f| w.updateFolk(f, dt);
        w.assignJobs();
        w.checkEnd();
    }

    fn checkEnd(w: *World) void {
        if (w.kiln().done() and w.rescued() == w.folk.len) w.phase = .won;
    }

    fn updateNodes(w: *World, dt: f32) void {
        for (&w.nodes) |*n| {
            n.shake = @max(0, n.shake - dt * 4);
            if (n.alive()) continue;
            n.respawn -= dt;
            if (n.respawn <= 0) n.hp = nodeHp(n.kind);
        }
    }

    fn updatePlayer(w: *World, move: Vec2, dt: f32) void {
        const p = &w.player;
        const strength = @min(1, move.len());
        if (strength > 0.05) {
            const dir = move.norm();
            p.pos = p.pos.add(dir.mul(7.5 * strength * dt));
            p.yaw = turn(p.yaw, std.math.atan2(dir.x, dir.y), dt * 12);
            p.walk += dt * 11 * strength;
        }
        p.pos = w.collide(p.pos, true);

        if (w.isWarm(p.pos)) {
            p.warmth = @min(100, p.warmth + dt * 24);
        } else {
            const cloak: f32 = @floatFromInt(w.levelOf(.cloak));
            p.warmth -= dt * (3.6 + 2.6 * w.darkness()) / (1 + 0.4 * cloak);
        }
        if (p.warmth <= 0) {
            if (w.fuel <= 0) {
                w.phase = .lost;
                return;
            }
            p.* = .{ .warmth = 50 };
            w.fainted = 3;
        }

        w.gather(dt);
        w.transfer -= dt;
        if (w.transfer <= 0 and w.exchange()) w.transfer = transfer_period;
        for (&w.folk) |*f| {
            if (f.frozen) f.thaw = std.math.clamp(f.thaw + (if (f.pos.dist(p.pos) < 2.4) dt else -dt * 0.3), 0, thaw_time);
            if (f.frozen and f.thaw >= thaw_time) {
                f.frozen = false;
                f.chill = 0;
            }
        }
    }

    fn gather(w: *World, dt: f32) void {
        const p = &w.player;
        p.working = false;
        if (p.count >= w.capacity()) return;
        const n = w.nearestNode(p.pos, null, 2.3) orelse return;
        const node = &w.nodes[n];
        p.working = true;
        const to = node.pos.sub(p.pos);
        p.yaw = turn(p.yaw, std.math.atan2(to.x, to.y), dt * 10);
        const before = p.swing;
        p.swing = @mod(p.swing + dt * 2.6, 1);
        if (p.swing >= before) return;
        const axe: f32 = @floatFromInt(w.levelOf(.axe));
        if (hitNode(node, 1 + 0.6 * axe)) for (0..yield) |_| {
            if (p.count >= w.capacity()) break;
            w.fly(node.kind, node.pos, 1, p.pos, 2);
            p.load[p.count] = node.kind;
            p.count += 1;
        };
    }

    const yield = 3;

    pub fn nearestNode(w: *const World, pos: Vec2, kind: ?Resource, range: f32) ?usize {
        var best: ?usize = null;
        var best_d = range;
        for (w.nodes, 0..) |n, i| {
            if (!n.alive() or (kind != null and n.kind != kind.?)) continue;
            const d = n.pos.dist(pos);
            if (d < best_d) {
                best = i;
                best_d = d;
            }
        }
        return best;
    }

    /// Moves at most one item between the player and whatever they stand on.
    fn exchange(w: *World) bool {
        const p = &w.player;
        if (p.pos.len() < kiln_feed_radius and w.fuel + log_fuel <= w.maxFuel() and w.take(.wood, .{}, 1.5)) {
            w.fuel += log_fuel;
            return true;
        }
        for (&w.pads) |*pad| {
            if (!w.padVisible(pad.*) or pad.done() or pad.pos.dist(p.pos) > pad_radius) continue;
            for ([_]Resource{ .wood, .stone }) |r| {
                if (pad.need(r) == 0 or !w.take(r, pad.pos, 0.2)) continue;
                pad.paid[@backingInt(r)] += 1;
                if (pad.need(.wood) == 0 and pad.need(.stone) == 0) {
                    pad.level += 1;
                    pad.paid = .{ 0, 0 };
                    pad.age = 0;
                    if (pad.kind == .kiln) w.fuel = @min(w.maxFuel(), w.fuel + 30);
                }
                return true;
            }
        }
        if (p.pos.dist(drop_pos) < pad_radius) {
            for ([_]Resource{ .wood, .stone }) |r| {
                if (!w.take(r, pilePos(r), 1)) continue;
                w.stock[@backingInt(r)] += 1;
                return true;
            }
        }
        for ([_]Resource{ .wood, .stone }) |r| {
            const pile = &w.stock[@backingInt(r)];
            if (pile.* == 0 or p.count >= w.capacity() or p.pos.dist(pilePos(r)) > pad_radius) continue;
            pile.* -= 1;
            p.load[p.count] = r;
            p.count += 1;
            w.fly(r, pilePos(r), 1, p.pos, 2);
            return true;
        }
        return false;
    }

    fn take(w: *World, r: Resource, to: Vec2, to_h: f32) bool {
        const p = &w.player;
        const i = std.mem.lastIndexOfScalar(Resource, p.load[0..p.count], r) orelse return false;
        std.mem.copyForwards(Resource, p.load[i .. p.count - 1], p.load[i + 1 .. p.count]);
        p.count -= 1;
        w.fly(r, p.pos, 2, to, to_h);
        return true;
    }

    fn fly(w: *World, kind: Resource, from: Vec2, from_h: f32, to: Vec2, to_h: f32) void {
        w.flights[w.next_flight] = .{ .kind = kind, .from = from, .from_h = from_h, .to = to, .to_h = to_h, .t = 0 };
        w.next_flight = (w.next_flight + 1) % w.flights.len;
    }

    fn assignJobs(w: *World) void {
        var free = [_]usize{ 3 * @as(usize, w.levelOf(.lodge)), 3 * @as(usize, w.levelOf(.quarry)) };
        var bed = w.beds();
        for (w.folk) |f| switch (f.job) {
            .cutter => free[0] -|= 1,
            .miner => free[1] -|= 1,
            else => {},
        };
        for (&w.folk) |*f| {
            if (f.frozen) continue;
            if (bed == 0) {
                f.job = .none;
                continue;
            }
            bed -= 1;
            if (f.job == .cutter or f.job == .miner) continue;
            const slot: usize = if (free[0] > 0) 0 else 1;
            if (free[slot] == 0) {
                f.job = .stoker;
                continue;
            }
            free[slot] -= 1;
            f.job = if (slot == 0) .cutter else .miner;
            f.target = null;
            f.kind = if (slot == 0) .wood else .stone;
        }
    }

    fn updateFolk(w: *World, f: *Folk, dt: f32) void {
        f.working = false;
        if (f.frozen) return;
        if (w.fuel <= 0 and !w.isWarm(f.pos)) {
            f.chill += dt;
            if (f.chill > 20) {
                f.* = .{ .pos = f.pos, .tint = f.tint, .yaw = f.yaw };
                return;
            }
        } else f.chill = 0;

        const hearth = ringSpot(f.tint, 5.4);
        switch (f.job) {
            .none => _ = w.walkTo(f, hearth, 0.6, dt),
            .stoker => w.stoke(f, hearth, dt),
            .cutter, .miner => {
                if (f.carrying > 0 and (f.carrying >= folk_load or w.isNight())) {
                    w.deliver(f, dt);
                } else if (w.isNight()) {
                    f.target = null;
                    _ = w.walkTo(f, hearth, 0.6, dt);
                } else w.harvest(f, dt);
            },
        }
    }

    fn harvest(w: *World, f: *Folk, dt: f32) void {
        if (f.target == null or !w.nodes[f.target.?].alive()) {
            f.target = w.nearestNode(f.pos.add(ringSpot(f.tint, 3)), f.kind, 45);
        }
        const node = &w.nodes[f.target orelse return];
        if (!w.walkTo(f, node.pos, 1.7, dt)) return;
        f.working = true;
        const before = f.timer;
        f.timer = @mod(f.timer + dt * 1.6, 1);
        if (f.timer < before and hitNode(node, 1)) {
            f.carrying = folk_load;
            w.fly(f.kind, node.pos, 1, f.pos, 2);
        }
    }

    fn deliver(w: *World, f: *Folk, dt: f32) void {
        const to_kiln = f.kind == .wood and w.fuel < w.maxFuel() * 0.55;
        const goal: Vec2 = if (to_kiln) .{} else pilePos(f.kind);
        if (!w.walkTo(f, goal, if (to_kiln) kiln_feed_radius else 1.8, dt)) return;
        for (0..f.carrying) |_| {
            w.fly(f.kind, f.pos, 1.6, goal, 1.2);
            if (to_kiln) {
                w.fuel = @min(w.maxFuel(), w.fuel + log_fuel);
            } else w.stock[@backingInt(f.kind)] += 1;
        }
        f.carrying = 0;
        f.target = null;
    }

    fn stoke(w: *World, f: *Folk, hearth: Vec2, dt: f32) void {
        f.kind = .wood;
        if (f.carrying > 0) {
            w.deliver(f, dt);
        } else if (w.fuel < w.maxFuel() * 0.55 and w.stock[0] > 0) {
            if (!w.walkTo(f, wood_pile, 1.8, dt)) return;
            f.carrying = @intCast(@min(folk_load, w.stock[0]));
            w.stock[0] -= f.carrying;
        } else _ = w.walkTo(f, hearth, 0.6, dt);
    }

    fn walkTo(w: *World, f: *Folk, goal: Vec2, reach: f32, dt: f32) bool {
        const to = goal.sub(f.pos);
        if (to.len() <= reach) return true;
        const soup: f32 = if (w.levelOf(.kettle) > 0) 1.4 else 1;
        const dir = to.norm();
        f.pos = w.collide(f.pos.add(dir.mul(3.6 * soup * dt)), false);
        f.yaw = turn(f.yaw, std.math.atan2(dir.x, dir.y), dt * 8);
        f.walk += dt * 9;
        return false;
    }

    fn collide(w: *const World, start: Vec2, with_nodes: bool) Vec2 {
        var pos = pushOut(start, .{}, 3);
        for (w.pads) |p| {
            if (p.built()) if (footprint(p)) |c| {
                pos = pushOut(pos, c.pos, c.radius);
            };
        }
        if (with_nodes) for (w.nodes) |n| {
            if (n.alive()) pos = pushOut(pos, n.pos, 0.9);
        };
        const l = pos.len();
        return if (l > world_half) pos.mul(world_half / l) else pos;
    }

    pub const Objective = struct { text: [:0]const u8, pos: Vec2 };

    /// The next useful thing to do, shown to the player as a hint and an arrow.
    pub fn objective(w: *const World) Objective {
        const p = &w.player;
        const wood = std.mem.count(Resource, p.load[0..p.count], &.{.wood});
        if (p.count > 0 and p.pos.dist(drop_pos) < pad_radius) return .{ .text = "Unload supplies at the depot", .pos = drop_pos };
        const low = w.fuel < w.maxFuel() * (if (w.isNight()) @as(f32, 0.35) else 0.45);
        if (w.fuel > 0 and !w.isWarm(p.pos) and p.warmth < 35) return .{ .text = "You are freezing! Get back to the light", .pos = w.nearestHeat(p.pos) };
        if (low and wood > 0) return .{ .text = "The kiln is fading! Feed it wood", .pos = ringToward(p.pos) };
        // Leaving at the same warmth that sends you back would bounce the hint at the edge of the light.
        if (w.isWarm(p.pos) and p.warmth < 70) return .{ .text = "Warm up before you head out", .pos = p.pos };
        if (low and p.count >= w.capacity()) return .{ .text = "Your pack is full. Drop it at the depot", .pos = drop_pos };
        if (low) return w.fetch(.wood, "The kiln is fading! Chop wood");

        for (w.folk) |f| {
            if (!f.frozen or w.isNight()) continue;
            if (f.pos.len() < w.kilnRadius() + 13 or w.lanternNear(f.pos)) {
                return .{ .text = "Someone is frozen! Stand close to thaw them", .pos = f.pos };
            }
        }
        const pad = w.nextPad() orelse return .{ .text = "Rescue everyone still frozen", .pos = w.nearestFrozen() };
        for ([_]Resource{ .wood, .stone }) |r| {
            const held = std.mem.count(Resource, p.load[0..p.count], &.{r});
            const need = pad.need(r);
            if (need == 0) continue;
            const full = p.count >= w.capacity();
            if (held >= need or (held > 0 and full) or (held > 0 and p.pos.dist(pad.pos) < pad_radius))
                return .{ .text = buildText(pad.kind), .pos = pad.pos };
            if (full) return .{ .text = "Your pack is full. Drop it at the depot", .pos = drop_pos };
            return w.fetch(r, if (r == .wood) "Gather wood" else "Mine stone");
        }
        return .{ .text = buildText(pad.kind), .pos = pad.pos };
    }

    fn fetch(w: *const World, r: Resource, text: [:0]const u8) Objective {
        if (w.stock[@backingInt(r)] >= 4) return .{ .text = "Take supplies from the pile", .pos = pilePos(r) };
        const from = w.player.pos;
        const n = w.nearestNode(from, r, 200) orelse return .{ .text = text, .pos = from };
        return .{ .text = text, .pos = w.nodes[n].pos };
    }

    fn nextPad(w: *const World) ?Pad {
        var best: ?Pad = null;
        for (w.pads) |p| {
            if (p.done() or !w.padVisible(p)) continue;
            // Upgrades are optional; suggest the first level only.
            if (p.level > 0 and p.kind != .kiln) continue;
            if (best == null or best.?.kind == .kiln or p.wood + p.stone < best.?.wood + best.?.stone) best = p;
        }
        return best;
    }

    fn lanternNear(w: *const World, pos: Vec2) bool {
        for (w.pads) |p| {
            if (p.kind == .lantern and p.built() and p.pos.dist(pos) < 14) return true;
        }
        return false;
    }

    fn nearestFrozen(w: *const World) Vec2 {
        var best: Vec2 = .{};
        var best_d: f32 = 1000;
        for (w.folk) |f| {
            const d = f.pos.dist(w.player.pos);
            if (f.frozen and d < best_d) {
                best = f.pos;
                best_d = d;
            }
        }
        return best;
    }

    fn nearestHeat(w: *const World, pos: Vec2) Vec2 {
        var best = ringToward(pos);
        var best_d = pos.len() - w.kilnRadius();
        for (w.pads) |p| {
            const d = p.pos.dist(pos) - lantern_radius;
            if (p.kind == .lantern and p.built() and d < best_d) {
                best = p.pos.add(.{ .x = 1.5 });
                best_d = d;
            }
        }
        return best;
    }
};

pub const Circle = struct { pos: Vec2, radius: f32 };

/// Where the finished building stands.
pub fn footprint(p: Pad) ?Circle {
    return switch (p.kind) {
        .kiln => null,
        .hut, .lodge, .quarry => .{ .pos = p.pos.add(.{ .y = -1 }), .radius = 2 },
        .kettle => .{ .pos = p.pos, .radius = 1.3 },
        .lantern => .{ .pos = p.pos, .radius = 0.6 },
        .pack, .axe, .cloak => .{ .pos = p.pos.add(.{ .y = -2.2 }), .radius = 0.9 },
    };
}

pub fn pilePos(r: Resource) Vec2 {
    return if (r == .wood) wood_pile else stone_pile;
}

fn buildText(kind: PadKind) [:0]const u8 {
    return switch (kind) {
        .kiln => "Stoke the kiln to a higher level",
        .hut => "Build a hut so folk can work",
        .lodge => "Build the woodcutters' lodge",
        .quarry => "Build the quarry",
        .kettle => "Set up the soup kettle",
        .lantern => "Raise a lantern post",
        .pack => "Stitch a bigger pack",
        .axe => "Sharpen your axe",
        .cloak => "Sew a warmer cloak",
    };
}

fn nodeHp(kind: Resource) f32 {
    return if (kind == .wood) 3 else 4;
}

/// Returns true when the node breaks.
fn hitNode(n: *Node, damage: f32) bool {
    if (!n.alive()) return false;
    n.shake = 1;
    n.hp -= damage;
    if (n.hp > 0) return false;
    n.hp = 0;
    n.respawn = if (n.kind == .wood) 40 else 55;
    return true;
}

fn ringSpot(i: u8, radius: f32) Vec2 {
    const a = @as(f32, @floatFromInt(i)) * std.math.tau / folk_init.len + 0.4;
    return .{ .x = @cos(a) * radius, .y = @sin(a) * radius };
}

fn ringToward(pos: Vec2) Vec2 {
    return pos.norm().mul(kiln_feed_radius - 0.6);
}

fn pushOut(pos: Vec2, center: Vec2, radius: f32) Vec2 {
    const off = pos.sub(center);
    const d = off.len();
    if (d >= radius) return pos;
    const n: Vec2 = if (d < 0.001) .{ .y = 1 } else off.mul(1 / d);
    // The sideways nudge stops walkers from stalling dead-centre behind an obstacle.
    const side: Vec2 = .{ .x = -n.y * 0.04, .y = n.x * 0.04 };
    return center.add(n.mul(radius)).add(side);
}

fn turn(from: f32, to: f32, amount: f32) f32 {
    const diff = @mod(to - from + std.math.pi, std.math.tau) - std.math.pi;
    return from + diff * @min(1, amount);
}

fn playByHints(w: *World, limit: f32) void {
    while (w.time < limit and w.phase == .playing) {
        const to = w.objective().pos.sub(w.player.pos);
        w.update(if (to.len() > 0.4) to.norm() else .{}, 1.0 / 30.0);
    }
}

test "following the on-screen hints wins the game" {
    // The last three once trapped the hints at the edge of the light until the kiln died.
    for ([_]u64{ 0, 1, 2, 3, 193, 231, 361 }) |seed| {
        var w: World = .init(seed);
        playByHints(&w, 60 * 40);
        errdefer std.debug.print("seed {d}: {t} at {d:.0}s, kiln {d}, rescued {d}, hint '{s}'\n", .{ seed, w.phase, w.time, w.kiln().level, w.rescued(), w.objective().text });
        try std.testing.expectEqual(Phase.won, w.phase);
        try std.testing.expect(w.time > 60 * 5);
    }
}

test "doing nothing lets the kiln die and loses" {
    var w: World = .init(1);
    while (w.time < 60 * 10 and w.phase == .playing) w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(Phase.lost, w.phase);
}

test "pads take exactly their cost and then level up" {
    var w: World = .init(1);
    const hut = &w.pads[1];
    w.player.pos = hut.pos;
    w.player.count = 8;
    w.player.load[0] = .stone;
    @memset(w.player.load[1..8], .wood);
    for (0..60) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(1, hut.need(.wood));
    try std.testing.expectEqual(1, w.player.count);
    try std.testing.expectEqual(Resource.stone, w.player.load[0]);
    w.player.load[1] = .wood;
    w.player.count = 2;
    for (0..10) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expect(hut.built());
    try std.testing.expectEqual(3, w.beds());
}
