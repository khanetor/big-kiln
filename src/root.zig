const std = @import("std");
pub const hints = @import("hints.zig");

pub const title = "Cinderwick";
pub const world_half: f32 = 58;
pub const day_len: f32 = 60;
pub const night_len: f32 = 30;
pub const max_kiln_level = 5;
pub const thaw_time: f32 = 2;
pub const pad_radius: f32 = 1.7;
pub const max_load = 32;
pub const tray_cap = 12;
pub const lantern_radius: f32 = 9;
/// Blizzards are announced this many seconds ahead.
pub const storm_warning: f32 = 30;
pub const kiln_feed_radius: f32 = 4.2;

const log_fuel: f32 = 8;
const transfer_period: f32 = 0.07;
const folk_load = 3;
/// How close people get to a trunk or rock, leaving room to swing.
const node_radius: f32 = 1.6;
/// Logs folk and ropeways leave in the warehouse for the kiln.
const fuel_reserve = 6;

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

pub const Item = enum {
    log,
    rock,
    root,
    plank,
    block,
    soup,

    pub fn raw(i: Item) bool {
        return i == .log or i == .rock or i == .root;
    }
};
pub const items = std.enums.values(Item);
pub const Goods = std.EnumArray(Item, u16);

/// Things worth hearing. The value kept per event is how loud it is at the player.
pub const Event = enum { chop, mine, dig, fell, pickup, full, deposit, feed, craft, build, rescue, step, faint, nightfall, dawn, low_fuel, storm, trouble, supper, won, lost };

/// Announcements shown across the screen.
pub const News = enum { none, storm_coming, storm_here, storm_over, last_storm, fed, hungry, no_beds, ill, healed, refrozen, spirit_low };

pub const Node = struct {
    pos: Vec2,
    kind: Item,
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

pub const PadKind = enum { kiln, warehouse, sawmill, mason, kettle, hut, infirmary, rope_saw, rope_mason, rope_food, lantern, pack, axe, cloak };

pub const Need = struct { kind: PadKind, level: u8 = 1 };

pub const Pad = struct {
    kind: PadKind,
    pos: Vec2,
    /// Kiln level at which the pad appears.
    unlock: u8,
    max_level: u8 = 1,
    /// Later huts cost more.
    tier: u8 = 0,
    level: u8 = 0,
    paid: Goods = .initFill(0),
    age: f32 = 0,

    pub fn cost(p: Pad) Goods {
        const n = p.level + 1;
        return switch (p.kind) {
            .kiln => switch (n) {
                2 => goods(0, 10, 0),
                3 => goods(0, 18, 10),
                4 => goods(0, 26, 18),
                else => goods(0, 34, 30),
            },
            // Only the first two buildings can be made from raw logs.
            .warehouse => if (n == 1) goods(6, 0, 0) else goods(0, 8 * n, 4 * n),
            .sawmill => if (n == 1) goods(10, 0, 0) else goods(0, 7 * n, 5 * n),
            .mason => if (n == 1) goods(0, 12, 0) else goods(0, 7 * n, 6 * n),
            .kettle => if (n == 1) goods(0, 8, 0) else goods(0, 14, 10),
            .hut => goods(0, 6 + 4 * p.tier, 4 * p.tier),
            .infirmary => goods(0, 14, 8),
            .rope_saw, .rope_mason, .rope_food => goods(0, 14, 12),
            .lantern => goods(0, 6, 4),
            .pack => goods(0, 5 * n, 0),
            .axe => goods(0, 4 * n, 3 * n),
            .cloak => goods(0, 5 * n, 3 * n),
        };
    }

    /// Buildings that must stand before this pad accepts anything.
    pub fn needs(p: Pad) []const Need {
        return switch (p.kind) {
            .kiln => switch (p.level + 1) {
                2 => &.{ .{ .kind = .sawmill }, .{ .kind = .hut } },
                3 => &.{ .{ .kind = .kettle }, .{ .kind = .mason }, .{ .kind = .hut, .level = 2 } },
                4 => &.{ .{ .kind = .infirmary }, .{ .kind = .sawmill, .level = 2 }, .{ .kind = .hut, .level = 3 } },
                else => &.{ .{ .kind = .warehouse, .level = 2 }, .{ .kind = .mason, .level = 2 }, .{ .kind = .rope_saw } },
            },
            .warehouse => if (p.level == 0) &.{} else &.{.{ .kind = .mason }},
            .sawmill => if (p.level == 0) &.{.{ .kind = .warehouse }} else &.{.{ .kind = .mason }},
            .mason => if (p.level == 0) &.{.{ .kind = .sawmill }} else &.{.{ .kind = .sawmill, .level = 2 }},
            .kettle => if (p.level == 0) &.{.{ .kind = .sawmill }} else &.{.{ .kind = .mason }},
            .hut => if (p.tier == 0) &.{.{ .kind = .sawmill }} else &.{.{ .kind = .mason }},
            .rope_saw => &.{.{ .kind = .sawmill, .level = 2 }},
            .rope_mason => &.{.{ .kind = .mason, .level = 2 }},
            .rope_food => &.{.{ .kind = .kettle, .level = 2 }},
            .pack => &.{.{ .kind = .sawmill }},
            .infirmary, .lantern, .axe, .cloak => &.{.{ .kind = .mason }},
        };
    }

    pub fn need(p: Pad, i: Item) u16 {
        return p.cost().get(i) - p.paid.get(i);
    }
    pub fn done(p: Pad) bool {
        return p.level >= p.max_level;
    }
    pub fn built(p: Pad) bool {
        return p.level > 0;
    }
};

fn goods(log: u16, plank: u16, block: u16) Goods {
    var g: Goods = .initFill(0);
    g.set(.log, log);
    g.set(.plank, plank);
    g.set(.block, block);
    return g;
}

/// One ropeway cable loop. It eases to a stop when there is nothing to carry.
pub const Line = struct {
    speed: f32 = 0,
    /// Distance the cable has travelled, which places the baskets and turns the wheels.
    reel: f32 = 0,

    fn run(l: *Line, busy: bool, dt: f32) void {
        l.speed += (@as(f32, if (busy) 2.2 else 0) - l.speed) * @min(1, dt);
        l.reel += l.speed * dt;
    }
};

/// Turns one item into another. Level one needs someone at the bench; from level two an engine runs it.
pub const Station = struct {
    kind: PadKind,
    rope: PadKind,
    pos: Vec2,
    takes: Item,
    makes: Item,
    yield: u16 = 1,
    /// Seconds of work per item.
    time: f32,
    in: u16 = 0,
    out: u16 = 0,
    work: f32 = 0,
    /// Strongest pair of hands at the bench this tick.
    hands: f32 = 0,
    running: bool = false,
    line_in: Line = .{},
    line_out: Line = .{},

    pub fn inPos(s: Station) Vec2 {
        return s.pos.add(.{ .x = -3, .y = 2.2 });
    }
    pub fn outPos(s: Station) Vec2 {
        return s.pos.add(.{ .x = 3, .y = 2.2 });
    }
    pub fn benchPos(s: Station) Vec2 {
        return s.pos.add(.{ .y = 2.5 });
    }
    pub fn canWork(s: Station) bool {
        return s.in > 0 and s.out < tray_cap;
    }
};

pub const Job = enum { rest, gather, haul, craft, stoke, sick };

pub const Folk = struct {
    pos: Vec2,
    tint: u8,
    frozen: bool = true,
    thaw: f32 = 0,
    chill: f32 = 0,
    /// Time spent out in the cold; too much of it makes them ill.
    exposure: f32 = 0,
    hungry: bool = false,
    job: Job = .rest,
    /// A node index when gathering, a station index when hauling or crafting.
    target: usize = 0,
    /// Hauling finished goods out of the station rather than raw goods in.
    outbound: bool = false,
    timer: f32 = 0,
    carrying: u16 = 0,
    kind: Item = .log,
    yaw: f32 = 0,
    walk: f32 = 0,
    working: bool = false,

    pub fn fit(f: Folk) bool {
        return !f.frozen and f.job != .sick;
    }
};

pub const Player = struct {
    pos: Vec2 = .{ .x = -2, .y = 9 },
    yaw: f32 = 0,
    walk: f32 = 0,
    warmth: f32 = 100,
    load: [max_load]Item = undefined,
    count: usize = 0,
    /// Seconds since the last step.
    still: f32 = 0,
    swing: f32 = 0,
    working: bool = false,

    pub fn held(p: *const Player, i: Item) usize {
        return std.mem.countScalar(Item, p.load[0..p.count], i);
    }
};

/// Purely visual: an item arcing from one place to another.
pub const Flight = struct {
    kind: Item,
    from: Vec2,
    from_h: f32,
    to: Vec2,
    to_h: f32,
    t: f32 = 1,
};

pub const Phase = enum { playing, lost, won };
pub const Defeat = enum { cold, spirit };

pub const drop_pos: Vec2 = .{ .x = 13, .y = 14 };

const pads_init = [_]Pad{
    .{ .kind = .kiln, .pos = .{ .x = 0, .y = 6.7 }, .unlock = 1, .level = 1, .max_level = max_kiln_level },
    .{ .kind = .warehouse, .pos = .{ .x = 18.5, .y = 11 }, .unlock = 1, .max_level = 3 },
    .{ .kind = .sawmill, .pos = .{ .x = 10.5, .y = 5 }, .unlock = 1, .max_level = 3 },
    .{ .kind = .hut, .pos = .{ .x = -8, .y = -2 }, .unlock = 1 },
    .{ .kind = .pack, .pos = .{ .x = -6, .y = 8 }, .unlock = 2, .max_level = 4 },
    .{ .kind = .kettle, .pos = .{ .x = -5.5, .y = -12 }, .unlock = 2, .max_level = 2 },
    .{ .kind = .mason, .pos = .{ .x = 14, .y = -7 }, .unlock = 2, .max_level = 3 },
    .{ .kind = .hut, .pos = .{ .x = -13.5, .y = 0 }, .unlock = 2, .tier = 1 },
    .{ .kind = .axe, .pos = .{ .x = -10.5, .y = 6 }, .unlock = 2, .max_level = 4 },
    .{ .kind = .lantern, .pos = .{ .x = 30, .y = 8 }, .unlock = 2 },
    .{ .kind = .infirmary, .pos = .{ .x = -15, .y = -7 }, .unlock = 3 },
    .{ .kind = .hut, .pos = .{ .x = -10, .y = -10 }, .unlock = 3, .tier = 2 },
    .{ .kind = .cloak, .pos = .{ .x = -10.5, .y = 11.5 }, .unlock = 3, .max_level = 3 },
    .{ .kind = .rope_saw, .pos = .{ .x = 17.5, .y = 4.5 }, .unlock = 3 },
    .{ .kind = .rope_mason, .pos = .{ .x = 16.5, .y = -13 }, .unlock = 3 },
    .{ .kind = .rope_food, .pos = .{ .x = 3, .y = -15 }, .unlock = 3 },
    .{ .kind = .lantern, .pos = .{ .x = -31, .y = -14 }, .unlock = 3 },
    .{ .kind = .lantern, .pos = .{ .x = 6, .y = -38 }, .unlock = 4 },
};

const saw = 0;
const mason = 1;
pub const kettle = 2;
const stations_init = [_]Station{
    .{ .kind = .sawmill, .rope = .rope_saw, .pos = .{ .x = 10.5, .y = -1.3 }, .takes = .log, .makes = .plank, .time = 1.8 },
    .{ .kind = .mason, .rope = .rope_mason, .pos = .{ .x = 9, .y = -12.5 }, .takes = .rock, .makes = .block, .time = 2.4 },
    // The settlers start with a few days of rations.
    .{ .kind = .kettle, .rope = .rope_food, .pos = .{ .x = -1.5, .y = -10.5 }, .takes = .root, .makes = .soup, .yield = 2, .time = 2.6, .out = 8 },
};

const folk_init = [_]Vec2{
    .{ .x = -16, .y = 14 }, .{ .x = 20, .y = -12 },  .{ .x = 3, .y = 22 },
    .{ .x = 28, .y = 12 },  .{ .x = -29, .y = -9 },  .{ .x = -26, .y = 22 },
    .{ .x = 10, .y = -40 }, .{ .x = -36, .y = -18 }, .{ .x = 36, .y = 4 },
};

const tree_count = 125;
const rock_count = 30;
const root_count = 24;

pub const World = struct {
    rng: std.Random.DefaultPrng,
    player: Player = .{},
    nodes: [tree_count + rock_count + root_count]Node = undefined,
    pads: [pads_init.len]Pad = pads_init,
    stations: [stations_init.len]Station = stations_init,
    folk: [folk_init.len]Folk = undefined,
    flights: [64]Flight = @splat(.{ .kind = .log, .from = .{}, .from_h = 0, .to = .{}, .to_h = 0 }),
    next_flight: usize = 0,
    stock: Goods = .initFill(0),
    fuel: f32 = 60,
    /// Morale. At zero the folk give up on the settlement.
    spirit: f32 = 60,
    time: f32 = 0,
    transfer: f32 = 0,
    rope_clock: f32 = 0,
    storm_at: f32 = 165,
    storm_len: f32 = 22,
    storms: u32 = 0,
    last_storm: bool = false,
    phase: Phase = .playing,
    defeat: Defeat = .cold,
    fainted: f32 = 0,
    won: bool = false,
    news: News = .none,
    news_age: f32 = 100,
    loud: std.EnumArray(Event, f32) = .initFill(0),

    pub fn init(seed: u64) World {
        var w: World = .{ .rng = .init(seed) };
        const r = w.rng.random();
        for (&w.folk, folk_init, 0..) |*f, pos, i| f.* = .{ .pos = pos, .tint = @intCast(i) };
        for (&w.nodes, 0..) |*n, i| {
            const kind: Item = if (i < tree_count) .log else if (i < tree_count + rock_count) .rock else .root;
            const size = 0.8 + 0.5 * r.float(f32);
            n.* = .{ .kind = kind, .size = size, .hp = nodeHp(kind), .pos = w.freeSpot(i, if (kind == .log) 13 else 17) };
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
        for (w.stations) |s| if (s.pos.dist(pos) < 7) return false;
        for (w.folk) |f| if (f.pos.dist(pos) < 3) return false;
        for (items) |i| if (pilePos(i).dist(pos) < 4.5) return false;
        return pos.dist(drop_pos) > 5;
    }

    pub fn kiln(w: *const World) *const Pad {
        return &w.pads[0];
    }

    pub fn maxFuel(w: *const World) f32 {
        return 80 + 30 * @as(f32, @floatFromInt(w.kiln().level));
    }

    /// Share of the kiln that is full, 0 to 1.
    pub fn heat(w: *const World) f32 {
        return w.fuel / w.maxFuel();
    }

    pub fn burnRate(w: *const World) f32 {
        const level: f32 = @floatFromInt(w.kiln().level);
        // Winter deepens a little every day, so standing still is not safe.
        const winter = 1 + 0.035 * @as(f32, @floatFromInt(w.day() - 1));
        return (0.5 + 0.15 * level) * winter * (1 + 0.9 * w.darkness()) * (1 + 0.8 * w.fury());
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

    /// Seconds until the next blizzard starts; negative while one is raging.
    pub fn stormIn(w: *const World) f32 {
        return w.storm_at - w.time;
    }

    pub fn stormLeft(w: *const World) f32 {
        return w.storm_at + w.storm_len - w.time;
    }

    /// How hard the blizzard blows, 0 to 1.
    pub fn fury(w: *const World) f32 {
        return std.math.clamp(@min(-w.stormIn(), w.stormLeft()) / 3, 0, 1);
    }

    pub fn kilnRadius(w: *const World) f32 {
        if (w.fuel <= 0) return 0;
        const base = 10.5 + 5 * @as(f32, @floatFromInt(w.kiln().level));
        return base * (0.5 + 0.5 * w.heat()) * (1 - 0.12 * w.darkness()) * (1 - 0.25 * w.fury());
    }

    pub fn isWarm(w: *const World, pos: Vec2) bool {
        if (pos.len() < w.kilnRadius()) return true;
        for (w.pads) |p| {
            if (p.kind == .lantern and p.built() and p.pos.dist(pos) < lantern_radius) return true;
        }
        return false;
    }

    /// Air temperature at the player in Celsius, for the HUD.
    pub fn temperature(w: *const World) f32 {
        const cold = -26 - @as(f32, @floatFromInt(w.day())) - 20 * w.darkness() - 30 * w.fury();
        const r = w.kilnRadius();
        const d = w.player.pos.len();
        if (d < r) return 22 - (22 + 4) * d / r;
        return if (w.isWarm(w.player.pos)) 6 else cold;
    }

    pub fn padVisible(w: *const World, p: Pad) bool {
        return p.unlock <= w.kiln().level;
    }

    /// The first building still missing before this pad can be paid for.
    pub fn missing(w: *const World, p: Pad) ?Need {
        for (p.needs()) |n| if (w.levelOf(n.kind) < n.level) return n;
        return null;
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

    /// Room per item in the warehouse.
    pub fn storage(w: *const World) u16 {
        return 15 * (1 + @as(u16, w.levelOf(.warehouse)));
    }

    pub fn beds(w: *const World) usize {
        return 3 * @as(usize, w.levelOf(.hut));
    }

    pub fn rescued(w: *const World) usize {
        var n: usize = 0;
        for (w.folk) |f| n += @intFromBool(!f.frozen);
        return n;
    }

    pub fn workers(w: *const World, job: Job) usize {
        var n: usize = 0;
        for (w.folk) |f| n += @intFromBool(!f.frozen and f.job == job);
        return n;
    }

    /// Soup ready or on the way, compared with one night's supper.
    pub fn foodShort(w: *const World) bool {
        const k = w.stations[kettle];
        return k.out + 2 * k.in < w.rescued() + 3;
    }

    pub fn objective(w: *const World) hints.Hint {
        return hints.next(w);
    }

    pub fn update(w: *World, move: Vec2, dt: f32) void {
        for (&w.flights) |*f| f.t = @min(1, f.t + dt * 3.2);
        for (&w.pads) |*p| p.age += dt;
        w.fainted = @max(0, w.fainted - dt);
        w.news_age += dt;
        if (w.phase != .playing) return;

        w.updateSky(dt);
        w.updateNodes(dt);
        for (&w.stations) |*s| s.hands = 0;
        w.updatePlayer(move, dt);
        for (&w.folk) |*f| w.updateFolk(f, dt);
        for (&w.stations) |*s| w.updateStation(s, dt);
        w.runRopes(dt);
        w.checkEnd();
    }

    fn updateSky(w: *World, dt: f32) void {
        const was_night = w.isNight();
        const was_low = w.heat() < 0.25;
        const before = w.stormIn();
        w.fuel = @max(0, w.fuel - dt * w.burnRate());
        w.time += dt;
        if (w.isNight() != was_night) {
            w.emit(if (was_night) .dawn else .nightfall, w.player.pos);
            if (was_night) w.wakeUp() else w.supper();
        }
        if (!was_low and w.heat() < 0.25) w.emit(.low_fuel, w.player.pos);
        // The dark, the wind and an empty kiln all wear people down.
        w.cheer(-dt * (0.04 + 0.006 * @as(f32, @floatFromInt(w.day())) + 0.2 * w.fury() + @as(f32, if (w.fuel <= 0) 1.6 else 0)));
        if (before > storm_warning and w.stormIn() <= storm_warning) w.tell(if (w.last_storm) .last_storm else .storm_coming, .trouble);
        if (before > 0 and w.stormIn() <= 0) w.tell(.storm_here, .storm);
        if (w.stormLeft() > 0) return;
        w.tell(.storm_over, .dawn);
        w.cheer(4);
        w.storms += 1;
        if (w.last_storm and !w.won) {
            w.won = true;
            w.phase = .won;
            w.emit(.won, w.player.pos);
        }
        w.last_storm = false;
        w.storm_at = w.time + 135;
        w.storm_len = @min(42, 22 + 5 * @as(f32, @floatFromInt(w.storms)));
    }

    /// Everyone eats at nightfall. A missed supper hurts, a second one makes people ill.
    fn supper(w: *World) void {
        const pot = &w.stations[kettle].out;
        var missed: f32 = 0;
        for (&w.folk) |*f| {
            if (f.frozen) continue;
            if (pot.* > 0) {
                pot.* -= 1;
                f.hungry = false;
                continue;
            }
            if (f.hungry) w.fallIll(f, .ill);
            f.hungry = true;
            missed += 1;
        }
        if (w.rescued() == 0) return;
        w.cheer(if (missed > 0) -4 * missed else 3);
        w.tell(if (missed > 0) .hungry else .fed, if (missed > 0) .trouble else .supper);
    }

    /// Nights without a bed leave some folk ill in the morning.
    fn wakeUp(w: *World) void {
        var bed = w.beds();
        for (&w.folk) |*f| {
            if (!f.fit()) continue;
            if (bed > 0) bed -= 1 else if (w.rng.random().float(f32) < 0.45) w.fallIll(f, .no_beds);
        }
    }

    fn fallIll(w: *World, f: *Folk, why: News) void {
        f.job = .sick;
        f.timer = 0;
        f.carrying = 0;
        f.exposure = 0;
        w.cheer(-4);
        w.tell(why, .trouble);
    }

    fn cheer(w: *World, amount: f32) void {
        const before = w.spirit;
        w.spirit = std.math.clamp(w.spirit + amount, 0, 100);
        if (before >= 25 and w.spirit < 25) w.tell(.spirit_low, .trouble);
    }

    fn tell(w: *World, news: News, sound: Event) void {
        w.news = news;
        w.news_age = 0;
        w.emit(sound, w.player.pos);
    }

    fn checkEnd(w: *World) void {
        if (w.spirit <= 0) {
            w.phase = .lost;
            w.defeat = .spirit;
            w.emit(.lost, w.player.pos);
        }
        if (w.won or w.last_storm or !w.kiln().done() or w.rescued() < w.folk.len) return;
        // The finished settlement has to prove itself against one long blizzard.
        w.last_storm = true;
        w.storm_at = @max(w.time, w.storm_at + if (w.stormIn() < 0) w.storm_len else 0) + storm_warning + 5;
        w.storm_len = 60;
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

    fn updateStation(w: *World, s: *Station, dt: f32) void {
        const engine: f32 = switch (w.levelOf(s.kind)) {
            0, 1 => 0,
            2 => 1,
            else => 1.8,
        };
        const speed = @max(engine, s.hands);
        s.running = speed > 0 and s.canWork();
        if (!s.running) return;
        s.work += dt * speed / s.time;
        if (s.work < 1) return;
        s.work = 0;
        s.in -= 1;
        s.out += s.yield;
        w.emit(.deposit, s.outPos());
    }

    /// Ropeways carry raw goods to a station and finished goods back, but never to a building site.
    fn runRopes(w: *World, dt: f32) void {
        w.rope_clock += dt;
        const due = w.rope_clock >= 1.1;
        if (due) w.rope_clock = 0;
        for (&w.stations) |*s| {
            if (w.levelOf(s.rope) == 0) continue;
            const bring = s.in < tray_cap and w.stock.get(s.takes) > reserve(s.takes);
            const clear = s.makes != .soup and s.out > 0 and w.stock.get(s.makes) < w.storage();
            s.line_in.run(bring, dt);
            s.line_out.run(clear, dt);
            if (!due) continue;
            if (bring) {
                w.stock.getPtr(s.takes).* -= 1;
                s.in += 1;
            }
            if (clear) {
                s.out -= 1;
                w.stock.getPtr(s.makes).* += 1;
            }
        }
    }

    fn updatePlayer(w: *World, move: Vec2, dt: f32) void {
        const p = &w.player;
        const strength = @min(1, move.len());
        p.still += dt;
        if (strength > 0.05) {
            p.still = 0;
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
            p.warmth -= dt * (3.8 + 2.8 * w.darkness() + 7 * w.fury()) / (1 + 0.4 * cloak);
        }
        if (p.warmth <= 0) {
            if (w.fuel <= 0) {
                w.phase = .lost;
                w.defeat = .cold;
                w.emit(.lost, p.pos);
                return;
            }
            p.* = .{ .warmth = 50 };
            w.fainted = 3;
            w.cheer(-8);
            w.emit(.faint, p.pos);
        }

        p.working = false;
        w.gather(dt);
        if (!p.working) w.workBench(dt);
        w.transfer -= dt;
        if (w.transfer <= 0 and w.exchange()) w.transfer = transfer_period;
        for (&w.folk) |*f| {
            if (!f.frozen) continue;
            f.thaw = std.math.clamp(f.thaw + (if (f.pos.dist(p.pos) < 2.4) dt else -dt * 0.3), 0, thaw_time);
            if (f.thaw < thaw_time) continue;
            f.frozen = false;
            w.cheer(6);
            w.emit(.rescue, f.pos);
        }
    }

    fn swing(w: *World, toward: Vec2, dt: f32) bool {
        const p = &w.player;
        p.working = true;
        const to = toward.sub(p.pos);
        p.yaw = turn(p.yaw, std.math.atan2(to.x, to.y), dt * 10);
        const before = p.swing;
        p.swing = @mod(p.swing + dt * 2, 1);
        return p.swing < before;
    }

    fn gather(w: *World, dt: f32) void {
        const p = &w.player;
        if (p.count >= w.capacity()) return;
        const node = &w.nodes[w.nearestNode(p.pos, null, 2.6) orelse return];
        if (!w.swing(node.pos, dt)) return;
        const axe: f32 = @floatFromInt(w.levelOf(.axe));
        if (w.strike(node, 1.2 + 0.6 * axe, p.pos)) for (0..3) |_| {
            if (p.count >= w.capacity()) break;
            w.pickUp(node.kind, node.pos);
        };
    }

    /// Standing at a bench works it, faster than folk do.
    fn workBench(w: *World, dt: f32) void {
        for (&w.stations) |*s| {
            if (w.levelOf(s.kind) != 1 or !s.canWork() or s.benchPos().dist(w.player.pos) > 1.4) continue;
            s.hands = 1.7;
            if (w.swing(s.pos, dt)) w.emit(.craft, s.pos);
        }
    }

    fn pickUp(w: *World, i: Item, from: Vec2) void {
        const p = &w.player;
        w.fly(i, from, 1, p.pos, 2);
        p.load[p.count] = i;
        p.count += 1;
        w.emit(if (p.count == w.capacity()) .full else .pickup, p.pos);
    }

    /// Returns true when the node breaks.
    fn strike(w: *World, n: *Node, damage: f32, from: Vec2) bool {
        if (!n.alive()) return false;
        w.emit(switch (n.kind) {
            .log => .chop,
            .rock => .mine,
            else => .dig,
        }, n.pos);
        const away = n.pos.sub(from);
        n.shake = 1;
        n.fall = std.math.atan2(away.x, away.y);
        n.hp -= damage;
        if (n.hp > 0) return false;
        n.hp = 0;
        n.respawn = respawnTime(n.kind);
        if (n.kind != .root) w.emit(.fell, n.pos);
        return true;
    }

    pub fn nearestNode(w: *const World, pos: Vec2, kind: ?Item, range: f32) ?usize {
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
        // Storage only reacts once the player stops, so walking past never empties or fills the pack.
        const stopped = p.still > 0.1;
        if (p.pos.len() < kiln_feed_radius and w.fuel + log_fuel <= w.maxFuel() and w.take(.log, .{}, 1.5)) {
            w.fuel += log_fuel;
            w.emit(.feed, p.pos);
            return true;
        }
        for (&w.pads) |*pad| {
            if (!w.padVisible(pad.*) or pad.done() or pad.pos.dist(p.pos) > pad_radius or w.missing(pad.*) != null) continue;
            for (items) |i| {
                if (pad.need(i) == 0 or !w.take(i, pad.pos, 0.2)) continue;
                w.pay(pad, i);
                return true;
            }
        }
        for (&w.stations) |*s| {
            if (w.levelOf(s.kind) == 0) continue;
            if (s.inPos().dist(p.pos) < pad_radius and s.in < tray_cap and w.take(s.takes, s.inPos(), 0.8)) {
                s.in += 1;
                w.emit(.deposit, p.pos);
                return true;
            }
            if (!stopped or s.makes == .soup or s.out == 0 or p.count >= w.capacity() or s.outPos().dist(p.pos) > pad_radius) continue;
            s.out -= 1;
            w.pickUp(s.makes, s.outPos());
            return true;
        }
        if (!stopped or w.levelOf(.warehouse) == 0) return false;
        if (p.pos.dist(drop_pos) < pad_radius) {
            if (p.count == 0) return false;
            const i = p.load[p.count - 1];
            _ = w.take(i, pilePos(i), 1);
            w.stock.getPtr(i).* += 1;
            w.emit(.deposit, p.pos);
            return true;
        }
        for (items) |i| {
            const pile = w.stock.getPtr(i);
            if (i == .soup or pile.* == 0 or p.count >= w.capacity() or p.pos.dist(pilePos(i)) > pad_radius) continue;
            pile.* -= 1;
            w.pickUp(i, pilePos(i));
            return true;
        }
        return false;
    }

    fn pay(w: *World, pad: *Pad, i: Item) void {
        w.emit(.deposit, pad.pos);
        pad.paid.getPtr(i).* += 1;
        for (items) |other| if (pad.need(other) > 0) return;
        pad.level += 1;
        pad.paid = .initFill(0);
        pad.age = 0;
        w.cheer(if (pad.kind == .kiln) 10 else 2);
        w.emit(.build, pad.pos);
        if (pad.kind == .kiln) w.fuel = @min(w.maxFuel(), w.fuel + 30);
    }

    fn take(w: *World, i: Item, to: Vec2, to_h: f32) bool {
        const p = &w.player;
        const at = std.mem.lastIndexOfScalar(Item, p.load[0..p.count], i) orelse return false;
        std.mem.copyForwards(Item, p.load[at .. p.count - 1], p.load[at + 1 .. p.count]);
        p.count -= 1;
        w.fly(i, p.pos, 2, to, to_h);
        return true;
    }

    fn fly(w: *World, kind: Item, from: Vec2, from_h: f32, to: Vec2, to_h: f32) void {
        w.flights[w.next_flight] = .{ .kind = kind, .from = from, .from_h = from_h, .to = to, .to_h = to_h, .t = 0 };
        w.next_flight = (w.next_flight + 1) % w.flights.len;
    }

    /// Working speed of a villager: beds and spirit help, hunger hurts.
    fn pace(w: *const World, f: *const Folk) f32 {
        const rested = @min(1, @as(f32, @floatFromInt(w.beds())) / @as(f32, @floatFromInt(@max(1, w.rescued()))));
        return (0.7 + 0.2 * rested + 0.3 * w.spirit / 100) * (if (f.hungry) @as(f32, 0.6) else 1);
    }

    /// Picks what the settlement needs most: heat, then the production chain, then raw goods.
    fn pickJob(w: *World, f: *Folk) void {
        const braced = w.stormIn() < storm_warning;
        if (w.heat() < @as(f32, if (braced) 0.9 else 0.6) and w.stock.get(.log) > 0 and
            w.workers(.stoke) < @as(usize, if (w.heat() < 0.4) 2 else 1))
        {
            f.job = .stoke;
            f.kind = .log;
            return;
        }
        // Some folk always stay on raw goods, or the whole chain runs dry.
        const chain = w.workers(.craft) + w.workers(.haul);
        if (chain * 2 < w.rescued()) {
            const order: [3]usize = if (w.foodShort()) .{ kettle, saw, mason } else .{ saw, mason, kettle };
            for (order) |i| if (w.joinChain(f, i)) return;
        }
        w.pickNode(f);
    }

    fn joinChain(w: *World, f: *Folk, i: usize) bool {
        const s = w.stations[i];
        const level = w.levelOf(s.kind);
        if (level == 0 or !w.safeToWork(s.benchPos())) return false;
        var crafters: usize = 0;
        var inbound: u16 = 0;
        var outbound: usize = 0;
        for (w.folk) |o| {
            if (o.frozen or o.target != i) continue;
            if (o.job == .craft) crafters += 1;
            if (o.job == .haul and o.outbound) outbound += 1;
            if (o.job == .haul and !o.outbound) inbound += folk_load;
        }
        f.target = i;
        if (level == 1 and s.canWork() and crafters == 0) {
            f.job = .craft;
            f.kind = s.takes;
            f.timer = 0;
            return true;
        }
        if (w.levelOf(s.rope) > 0) return false;
        const enough = s.out + w.stock.get(s.makes) >= w.storage();
        if (!enough and s.in + inbound < 6 and w.stock.get(s.takes) > reserve(s.takes)) {
            f.job = .haul;
            f.outbound = false;
            f.kind = s.takes;
            return true;
        }
        if (s.makes != .soup and s.out >= 4 and outbound == 0 and w.stock.get(s.makes) < w.storage()) {
            f.job = .haul;
            f.outbound = true;
            f.kind = s.makes;
            return true;
        }
        return false;
    }

    fn pickNode(w: *World, f: *Folk) void {
        var best: ?Item = null;
        var best_fill: f32 = 1;
        for ([_]Item{ .log, .rock, .root }) |i| {
            if (i == .rock and w.levelOf(.mason) == 0) continue;
            if (i == .root and w.levelOf(.kettle) == 0) continue;
            var coming: u16 = 0;
            for (w.folk) |o| {
                if (!o.frozen and o.job == .gather and o.kind == i) coming += folk_load;
            }
            // Before the warehouse stands, logs can only go straight into the kiln.
            const share: f32 = switch (i) {
                .log => 1,
                .rock => 0.7,
                else => if (w.foodShort()) 0.9 else 0.4,
            };
            const fill = if (w.levelOf(.warehouse) == 0)
                w.heat() + 0.2
            else
                @as(f32, @floatFromInt(w.stock.get(i) + coming)) / (@as(f32, @floatFromInt(w.storage())) * share);
            if (fill >= best_fill) continue;
            f.target = w.freeNode(f, i) orelse continue;
            best = i;
            best_fill = fill;
        }
        f.kind = best orelse return;
        f.job = .gather;
        f.target = w.freeNode(f, f.kind) orelse return;
    }

    fn freeNode(w: *const World, f: *const Folk, kind: Item) ?usize {
        const near = pilePos(kind).mul(0.5).add(f.pos.mul(0.5));
        var best: ?usize = null;
        var best_d: f32 = 40;
        nodes: for (w.nodes, 0..) |n, i| {
            const d = n.pos.dist(near);
            if (!n.alive() or n.kind != kind or d >= best_d or !w.safeToWork(n.pos)) continue;
            for (&w.folk) |*o| if (o != f and !o.frozen and o.job == .gather and o.target == i) continue :nodes;
            best = i;
            best_d = d;
        }
        return best;
    }

    /// At night and in blizzards folk only work inside the light.
    fn safeToWork(w: *const World, pos: Vec2) bool {
        return (!w.isNight() and w.stormIn() > 4) or w.isWarm(pos);
    }

    fn updateFolk(w: *World, f: *Folk, dt: f32) void {
        f.working = false;
        if (f.frozen) return;
        const warm = w.isWarm(f.pos);
        if (w.fuel <= 0 and !warm) {
            f.chill += dt;
            if (f.chill > 20) return w.refreeze(f);
        } else f.chill = 0;
        f.exposure = if (warm) @max(0, f.exposure - dt * 3) else f.exposure + dt * (1 + 3 * w.fury());
        if (f.job == .sick) return w.recover(f, dt);
        if (f.exposure > 45) return w.fallIll(f, .ill);

        if (f.job == .rest) w.pickJob(f);
        if (f.carrying > 0) return w.deliver(f, dt);
        switch (f.job) {
            .rest => _ = w.walkTo(f, ringSpot(f.tint, 5.6), 0.6, dt),
            .gather => w.harvest(f, dt),
            .craft => w.craft(f, dt),
            .haul, .stoke => w.collect(f, dt),
            .sick => unreachable,
        }
    }

    fn refreeze(w: *World, f: *Folk) void {
        f.* = .{ .pos = f.pos, .tint = f.tint, .yaw = f.yaw };
        w.cheer(-10);
        w.tell(.refrozen, .trouble);
    }

    /// The infirmary heals quickly. Without one the sick lie by the kiln and may freeze over again.
    fn recover(w: *World, f: *Folk, dt: f32) void {
        const cared = w.levelOf(.infirmary) > 0;
        const bed = if (cared) infirmary_door.add(ringSpot(f.tint, 1.3)) else ringSpot(f.tint, 5.6);
        if (!w.walkTo(f, bed, 0.6, dt)) return;
        f.timer += dt;
        if (f.timer < @as(f32, if (cared) 18 else 60)) return;
        if (!cared and w.rng.random().float(f32) < 0.25) return w.refreeze(f);
        f.job = .rest;
        w.tell(.healed, .rescue);
    }

    fn harvest(w: *World, f: *Folk, dt: f32) void {
        const node = &w.nodes[f.target];
        if (!node.alive() or node.kind != f.kind or !w.safeToWork(node.pos)) {
            f.job = .rest;
            return;
        }
        if (!w.walkTo(f, node.pos, 1.85, dt)) return;
        if (!w.labour(f, node.pos, dt)) return;
        if (w.strike(node, 1, f.pos)) {
            f.carrying = folk_load;
            w.fly(f.kind, node.pos, 1, f.pos, 2);
        }
    }

    /// Swings a tool; true each time a blow lands.
    fn labour(w: *World, f: *Folk, toward: Vec2, dt: f32) bool {
        f.working = true;
        const to = toward.sub(f.pos);
        f.yaw = turn(f.yaw, std.math.atan2(to.x, to.y), dt * 8);
        const before = f.timer;
        f.timer = @mod(f.timer + dt * 1.2 * w.pace(f), 1);
        return f.timer < before;
    }

    fn craft(w: *World, f: *Folk, dt: f32) void {
        const s = &w.stations[f.target];
        if (!s.canWork() or w.levelOf(s.kind) != 1 or !w.safeToWork(s.benchPos())) {
            f.job = .rest;
            return;
        }
        if (!w.walkTo(f, s.benchPos(), 0.5, dt)) return;
        s.hands = @max(s.hands, w.pace(f));
        if (w.labour(f, s.pos, dt)) w.emit(.craft, s.pos);
    }

    /// Picks up goods for the kiln, a station, or the warehouse.
    fn collect(w: *World, f: *Folk, dt: f32) void {
        const s = &w.stations[f.target % w.stations.len];
        const from_tray = f.job == .haul and f.outbound;
        const source = if (from_tray) &s.out else w.stock.getPtr(f.kind);
        if (source.* == 0) {
            f.job = .rest;
            return;
        }
        if (!w.walkTo(f, if (from_tray) s.outPos() else pilePos(f.kind), 1.2, dt)) return;
        f.carrying = @min(folk_load, source.*);
        source.* -= f.carrying;
    }

    fn deliver(w: *World, f: *Folk, dt: f32) void {
        const s = &w.stations[f.target % w.stations.len];
        const to_tray = f.job == .haul and !f.outbound and s.in < tray_cap;
        const to_kiln = f.job == .stoke or
            (f.job == .gather and f.kind == .log and (w.heat() < 0.5 or w.levelOf(.warehouse) == 0));
        const goal: Vec2 = if (to_tray) s.inPos() else if (to_kiln) .{} else pilePos(f.kind);
        if (!w.walkTo(f, goal, if (to_kiln) kiln_feed_radius else 1.2, dt)) return;
        w.emit(if (to_kiln) .feed else .deposit, f.pos);
        while (f.carrying > 0) : (f.carrying -= 1) {
            w.fly(f.kind, f.pos, 1.6, goal, 1.2);
            if (to_tray) {
                s.in += 1;
            } else if (to_kiln) {
                w.fuel = @min(w.maxFuel(), w.fuel + log_fuel);
            } else w.stock.getPtr(f.kind).* += 1;
        }
        f.job = .rest;
    }

    fn walkTo(w: *World, f: *Folk, goal: Vec2, reach: f32, dt: f32) bool {
        const to = goal.sub(f.pos);
        if (to.len() <= reach) return true;
        const dir = to.norm();
        const speed: f32 = if (f.job == .sick) 2.2 else 4.2 * w.pace(f);
        f.pos = w.collide(f.pos.add(dir.mul(speed * dt)), false);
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
            if (n.alive() and n.kind != .root) pos = pushOut(pos, n.pos, node_radius);
        };
        const l = pos.len();
        return if (l > world_half) pos.mul(world_half / l) else pos;
    }
};

pub const Circle = struct { pos: Vec2, radius: f32 };

const infirmary_door: Vec2 = .{ .x = -15, .y = -4.5 };

/// Where the finished building stands.
pub fn footprint(p: Pad) ?Circle {
    for (stations_init) |s| if (s.kind == p.kind) return .{ .pos = s.pos, .radius = 1.8 };
    return switch (p.kind) {
        .hut, .warehouse, .infirmary => .{ .pos = p.pos.add(.{ .y = -1 }), .radius = 2 },
        .lantern => .{ .pos = p.pos, .radius = 0.6 },
        .pack, .axe, .cloak, .rope_saw, .rope_mason, .rope_food => .{ .pos = p.pos.add(.{ .y = -2.2 }), .radius = 0.9 },
        else => null,
    };
}

/// Each item's spot in the warehouse yard, ordered so the ropeways run side by side.
pub fn pilePos(i: Item) Vec2 {
    return switch (i) {
        .root => .{ .x = 5, .y = 10 },
        .log => .{ .x = 9, .y = 10 },
        .plank => .{ .x = 13, .y = 10 },
        .rock => .{ .x = 5, .y = 14 },
        .block => .{ .x = 9, .y = 14 },
        .soup => stations_init[kettle].outPos(),
    };
}

fn reserve(i: Item) u16 {
    return if (i == .log) fuel_reserve else 0;
}

fn nodeHp(kind: Item) f32 {
    return switch (kind) {
        .log => 3,
        .rock => 4,
        else => 2,
    };
}

fn respawnTime(kind: Item) f32 {
    return switch (kind) {
        .log => 60,
        .rock => 70,
        else => 50,
    };
}

pub fn ringSpot(i: u8, radius: f32) Vec2 {
    const a = @as(f32, @floatFromInt(i)) * std.math.tau / folk_init.len + 0.4;
    return .{ .x = @cos(a) * radius, .y = @sin(a) * radius };
}

pub fn ringToward(pos: Vec2) Vec2 {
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

/// Plays by the on-screen hints; with `idle` the player also dawdles that share of the time.
pub fn playByHints(w: *World, limit: f32, idle: f32) void {
    while (w.time < limit and w.phase == .playing) {
        const to = w.objective().pos.sub(w.player.pos);
        const busy = @mod(w.time, 30) >= 30 * idle;
        w.update(if (busy and to.len() > 0.3) to.norm() else .{}, 1.0 / 30.0);
    }
}

fn findPad(w: *World, kind: PadKind) *Pad {
    for (&w.pads) |*p| if (p.kind == kind) return p;
    unreachable;
}

/// A settlement with everyone awake and the whole chain built to the given level.
fn staffed(seed: u64, level: u8) World {
    var w: World = .init(seed);
    for (&w.folk) |*f| f.* = .{ .pos = ringSpot(f.tint, 6), .tint = f.tint, .frozen = false };
    for (&w.pads) |*p| {
        if (p.kind != .kiln and p.kind != .lantern) p.level = @min(level, p.max_level);
    }
    w.pads[0].level = 3;
    w.fuel = w.maxFuel();
    return w;
}

test {
    _ = hints;
}

test "following the on-screen hints wins the game" {
    // The last two once walked in circles past the drop-off pad.
    for ([_]u64{ 0, 1, 2, 115, 125 }) |seed| {
        var w: World = .init(seed);
        playByHints(&w, 60 * 60, 0);
        errdefer std.debug.print("seed {d}: {t} at {d:.0}s, kiln {d}, rescued {d}, hint '{s}'\n", .{ seed, w.phase, w.time, w.kiln().level, w.rescued(), w.objective().text });
        try std.testing.expectEqual(Phase.won, w.phase);
    }
}

test "doing nothing loses" {
    var w: World = .init(1);
    while (w.time < 60 * 10 and w.phase == .playing) w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(Phase.lost, w.phase);
}

test "a hut refuses raw logs and takes exactly its planks" {
    var w: World = .init(1);
    findPad(&w, .sawmill).level = 1;
    const hut = findPad(&w, .hut);
    w.player.pos = hut.pos;
    w.player.count = 8;
    @memset(w.player.load[0..8], .plank);
    w.player.load[0] = .log;
    for (0..60) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expect(hut.built());
    try std.testing.expectEqual(1, w.player.held(.log));
    try std.testing.expectEqual(1, w.player.held(.plank));
}

test "the kiln stays locked until its buildings stand" {
    var w: World = .init(1);
    w.player.pos = w.kiln().pos;
    w.player.count = 8;
    @memset(w.player.load[0..8], .plank);
    for (0..60) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(8, w.player.count);
    findPad(&w, .sawmill).level = 1;
    findPad(&w, .hut).level = 1;
    for (0..60) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(0, w.player.count);
}

test "a station needs hands at level one and runs itself at level two" {
    var w: World = .init(1);
    const mill = findPad(&w, .sawmill);
    mill.level = 1;
    w.stations[saw].in = 5;
    for (0..30 * 5) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(5, w.stations[saw].in);
    mill.level = 2;
    for (0..30 * 12) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(0, w.stations[saw].in);
    try std.testing.expectEqual(5, w.stations[saw].out);
}

test "folk and ropeways fill the warehouse but never a building site" {
    for ([_]u8{ 1, 3 }) |level| {
        var w = staffed(3, level);
        const before = w.pads;
        while (w.time < 150) w.update(.{}, 1.0 / 30.0);
        try std.testing.expect(w.stock.get(.plank) + w.stations[saw].out > 8);
        try std.testing.expect(w.stock.get(.block) + w.stations[mason].out > 3);
        for (before, w.pads) |a, b| {
            try std.testing.expectEqual(a.level, b.level);
            for (items) |i| try std.testing.expectEqual(a.paid.get(i), b.paid.get(i));
        }
    }
}

test "walking past the drop-off keeps the pack, stopping empties it" {
    var w: World = .init(1);
    findPad(&w, .warehouse).level = 1;
    w.player.pos = drop_pos.add(.{ .x = -4 });
    w.player.count = 5;
    @memset(w.player.load[0..5], .block);
    for (0..34) |_| w.update(.{ .x = 1 }, 1.0 / 30.0);
    try std.testing.expectEqual(5, w.player.count);
    w.player.pos = drop_pos;
    for (0..30) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(5, w.stock.get(.block));
}

test "a ropeway turns while it has goods and rests when it has none" {
    var w: World = .init(1);
    findPad(&w, .rope_saw).level = 1;
    w.stock.set(.log, fuel_reserve + 5);
    for (0..60) |_| w.update(.{}, 1.0 / 30.0);
    const line = &w.stations[saw].line_in;
    try std.testing.expect(line.speed > 1);
    for (0..30 * 20) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(5, w.stations[saw].in);
    try std.testing.expectEqual(fuel_reserve, w.stock.get(.log));
    try std.testing.expect(line.speed < 0.01);
}

test "missed suppers cost spirit and then health" {
    var w = staffed(2, 1);
    w.stations[kettle].out = 0;
    const spirit = w.spirit;
    w.supper();
    try std.testing.expect(w.spirit < spirit);
    try std.testing.expectEqual(0, w.workers(.sick));
    w.supper();
    try std.testing.expectEqual(w.folk.len, w.workers(.sick));
}

test "there is always room to walk between trees" {
    for (0..20) |seed| {
        const w: World = .init(seed);
        for (w.nodes, 0..) |a, i| for (w.nodes[0..i]) |b| {
            try std.testing.expect(a.pos.dist(b.pos) > node_radius * 2);
        };
    }
}
