const std = @import("std");
pub const hints = @import("hints.zig");
pub const content = @import("content.zig");
pub const Rule = content.Rule;
pub const Skill = content.Skill;
pub const Relic = content.Relic;
pub const Storm = content.Storm;
pub const Valley = content.Valley;

pub const title = "Big Kiln";
pub const world_half: f32 = 58;
pub const day_len: f32 = 60;
pub const night_len: f32 = 30;
pub const simulation_step: f32 = 1.0 / 60.0;
pub const max_kiln_level = 5;
pub const thaw_time: f32 = 2;
pub const pad_radius: f32 = 1.7;
pub const max_load = 40;
pub const tray_cap = 12;
pub const lantern_radius: f32 = 9;
pub const kiln_feed_radius: f32 = 4.2;

const log_fuel: f32 = 8;
const transfer_period: f32 = 0.07;
/// Seconds of hammering to mend something, and of digging to free a relic.
pub const mend_time: f32 = 2.4;
pub const dig_time: f32 = 3;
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
pub const Event = enum { chop, mine, dig, fell, pickup, full, deposit, feed, craft, build, rescue, step, faint, nightfall, dawn, low_fuel, storm, trouble, supper, crack, relic, gather_round, won, lost };

/// Announcements shown across the screen.
pub const News = enum { none, storm_coming, storm_here, storm_over, last_storm, fed, hungry, no_beds, ill, healed, refrozen, spirit_low, broken, mended, relic, decided };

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
    /// Seconds of mending still to do; a broken building does nothing.
    broken: f32 = 0,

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
    pub fn works(p: Pad) bool {
        return p.level > 0 and p.broken <= 0;
    }
    fn breakable(p: Pad) bool {
        return switch (p.kind) {
            .warehouse, .pack, .axe, .cloak => false,
            else => p.works(),
        };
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
    /// How much the finished tray holds.
    room: u16 = tray_cap,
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
    pub fn canWork(s: Station, batch: u16) bool {
        return s.in > 0 and s.room -| s.out >= batch;
    }
};

pub const Job = enum { rest, gather, haul, craft, stoke, mend, sick };

pub const Folk = struct {
    pos: Vec2,
    tint: u8,
    frozen: bool = true,
    thaw: f32 = 0,
    chill: f32 = 0,
    /// Time spent out in the cold; too much of it makes them ill.
    exposure: f32 = 0,
    hungry: bool = false,
    ill: bool = false,
    /// Seconds of recovery so far.
    healing: f32 = 0,
    skill: Skill = .runner,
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

    pub fn name(f: Folk) [:0]const u8 {
        return content.names[f.tint];
    }
    fn gifted(f: *const Folk, i: Item) bool {
        return switch (i) {
            .log => f.skill == .woodcutter,
            .rock => f.skill == .miner,
            .root => f.skill == .forager,
            else => false,
        };
    }
    pub fn fit(f: Folk) bool {
        return !f.frozen and !f.ill;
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

/// A relic buried far from camp.
pub const Site = struct {
    pos: Vec2,
    relic: Relic,
    dug: f32 = 0,

    pub fn open(s: Site) bool {
        return s.dug >= dig_time;
    }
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
    .{ .kind = .lantern, .pos = .{ .x = -37, .y = 20 }, .unlock = 3 },
    .{ .kind = .hut, .pos = .{ .x = -18, .y = 7 }, .unlock = 4, .tier = 3 },
};

const saw = 0;
const mason = 1;
pub const kettle = 2;
const stations_init = [_]Station{
    .{ .kind = .sawmill, .rope = .rope_saw, .pos = .{ .x = 10.5, .y = -1.3 }, .takes = .log, .makes = .plank, .time = 1.8 },
    .{ .kind = .mason, .rope = .rope_mason, .pos = .{ .x = 9, .y = -12.5 }, .takes = .rock, .makes = .block, .time = 2.4 },
    // The settlers start with a few days of rations.
    .{ .kind = .kettle, .rope = .rope_food, .pos = .{ .x = -1.5, .y = -10.5 }, .takes = .root, .makes = .soup, .time = 2.6, .out = 8, .room = 26 },
};

const folk_init = [_]Vec2{
    .{ .x = -16, .y = 14 }, .{ .x = 20, .y = -12 },  .{ .x = 3, .y = 22 },
    .{ .x = 28, .y = 12 },  .{ .x = -29, .y = -9 },  .{ .x = -26, .y = 22 },
    .{ .x = 10, .y = -40 }, .{ .x = -36, .y = -18 }, .{ .x = 36, .y = 4 },
    .{ .x = -44, .y = 26 }, .{ .x = -47, .y = 21 },  .{ .x = -42, .y = 17 },
};

const node_count = 179;
/// Everything beyond this distance is turned to suit the valley.
const outlands: f32 = 26;

pub const World = struct {
    rng: std.Random.DefaultPrng,
    player: Player = .{},
    nodes: [node_count]Node = undefined,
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
    storm: Storm = .gale,
    last_storm: bool = false,
    next_break: f32 = 0,
    /// What broke, or was mended, most recently.
    broke: PadKind = .hut,
    valley: Valley,
    sites: [std.enums.values(Relic).len]Site = undefined,
    found: Relic = .brass_boots,
    rules: std.EnumSet(Rule) = .empty,
    order: [content.dilemmas.len]u8 = undefined,
    asked: usize = 0,
    /// The village is waiting for an answer; time stands still until `choose`.
    dilemma: ?content.Dilemma = null,
    phase: Phase = .playing,
    defeat: Defeat = .cold,
    fainted: f32 = 0,
    won: bool = false,
    news: News = .none,
    news_age: f32 = 100,
    loud: std.EnumArray(Event, f32) = .initFill(0),

    /// The same seed and valley reproduce the starting map in this build.
    pub fn init(seed: u64, valley: Valley) World {
        var w: World = .{ .rng = .init(seed), .valley = valley };
        const land = valley.profile();
        const r = w.rng.random();

        var skills: [folk_init.len]Skill = undefined;
        for (&skills, 0..) |*k, i| k.* = @fromBackingInt(@intCast(i % std.enums.values(Skill).len));
        r.shuffle(Skill, &skills);
        for (&w.folk, folk_init, skills, 0..) |*f, pos, skill, i| f.* = .{ .pos = turned(pos, land.turn), .tint = @intCast(i), .skill = skill };
        for (&w.pads) |*p| p.pos = turned(p.pos, land.turn);

        var relics = std.enums.values(Relic)[0..w.sites.len].*;
        r.shuffle(Relic, &relics);
        for (&w.sites, relics, 0..) |*site, relic, i| {
            const angle = land.turn + (@as(f32, @floatFromInt(i)) + 0.6 * r.float(f32)) * std.math.tau / @as(f32, w.sites.len);
            const far = 43 + 8 * r.float(f32);
            site.* = .{ .pos = .{ .x = @cos(angle) * far, .y = @sin(angle) * far }, .relic = relic };
        }
        for (&w.order, 0..) |*o, i| o.* = @intCast(i);
        r.shuffle(u8, &w.order);
        w.storm = w.pickStorm();

        for (&w.nodes, 0..) |*n, i| {
            const kind: Item = if (i < land.trees) .log else if (i < land.trees + land.rocks) .rock else .root;
            const size = 0.8 + 0.5 * r.float(f32);
            n.* = .{ .kind = kind, .size = size, .hp = nodeHp(kind), .pos = w.freeSpot(i, if (kind == .log) 13 else 17) };
        }
        return w;
    }

    fn pickStorm(w: *World) Storm {
        const kinds = [_]Storm{ .gale, .freeze, .snowfall };
        return kinds[w.rng.random().weightedIndex(f32, &w.valley.profile().weather)];
    }

    fn freeSpot(w: *World, placed: usize, near: f32) Vec2 {
        const r = w.rng.random();
        for (0..200) |_| {
            const share = r.float(f32);
            const radius = near + (world_half - 4 - near) * share * (0.5 + 0.5 * share);
            const angle = r.float(f32) * std.math.tau;
            const pos: Vec2 = .{ .x = @cos(angle) * radius, .y = @sin(angle) * radius };
            if (w.spotIsClear(pos, placed)) return pos;
        }
        return w.clearGridSpot(placed, near) orelse @panic("Valley has no room for another resource node");
    }

    fn clearGridSpot(w: *const World, placed: usize, near: f32) ?Vec2 {
        const edge: usize = @intFromFloat(world_half - 4);
        for (0..2 * edge + 1) |x| for (0..2 * edge + 1) |y| {
            const pos: Vec2 = .{ .x = @as(f32, @floatFromInt(x)) - edge, .y = @as(f32, @floatFromInt(y)) - edge };
            const radius = pos.len();
            if (radius >= near and radius <= world_half - 4 and w.spotIsClear(pos, placed)) return pos;
        };
        return null;
    }

    fn spotIsClear(w: *const World, pos: Vec2, placed: usize) bool {
        for (w.nodes[0..placed]) |n| if (n.pos.dist(pos) < node_radius * 2 + 0.3) return false;
        for (w.pads) |p| if (p.pos.dist(pos) < 5) return false;
        for (w.stations) |s| if (s.pos.dist(pos) < 7) return false;
        for (w.folk) |f| if (f.pos.dist(pos) < 3) return false;
        for (w.sites) |site| if (site.pos.dist(pos) < 4) return false;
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
        const habit = w.either(.big_fires, 1.25, .banked_embers, 0.8);
        const leak: f32 = if (w.kiln().broken > 0) 1.35 else 1;
        const bellows: f32 = if (w.has(.great_bellows)) 0.88 else 1;
        return (0.5 + 0.15 * level) * winter * habit * leak * bellows * (1 + 0.9 * w.darkness()) * (1 + 0.8 * w.bite());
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

    /// How cold the current blizzard makes it.
    fn bite(w: *const World) f32 {
        return w.fury() * w.storm.traits().cold;
    }

    /// Everyone wades slowly through heavy snow.
    fn footing(w: *const World) f32 {
        return 1 - w.fury() * (1 - w.storm.traits().pace);
    }

    /// Seconds of notice before a blizzard.
    pub fn warning(w: *const World) f32 {
        return if (w.has(.storm_glass)) 48 else 30;
    }

    pub fn has(w: *const World, relic: Relic) bool {
        for (w.sites) |site| if (site.relic == relic) return site.open();
        return false;
    }

    /// The factor for whichever of two opposed rules is in force, or 1.
    fn either(w: *const World, a: Rule, for_a: f32, b: Rule, for_b: f32) f32 {
        return if (w.rules.contains(a)) for_a else if (w.rules.contains(b)) for_b else 1;
    }

    pub fn kilnRadius(w: *const World) f32 {
        if (w.fuel <= 0) return 0;
        const base = 10.5 + 5 * @as(f32, @floatFromInt(w.kiln().level));
        return base * w.either(.big_fires, 1.2, .banked_embers, 0.88) *
            (0.5 + 0.5 * w.heat()) * (1 - 0.12 * w.darkness()) * (1 - 0.22 * w.bite());
    }

    pub fn isWarm(w: *const World, pos: Vec2) bool {
        return w.heatGap(pos) <= 0;
    }

    /// Distance to the nearest light; zero or less when inside one.
    pub fn heatGap(w: *const World, pos: Vec2) f32 {
        var gap = if (w.fuel > 0) pos.len() - w.kilnRadius() else world_half;
        for (w.pads) |p| {
            if (p.kind == .lantern and p.works()) gap = @min(gap, p.pos.dist(pos) - lantern_radius);
        }
        return gap;
    }

    /// Warmth lost per second. It bites harder the further out you go.
    pub fn chillRate(w: *const World, gap: f32) f32 {
        const cloak: f32 = @floatFromInt(w.levelOf(.cloak));
        return (3.8 + 2.8 * w.darkness() + 7 * w.bite()) * (1 + gap / 14) / (1 + 0.45 * cloak);
    }

    pub fn walkSpeed(w: *const World) f32 {
        return (if (w.has(.brass_boots)) @as(f32, 8.8) else 7.5) * w.footing();
    }

    /// Warmth needed to get back into the light from here.
    pub fn wayBack(w: *const World, pos: Vec2) f32 {
        const gap = @max(0, w.heatGap(pos));
        return gap / w.walkSpeed() * w.chillRate(gap / 2);
    }

    /// Whether a trip out there and back, with a few seconds of work, can be survived.
    pub fn canReach(w: *const World, pos: Vec2) bool {
        const gap = w.heatGap(pos);
        return gap <= 0 or 2.3 * w.wayBack(pos) + 3 * w.chillRate(gap) < 74;
    }

    /// Air temperature at the player in Celsius, for the HUD.
    pub fn temperature(w: *const World) f32 {
        const cold = -26 - @as(f32, @floatFromInt(w.day())) - 20 * w.darkness() - 30 * w.bite();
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

    /// Like levelOf, but leaves out anything broken.
    pub fn working(w: *const World, kind: PadKind) u8 {
        var n: u8 = 0;
        for (w.pads) |p| {
            if (p.kind == kind and p.works()) n += p.level;
        }
        return n;
    }

    pub fn brokenCount(w: *const World) usize {
        var n: usize = 0;
        for (w.pads) |p| n += @intFromBool(p.broken > 0);
        return n;
    }

    pub fn capacity(w: *const World) usize {
        return @as(usize, if (w.has(.old_sled)) 16 else 8) + 6 * @as(usize, w.levelOf(.pack));
    }

    /// Stock limit per item for automated deliveries.
    pub fn storage(w: *const World) u16 {
        return 15 * (1 + @as(u16, w.levelOf(.warehouse)));
    }

    pub fn beds(w: *const World) usize {
        return 3 * @as(usize, w.working(.hut));
    }

    pub fn rescued(w: *const World) usize {
        var n: usize = 0;
        for (w.folk) |f| n += @intFromBool(!f.frozen);
        return n;
    }

    pub fn sick(w: *const World) usize {
        var n: usize = 0;
        for (w.folk) |f| n += @intFromBool(!f.frozen and f.ill);
        return n;
    }

    fn gifts(w: *const World, skill: Skill) usize {
        var n: usize = 0;
        for (w.folk) |f| n += @intFromBool(f.fit() and f.skill == skill);
        return n;
    }

    /// Bowls eaten in one night.
    pub fn appetite(w: *const World) usize {
        var total: usize = 0;
        for (w.folk) |f| if (!f.frozen) {
            total += w.ration(f);
        };
        return total;
    }

    fn ration(w: *const World, f: Folk) u16 {
        return if (w.rules.contains(.second_helpings) or (f.ill and w.rules.contains(.sickbed_soup))) 2 else 1;
    }

    pub fn workers(w: *const World, job: Job) usize {
        var n: usize = 0;
        for (w.folk) |f| n += @intFromBool(!f.frozen and f.job == job);
        return n;
    }

    /// Soup ready or on the way, compared with one night's supper.
    pub fn foodShort(w: *const World) bool {
        const k = w.stations[kettle];
        return k.out + k.in * w.bowls() < w.appetite() + 3;
    }

    fn bowls(w: *const World) u16 {
        return if (w.rules.contains(.thin_soup)) 3 else 2;
    }

    pub fn batchSize(w: *const World, s: Station) u16 {
        return if (s.makes == .soup) w.bowls() else 1;
    }

    /// The next suggested action and its world-space destination.
    pub fn objective(w: *const World) hints.Hint {
        return hints.next(w);
    }

    /// Advance one simulation step in seconds. Movement is a direction with strength clamped to 1.
    /// Use simulation_step for gameplay; only visual timers advance during council or after the run ends.
    pub fn update(w: *World, move: Vec2, dt: f32) void {
        for (&w.flights) |*f| f.t = @min(1, f.t + dt * 3.2);
        for (&w.pads) |*p| p.age += dt;
        w.fainted = @max(0, w.fainted - dt);
        w.news_age += dt;
        if (w.phase != .playing or w.dilemma != null) return;

        const final_storm_ended = w.updateSky(dt);
        w.updateNodes(dt);
        for (&w.stations) |*s| s.hands = 0;
        w.updatePlayer(move, dt);
        for (&w.folk) |*f| w.updateFolk(f, dt);
        for (&w.stations) |*s| w.updateStation(s, dt);
        w.runRopes(dt);
        w.checkEnd(final_storm_ended);
    }

    fn updateSky(w: *World, dt: f32) bool {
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
        // The dark, the wind, broken homes and an empty kiln all wear people down.
        const wear = 0.04 + 0.006 * @as(f32, @floatFromInt(w.day())) + 0.2 * w.fury() +
            0.03 * @as(f32, @floatFromInt(w.brokenCount())) + @as(f32, if (w.rules.contains(.long_days)) 0.045 else 0);
        w.cheer(-dt * (wear * @as(f32, if (w.has(.music_box)) 0.6 else 1) + @as(f32, if (w.fuel <= 0) 1.6 else 0)));
        if (before > w.warning() and w.stormIn() <= w.warning()) w.tell(if (w.last_storm) .last_storm else .storm_coming, .trouble);
        if (before > 0 and w.stormIn() <= 0) {
            w.tell(.storm_here, .storm);
            w.next_break = w.time + 4;
        }
        if (w.stormIn() <= 0 and w.stormLeft() > 3 and w.time >= w.next_break) w.breakSomething();
        if (w.stormLeft() > 0) return false;
        const final_storm_ended = w.last_storm;
        w.tell(.storm_over, .dawn);
        w.cheer(4);
        w.storms += 1;
        w.last_storm = false;
        w.storm = w.pickStorm();
        w.storm_at = w.time + 135;
        w.storm_len = @min(42, 22 + 5 * @as(f32, @floatFromInt(w.storms)));
        return final_storm_ended;
    }

    /// Wind and ice put one building out of action at a time.
    fn breakSomething(w: *World) void {
        const careful: f32 = if (w.has(.storm_glass)) 1.8 else 1;
        const early: f32 = if (w.storms == 0) 1.6 else 1;
        w.next_break = w.time + w.storm.traits().breaks * careful * early;
        var count: usize = 0;
        for (w.pads) |p| count += @intFromBool(p.breakable());
        if (count == 0) return;
        // The first blast and the last gust hit the kiln, even if the other damage is elsewhere.
        if (w.last_storm and (w.stormIn() > -5 or w.stormLeft() < 12) and w.kiln().works()) {
            w.damagePad(&w.pads[0]);
            return;
        }
        var pick = w.rng.random().uintLessThan(usize, count);
        for (&w.pads) |*p| {
            if (!p.breakable()) continue;
            if (pick > 0) {
                pick -= 1;
                continue;
            }
            w.damagePad(p);
            return;
        }
    }

    fn damagePad(w: *World, p: *Pad) void {
        p.broken = mend_time;
        w.broke = p.kind;
        w.tell(.broken, .crack);
    }

    fn mend(w: *World, p: *Pad, work: f32) void {
        p.broken -= work;
        if (p.broken > 0) return;
        p.broken = 0;
        p.age = 0;
        w.broke = p.kind;
        w.cheer(1);
        w.tell(.mended, .build);
    }

    /// Everyone eats at nightfall. A missed supper hurts, a second one makes people ill.
    fn supper(w: *World) void {
        const pot = &w.stations[kettle].out;
        var missed: f32 = 0;
        for (&w.folk) |*f| {
            if (f.frozen) continue;
            const bowls_needed = w.ration(f.*);
            if (pot.* < bowls_needed) {
                if (f.hungry) w.fallIll(f, .ill);
                f.hungry = true;
                missed += 1;
                continue;
            }
            pot.* -= bowls_needed;
            f.hungry = false;
        }
        if (w.rescued() == 0) return;
        const singers = 2.5 * @as(f32, @floatFromInt(w.gifts(.singer)));
        const songs: f32 = if (w.rules.contains(.evening_songs)) 5 else 0;
        const thin: f32 = if (w.rules.contains(.thin_soup)) 4 else 0;
        w.cheer(singers + songs - thin + (if (missed > 0) -4 * missed else 3));
        w.tell(if (missed > 0) .hungry else .fed, if (missed > 0) .trouble else .supper);
    }

    /// Nights without a bed leave some folk ill. Every other morning the village has a question.
    fn wakeUp(w: *World) void {
        var bed = w.beds();
        for (&w.folk) |*f| {
            if (!f.fit()) continue;
            if (bed > 0) bed -= 1 else if (w.rng.random().float(f32) < 0.45) w.fallIll(f, .no_beds);
        }
        if (w.day() < 3 or w.day() % 2 == 0 or w.asked >= w.order.len) return;
        w.dilemma = content.dilemmas[w.order[w.asked]];
        w.asked += 1;
        w.emit(.gather_round, w.player.pos);
    }

    /// Answers the open question. The rule stays for the rest of the game.
    pub fn choose(w: *World, option: u1) void {
        const d = w.dilemma orelse return;
        const rule = d.options[option];
        w.rules.insert(rule);
        if (rule == .light_duty) for (&w.folk) |*f| {
            if (f.job == .sick) f.job = .rest;
        };
        w.dilemma = null;
        w.tell(.decided, .build);
    }

    fn fallIll(w: *World, f: *Folk, why: News) void {
        if (f.ill) return;
        f.ill = true;
        f.healing = 0;
        f.exposure = 0;
        if (!w.rules.contains(.light_duty)) {
            f.job = .sick;
            f.carrying = 0;
        }
        w.cheer(-4);
        w.tell(why, .trouble);
    }

    fn cheer(w: *World, amount: f32) void {
        const before = w.spirit;
        if (before <= 0) return;
        w.spirit = std.math.clamp(before + amount, 0, 100);
        if (before >= 25 and w.spirit < 25) w.tell(.spirit_low, .trouble);
    }

    fn tell(w: *World, news: News, sound: Event) void {
        w.news = news;
        w.news_age = 0;
        w.emit(sound, w.player.pos);
    }

    fn checkEnd(w: *World, final_storm_ended: bool) void {
        if (w.phase == .lost) return;
        if (w.spirit <= 0) {
            w.phase = .lost;
            w.defeat = .spirit;
            w.emit(.lost, w.player.pos);
            return;
        }
        if (w.phase != .playing or w.won or w.last_storm or w.stormIn() < 0 or !w.kiln().done() or w.rescued() < w.folk.len) return;
        if (final_storm_ended and w.kiln().works() and w.fuel > 0) {
            w.won = true;
            w.phase = .won;
            w.emit(.won, w.player.pos);
            return;
        }
        w.last_storm = true;
        w.storm = .last;
        w.storm_at = w.time + w.warning();
        w.storm_len = 60;
        w.tell(.last_storm, .trouble);
    }

    fn emit(w: *World, e: Event, pos: Vec2) void {
        w.loud.set(e, @max(w.loud.get(e), 1 - pos.dist(w.player.pos) / 26));
    }

    fn updateNodes(w: *World, dt: f32) void {
        for (&w.nodes) |*n| {
            n.shake = @max(0, n.shake - dt * 2.2);
            if (n.alive()) continue;
            n.respawn -= if (n.kind == .root and w.has(.seed_pouch)) 2 * dt else dt;
            if (n.respawn <= 0) n.hp = nodeHp(n.kind);
        }
    }

    fn updateStation(w: *World, s: *Station, dt: f32) void {
        s.running = false;
        if (w.working(s.kind) == 0) return;
        const engine: f32 = switch (w.levelOf(s.kind)) {
            0, 1 => 0,
            2 => 1,
            else => 1.8,
        };
        const speed = @max(engine, s.hands);
        const batch = w.batchSize(s.*);
        s.running = speed > 0 and s.canWork(batch);
        if (!s.running) return;
        s.work += dt * speed / s.time;
        if (s.work < 1) return;
        s.work = 0;
        s.in -= 1;
        s.out += batch;
        w.emit(.deposit, s.outPos());
    }

    /// Ropeways carry raw goods to a station and finished goods back, but never to a building site.
    fn runRopes(w: *World, dt: f32) void {
        w.rope_clock += dt;
        const due = w.rope_clock >= 1.1;
        if (due) w.rope_clock = 0;
        for (&w.stations) |*s| {
            if (w.working(s.rope) == 0) {
                s.line_in.run(false, dt);
                s.line_out.run(false, dt);
                continue;
            }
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
            p.pos = p.pos.add(dir.mul(w.walkSpeed() * strength * dt));
            p.yaw = turn(p.yaw, std.math.atan2(dir.x, dir.y), dt * 12);
            const stride = @floor(p.walk / std.math.pi);
            p.walk += dt * 11 * strength;
            if (@floor(p.walk / std.math.pi) != stride) w.emit(.step, p.pos);
        }
        p.pos = w.collide(p.pos, true);

        if (w.isWarm(p.pos)) {
            p.warmth = @min(100, p.warmth + dt * 24);
        } else {
            p.warmth -= dt * w.chillRate(w.heatGap(p.pos));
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
        w.repair(dt);
        if (!p.working) w.excavate(dt);
        if (!p.working) w.gather(dt);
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

    /// Standing next to something broken mends it.
    fn repair(w: *World, dt: f32) void {
        for (&w.pads) |*pad| {
            if (pad.broken <= 0) continue;
            const spot = footprint(pad.*) orelse Circle{ .pos = .{}, .radius = 3 };
            if (spot.pos.dist(w.player.pos) > spot.radius + 1.8) continue;
            if (w.swing(spot.pos, dt)) w.emit(.craft, spot.pos);
            return w.mend(pad, dt);
        }
    }

    fn excavate(w: *World, dt: f32) void {
        for (&w.sites) |*site| {
            if (site.open() or site.pos.dist(w.player.pos) > 2.3) continue;
            if (w.swing(site.pos, dt)) w.emit(.dig, site.pos);
            site.dug += dt;
            if (!site.open()) return;
            w.found = site.relic;
            w.cheer(5);
            return w.tell(.relic, .relic);
        }
    }

    fn gather(w: *World, dt: f32) void {
        const p = &w.player;
        if (p.count >= w.capacity()) return;
        const kind: ?Item = if (w.levelOf(.warehouse) == 0) .log else null;
        const node = &w.nodes[w.nearestNode(p.pos, kind, 2.6) orelse return];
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
            if (w.working(s.kind) != 1 or !s.canWork(w.batchSize(s.*)) or s.benchPos().dist(w.player.pos) > 1.4) continue;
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

    /// Find the closest live node strictly within range, optionally matching a resource kind.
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
            if (!w.padVisible(pad.*) or pad.broken > 0 or pad.done() or pad.pos.dist(p.pos) > pad_radius or w.missing(pad.*) != null) continue;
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
            // shortcut: manual drop-off may overflow a pile, until players can empty a pack stuck with surplus goods.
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
        const fed: f32 = if (f.hungry) 0.6 else if (w.rules.contains(.second_helpings)) 1.25 else 1;
        const health: f32 = if (f.ill) 0.5 else 1;
        const day_shift: f32 = if (w.rules.contains(.early_nights)) 1.25 else 1;
        return (0.7 + 0.2 * rested + 0.3 * w.spirit / 100) * fed * health * day_shift * w.either(.long_days, 1.2, .evening_songs, 0.9);
    }

    fn folkLoad(w: *const World, f: *const Folk) u16 {
        const load: u16 = if (w.rules.contains(.heavy_loads)) 5 else if (w.rules.contains(.light_feet)) 2 else 3;
        return if (f.job == .gather and f.gifted(f.kind)) load + 2 else load;
    }

    /// Picks what the settlement needs most: heat, then the production chain, then raw goods.
    fn pickJob(w: *World, f: *Folk) void {
        if (f.skill == .carpenter) for (w.pads, 0..) |p, i| {
            const spot = footprint(p) orelse Circle{ .pos = .{}, .radius = 3 };
            if (p.broken <= 0 or !w.safeToWork(spot.pos)) continue;
            f.job = .mend;
            f.target = i;
            return;
        };
        const braced = w.stormIn() < w.warning();
        if (w.heat() < @as(f32, if (braced) 0.9 else 0.6) and w.stock.get(.log) > 0 and
            w.workers(.stoke) < @as(usize, if (w.heat() < 0.4) 2 else 1))
        {
            f.job = .stoke;
            f.kind = .log;
            return;
        }
        if (w.isNight() and w.rules.contains(.early_nights)) return;
        // Some folk always stay on raw goods, or the whole chain runs dry.
        const chain = w.workers(.craft) + w.workers(.haul);
        if (chain * 2 < w.rescued()) {
            const order: [3]usize = if (w.foodShort() or f.skill == .cook) .{ kettle, saw, mason } else .{ saw, mason, kettle };
            for (order) |i| if (w.joinChain(f, i)) return;
        }
        w.pickNode(f);
    }

    fn joinChain(w: *World, f: *Folk, i: usize) bool {
        const s = w.stations[i];
        const level = w.working(s.kind);
        if (level == 0 or !w.safeToWork(s.benchPos())) return false;
        var crafters: usize = 0;
        var inbound: u16 = 0;
        var outbound: usize = 0;
        for (&w.folk) |*o| {
            if (o.frozen or o.target != i) continue;
            if (o.job == .craft) crafters += 1;
            if (o.job == .haul and o.outbound) outbound += 1;
            if (o.job == .haul and !o.outbound) inbound += if (o.carrying > 0) o.carrying else w.folkLoad(o);
        }
        f.target = i;
        if (level == 1 and s.canWork(w.batchSize(s)) and crafters == 0) {
            f.job = .craft;
            f.kind = s.takes;
            f.timer = 0;
            return true;
        }
        if (w.working(s.rope) > 0) return false;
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
            for (&w.folk) |*o| {
                if (o.frozen or o.job != .gather or o.kind != i) continue;
                coming += if (o.carrying > 0) o.carrying else w.folkLoad(o);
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
                @as(f32, @floatFromInt(w.stock.get(i) + coming)) / (@as(f32, @floatFromInt(w.storage())) * share * @as(f32, if (f.gifted(i)) 1.8 else 1));
            if (fill >= best_fill) continue;
            f.target = w.freeNode(f, i) orelse continue;
            best = i;
            best_fill = fill;
        }
        f.kind = best orelse return;
        f.job = .gather;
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

    /// Blizzard work stays in the light, as does night work without lamp shifts.
    fn safeToWork(w: *const World, pos: Vec2) bool {
        return ((!w.isNight() or w.rules.contains(.lamp_shifts)) and w.stormIn() > 4) or w.isWarm(pos);
    }

    fn updateFolk(w: *World, f: *Folk, dt: f32) void {
        f.working = false;
        if (f.frozen) return;
        const warm = w.isWarm(f.pos);
        if (w.fuel <= 0 and !warm) {
            f.chill += dt;
            if (f.chill > 20) return w.refreeze(f);
        } else f.chill = 0;
        f.exposure = if (warm) @max(0, f.exposure - dt * 3) else f.exposure + dt * (1 + 3 * w.bite()) * @as(f32, if (w.rules.contains(.lamp_shifts)) 1.8 else 1);
        if (f.ill) {
            w.heal(f, dt);
            if (f.job == .sick or f.frozen) return;
        }
        if (!f.ill and f.exposure > 45) return w.fallIll(f, .ill);
        if (w.isNight() and w.rules.contains(.early_nights) and f.carrying == 0 and
            (f.job == .gather or f.job == .craft or f.job == .haul)) f.job = .rest;

        if (f.carrying > 0) return w.deliver(f, dt);
        if (f.job == .rest) w.pickJob(f);
        switch (f.job) {
            .rest => _ = w.walkTo(f, ringSpot(f.tint, 5.6), 0.6, dt),
            .gather => w.harvest(f, dt),
            .craft => w.craft(f, dt),
            .haul, .stoke => w.collect(f, dt),
            .mend => w.carpentry(f, dt),
            .sick => unreachable,
        }
    }

    fn refreeze(w: *World, f: *Folk) void {
        f.* = .{ .pos = f.pos, .tint = f.tint, .skill = f.skill, .yaw = f.yaw };
        w.cheer(-10);
        w.tell(.refrozen, .trouble);
    }

    /// The infirmary heals quickly. Without one the sick lie by the kiln and may freeze over again.
    fn heal(w: *World, f: *Folk, dt: f32) void {
        const cared = w.working(.infirmary) > 0;
        if (f.job == .sick) {
            const bed = if (cared) infirmary_door.add(ringSpot(f.tint, 1.3)) else ringSpot(f.tint, 5.6);
            if (!w.walkTo(f, bed, 0.6, dt)) return;
        }
        const helped: f32 = if (w.gifts(.healer) > 0) 1.6 else 1;
        f.healing += dt * helped * w.either(.sickbed_soup, 2, .light_duty, 0.5);
        if (f.healing < @as(f32, if (cared) 18 else 60)) return;
        if (!cared and w.rng.random().float(f32) < 0.25) return w.refreeze(f);
        f.ill = false;
        if (f.job == .sick) f.job = .rest;
        w.tell(.healed, .rescue);
    }

    fn carpentry(w: *World, f: *Folk, dt: f32) void {
        const pad = &w.pads[f.target];
        const spot = footprint(pad.*) orelse Circle{ .pos = .{}, .radius = 3 };
        if (pad.broken <= 0 or !w.safeToWork(spot.pos)) {
            f.job = .rest;
            return;
        }
        if (!w.walkTo(f, spot.pos, spot.radius + 1, dt)) return;
        if (w.labour(f, spot.pos, dt)) w.emit(.craft, spot.pos);
        w.mend(pad, dt * 0.7 * w.pace(f));
    }

    fn harvest(w: *World, f: *Folk, dt: f32) void {
        const node = &w.nodes[f.target];
        if (!node.alive() or node.kind != f.kind or !w.safeToWork(node.pos)) {
            f.job = .rest;
            return;
        }
        if (!w.walkTo(f, node.pos, 1.85, dt)) return;
        if (!w.labour(f, node.pos, dt)) return;
        if (w.strike(node, if (f.gifted(f.kind)) 2 else 1, f.pos)) {
            f.carrying = w.folkLoad(f);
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
        if (!s.canWork(w.batchSize(s.*)) or w.working(s.kind) != 1 or !w.safeToWork(s.benchPos())) {
            f.job = .rest;
            return;
        }
        if (!w.walkTo(f, s.benchPos(), 0.5, dt)) return;
        const knack: f32 = if ((f.skill == .cook and s.makes == .soup) or (f.skill == .carpenter and s.makes == .plank)) 2 else 1;
        s.hands = @max(s.hands, w.pace(f) * knack);
        if (w.labour(f, s.pos, dt)) w.emit(.craft, s.pos);
    }

    /// Picks up goods for the kiln, a station, or the warehouse.
    fn collect(w: *World, f: *Folk, dt: f32) void {
        const s = &w.stations[f.target % w.stations.len];
        const from_tray = f.job == .haul and f.outbound;
        const source = if (from_tray) &s.out else w.stock.getPtr(f.kind);
        const available = source.* -| if (f.job == .haul and !from_tray) reserve(f.kind) else 0;
        if (available == 0) {
            f.job = .rest;
            return;
        }
        if (!w.walkTo(f, if (from_tray) s.outPos() else pilePos(f.kind), 1.2, dt)) return;
        f.carrying = @min(w.folkLoad(f), available);
        source.* -= f.carrying;
    }

    fn deliver(w: *World, f: *Folk, dt: f32) void {
        const s = &w.stations[f.target % w.stations.len];
        const to_tray = f.job == .haul and !f.outbound;
        const to_kiln = f.job == .stoke or
            (f.kind == .log and (w.levelOf(.warehouse) == 0 or (!to_tray and w.heat() < 0.5)));
        const goal: Vec2 = if (to_tray) s.inPos() else if (to_kiln) .{} else pilePos(f.kind);
        if (!w.walkTo(f, goal, if (to_kiln) kiln_feed_radius else 1.2, dt)) return;
        const room: u16 = if (to_tray) tray_cap -| s.in else if (to_kiln)
            @intFromFloat(@max(0, w.maxFuel() - w.fuel) / log_fuel)
        else
            w.storage() -| w.stock.get(f.kind);
        const count = @min(f.carrying, room);
        if (count > 0) w.emit(if (to_kiln) .feed else .deposit, f.pos);
        for (0..count) |_| w.fly(f.kind, f.pos, 1.6, goal, 1.2);
        if (to_tray) {
            s.in += count;
        } else if (to_kiln) {
            w.fuel += log_fuel * @as(f32, @floatFromInt(count));
        } else w.stock.getPtr(f.kind).* += count;
        f.carrying -= count;
        f.job = .rest;
    }

    fn walkTo(w: *World, f: *Folk, goal: Vec2, reach: f32, dt: f32) bool {
        const to = goal.sub(f.pos);
        if (to.len() <= reach) return true;
        const dir = to.norm();
        const legs: f32 = if (f.skill == .runner) 1.5 else 1;
        const speed = w.footing() * if (f.job == .sick) 2.2 else 4.2 * w.pace(f) * legs * w.either(.heavy_loads, 0.85, .light_feet, 1.33);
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

/// Turns far-off places around the camp so every valley is laid out differently.
fn turned(pos: Vec2, angle: f32) Vec2 {
    if (pos.len() < outlands) return pos;
    return .{ .x = pos.x * @cos(angle) - pos.y * @sin(angle), .y = pos.x * @sin(angle) + pos.y * @cos(angle) };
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
    for (0..@as(usize, @intFromFloat(@ceil(limit / simulation_step)))) |_| {
        if (w.time >= limit or w.phase != .playing) break;
        const to = w.objective().pos.sub(w.player.pos);
        const busy = @mod(w.time, 30) >= 30 * idle;
        if (w.dilemma != null) w.choose(@intCast(w.rng.random().uintLessThan(u8, 2)));
        w.update(if (busy and to.len() > 0.3) to.norm() else .{}, simulation_step);
    }
}

fn findPad(w: *World, kind: PadKind) *Pad {
    for (&w.pads) |*p| if (p.kind == kind) return p;
    unreachable;
}

/// A settlement with everyone awake and the whole chain built to the given level.
fn staffed(seed: u64, level: u8) World {
    var w: World = .init(seed, .pinehollow);
    for (&w.folk) |*f| f.* = .{ .pos = ringSpot(f.tint, 6), .tint = f.tint, .skill = .singer, .frozen = false };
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
    for (std.enums.values(Valley)) |valley| for ([_]u64{ 1, 2 }) |seed| {
        var w: World = .init(seed, valley);
        playByHints(&w, 60 * 60, 0);
        errdefer std.debug.print("{t} seed {d}: {t} at {d:.0}s, kiln {d}, rescued {d}, hint '{s}'\n", .{ valley, seed, w.phase, w.time, w.kiln().level, w.rescued(), w.objective().text });
        try std.testing.expectEqual(Phase.won, w.phase);
    };
}

test "the last blizzard cracks the kiln and cannot be won with it broken" {
    var w = staffed(1, 2);
    w.pads[0].level = max_kiln_level;
    w.checkEnd(false);
    try std.testing.expectEqual(Storm.last, w.storm);
    w.time = w.storm_at - 0.1;
    for (0..30 * 5) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expect(!w.kiln().works());

    w.time = w.storm_at + w.storm_len - 0.1;
    w.update(.{}, 0.2);
    try std.testing.expectEqual(Phase.playing, w.phase);
    try std.testing.expect(w.last_storm);

    w.player.pos = ringToward(.{ .y = 1 });
    for (0..30 * 4) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expect(w.kiln().works());
    w.time = w.storm_at + w.storm_len - 0.1;
    w.update(.{}, 0.2);
    try std.testing.expectEqual(Phase.won, w.phase);
}

test "doing nothing loses" {
    var w: World = .init(1, .pinehollow);
    for (0..30 * 60 * 10) |_| {
        if (w.phase != .playing) break;
        w.update(.{}, 1.0 / 30.0);
    }
    try std.testing.expectEqual(Phase.lost, w.phase);
}

test "a hut refuses raw logs and takes exactly its planks" {
    var w: World = .init(1, .pinehollow);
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
    var w: World = .init(1, .pinehollow);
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
    var w: World = .init(1, .pinehollow);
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
        for (0..30 * 150) |_| w.update(.{}, 1.0 / 30.0);
        try std.testing.expectEqual(Phase.playing, w.phase);
        try std.testing.expect(w.time > 149);
        try std.testing.expect(w.stock.get(.plank) > 0);
        try std.testing.expect(w.stock.get(.block) > 0);
        for (before, w.pads) |a, b| {
            try std.testing.expectEqual(a.level, b.level);
            for (items) |i| try std.testing.expectEqual(a.paid.get(i), b.paid.get(i));
        }
    }
}

test "walking past the drop-off keeps the pack, stopping empties it" {
    var w: World = .init(1, .pinehollow);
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
    var w: World = .init(1, .pinehollow);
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
    try std.testing.expectEqual(0, w.sick());
    w.supper();
    try std.testing.expectEqual(w.folk.len, w.sick());
}

test "there is always room to walk between trees" {
    for (0..20) |seed| {
        const w: World = .init(seed, @fromBackingInt(@intCast(seed % 4)));
        for (w.nodes, 0..) |a, i| for (w.nodes[0..i]) |b| {
            try std.testing.expect(a.pos.dist(b.pos) > node_radius * 2);
        };
    }
}

test "fallback resource placement keeps clear of the whole camp" {
    const w: World = .init(1, .pinehollow);
    const pos = w.clearGridSpot(w.nodes.len, 17) orelse return error.NoFallbackSpot;
    try std.testing.expect(w.spotIsClear(pos, w.nodes.len));
}

test "gathering before building a warehouse cannot fill the pack with unusable goods" {
    var w: World = .init(1, .pinehollow);
    const n = w.nearestNode(w.player.pos, .rock, 200).?;
    w.player.pos = w.nodes[n].pos;
    w.nodes[n].hp = 1;
    w.player.swing = 0.99;
    w.gather(simulation_step);
    try std.testing.expectEqual(0, w.player.count);
    findPad(&w, .warehouse).level = 1;
    w.gather(simulation_step);
    try std.testing.expectEqual(3, w.player.held(.rock));
}

test "the hint sends the player to cook when the ingredients are ready but supper is not" {
    var w = staffed(2, 1);
    const pot = &w.stations[kettle];
    pot.out = 0;
    pot.in = 8;
    try std.testing.expect(!w.foodShort());
    try std.testing.expectEqual(pot.benchPos(), w.objective().pos);
}

test "a damaged building refuses upgrade payments until mended" {
    var w = staffed(2, 1);
    const mill = findPad(&w, .sawmill);
    mill.broken = mend_time;
    w.player.pos = mill.pos;
    w.player.load[0] = .plank;
    w.player.count = 1;
    try std.testing.expect(!w.exchange());
    mill.broken = 0;
    try std.testing.expect(w.exchange());
    try std.testing.expectEqual(1, mill.paid.get(.plank));
}

test "supper and its forecast agree when two council rules require double rations" {
    var w = staffed(2, 1);
    w.rules.insert(.second_helpings);
    w.rules.insert(.sickbed_soup);
    for (w.folk[0..4]) |*f| f.ill = true;
    try std.testing.expectEqual(24, w.appetite());
    w.stations[kettle].out = 24;
    w.supper();
    try std.testing.expectEqual(0, w.stations[kettle].out);
    for (w.folk) |f| try std.testing.expect(!f.hungry);
}

test "thin soup at critically low spirit cannot raise morale" {
    var w = staffed(2, 1);
    for (&w.folk) |*f| f.skill = .runner;
    w.rules.insert(.thin_soup);
    w.spirit = 1;
    w.stations[kettle].out = 12;
    w.supper();
    w.cheer(4);
    w.checkEnd(false);
    try std.testing.expectEqual(Phase.lost, w.phase);
}

test "light duty puts current patients back to work" {
    var w = staffed(2, 1);
    const f = &w.folk[0];
    w.fallIll(f, .ill);
    f.healing = 3;
    w.dilemma = content.dilemmas[2];
    w.choose(1);
    try std.testing.expectEqual(Job.rest, f.job);
    try std.testing.expect(f.ill);
    try std.testing.expectEqual(3, f.healing);
}

test "competing sawmill haulers leave the kiln reserve untouched" {
    var w = staffed(2, 1);
    w.stock.set(.log, fuel_reserve + 1);
    var first: Folk = .{ .pos = pilePos(.log), .tint = 0, .job = .haul };
    var second = first;
    w.collect(&first, simulation_step);
    w.collect(&second, simulation_step);
    try std.testing.expectEqual(1, first.carrying);
    try std.testing.expectEqual(0, second.carrying);
    try std.testing.expectEqual(fuel_reserve, w.stock.get(.log));
}

test "deliveries keep goods that do not fit and stations wait for room for the batch" {
    var w = staffed(2, 2);
    const s = &w.stations[saw];
    s.in = tray_cap - 1;
    var f: Folk = .{ .pos = s.inPos(), .tint = 0, .job = .haul, .carrying = 3 };
    w.deliver(&f, simulation_step);
    try std.testing.expectEqual(tray_cap, s.in);
    try std.testing.expectEqual(2, f.carrying);

    f.job = .stoke;
    f.pos = ringToward(.{ .y = 1 });
    w.fuel = w.maxFuel() - log_fuel;
    w.deliver(&f, simulation_step);
    try std.testing.expectEqual(w.maxFuel(), w.fuel);
    try std.testing.expectEqual(1, f.carrying);
    f.pos = pilePos(.log);
    w.stock.set(.log, w.storage());
    w.deliver(&f, simulation_step);
    try std.testing.expectEqual(w.storage(), w.stock.get(.log));
    try std.testing.expectEqual(1, f.carrying);

    const pot = &w.stations[kettle];
    w.rules.insert(.thin_soup);
    pot.in = 1;
    pot.out = pot.room - 1;
    w.updateStation(pot, pot.time);
    try std.testing.expectEqual(1, pot.in);
    pot.out = pot.room - 3;
    w.updateStation(pot, pot.time);
    try std.testing.expectEqual(0, pot.in);
    try std.testing.expectEqual(pot.room, pot.out);
}

test "the last storm cannot end in victory if a villager refreezes that tick" {
    var w = staffed(2, 2);
    findPad(&w, .infirmary).level = 0;
    w.pads[0].level = max_kiln_level;
    w.checkEnd(false);
    w.time = w.storm_at + w.storm_len - simulation_step / 2;
    const f = &w.folk[0];
    f.ill = true;
    f.healing = 60;
    const seed = for (0..32) |seed| {
        w.rng = .init(seed);
        _ = w.pickStorm();
        if (w.rng.random().float(f32) < 0.25) break seed;
    } else return error.NoRefreezeSeed;
    w.rng = .init(seed);
    w.update(.{}, simulation_step);
    try std.testing.expect(f.frozen);
    try std.testing.expectEqual(Phase.playing, w.phase);
}

test "every valley places the same number of nodes" {
    for (std.enums.values(Valley)) |v| {
        const land = v.profile();
        try std.testing.expectEqual(node_count, land.trees + land.rocks + land.roots);
    }
}

test "a question stops the clock until it is answered, and the rule sticks" {
    var w: World = .init(1, .pinehollow);
    w.dilemma = content.dilemmas[3];
    w.update(.{}, 1);
    try std.testing.expectEqual(0, w.time);
    const before = w.burnRate();
    w.choose(1);
    try std.testing.expect(w.rules.contains(.banked_embers));
    try std.testing.expect(w.burnRate() < before);
    w.update(.{}, 0.1);
    try std.testing.expect(w.time > 0);
}

test "a broken hut loses its beds until someone mends it" {
    var w: World = .init(1, .pinehollow);
    const hut = findPad(&w, .hut);
    hut.level = 1;
    hut.broken = mend_time;
    try std.testing.expectEqual(0, w.beds());
    w.player.pos = hut.pos.add(.{ .y = 1.5 });
    for (0..30 * 4) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expectEqual(3, w.beds());
}

test "far relics are out of reach until a lantern or cloak helps" {
    var w: World = .init(1, .pinehollow);
    const site = &w.sites[0];
    try std.testing.expect(!w.canReach(site.pos));
    findPad(&w, .cloak).level = 3;
    try std.testing.expect(w.canReach(site.pos));
    w.player.pos = site.pos;
    for (0..30 * 4) |_| w.update(.{}, 1.0 / 30.0);
    try std.testing.expect(w.has(site.relic));
}
