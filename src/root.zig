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
/// Folk stop gathering a resource once the pile is this big.
pub const stock_cap = 150;
/// Haulers leave this many logs behind so the kiln never competes with construction.
const wood_reserve = 8;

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
const resources = [_]Resource{ .wood, .stone };

/// Things worth hearing. The value kept per event is how loud it is at the player.
pub const Event = enum { chop, mine, fell, pickup, full, deposit, feed, build, rescue, step, faint, nightfall, dawn, low_fuel, won, lost };

pub const Node = struct {
    pos: Vec2,
    kind: Resource,
    size: f32,
    hp: f32,
    respawn: f32 = 0,
    shake: f32 = 0,
    /// Direction of the last blow, which it bends and finally topples along.
    fall: f32 = 0,

    pub fn alive(n: Node) bool {
        return n.hp > 0;
    }
    pub fn deadFor(n: Node) f32 {
        return respawnTime(n.kind) - n.respawn;
    }
};

pub const PadKind = enum { kiln, hut, lodge, quarry, yard, kettle, lantern, pack, axe, cloak };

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
    /// Lower goes first: new buildings, then the kiln, then upgrades.
    fn priority(p: Pad) u32 {
        if (p.kind == .kiln) return 1000;
        const total = p.cost(.wood) + p.cost(.stone);
        return if (p.level > 0) 2000 + @as(u32, total) else total;
    }
};

pub const Job = enum { rest, chop, mine, stoke, build };

pub const Folk = struct {
    pos: Vec2,
    tint: u8,
    frozen: bool = true,
    thaw: f32 = 0,
    chill: f32 = 0,
    job: Job = .rest,
    /// A node index when gathering, a pad index when building.
    target: usize = 0,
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
    .{ .kind = .lodge, .pos = .{ .x = 9, .y = -3 }, .unlock = 2, .wood = 14, .stone = 0, .max_level = 3 },
    .{ .kind = .pack, .pos = .{ .x = -6, .y = 7 }, .unlock = 2, .wood = 8, .stone = 0, .max_level = 4 },
    .{ .kind = .axe, .pos = .{ .x = -10, .y = 5 }, .unlock = 2, .wood = 6, .stone = 4, .max_level = 4 },
    .{ .kind = .hut, .pos = .{ .x = -13, .y = -1 }, .unlock = 3, .wood = 16, .stone = 6 },
    .{ .kind = .quarry, .pos = .{ .x = 14, .y = 1 }, .unlock = 3, .wood = 18, .stone = 8, .max_level = 3 },
    .{ .kind = .yard, .pos = .{ .x = -1, .y = -12 }, .unlock = 3, .wood = 16, .stone = 10, .max_level = 2 },
    .{ .kind = .lantern, .pos = .{ .x = 30, .y = 8 }, .unlock = 2, .wood = 8, .stone = 4 },
    .{ .kind = .cloak, .pos = .{ .x = -10, .y = 10 }, .unlock = 3, .wood = 8, .stone = 8, .max_level = 3 },
    .{ .kind = .lantern, .pos = .{ .x = -31, .y = -14 }, .unlock = 3, .wood = 12, .stone = 8 },
    .{ .kind = .kettle, .pos = .{ .x = 7, .y = -10 }, .unlock = 4, .wood = 20, .stone = 20 },
    .{ .kind = .hut, .pos = .{ .x = -9, .y = -10 }, .unlock = 4, .wood = 24, .stone = 14 },
    .{ .kind = .lantern, .pos = .{ .x = 6, .y = -38 }, .unlock = 4, .wood = 16, .stone = 16 },
};

/// How close people get to a trunk or rock, leaving room to swing.
const node_radius: f32 = 1.6;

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
    won: bool = false,
    loud: std.EnumArray(Event, f32) = .initFill(0),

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
        for (w.nodes[0..placed]) |n| if (n.pos.dist(pos) < node_radius * 2 + 0.3) return false;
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

        const was_night = w.isNight();
        const was_low = w.fuel < w.maxFuel() * 0.25;
        w.time += dt;
        const level: f32 = @floatFromInt(w.kiln().level);
        w.fuel = @max(0, w.fuel - dt * (0.5 + 0.12 * level) * (1 + w.darkness()));
        if (w.isNight() != was_night) w.emit(if (was_night) .dawn else .nightfall, w.player.pos);
        if (!was_low and w.fuel < w.maxFuel() * 0.25) w.emit(.low_fuel, w.player.pos);

        w.updateNodes(dt);
        w.updatePlayer(move, dt);
        for (&w.folk) |*f| w.updateFolk(f, dt);
        w.checkEnd();
    }

    fn checkEnd(w: *World) void {
        if (w.won or !w.kiln().done() or w.rescued() < w.folk.len) return;
        w.won = true;
        w.phase = .won;
        w.emit(.won, w.player.pos);
    }

    fn emit(w: *World, e: Event, pos: Vec2) void {
        w.loud.set(e, @max(w.loud.get(e), 1 - pos.dist(w.player.pos) / 26));
    }

    fn updateNodes(w: *World, dt: f32) void {
        for (&w.nodes) |*n| {
            n.shake = @max(0, n.shake - dt * 2.2);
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
            const stride = @floor(p.walk / std.math.pi);
            p.walk += dt * 11 * strength;
            if (@floor(p.walk / std.math.pi) != stride) w.emit(.step, p.pos);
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
                w.emit(.lost, p.pos);
                return;
            }
            p.* = .{ .warmth = 50 };
            w.fainted = 3;
            w.emit(.faint, p.pos);
        }

        w.gather(dt);
        w.transfer -= dt;
        if (w.transfer <= 0 and w.exchange()) w.transfer = transfer_period;
        for (&w.folk) |*f| {
            if (f.frozen) f.thaw = std.math.clamp(f.thaw + (if (f.pos.dist(p.pos) < 2.4) dt else -dt * 0.3), 0, thaw_time);
            if (f.frozen and f.thaw >= thaw_time) {
                f.frozen = false;
                f.chill = 0;
                w.emit(.rescue, f.pos);
            }
        }
    }

    fn gather(w: *World, dt: f32) void {
        const p = &w.player;
        p.working = false;
        if (p.count >= w.capacity()) return;
        const n = w.nearestNode(p.pos, null, 2.6) orelse return;
        const node = &w.nodes[n];
        p.working = true;
        const to = node.pos.sub(p.pos);
        p.yaw = turn(p.yaw, std.math.atan2(to.x, to.y), dt * 10);
        const before = p.swing;
        p.swing = @mod(p.swing + dt * 2, 1);
        if (p.swing >= before) return;
        const axe: f32 = @floatFromInt(w.levelOf(.axe));
        if (w.strike(node, 1.2 + 0.6 * axe, p.pos)) for (0..yield) |_| {
            if (p.count >= w.capacity()) break;
            w.pickUp(node.kind, node.pos);
        };
    }

    fn pickUp(w: *World, r: Resource, from: Vec2) void {
        const p = &w.player;
        w.fly(r, from, 1, p.pos, 2);
        p.load[p.count] = r;
        p.count += 1;
        w.emit(if (p.count == w.capacity()) .full else .pickup, p.pos);
    }

    /// Returns true when the node breaks.
    fn strike(w: *World, n: *Node, damage: f32, from: Vec2) bool {
        if (!n.alive()) return false;
        w.emit(if (n.kind == .wood) .chop else .mine, n.pos);
        const away = n.pos.sub(from);
        n.shake = 1;
        n.fall = std.math.atan2(away.x, away.y);
        n.hp -= damage;
        if (n.hp > 0) return false;
        n.hp = 0;
        n.respawn = respawnTime(n.kind);
        w.emit(.fell, n.pos);
        return true;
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
            w.emit(.feed, p.pos);
            return true;
        }
        for (&w.pads) |*pad| {
            if (!w.padVisible(pad.*) or pad.done() or pad.pos.dist(p.pos) > pad_radius) continue;
            for (resources) |r| {
                if (pad.need(r) == 0 or !w.take(r, pad.pos, 0.2)) continue;
                w.pay(pad, r);
                return true;
            }
        }
        if (p.pos.dist(drop_pos) < pad_radius) {
            for (resources) |r| {
                if (!w.take(r, pilePos(r), 1)) continue;
                w.stock[@backingInt(r)] += 1;
                w.emit(.deposit, p.pos);
                return true;
            }
        }
        for (resources) |r| {
            const pile = &w.stock[@backingInt(r)];
            if (pile.* == 0 or p.count >= w.capacity() or p.pos.dist(pilePos(r)) > pad_radius) continue;
            pile.* -= 1;
            w.pickUp(r, pilePos(r));
            return true;
        }
        return false;
    }

    fn pay(w: *World, pad: *Pad, r: Resource) void {
        w.emit(.deposit, pad.pos);
        pad.paid[@backingInt(r)] += 1;
        if (pad.need(.wood) > 0 or pad.need(.stone) > 0) return;
        pad.level += 1;
        pad.paid = .{ 0, 0 };
        pad.age = 0;
        w.emit(.build, pad.pos);
        if (pad.kind == .kiln) w.fuel = @min(w.maxFuel(), w.fuel + 30);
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

    pub fn workers(w: *const World, job: Job) usize {
        var n: usize = 0;
        for (w.folk) |f| n += @intFromBool(!f.frozen and f.job == job);
        return n;
    }

    fn folkLoad(w: *const World, r: Resource) u8 {
        return 2 + w.levelOf(if (r == .wood) .lodge else .quarry);
    }

    /// Folk without a bed work slower, and hot soup speeds everyone up.
    fn pace(w: *const World) f32 {
        const rested = @min(1, @as(f32, @floatFromInt(w.beds())) / @as(f32, @floatFromInt(@max(1, w.rescued()))));
        return (0.75 + 0.35 * rested) * (if (w.levelOf(.kettle) > 0) @as(f32, 1.35) else 1);
    }

    /// Picks whatever the settlement needs most: heat first, then construction, then the smaller pile.
    fn pickJob(w: *World, f: *Folk) void {
        const heat = w.fuel / w.maxFuel();
        if (heat < 0.7 and w.stock[0] > 0 and w.workers(.stoke) < @as(usize, if (heat < 0.4) 3 else 1)) {
            f.job = .stoke;
            f.kind = .wood;
            return;
        }
        if (w.workers(.build) < 2 * @as(usize, w.levelOf(.yard))) if (w.nextDelivery()) |d| {
            f.job = .build;
            f.kind = d.kind;
            f.target = d.pad;
            return;
        };
        const mine_first = w.expected(.stone) < w.expected(.wood);
        for ([_]Resource{ if (mine_first) .stone else .wood, if (mine_first) .wood else .stone }) |r| {
            // Nothing costs stone before the kiln reaches level two.
            if (w.expected(r) >= stock_cap or (r == .stone and w.kiln().level < 2)) continue;
            f.target = w.freeNode(f, r) orelse continue;
            f.job = if (r == .wood) .chop else .mine;
            f.kind = r;
            return;
        }
    }

    fn expected(w: *const World, r: Resource) usize {
        return w.stock[@backingInt(r)] + w.workers(if (r == .wood) .chop else .mine) * w.folkLoad(r);
    }

    fn freeNode(w: *const World, f: *const Folk, r: Resource) ?usize {
        const near = pilePos(r).mul(0.5).add(f.pos.mul(0.5));
        var best: ?usize = null;
        var best_d: f32 = 45;
        nodes: for (w.nodes, 0..) |n, i| {
            const d = n.pos.dist(near);
            if (!n.alive() or n.kind != r or d >= best_d or !w.safeToWork(n.pos)) continue;
            for (w.folk) |o| if (o.target == i and (o.job == .chop or o.job == .mine)) continue :nodes;
            best = i;
            best_d = d;
        }
        return best;
    }

    /// At night folk only work inside the light, so more warmth means more night work.
    fn safeToWork(w: *const World, pos: Vec2) bool {
        return !w.isNight() or w.isWarm(pos);
    }

    const Delivery = struct { pad: usize, kind: Resource };

    fn nextDelivery(w: *const World) ?Delivery {
        var best: ?Delivery = null;
        for (w.pads, 0..) |p, i| {
            if (p.done() or !w.padVisible(p)) continue;
            if (best) |b| if (p.priority() >= w.pads[b.pad].priority()) continue;
            for (resources) |r| {
                var coming: usize = 0;
                for (w.folk) |f| {
                    if (f.job == .build and f.target == i and f.kind == r) coming += @max(f.carrying, w.folkLoad(r));
                }
                const reserve: u32 = if (r == .wood) wood_reserve else 0;
                if (p.need(r) <= coming or w.stock[@backingInt(r)] <= reserve) continue;
                best = .{ .pad = i, .kind = r };
                break;
            }
        }
        return best;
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

        if (f.job == .rest) w.pickJob(f);
        if (f.carrying > 0) return w.deliver(f, dt);
        switch (f.job) {
            .rest => _ = w.walkTo(f, ringSpot(f.tint, 5.4), 0.6, dt),
            .chop, .mine => w.harvest(f, dt),
            .stoke, .build => w.collect(f, dt),
        }
    }

    fn harvest(w: *World, f: *Folk, dt: f32) void {
        const node = &w.nodes[f.target];
        if (!node.alive() or !w.safeToWork(node.pos)) {
            f.job = .rest;
            return;
        }
        if (!w.walkTo(f, node.pos, 1.85, dt)) return;
        f.working = true;
        const to = node.pos.sub(f.pos);
        f.yaw = turn(f.yaw, std.math.atan2(to.x, to.y), dt * 8);
        const before = f.timer;
        f.timer = @mod(f.timer + dt * 1.3 * w.pace(), 1);
        if (f.timer < before and w.strike(node, 1, f.pos)) {
            f.carrying = w.folkLoad(f.kind);
            w.fly(f.kind, node.pos, 1, f.pos, 2);
        }
    }

    /// Fetches goods from the pile for the kiln or a building site.
    fn collect(w: *World, f: *Folk, dt: f32) void {
        const pile = &w.stock[@backingInt(f.kind)];
        const wanted: u32 = if (f.job == .build) w.pads[f.target].need(f.kind) else std.math.maxInt(u32);
        if (pile.* == 0 or wanted == 0) {
            f.job = .rest;
            return;
        }
        if (!w.walkTo(f, pilePos(f.kind), 1.8, dt)) return;
        f.carrying = @intCast(@min(w.folkLoad(f.kind), pile.*, wanted));
        pile.* -= f.carrying;
    }

    fn deliver(w: *World, f: *Folk, dt: f32) void {
        const pad = &w.pads[f.target % w.pads.len];
        const to_pad = f.job == .build and pad.need(f.kind) > 0 and !pad.done();
        const to_kiln = f.job == .stoke or (f.job == .chop and w.fuel < w.maxFuel() * 0.55);
        const goal: Vec2 = if (to_pad) pad.pos else if (to_kiln) .{} else pilePos(f.kind);
        if (!w.walkTo(f, goal, if (to_kiln) kiln_feed_radius else 1.8, dt)) return;
        while (f.carrying > 0) : (f.carrying -= 1) {
            // The last item may finish the building; anything left over goes back to the pile.
            if (to_pad and pad.need(f.kind) == 0) return;
            w.fly(f.kind, f.pos, 1.6, goal, 1.2);
            if (to_pad) {
                const level = pad.level;
                w.pay(pad, f.kind);
                if (pad.level == level) continue;
                f.carrying -= 1;
                f.job = if (f.kind == .wood) .chop else .mine;
                return;
            } else if (to_kiln) {
                w.fuel = @min(w.maxFuel(), w.fuel + log_fuel);
                w.emit(.feed, f.pos);
            } else {
                w.stock[@backingInt(f.kind)] += 1;
                w.emit(.deposit, f.pos);
            }
        }
        f.job = .rest;
    }

    fn walkTo(w: *World, f: *Folk, goal: Vec2, reach: f32, dt: f32) bool {
        const to = goal.sub(f.pos);
        if (to.len() <= reach) return true;
        const dir = to.norm();
        f.pos = w.collide(f.pos.add(dir.mul(4 * w.pace() * dt)), false);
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
            if (n.alive()) pos = pushOut(pos, n.pos, node_radius);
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
        const pad = w.nextPad() orelse return if (w.rescued() < w.folk.len)
            .{ .text = "Rescue everyone still frozen", .pos = w.nearestFrozen() }
        else
            .{ .text = "The settlement runs itself. Enjoy the fire", .pos = p.pos };
        for (resources) |r| {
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
            if (best == null or p.priority() < best.?.priority()) best = p;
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
        .hut, .lodge, .quarry, .yard => .{ .pos = p.pos.add(.{ .y = -1 }), .radius = 2 },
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
        .hut => "Build a hut. Rested folk work faster",
        .lodge => "Build the lodge. Folk carry more logs",
        .quarry => "Build the quarry. Folk carry more stone",
        .yard => "Build the yard. Folk will build for you",
        .kettle => "Set up the soup kettle. Everyone speeds up",
        .lantern => "Raise a lantern post",
        .pack => "Stitch a bigger pack",
        .axe => "Sharpen your axe",
        .cloak => "Sew a warmer cloak",
    };
}

fn nodeHp(kind: Resource) f32 {
    return if (kind == .wood) 3 else 4;
}

fn respawnTime(kind: Resource) f32 {
    return if (kind == .wood) 40 else 55;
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

test "rescued folk start gathering without any buildings" {
    var w: World = .init(1);
    w.folk[0].frozen = false;
    w.fuel = w.maxFuel();
    for (0..30 * 50) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expect(w.stock[0] > 0);
}

test "a staffed settlement with a yard runs and grows by itself" {
    for (0..6) |seed| {
        var w: World = .init(seed);
        for (&w.folk) |*f| f.* = .{ .pos = ringSpot(f.tint, 6), .tint = f.tint, .frozen = false };
        w.pads[0].level = 3;
        for (&w.pads) |*p| {
            if (p.kind == .yard) p.level = 1;
        }
        while (w.time < 60 * 30) {
            w.update(.{}, 1.0 / 30.0);
            try std.testing.expect(w.fuel > 0);
            if (w.phase == .won) w.phase = .playing;
        }
        for (w.pads) |p| try std.testing.expect(p.done());
    }
}

test "there is always room to walk between trees" {
    for (0..20) |seed| {
        const w: World = .init(seed);
        for (w.nodes, 0..) |a, i| for (w.nodes[0..i]) |b| {
            try std.testing.expect(a.pos.dist(b.pos) > node_radius * 2);
        };
    }
}
