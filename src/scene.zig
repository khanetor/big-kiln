const std = @import("std");
const rl = @import("raylib");
const game = @import("big_kiln");
const V = game.Vec2;
const M = rl.Matrix;
const C = rl.Color;

pub const ink = rgb(27, 31, 54);
pub const snow = rgb(240, 248, 255);
pub const amber = rgb(255, 196, 72);
pub const teal = rgb(54, 205, 190);
pub const ice = rgb(120, 208, 255);
const ember = rgb(255, 106, 44);
const wood = rgb(176, 108, 58);
const dark_wood = rgb(122, 72, 44);
const pale_wood = rgb(238, 190, 122);
const stone = rgb(150, 162, 184);
const dark_stone = rgb(104, 114, 140);
const plaster = rgb(250, 228, 186);
const roof_red = rgb(228, 88, 60);
const leaf = rgb(76, 172, 66);
const frost_pine = rgb(44, 130, 122);
const clay = rgb(222, 122, 72);
const copper = rgb(196, 108, 56);
const wax = rgb(255, 232, 200);
const gold = rgb(255, 208, 60);

/// Angle the camera looks from, so two sides of every building show.
pub const view_yaw: f32 = 0.62;
const outline_width: f32 = 0.055;

pub fn rgb(r: u8, g: u8, b: u8) C {
    return .{ .r = r, .g = g, .b = b, .a = 255 };
}

pub fn v3(p: V, y: f32) rl.Vector3 {
    return .{ .x = p.x, .y = y, .z = p.y };
}

/// Hats show at a glance what everyone is doing; the HUD uses the same colours.
pub fn jobColor(job: game.Job) C {
    return switch (job) {
        .rest => copper,
        .gather => rgb(98, 200, 84),
        .haul => gold,
        .craft => rgb(112, 150, 236),
        .stoke => rgb(255, 104, 72),
        .mend => rgb(224, 158, 250),
        .sick => rgb(196, 214, 170),
    };
}

pub fn itemColor(i: game.Item) C {
    return switch (i) {
        .log => rgb(206, 128, 70),
        .rock => rgb(150, 162, 184),
        .root => rgb(206, 110, 190),
        .plank => rgb(250, 206, 130),
        .block => ice,
        .soup => rgb(255, 150, 70),
    };
}

const Model = enum { box, ball, cone, tube, plane };
const Look = enum(u8) { outlined, bare, glow, ground, outline, flat };

pub const Scene = struct {
    models: std.EnumArray(Model, rl.Mesh),
    material: rl.Material,
    dark_loc: i32,
    heat_loc: i32,
    grass_loc: i32,
    focus: V = .{},
    reach: V = .{},
    time: f32 = 0,

    pub fn init() !Scene {
        var mat = try rl.loadMaterialDefault();
        errdefer rl.unloadMaterial(mat);
        mat.shader = try rl.loadShaderFromMemory(vertex, fragment);
        mat.shader.locs[@backingInt(rl.ShaderLocationIndex.color_specular)] = rl.getShaderLocation(mat.shader, "style");
        return .{
            .models = .init(.{
                .box = rl.genMeshCube(1, 1, 1),
                .ball = rl.genMeshSphere(0.5, 10, 14),
                .cone = rl.genMeshCone(0.5, 1, 14),
                .tube = rl.genMeshCylinder(0.5, 1, 14),
                .plane = rl.genMeshPlane(1, 1, 1, 1),
            }),
            .material = mat,
            .dark_loc = rl.getShaderLocation(mat.shader, "dark"),
            .heat_loc = rl.getShaderLocation(mat.shader, "heat"),
            .grass_loc = rl.getShaderLocation(mat.shader, "meadowColor"),
        };
    }

    pub fn deinit(s: *Scene) void {
        for (s.models.values) |m| rl.unloadMesh(m);
        // Raylib unloads a material's custom shader with the material.
        rl.unloadMaterial(s.material);
    }

    fn submit(s: *Scene, model: Model, dims: [3]f32, local: M, color: C, look: Look) void {
        const base: f32 = switch (model) {
            .box, .ball, .plane => 0,
            .cone => if (look == .outline) -outline_width else 0,
            .tube => -dims[1] / 2,
        };
        s.material.maps[@backingInt(rl.MaterialMapIndex.albedo)].color = color;
        s.material.maps[@backingInt(rl.MaterialMapIndex.metalness)].color = rgb(@backingInt(look), 0, 0);
        rl.drawMesh(s.models.get(model), s.material, M.scale(dims[0], dims[1], dims[2]).multiply(M.translate(0, base, 0)).multiply(local));
    }

    fn full(s: *Scene, root: M, model: Model, at: [3]f32, rot: [3]f32, dims: [3]f32, color: C, look: Look) void {
        const local = M.rotateXYZ(.{ .x = rot[0], .y = rot[1], .z = rot[2] }).multiply(M.translate(at[0], at[1], at[2])).multiply(root);
        if (look == .outlined) {
            const w = outline_width * 2;
            // Drawing a slightly larger back side first leaves a cartoon outline around the part.
            rl.gl.rlSetCullFace(@backingInt(rl.gl.rlCullMode.rl_cull_face_front));
            s.submit(model, .{ dims[0] + w, dims[1] + w * @as(f32, if (model == .cone) 1.6 else 1), dims[2] + w }, local, color, .outline);
            rl.gl.rlSetCullFace(@backingInt(rl.gl.rlCullMode.rl_cull_face_back));
        }
        s.submit(model, dims, local, color, look);
    }

    fn part(s: *Scene, root: M, model: Model, at: [3]f32, dims: [3]f32, color: C) void {
        s.full(root, model, at, .{ 0, 0, 0 }, dims, color, .outlined);
    }

    fn bare(s: *Scene, root: M, model: Model, at: [3]f32, dims: [3]f32, color: C) void {
        s.full(root, model, at, .{ 0, 0, 0 }, dims, color, .bare);
    }

    fn glow(s: *Scene, root: M, model: Model, at: [3]f32, dims: [3]f32, color: C) void {
        s.full(root, model, at, .{ 0, 0, 0 }, dims, color, .glow);
    }

    fn shadow(s: *Scene, p: V, radius: f32) void {
        s.full(place(p.add(.{ .x = 0.25, .y = 0.1 }), 0), .tube, .{ 0, 0.02, 0 }, .{ 0, 0, 0 }, .{ radius * 2, 0.02, radius * 2 }, rl.fade(ink, 0.26), .flat);
    }

    pub fn draw(s: *Scene, w: *const game.World, cam: rl.Camera3D, time: f32) void {
        const aspect = @as(f32, @floatFromInt(rl.getScreenWidth())) / @as(f32, @floatFromInt(rl.getScreenHeight()));
        s.focus = .{ .x = cam.target.x, .y = cam.target.z };
        s.reach = .{ .x = cam.fovy * aspect / 2 + 3, .y = cam.fovy * 0.64 + 5 };
        s.time = time;
        s.light(w);

        rl.beginMode3D(cam);
        defer rl.endMode3D();
        s.full(M.identity(), .plane, .{ 0, 0, 0 }, .{ 0, 0, 0 }, .{ 260, 1, 260 }, snow, .ground);
        s.meadow(w);
        s.cliffs();
        for (w.nodes) |n| {
            if (s.visible(n.pos)) s.node(n, w.isWarm(n.pos));
        }
        for (w.pads) |p| {
            if (!w.padVisible(p)) continue;
            if (!p.done() and p.broken <= 0 and s.visible(p.pos))
                s.tile(p.pos, if (w.missing(p) != null) dark_stone else if (p.kind == .kiln) amber else teal);
            const spot = game.footprint(p) orelse continue;
            if (!p.built() or !s.visible(spot.pos)) continue;
            const reel = for (w.stations) |st| {
                if (st.rope == p.kind) break st.line_in.reel;
            } else 0;
            s.building(p, spot, w.isWarm(spot.pos), reel);
        }
        s.depot(w);
        for (w.stations) |st| {
            if (w.levelOf(st.kind) > 0 and s.visible(st.pos)) s.station(st, w.levelOf(st.kind));
            if (w.levelOf(st.rope) == 0) continue;
            // Towers stand in the gaps beside the piles and on the outer side of each tray.
            s.ropeway(game.pilePos(st.takes).add(.{ .x = -2 }), st.inPos().add(.{ .x = -1.9 }), st.takes, st.line_in.reel);
            if (st.makes != .soup) s.ropeway(st.outPos().add(.{ .x = 1.9 }), game.pilePos(st.makes).add(.{ .x = 2 }), st.makes, st.line_out.reel);
        }
        for (w.sites) |site| {
            if (!s.visible(site.pos) or site.open()) continue;
            const root = place(site.pos, 0.28);
            s.part(root, .ball, .{ 0, 0.15, 0 }, .{ 2.05, 0.75, 1.6 }, snow);
            s.part(root, .box, .{ 0, 0.46, 0 }, .{ 0.88, 0.43, 0.54 }, dark_wood);
            s.glow(root, .box, .{ 0, 0.57, 0.28 }, .{ 0.21, 0.19 + 0.04 * @sin(time * 5), 0.09 }, gold);
        }
        for (w.folk) |f| {
            if (s.visible(f.pos)) s.folk(f);
        }
        const p = &w.player;
        s.full(place(p.pos, 0), .tube, .{ 0, 0.03, 0 }, .{ 0, 0, 0 }, .{ 2, 0.02, 2 }, rl.fade(teal, 0.5), .flat);
        s.person(.{
            .pos = p.pos,
            .yaw = p.yaw,
            .walk = p.walk,
            .swing = if (p.working) p.swing else null,
            .tool = if (w.nearestNode(p.pos, null, 3)) |n| w.nodes[n].kind else .plank,
            .coat = gold,
            .hat = copper,
            .load = p.load[0..p.count],
            .size = 1.15,
        });
        for (w.nodes) |n| {
            if (s.visible(n.pos)) s.flash(n);
        }
        // Last, because smoke is see-through.
        s.kiln(w);
        for (w.flights) |f| {
            if (f.t >= 1 or !s.visible(f.from)) continue;
            const at = f.from.add(f.to.sub(f.from).mul(f.t));
            const h = f.from_h + (f.to_h - f.from_h) * f.t + @sin(f.t * std.math.pi) * 2.4;
            s.item(place(at, f.t * 7), f.kind, .{ 0, h, 0 }, 1);
        }
    }

    fn light(s: *Scene, w: *const game.World) void {
        var heat: [5]rl.Vector3 = @splat(.{ .x = 0, .y = 0, .z = 0 });
        heat[0].z = w.kilnRadius();
        var n: usize = 1;
        for (w.pads) |p| {
            if (p.kind != .lantern) continue;
            if (p.works()) heat[n] = .{ .x = p.pos.x, .y = p.pos.y, .z = game.lantern_radius };
            n += 1;
        }
        const grass = w.valley.profile().grass;
        rl.setShaderValue(s.material.shader, s.grass_loc, &grass, .vec3);
        const dark = w.darkness();
        rl.setShaderValue(s.material.shader, s.dark_loc, &dark, .float);
        rl.setShaderValueV(s.material.shader, s.heat_loc, &heat, .vec3, heat.len);
    }

    fn visible(s: *const Scene, p: V) bool {
        const d = p.sub(s.focus);
        const across = d.x * @cos(view_yaw) - d.y * @sin(view_yaw);
        const along = d.x * @sin(view_yaw) + d.y * @cos(view_yaw);
        return @abs(across) < s.reach.x and @abs(along) < s.reach.y;
    }

    /// Grass and flowers sprout wherever the heat reaches.
    fn meadow(s: *Scene, w: *const game.World) void {
        var rng: std.Random.DefaultPrng = .init(161);
        const r = rng.random();
        for (0..420) |i| {
            const a = r.float(f32) * std.math.tau;
            const d = 5 + 40 * r.float(f32);
            const size = 0.7 + 0.6 * r.float(f32);
            const p: V = .{ .x = @cos(a) * d, .y = @sin(a) * d };
            if (!s.visible(p) or !w.isWarm(p.mul(1.05))) continue;
            const root = M.scale(size, size, size).multiply(place(p, a));
            if (i % 4 == 0) {
                const petal = ([_]C{ snow, rgb(255, 150, 180), gold })[i / 4 % 3];
                s.bare(root, .tube, .{ 0, 0.15, 0 }, .{ 0.06, 0.3, 0.06 }, leaf);
                s.bare(root, .ball, .{ 0, 0.34, 0 }, .{ 0.3, 0.2, 0.3 }, petal);
            } else for ([_]f32{ -0.16, 0, 0.16 }) |x| {
                s.bare(root, .cone, .{ x, 0, x * x * 4 }, .{ 0.17, 0.42 - @abs(x), 0.17 }, rgb(122, 200, 66));
            }
        }
    }

    fn cliffs(s: *Scene) void {
        for (0..64) |i| {
            const a = @as(f32, @floatFromInt(i)) * std.math.tau / 64;
            const p: V = .{ .x = @cos(a) * 62.5, .y = @sin(a) * 62.5 };
            if (!s.visible(p)) continue;
            const h = 5 + @sin(a * 91) * 1.8;
            s.part(place(p, a), .cone, .{ 0, -0.3, 0 }, .{ 7, h, 7 }, dark_stone);
            s.bare(place(p, a), .cone, .{ 0, h * 0.52, 0 }, .{ 3.5, h * 0.46, 3.5 }, snow);
        }
    }

    /// A star where the tool lands, drawn over whatever would hide it.
    fn flash(s: *Scene, n: game.Node) void {
        const t = (1 - n.shake) / 0.3;
        if (t >= 1) return;
        rl.gl.rlDisableDepthTest();
        defer rl.gl.rlEnableDepthTest();
        const wide = 1.7 * (1 - t) + 0.2;
        const root = M.translate(0, 1.5, 0.2).multiply(place(n.pos, n.fall));
        for (0..3) |i| s.full(root, .box, .{ 0, 0, 0 }, .{ 0, 0, @as(f32, @floatFromInt(i)) * std.math.pi / 3.0 }, .{ wide * 1.2, 0.11, 0.11 }, snow, .glow);
        s.glow(root, .ball, .{ 0, 0, 0 }, .{ wide * 0.28, wide * 0.28, wide * 0.28 }, snow);
    }

    fn node(s: *Scene, n: game.Node, warm: bool) void {
        const a = n.size;
        const hit = 1 - n.shake;
        const chip = switch (n.kind) {
            .log => pale_wood,
            .rock => ice,
            else => dark_wood,
        };
        if (n.shake > 0) s.burst(place(n.pos, 0), 0.9, hit, chip, 10);
        if (n.kind == .root) {
            const root = M.scale(a, a, a).multiply(M.rotateX(@sin(hit * 15) * n.shake * 0.2)).multiply(place(n.pos, n.fall));
            s.part(root, .ball, .{ 0, 0.02, 0 }, .{ 1.7, 0.5, 1.5 }, if (warm) dark_wood else snow);
            if (!n.alive()) return;
            for ([_][2]f32{ .{ -0.35, 0.1 }, .{ 0.35, 0.2 }, .{ 0, -0.3 } }) |at| {
                s.part(root, .ball, .{ at[0], 0.35, at[1] }, .{ 0.55, 0.6, 0.55 }, itemColor(.root));
                for ([_]f32{ -0.5, 0, 0.5 }) |lean| s.full(root, .cone, .{ at[0], 0.55, at[1] }, .{ 0, 0, lean }, .{ 0.2, 0.75, 0.2 }, leaf, .outlined);
            }
            return;
        }
        if (n.kind == .rock) {
            if (!n.alive()) {
                s.part(place(n.pos, a), .ball, .{ 0, 0.05, 0 }, .{ a, 0.4, a * 0.8 }, dark_stone);
                return;
            }
            s.shadow(n.pos, a * 1.25);
            const squash = 1 - n.shake * 0.12;
            const root = M.scale(a / squash, a * squash, a / squash).multiply(place(n.pos, a * 40));
            s.part(root, .ball, .{ 0, 0.55, 0 }, .{ 2.1, 1.7, 1.8 }, stone);
            s.part(root, .ball, .{ 0.75, 0.3, 0.35 }, .{ 1.1, 0.9, 1 }, dark_stone);
            for ([_][2]f32{ .{ -0.35, 0.3 }, .{ 0.25, -0.25 }, .{ 0.15, 0.65 } }, 0..) |at, i| {
                const tall = 0.7 + 0.25 * @as(f32, @floatFromInt(i));
                s.full(root, .cone, .{ at[0], 0.95, at[1] }, .{ at[1] * 0.7, 0, -at[0] * 0.9 }, .{ 0.42, tall, 0.42 }, ice, .outlined);
            }
            if (!warm) s.bare(root, .ball, .{ -0.1, 1.18, -0.2 }, .{ 1.35, 0.5, 1.1 }, snow);
            return;
        }
        s.part(place(n.pos, 0), .tube, .{ 0, 0.2 * a, 0 }, .{ 0.62 * a, 0.5 * a, 0.62 * a }, dark_wood);
        s.bare(place(n.pos, 0), .tube, .{ 0, 0.46 * a, 0 }, .{ 0.46 * a, 0.03, 0.46 * a }, pale_wood);
        const dead = n.deadFor();
        if (!n.alive() and dead > 0.95) return;
        s.shadow(n.pos, a * 1.35);
        // A felled tree tips over, bounces once and shrinks away.
        const drop = @min(1, dead / 0.5);
        const tip = if (n.alive()) @sin(hit * 15) * n.shake * n.shake * 0.3 else drop * drop * 1.5 - @max(0, @sin((dead - 0.5) * 12)) * 0.12;
        const size = a * (if (n.alive()) 1 else std.math.clamp((0.95 - dead) / 0.25, 0.01, 1));
        const root = M.scale(size, size, size).multiply(M.rotateX(tip)).multiply(place(n.pos, n.fall));
        s.part(root, .tube, .{ 0, 0.55, 0 }, .{ 0.5, 1.1, 0.5 }, wood);
        for ([_][3]f32{ .{ 0.85, 2.3, 1.9 }, .{ 1.8, 1.85, 1.7 }, .{ 2.7, 1.35, 1.6 } }, 0..) |tier, i| {
            const green = rl.colorLerp(if (warm) leaf else frost_pine, if (warm) rgb(140, 214, 84) else teal, @as(f32, @floatFromInt(i)) * 0.22);
            s.part(root, .cone, .{ 0, tier[0], 0 }, .{ tier[1], tier[2], tier[1] }, green);
            if (!warm) s.bare(root, .cone, .{ 0, tier[0] + tier[2] * 0.42, 0 }, .{ tier[1] * 0.68, tier[2] * 0.66, tier[1] * 0.68 }, snow);
        }
    }

    /// Debris flying out from a hit; `t` runs from 0 to 1.
    fn burst(s: *Scene, root: M, h: f32, t: f32, color: C, count: usize) void {
        for (0..count) |i| {
            const k: f32 = @floatFromInt(i);
            const a = k * 2.4;
            const far = 0.4 + t * (1.2 + 0.45 * @mod(k, 3));
            const y = h + t * (2.2 + 0.5 * @mod(k, 4)) - t * t * 4;
            const size = 0.3 * (1 - t * 0.7);
            if (y > 0) s.full(root, .box, .{ @cos(a) * far, y, @sin(a) * far }, .{ t * 9 + k, k, t * 7 }, .{ size, size * 0.5, size * 0.8 }, color, .outlined);
        }
    }

    fn building(s: *Scene, p: game.Pad, g: game.Circle, warm: bool, reel: f32) void {
        s.shadow(g.pos, g.radius + 0.35);
        // New buildings and upgrades pop in with a wobble.
        const pop = 1 + 0.35 * @exp(-p.age * 5) * @cos(p.age * 16);
        const root = M.scale(pop, 2 - pop, pop).multiply(place(g.pos, 0));
        switch (p.kind) {
            .hut => s.hut(root, warm, roof_red),
            .infirmary => {
                s.hut(root, warm, rgb(94, 196, 184));
                s.part(root, .box, .{ 0, 2.2, 1.95 }, .{ 1.1, 1.1, 0.16 }, snow);
                for ([_]f32{ -0.17, 0.17 }) |x| s.bare(root, .ball, .{ x, 2.33, 2.04 }, .{ 0.42, 0.42, 0.12 }, roof_red);
                s.full(root, .box, .{ 0, 2.16, 2.04 }, .{ 0, 0, std.math.pi / 4.0 }, .{ 0.42, 0.42, 0.1 }, roof_red, .bare);
            },
            .sawmill => s.sawmill(root, p.level, warm),
            .mason => s.mason(root, p.level),
            .warehouse => s.warehouse(root, p.level),
            .rope_saw, .rope_mason, .rope_food => {
                // The winch: a drum of rope between two timber cheeks, with a flywheel outside.
                s.part(root, .box, .{ 0, 0.18, 0 }, .{ 2.3, 0.36, 1.8 }, stone);
                for ([_]f32{ -0.7, 0.7 }) |x| for ([_]f32{ -0.3, 0.3 }) |k| {
                    s.full(root, .box, .{ x, 1.05, k * 1.1 }, .{ -k * 1.2, 0, 0 }, .{ 0.2, 1.75, 0.22 }, wood, .outlined);
                };
                const drum = M.rotateX(reel).multiply(M.translate(0, 1.6, 0)).multiply(root);
                s.full(drum, .tube, .{ 0, 0, 0 }, .{ 0, 0, std.math.pi / 2.0 }, .{ 0.85, 1.1, 0.85 }, pale_wood, .outlined);
                for ([_]f32{ -0.3, 0, 0.3 }) |x| s.full(drum, .tube, .{ x, 0, 0 }, .{ 0, 0, std.math.pi / 2.0 }, .{ 0.95, 0.08, 0.95 }, dark_wood, .bare);
                s.wheel(drum, .{ 1.02, 0, 0 }, 1.5);
            },
            .kettle => {
                for (0..7) |i| {
                    const a = @as(f32, @floatFromInt(i)) * std.math.tau / 7;
                    s.part(root, .ball, .{ @cos(a) * 1.1, 0.15, @sin(a) * 1.1 }, .{ 0.6, 0.45, 0.6 }, stone);
                }
                s.glow(root, .cone, .{ 0, 0.1, 0 }, .{ 1.3, 0.8, 1.3 }, ember);
                s.part(root, .ball, .{ 0, 1.15, 0 }, .{ 2.1, 1.6, 2.1 }, dark_stone);
                s.part(root, .tube, .{ 0, 1.75, 0 }, .{ 1.9, 0.22, 1.9 }, stone);
                s.glow(root, .tube, .{ 0, 1.86, 0 }, .{ 1.55, 0.06, 1.55 }, amber);
                s.full(root, .tube, .{ 0.4, 2.2, 0 }, .{ 0, 0, -0.5 }, .{ 0.14, 1.5, 0.14 }, wood, .outlined);
                s.smoke(root, 2, 3);
            },
            .lantern => {
                s.part(root, .tube, .{ 0, 0.2, 0 }, .{ 1.1, 0.4, 1.1 }, stone);
                s.part(root, .tube, .{ 0, 1.6, 0 }, .{ 0.3, 2.8, 0.3 }, wood);
                s.part(root, .tube, .{ 0, 2.95, 0 }, .{ 0.95, 0.16, 0.95 }, dark_wood);
                if (p.works()) s.glow(root, .ball, .{ 0, 3.4, 0 }, .{ 0.85, 0.95 + 0.06 * @sin(s.time * 9), 0.85 }, amber) else s.part(root, .ball, .{ 0, 3.4, 0 }, .{ 0.85, 0.85, 0.85 }, dark_stone);
                s.part(root, .cone, .{ 0, 3.75, 0 }, .{ 1.25, 0.75, 1.25 }, copper);
            },
            .pack, .axe, .cloak => s.stall(root, p.kind),
            .kiln => unreachable,
        }
        if (p.age < 0.9) s.burst(root, 0.6, p.age / 0.9, gold, 16);
    }

    fn tile(s: *Scene, p: V, color: C) void {
        const root = place(p, 0);
        s.part(root, .box, .{ 0, 0.03, 0 }, .{ 3.2, 0.1, 3.2 }, dark_wood);
        for ([_]f32{ -0.9, 0, 0.9 }) |x| s.bare(root, .box, .{ x, 0.07, 0 }, .{ 0.8, 0.08, 2.7 }, wood);
        for ([_]f32{ -1.5, 1.5 }) |k| {
            s.bare(root, .box, .{ k, 0.1, 0 }, .{ 0.2, 0.12, 3.2 }, color);
            s.bare(root, .box, .{ 0, 0.1, k }, .{ 3.2, 0.12, 0.2 }, color);
        }
    }

    /// A round candle-shaped hut with its own little flame.
    fn hut(s: *Scene, root: M, warm: bool, roof: C) void {
        s.part(root, .tube, .{ 0, 0.2, 0 }, .{ 3.7, 0.4, 3.7 }, stone);
        s.part(root, .tube, .{ 0, 1.05, 0 }, .{ 3.1, 1.5, 3.1 }, plaster);
        for ([_]f32{ -0.65, 0.65, 1.9, 3.14, 4.4 }) |a| s.part(root, .tube, .{ @sin(a) * 1.52, 1.05, @cos(a) * 1.52 }, .{ 0.3, 1.6, 0.3 }, wood);
        s.part(root, .box, .{ 0, 0.95, 1.5 }, .{ 1, 1.4, 0.3 }, dark_wood);
        s.glow(root, .ball, .{ 0.32, 0.95, 1.66 }, .{ 0.13, 0.13, 0.13 }, gold);
        for ([_]f32{ 1.27, -1.27 }) |a| s.full(root, .box, .{ @sin(a) * 1.5, 1.2, @cos(a) * 1.5 }, .{ 0, a, 0 }, .{ 0.65, 0.65, 0.16 }, amber, .glow);
        s.part(root, .cone, .{ 0, 1.6, 0 }, .{ 4.7, 2.1, 4.7 }, roof);
        s.part(root, .cone, .{ 0, 2.6, 0 }, .{ 2.9, 1.8, 2.9 }, rl.colorLerp(roof, amber, 0.25));
        if (!warm) s.bare(root, .cone, .{ 0, 3.25, 0 }, .{ 2, 1.25, 2 }, snow);
        s.glow(root, .ball, .{ 0, 4.55, 0 }, .{ 0.38, 0.62 + 0.07 * @sin(s.time * 11), 0.38 }, amber);
    }

    fn sawmill(s: *Scene, root: M, level: u8, warm: bool) void {
        s.part(root, .box, .{ 0, 0.15, 0 }, .{ 4, 0.3, 3.2 }, stone);
        s.part(root, .box, .{ 0, 1.1, 0 }, .{ 3.3, 1.7, 2.4 }, dark_wood);
        for (0..4) |i| {
            const y = 0.5 + @as(f32, @floatFromInt(i)) * 0.42;
            for ([_]f32{ -1.2, 1.2 }) |z| s.log(root, .{ 0, y, z }, 0, 3.9, 0.44);
            for ([_]f32{ -1.65, 1.65 }) |x| s.log(root, .{ x, y + 0.1, 0 }, std.math.pi / 2.0, 3, 0.4);
        }
        s.part(root, .box, .{ 0, 0.9, 1.4 }, .{ 0.95, 1.3, 0.3 }, rgb(86, 50, 34));
        for ([_]f32{ -1, 1 }) |side| {
            s.full(root, .box, .{ side * 1.07, 2.75, 0 }, .{ 0, 0, -side * 0.72 }, .{ 2.9, 0.32, 3.7 }, rgb(74, 160, 96), .outlined);
            if (!warm) s.full(root, .box, .{ side * 1, 2.95, 0 }, .{ 0, 0, -side * 0.72 }, .{ 2.2, 0.2, 3.5 }, snow, .bare);
        }
        s.log(root, .{ 0, 3.65, 0 }, std.math.pi / 2.0, 4, 0.34);
        if (level > 1) s.engine(root, level);
    }

    /// Boiler and chimney that mark a station running without hands.
    fn engine(s: *Scene, root: M, level: u8) void {
        s.full(root, .tube, .{ -2.3, 0.75, -0.6 }, .{ std.math.pi / 2.0, 0, 0 }, .{ 1.2, 1.9, 1.2 }, copper, .outlined);
        s.part(root, .tube, .{ -2.3, 1.9, -1 }, .{ 0.4, 1.6, 0.4 }, dark_stone);
        s.glow(root, .ball, .{ -2.3, 0.75, 0.38 }, .{ 0.5, 0.5, 0.2 }, if (level > 2) gold else ember);
        s.smoke(root, 2.7, 3);
    }

    fn mason(s: *Scene, root: M, level: u8) void {
        s.part(root, .tube, .{ 0, 0.5, 0 }, .{ 4, 1, 4 }, dark_stone);
        s.part(root, .tube, .{ 0, 1.3, -0.2 }, .{ 3, 0.9, 3 }, stone);
        s.part(root, .box, .{ 0, 0.8, 1.6 }, .{ 1.3, 1.5, 0.8 }, rgb(70, 60, 74));
        for ([_]f32{ -0.75, 0.75 }) |x| s.part(root, .box, .{ x, 0.85, 2 }, .{ 0.28, 1.7, 0.28 }, wood);
        s.part(root, .box, .{ 0, 1.75, 2 }, .{ 2, 0.3, 0.36 }, wood);
        s.part(root, .tube, .{ -0.7, 2.9, -0.4 }, .{ 0.32, 2.6, 0.32 }, wood);
        s.full(root, .box, .{ 0.4, 4, -0.4 }, .{ 0, 0, 0.12 }, .{ 3, 0.28, 0.32 }, pale_wood, .outlined);
        const sway = @sin(s.time * 1.4) * 0.12;
        s.part(root, .tube, .{ 1.6 + sway * 0.5, 3.5, -0.4 }, .{ 0.07, 1.2, 0.07 }, dark_wood);
        s.part(root, .ball, .{ 1.6 + sway, 2.75, -0.4 }, .{ 0.8, 0.7, 0.8 }, ice);
        if (level > 1) s.engine(root, level);
        for (0..@as(usize, level) * 2) |i| {
            const a = 0.7 + @as(f32, @floatFromInt(i)) * 0.95;
            s.full(root, .cone, .{ @sin(a) * 1.9, 0.6, @cos(a) * 1.9 }, .{ @cos(a) * 0.4, 0, -@sin(a) * 0.4 }, .{ 0.6, 1.3, 0.6 }, ice, .outlined);
        }
    }

    /// An open store under a striped awning.
    fn warehouse(s: *Scene, root: M, level: u8) void {
        s.part(root, .box, .{ 0, 0.12, 0 }, .{ 4, 0.24, 3.4 }, pale_wood);
        for ([_][2]f32{ .{ -1.7, -1.3 }, .{ 1.7, -1.3 }, .{ -1.7, 1.3 }, .{ 1.7, 1.3 } }) |c| s.part(root, .tube, .{ c[0], 1.4, c[1] }, .{ 0.32, 2.6, 0.32 }, wood);
        s.part(root, .box, .{ 0, 0.85, -0.5 }, .{ 2.2, 0.25, 1.1 }, wood);
        for ([_]f32{ -0.85, 0.85 }) |x| s.part(root, .box, .{ x, 0.5, -0.5 }, .{ 0.25, 0.6, 0.9 }, dark_wood);
        s.full(root, .tube, .{ 0.2, 1.15, -0.4 }, .{ 0, 0.5, 1.57 }, .{ 0.13, 1.1, 0.13 }, pale_wood, .outlined);
        s.part(root, .box, .{ 0.68, 1.2, -0.65 }, .{ 0.32, 0.36, 0.6 }, stone);
        s.part(root, .box, .{ -1.1, 0.6, 1 }, .{ 0.8, 0.75, 0.8 }, copper);
        for (0..6) |i| {
            const x = (@as(f32, @floatFromInt(i)) - 2.5) * 0.75;
            s.full(root, .box, .{ x, 2.95, 0 }, .{ 0.2, 0, 0 }, .{ 0.75, 0.26, 4 }, if (i % 2 == 0) gold else snow, .outlined);
        }
        for (0..level) |i| {
            const x = (@as(f32, @floatFromInt(i)) - 1) * 1.7;
            s.part(root, .tube, .{ x, 3.6, -1.3 }, .{ 0.12, 1.6, 0.12 }, dark_wood);
            s.part(root, .box, .{ x + 0.45, 4.1 + 0.05 * @sin(s.time * 5), -1.3 }, .{ 0.8, 0.5, 0.08 }, roof_red);
        }
    }

    fn stall(s: *Scene, root: M, kind: game.PadKind) void {
        const cloth = switch (kind) {
            .pack => rgb(232, 142, 60),
            .axe => rgb(96, 142, 226),
            else => rgb(176, 104, 212),
        };
        s.part(root, .box, .{ 0, 0.5, 0 }, .{ 2, 0.9, 1.1 }, wood);
        for ([_]f32{ -0.9, 0.9 }) |x| s.part(root, .tube, .{ x, 1.3, -0.4 }, .{ 0.18, 2.3, 0.18 }, dark_wood);
        for (0..4) |i| {
            const x = (@as(f32, @floatFromInt(i)) - 1.5) * 0.62;
            s.full(root, .box, .{ x, 2.45, -0.1 }, .{ 0.35, 0, 0 }, .{ 0.62, 0.18, 1.5 }, if (i % 2 == 0) cloth else snow, .outlined);
        }
        const top = M.rotateY(s.time).multiply(M.translate(0, 1.35 + 0.08 * @sin(s.time * 3), 0.25)).multiply(root);
        switch (kind) {
            .pack => {
                s.part(top, .box, .{ 0, 0, 0 }, .{ 0.65, 0.7, 0.45 }, copper);
                s.part(top, .box, .{ 0, 0.2, 0.2 }, .{ 0.5, 0.25, 0.2 }, pale_wood);
            },
            .axe => {
                s.part(top, .tube, .{ 0, 0, 0 }, .{ 0.12, 1, 0.12 }, dark_wood);
                s.part(top, .box, .{ 0.18, 0.32, 0 }, .{ 0.5, 0.36, 0.12 }, ice);
            },
            else => s.part(top, .cone, .{ 0, -0.4, 0 }, .{ 0.8, 0.9, 0.8 }, cloth),
        }
    }

    fn kiln(s: *Scene, w: *const game.World) void {
        if (!s.visible(.{})) return;
        const level: f32 = @floatFromInt(w.kiln().level);
        const pop = 1 + 0.2 * @exp(-w.kiln().age * 5) * @cos(w.kiln().age * 16);
        const root = M.scale(pop, 2 - pop, pop).multiply(place(.{}, 0));
        const height = 2.5 + level * 0.45;
        s.shadow(.{}, 3.3);
        for (0..12) |i| {
            const a = @as(f32, @floatFromInt(i)) * std.math.tau / 12;
            s.full(root, .box, .{ @sin(a) * 2.5, 0.25, @cos(a) * 2.5 }, .{ 0, a, 0 }, .{ 1.25, 0.6, 0.7 }, if (i % 2 == 0) stone else dark_stone, .outlined);
        }
        s.part(root, .ball, .{ 0, 0.4, 0 }, .{ 4.7, height * 2, 4.7 }, clay);
        // One gold band per kiln level.
        for (0..w.kiln().level) |i| {
            const y = 0.9 + (height - 1.2) * (@as(f32, @floatFromInt(i)) + 0.5) / 5;
            const up = y / height;
            const wide = 4.7 * @sqrt(1 - up * up) + 0.14;
            s.part(root, .tube, .{ 0, 0.4 + y, 0 }, .{ wide, 0.16, wide }, gold);
        }
        s.part(root, .tube, .{ 0, height + 0.6, 0 }, .{ 1.2, 0.9, 1.2 }, copper);
        s.part(root, .tube, .{ 0, height + 1.1, 0 }, .{ 1.6, 0.26, 1.6 }, stone);
        for ([_]f32{ 0, std.math.pi / 2.0 }) |a| s.mouth(M.rotateY(a).multiply(root), w.fuel / w.maxFuel());
        if (w.fuel > 0) s.smoke(root, height + 1.3, 6);
        if (w.kiln().age < 0.9 and w.time > 1) s.burst(root, 2.5, w.kiln().age / 0.9, gold, 20);
    }

    fn mouth(s: *Scene, root: M, fuel: f32) void {
        s.part(root, .box, .{ 0, 0.95, 1.85 }, .{ 2.1, 1.6, 1 }, stone);
        s.part(root, .box, .{ 0, 1.85, 1.95 }, .{ 2.4, 0.32, 1.2 }, dark_stone);
        s.bare(root, .box, .{ 0, 0.85, 2.1 }, .{ 1.5, 1.2, 0.6 }, if (fuel > 0) rgb(120, 34, 22) else ink);
        if (fuel <= 0) return;
        for (0..4) |i| {
            const k: f32 = @floatFromInt(i);
            const tall = (0.7 + 0.16 * @sin(s.time * 10 + k * 7)) * (0.55 + 0.6 * fuel);
            s.glow(root, .cone, .{ (k - 1.5) * 0.36, 0.3, 2.42 }, .{ 0.5, tall * 1.5, 0.3 }, ember);
            s.glow(root, .cone, .{ (k - 1.5) * 0.34, 0.3, 2.5 }, .{ 0.3, tall, 0.3 }, amber);
        }
    }

    fn smoke(s: *Scene, root: M, h: f32, count: usize) void {
        for (0..count) |i| {
            const t = @mod(s.time * 0.4 + @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(count)), 1);
            const size = 0.4 + t * 1.1;
            s.full(root, .ball, .{ t * t * 1.8, h + t * 3.6, -t * 0.6 }, .{ 0, 0, 0 }, .{ size, size, size }, rl.fade(snow, (1 - t) * 0.75), .bare);
        }
    }

    fn depot(s: *Scene, w: *const game.World) void {
        if (w.levelOf(.warehouse) == 0) return;
        if (s.visible(game.drop_pos)) s.tile(game.drop_pos, snow);
        for ([_]game.Item{ .log, .rock, .root, .plank, .block }) |r| {
            const pos = game.pilePos(r);
            if (!s.visible(pos)) continue;
            const root = place(pos, 0);
            s.part(root, .box, .{ 0, 0.1, 0 }, .{ 2.9, 0.2, 2.6 }, pale_wood);
            for ([_]f32{ -1.45, 1.45 }) |x| s.part(root, .box, .{ x, 0.4, 0 }, .{ 0.16, 0.8, 2.6 }, wood);
            s.stack(root, r, @min(27, (w.stock.get(r) + 1) / 2));
        }
    }

    /// Goods piled three by three on a pallet or tray.
    fn stack(s: *Scene, root: M, i: game.Item, count: usize) void {
        for (0..count) |n| {
            const x: f32 = @floatFromInt(n % 3);
            const z: f32 = @floatFromInt(n / 3 % 3);
            const y = 0.4 + @as(f32, @floatFromInt(n / 9)) * 0.36;
            s.item(root, i, .{ (x - 1) * 0.82, y, (z - 1) * 0.72 }, 0.85);
        }
    }

    fn station(s: *Scene, st: game.Station, level: u8) void {
        for ([_]V{ st.inPos(), st.outPos() }, [_]game.Item{ st.takes, st.makes }, [_]u16{ st.in, st.out }, [_]C{ teal, gold }) |at, i, count, rim| {
            const root = place(at, 0);
            s.part(root, .box, .{ 0, 0.12, 0 }, .{ 2.7, 0.24, 2.4 }, wood);
            for ([_]f32{ -1.25, 1.25 }) |z| s.bare(root, .box, .{ 0, 0.26, z * 0.92 }, .{ 2.7, 0.12, 0.14 }, rim);
            s.stack(root, i, count);
        }
        const bench = place(st.benchPos(), 0);
        if (st.kind == .kettle) return;
        s.part(bench, .box, .{ 0, 0.55, -0.75 }, .{ 2.2, 0.9, 0.7 }, pale_wood);
        const spin = if (st.running) s.time * 12 else 0;
        const blade = M.rotateZ(spin).multiply(M.translate(0, 1.05, -0.75)).multiply(bench);
        if (st.kind == .sawmill) {
            s.full(blade, .tube, .{ 0, 0, 0 }, .{ std.math.pi / 2.0, 0, 0 }, .{ 1.15, 0.12, 1.15 }, snow, .outlined);
            for (0..6) |i| {
                const a = @as(f32, @floatFromInt(i)) * std.math.tau / 6;
                s.full(blade, .cone, .{ @cos(a) * 0.5, @sin(a) * 0.5, 0 }, .{ 0, 0, a - std.math.pi / 2.0 }, .{ 0.24, 0.26, 0.12 }, stone, .outlined);
            }
        } else s.item(bench, .block, .{ 0, 1.2, -0.75 }, 1.2);
        if (st.running) s.burst(bench, 1.1, @mod(s.time * 2.2, 1), itemColor(st.makes), 5);
        // A pulsing ring calls for someone to work the bench.
        if (level > 1 or st.running or !st.canWork(1)) return;
        const wide = 1.9 + 0.25 * @sin(s.time * 5);
        s.full(bench, .tube, .{ 0, 0.04, 0.15 }, .{ 0, 0, 0 }, .{ wide, 0.02, wide }, rl.fade(amber, 0.7), .flat);
    }

    /// Spoked wheel turning around its parent's x axis.
    fn wheel(s: *Scene, root: M, at: [3]f32, size: f32) void {
        const flat = std.math.pi / 2.0;
        s.full(root, .tube, at, .{ 0, 0, flat }, .{ size, 0.16, size }, copper, .outlined);
        s.full(root, .tube, at, .{ 0, 0, flat }, .{ size * 0.72, 0.18, size * 0.72 }, dark_wood, .bare);
        for (0..3) |i| s.full(root, .box, at, .{ @as(f32, @floatFromInt(i)) * std.math.pi / 3.0, 0, 0 }, .{ 0.2, size * 0.9, size * 0.12 }, copper, .bare);
        s.full(root, .tube, at, .{ 0, 0, flat }, .{ size * 0.26, 0.3, size * 0.26 }, gold, .bare);
    }

    /// A loop of cable between two towers: full baskets ride out, empty ones come back.
    fn ropeway(s: *Scene, from: V, to: V, i: game.Item, reel: f32) void {
        const span = to.sub(from);
        const len = span.len();
        const root = place(from, std.math.atan2(span.x, span.y));
        // Longer lines hang from taller towers, which keeps crossing cables apart.
        const high = 3.3 + len * 0.1;
        for ([_]f32{ 0, len }) |z| s.tower(root, z, high, i, reel);

        const lane = 0.5;
        const pieces = 14;
        for (0..pieces) |n| {
            const z0 = len * @as(f32, @floatFromInt(n)) / pieces;
            const z1 = z0 + len / pieces;
            const y0 = cableHeight(z0 / len, len, high);
            const y1 = cableHeight(z1 / len, len, high);
            const piece = @sqrt((z1 - z0) * (z1 - z0) + (y1 - y0) * (y1 - y0)) + 0.03;
            for ([_]f32{ -lane, lane }) |x| {
                s.full(root, .tube, .{ x, (y0 + y1) / 2, (z0 + z1) / 2 }, .{ std.math.atan2(z1 - z0, y1 - y0), 0, 0 }, .{ 0.075, piece, 0.075 }, ink, .bare);
            }
        }

        const count: usize = @intFromFloat(@max(1, @round(len / 8)));
        for (0..count) |n| {
            const slot = @as(f32, @floatFromInt(n)) / @as(f32, @floatFromInt(count));
            const t = @mod(reel / len + slot, 1);
            // Baskets fill as they leave and tip out as they arrive.
            const fill = std.math.clamp(@min(t, 1 - t) * len / 0.9 - 0.4, 0, 1);
            s.basket(root, .{ lane, cableHeight(t, len, high), t * len }, i, fill, t * 40);
            const back = @mod(1 - t + 0.5 / @as(f32, @floatFromInt(count)), 1);
            s.basket(root, .{ -lane, cableHeight(back, len, high), back * len }, i, 0, back * 40);
            for ([_]f32{ t, back }) |at| s.shadow(from.add(span.mul(at)), 0.36);
        }
    }

    fn tower(s: *Scene, root: M, z: f32, high: f32, i: game.Item, reel: f32) void {
        const lean = 0.42 / high;
        for ([_]f32{ -1, 1 }) |k| {
            s.part(root, .box, .{ k * 0.56, 0.12, z }, .{ 0.5, 0.26, 0.5 }, stone);
            s.full(root, .box, .{ k * 0.36, high / 2, z }, .{ 0, 0, k * lean }, .{ 0.2, high, 0.22 }, wood, .outlined);
        }
        for ([_]f32{ 0.3, 0.62 }) |h| s.part(root, .box, .{ 0, high * h, z }, .{ 1.05 - 0.5 * h, 0.14, 0.16 }, dark_wood);
        s.part(root, .box, .{ 0, high + 0.12, z }, .{ 1.7, 0.2, 0.3 }, wood);
        for ([_]f32{ -1, 1 }) |k| {
            const spin = M.rotateX(k * reel / 0.32).multiply(M.translate(k * 0.5, high - 0.24, z)).multiply(root);
            s.wheel(spin, .{ 0, 0, 0 }, 0.64);
        }
        // A pennant in the colour of the goods tells the lines apart.
        s.part(root, .tube, .{ 0, high + 0.65, z }, .{ 0.09, 1, 0.09 }, dark_wood);
        const wave = @sin(s.time * 4 + high) * 0.25;
        s.full(root, .cone, .{ 0.05, high + 0.95, z }, .{ 0, wave, -std.math.pi / 2.0 }, .{ 0.42, 0.85, 0.12 }, itemColor(i), .outlined);
    }

    fn basket(s: *Scene, root: M, at: [3]f32, i: game.Item, fill: f32, phase: f32) void {
        const hang = M.rotateX(@sin(phase) * 0.09).multiply(M.rotateZ(@sin(s.time * 1.7 + phase) * 0.06)).multiply(M.translate(at[0], at[1], at[2])).multiply(root);
        s.part(hang, .box, .{ 0, 0.02, 0 }, .{ 0.16, 0.18, 0.34 }, dark_stone);
        s.part(hang, .tube, .{ 0, -0.3, 0 }, .{ 0.07, 0.5, 0.07 }, dark_stone);
        for ([_]f32{ -1, 1 }) |k| s.full(hang, .tube, .{ 0, -0.7, k * 0.19 }, .{ -k * 0.75, 0, 0 }, .{ 0.06, 0.56, 0.06 }, dark_stone, .bare);
        s.part(hang, .tube, .{ 0, -1.08, 0 }, .{ 0.74, 0.4, 0.74 }, wood);
        s.bare(hang, .tube, .{ 0, -1.12, 0 }, .{ 0.78, 0.07, 0.78 }, dark_wood);
        s.part(hang, .tube, .{ 0, -0.88, 0 }, .{ 0.84, 0.1, 0.84 }, itemColor(i));
        s.bare(hang, .tube, .{ 0, -0.83, 0 }, .{ 0.66, 0.02, 0.66 }, ink);
        if (fill < 0.1) return;
        s.item(hang, i, .{ -0.1, -0.76, 0.08 }, 0.72 * fill);
        s.item(hang, i, .{ 0.1, -0.62, -0.08 }, 0.66 * fill);
    }

    fn log(s: *Scene, root: M, at: [3]f32, yaw: f32, len: f32, thick: f32) void {
        const turned = M.rotateZ(std.math.pi / 2.0).multiply(M.rotateY(yaw)).multiply(M.translate(at[0], at[1], at[2])).multiply(root);
        s.part(turned, .tube, .{ 0, 0, 0 }, .{ thick, len, thick }, wood);
        s.bare(turned, .tube, .{ 0, 0, 0 }, .{ thick * 0.72, len + 0.06, thick * 0.72 }, pale_wood);
    }

    fn item(s: *Scene, root: M, i: game.Item, at: [3]f32, size: f32) void {
        switch (i) {
            .log => s.log(root, at, 0, size * 0.95, size * 0.32),
            .rock => s.part(root, .ball, at, .{ size * 0.66, size * 0.5, size * 0.58 }, stone),
            .root => {
                s.part(root, .ball, at, .{ size * 0.5, size * 0.44, size * 0.5 }, itemColor(.root));
                s.part(root, .cone, .{ at[0], at[1] + size * 0.16, at[2] }, .{ size * 0.2, size * 0.34, size * 0.2 }, leaf);
            },
            .plank => s.part(root, .box, at, .{ size * 0.95, size * 0.16, size * 0.42 }, itemColor(.plank)),
            .block => s.part(root, .box, at, .{ size * 0.62, size * 0.36, size * 0.5 }, ice),
            .soup => {
                s.part(root, .ball, at, .{ size * 0.6, size * 0.4, size * 0.6 }, dark_wood);
                s.glow(root, .tube, .{ at[0], at[1] + size * 0.14, at[2] }, .{ size * 0.5, size * 0.06, size * 0.5 }, itemColor(.soup));
            },
        }
    }

    fn folk(s: *Scene, f: game.Folk) void {
        const coats = [_]C{ rgb(72, 176, 216), rgb(232, 104, 128), rgb(150, 122, 226), rgb(112, 196, 112), rgb(240, 150, 84) };
        const load: [8]game.Item = @splat(f.kind);
        s.person(.{
            .pos = f.pos,
            .yaw = f.yaw,
            .walk = f.walk,
            .swing = if (f.working) f.timer else null,
            .tool = if (f.job == .craft) .plank else f.kind,
            .coat = if (f.frozen) rgb(142, 178, 214) else coats[f.tint % coats.len],
            .hat = if (f.frozen) rgb(112, 148, 190) else jobColor(f.job),
            .lit = !f.frozen,
            .load = load[0..f.carrying],
        });
        if (!f.frozen) return;
        const left = 1 - f.thaw / game.thaw_time;
        const shiver = if (f.thaw > 0) @sin(s.time * 50) * 0.04 else 0;
        const root = place(f.pos.add(.{ .x = shiver }), 0.5);
        s.full(root, .box, .{ 0, 0.25 + 1.3 * left, 0 }, .{ 0, 0, 0 }, .{ 1.9, 0.3 + 2.6 * left, 1.9 }, rl.fade(ice, 0.5), .bare);
        s.part(root, .box, .{ 0, 0.15, 0 }, .{ 2.1, 0.35, 2.1 }, ice);
    }

    const Pose = struct {
        pos: V,
        yaw: f32,
        walk: f32,
        /// Progress through a tool swing, landing at 1; null when hands are free.
        swing: ?f32,
        /// What is being worked, which decides the tool in hand.
        tool: game.Item,
        coat: C,
        hat: C,
        lit: bool = true,
        load: []const game.Item,
        size: f32 = 1,
    };

    fn person(s: *Scene, p: Pose) void {
        s.shadow(p.pos, 0.75 * p.size);
        const stride = @sin(p.walk);
        const lean: f32 = if (p.swing) |t| leanAt(t) else 0;
        const root = M.scale(p.size, p.size, p.size).multiply(place(p.pos, p.yaw));
        for ([_]f32{ -1, 1 }) |k| s.part(root, .ball, .{ k * 0.27, 0.16 + @max(0, stride * k) * 0.18, stride * k * 0.32 }, .{ 0.42, 0.36, 0.58 }, dark_wood);
        const body = M.rotateX(lean).multiply(M.translate(0, 0.12 + @abs(stride) * 0.09, 0)).multiply(root);
        s.part(body, .cone, .{ 0, 0.1, 0 }, .{ 1.35, 1.9, 1.2 }, p.coat);
        s.part(body, .tube, .{ 0, 1.2, 0 }, .{ 0.82, 0.24, 0.78 }, snow);
        s.part(body, .ball, .{ 0, 1.72, 0.02 }, .{ 1.08, 1, 1 }, wax);
        for ([_]f32{ -0.2, 0.2 }) |x| s.bare(body, .ball, .{ x, 1.72, 0.48 }, .{ 0.14, 0.22, 0.1 }, ink);
        s.bare(body, .ball, .{ 0, 1.6, 0.52 }, .{ 0.18, 0.14, 0.16 }, rgb(255, 160, 130));
        s.part(body, .tube, .{ 0, 2.06, 0 }, .{ 1.28, 0.16, 1.24 }, p.hat);
        s.part(body, .cone, .{ 0, 2.1, 0 }, .{ 0.98, 0.85, 0.98 }, p.hat);
        if (p.lit) s.glow(body, .ball, .{ 0, 3.08, 0 }, .{ 0.3, 0.52 + 0.08 * @sin(s.time * 13 + p.pos.x), 0.3 }, amber);

        for ([_]f32{ -1, 1 }) |k| {
            const angle = if (p.swing) |t| swingAt(t) else stride * k * 0.6;
            const inward: f32 = if (p.swing != null) -k * 0.42 else k * 0.25;
            const arm = M.rotateZ(inward).multiply(M.rotateX(angle)).multiply(M.translate(k * 0.48, 1.18, 0.08)).multiply(body);
            s.part(arm, .tube, .{ 0, -0.3, 0 }, .{ 0.3, 0.62, 0.3 }, p.coat);
            s.part(arm, .ball, .{ 0, -0.66, 0 }, .{ 0.32, 0.32, 0.32 }, wax);
        }
        if (p.swing) |t| {
            s.tool(M.scale(1.3, 0.88, 1.3).multiply(M.rotateX(swingAt(t))).multiply(M.translate(0, 1.18, 0.08)).multiply(body), p.tool);
            // A bright smear trails the tool head through the fast part of the swing.
            if (t > 0.72) for (1..5) |i| {
                const k: f32 = @floatFromInt(i);
                const behind = M.rotateX(swingAt(@max(0.7, t - k * 0.035))).multiply(M.translate(0, 1.18, 0.08)).multiply(body);
                s.full(behind, .box, .{ 0, -1.55, -0.3 }, .{ 0, 0, 0 }, .{ 0.12, 0.75, 0.8 }, rl.fade(snow, 0.7 - k * 0.12), .flat);
            };
        }

        if (p.load.len > 0) s.part(body, .box, .{ 0, 0.85, -0.62 }, .{ 0.95, 0.16, 0.6 }, dark_wood);
        for (p.load, 0..) |r, i| {
            const y = 1.08 + @as(f32, @floatFromInt(i)) * 0.25;
            // The stack sways more towards the top.
            const sway = @sin(p.walk + y) * 0.02 * @as(f32, @floatFromInt(i));
            s.item(body, r, .{ sway, y, -0.68 }, 1);
        }
    }

    fn tool(s: *Scene, grip: M, kind: game.Item) void {
        s.part(grip, .tube, .{ 0, -1.15, 0 }, .{ 0.15, 1.6, 0.15 }, pale_wood);
        switch (kind) {
            .log => {
                s.part(grip, .box, .{ 0, -1.75, -0.18 }, .{ 0.2, 0.42, 0.6 }, dark_stone);
                s.part(grip, .box, .{ 0, -1.75, -0.55 }, .{ 0.12, 0.72, 0.24 }, snow);
            },
            .rock => for ([_]f32{ -1, 1 }) |k| {
                s.full(grip, .cone, .{ 0, -1.8, 0 }, .{ k * std.math.pi / 2.0 + 0.2 * k, 0, 0 }, .{ 0.28, 0.85, 0.28 }, stone, .outlined);
            },
            .root => s.part(grip, .box, .{ 0, -2.05, 0 }, .{ 0.5, 0.65, 0.12 }, stone),
            else => s.part(grip, .box, .{ 0, -1.7, 0 }, .{ 0.42, 0.42, 0.8 }, dark_stone),
        }
    }
};

/// Cables sag most in the middle; `t` runs from 0 to 1 along the line.
fn cableHeight(t: f32, len: f32, high: f32) f32 {
    return high - len * 0.14 * t * (1 - t);
}

fn place(p: V, yaw: f32) M {
    return M.rotateY(yaw).multiply(M.translate(p.x, 0, p.y));
}

/// Arm angle over one swing: haul the tool overhead, hang there, then slam it down.
fn swingAt(t: f32) f32 {
    const low = -1.2;
    const high = -3.5;
    if (t < 0.45) {
        const k = t / 0.45;
        return low + (high - low) * k * k * (3 - 2 * k);
    }
    if (t < 0.72) return high - 0.12 * (t - 0.45) / 0.27;
    const k = (t - 0.72) / 0.28;
    return high - 0.12 + (low - high + 0.12) * k * k;
}

/// The whole body rocks back with the wind-up and throws itself into the blow.
fn leanAt(t: f32) f32 {
    if (t < 0.45) return 0.38 - 0.62 * t / 0.45;
    if (t < 0.72) return -0.24;
    const k = (t - 0.72) / 0.28;
    return -0.24 + 0.62 * k * k;
}

test "a tool swing is one continuous motion" {
    var t: f32 = 0;
    while (t < 1) : (t += 0.001) {
        try std.testing.expect(@abs(swingAt(t + 0.001) - swingAt(t)) < 0.05);
        try std.testing.expect(@abs(leanAt(t + 0.001) - leanAt(t)) < 0.05);
    }
    try std.testing.expectApproxEqAbs(swingAt(0), swingAt(1), 0.001);
    try std.testing.expectApproxEqAbs(leanAt(0), leanAt(1), 0.001);
}

const vertex =
    \\#version 330
    \\in vec3 vertexPosition;
    \\in vec3 vertexNormal;
    \\uniform mat4 mvp;
    \\uniform mat4 matModel;
    \\uniform mat4 matNormal;
    \\out vec3 normal;
    \\out vec3 world;
    \\void main() {
    \\    normal = mat3(matNormal) * vertexNormal;
    \\    world = (matModel * vec4(vertexPosition, 1.0)).xyz;
    \\    gl_Position = mvp * vec4(vertexPosition, 1.0);
    \\}
;

const fragment =
    \\#version 330
    \\in vec3 normal;
    \\in vec3 world;
    \\uniform vec4 colDiffuse;
    \\uniform vec4 style;
    \\uniform float dark;
    \\uniform vec3 heat[5];
    \\uniform vec3 meadowColor;
    \\out vec4 color;
    \\
    \\float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
    \\float noise(vec2 p) {
    \\    vec2 i = floor(p), f = fract(p);
    \\    f = f * f * (3.0 - 2.0 * f);
    \\    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
    \\}
    \\
    \\vec3 ground(vec2 p, float thaw) {
    \\    float soft = noise(p * 0.22), fine = noise(p * 1.3);
    \\    vec3 snow = mix(vec3(0.80, 0.90, 0.99), vec3(0.95, 0.98, 1.0), smoothstep(0.35, 0.65, soft + fine * 0.25));
    \\    vec3 grass = mix(meadowColor * 0.93, meadowColor * 1.09, step(0.5, soft * 0.7 + fine * 0.3));
    \\    vec3 dirt = mix(vec3(0.80, 0.61, 0.38), vec3(0.88, 0.70, 0.46), step(0.5, fine));
    \\    float edge = thaw + (fine - 0.5) * 1.6 + (soft - 0.5) * 2.0;
    \\    grass = mix(dirt, grass, smoothstep(5.1, 5.3, length(p) + (fine - 0.5) * 1.8));
    \\    vec3 c = mix(snow, vec3(0.62, 0.76, 0.93), smoothstep(-0.55, -0.5, edge));
    \\    c = mix(c, vec3(0.60, 0.50, 0.32), smoothstep(-0.12, -0.07, edge));
    \\    return mix(c, grass, smoothstep(0.55, 0.6, edge));
    \\}
    \\
    \\void main() {
    \\    int look = int(style.x * 255.0 + 0.5);
    \\    float thaw = -100.0, fire = 0.0;
    \\    for (int i = 0; i < 5; i++) {
    \\        if (heat[i].z <= 0.0) continue;
    \\        float d = distance(world.xz, heat[i].xy);
    \\        thaw = max(thaw, heat[i].z - d);
    \\        fire = max(fire, 1.0 - smoothstep(0.1, 1.12, d / heat[i].z));
    \\    }
    \\    vec3 c = colDiffuse.rgb;
    \\    if (look == 3) c = ground(world.xz, thaw);
    \\    if (look == 4) c = c * 0.26 + vec3(0.02, 0.02, 0.05);
    \\    if (look < 2) {
    \\        vec3 n = normalize(normal);
    \\        float sun = dot(n, normalize(vec3(-0.35, 1.0, 0.75)));
    \\        c *= 0.70 + 0.20 * smoothstep(0.08, 0.16, sun) + 0.14 * smoothstep(0.66, 0.74, sun);
    \\    }
    \\    vec3 night = mix(vec3(0.34, 0.42, 0.80), vec3(1.10, 0.84, 0.62), fire);
    \\    if (look != 2) c *= mix(vec3(1.0), night, dark);
    \\    color = vec4(c, colDiffuse.a);
    \\}
;
