const std = @import("std");
const rl = @import("raylib");
const game = @import("whiteout_survival");
const V = game.Vec2;
const M = rl.Matrix;
const C = rl.Color;

pub const ink = rgb(15, 30, 47);
pub const snow = rgb(220, 237, 242);
pub const amber = rgb(255, 190, 102);
pub const teal = rgb(99, 220, 212);
pub const ice = rgb(144, 216, 249);
const wood = rgb(130, 79, 53);
const pine = rgb(40, 88, 93);
const slate = rgb(105, 132, 152);
const clay = rgb(196, 112, 78);
const copper = rgb(176, 98, 58);
const wax = rgb(250, 232, 205);
const ember = rgb(248, 108, 52);

pub fn rgb(r: u8, g: u8, b: u8) C {
    return .{ .r = r, .g = g, .b = b, .a = 255 };
}

pub fn v3(p: V, y: f32) rl.Vector3 {
    return .{ .x = p.x, .y = y, .z = p.y };
}

pub const Scene = struct {
    box_mesh: rl.Mesh,
    gem_mesh: rl.Mesh,
    cone_mesh: rl.Mesh,
    material: rl.Material,
    dark: f32 = 0,
    focus: V = .{},
    time: f32 = 0,

    pub fn init() !Scene {
        var mat = try rl.loadMaterialDefault();
        errdefer rl.unloadMaterial(mat);
        mat.shader = try rl.loadShaderFromMemory(vertex, fragment);
        return .{
            .box_mesh = rl.genMeshCube(1, 1, 1),
            .gem_mesh = rl.genMeshSphere(0.5, 4, 7),
            .cone_mesh = rl.genMeshCone(0.5, 1, 8),
            .material = mat,
        };
    }

    pub fn deinit(s: *Scene) void {
        rl.unloadMesh(s.box_mesh);
        rl.unloadMesh(s.gem_mesh);
        rl.unloadMesh(s.cone_mesh);
        // Raylib unloads a material's custom shader with the material.
        rl.unloadMaterial(s.material);
    }

    fn tint(s: *const Scene, c: C) C {
        // Firelight is its own light source, so night must not dim it.
        if (std.meta.eql(c, amber) or std.meta.eql(c, ember)) return c;
        return rl.colorLerp(c, rgb(c.r / 3, c.g / 2, @intCast(@as(u16, c.b) * 3 / 4)), s.dark * 0.73);
    }

    fn mesh(s: *Scene, model: rl.Mesh, pos: rl.Vector3, dims: rl.Vector3, rot: rl.Vector3, color: C) void {
        // drawMesh skips the batch, so flush the ground first or see-through meshes blend with nothing.
        if (color.a < 255) rl.gl.rlDrawRenderBatchActive();
        const transform = M.scale(dims.x, dims.y, dims.z).multiply(M.rotateXYZ(rot)).multiply(M.translate(pos.x, pos.y, pos.z));
        s.material.maps[0].color = color;
        rl.drawMesh(model, s.material, transform);
    }

    fn box(s: *Scene, p: V, h: f32, x: f32, y: f32, z: f32, yaw: f32, c: C) void {
        s.mesh(s.box_mesh, v3(p, h), .{ .x = x, .y = y, .z = z }, .{ .x = 0, .y = yaw, .z = 0 }, s.tint(c));
    }

    fn gem(s: *Scene, p: V, h: f32, x: f32, y: f32, z: f32, c: C) void {
        s.mesh(s.gem_mesh, v3(p, h), .{ .x = x, .y = y, .z = z }, .{ .x = 0, .y = 0.22, .z = 0 }, c);
    }

    fn cone(s: *Scene, p: V, h: f32, width: f32, height: f32, c: C) void {
        s.mesh(s.cone_mesh, v3(p, h), .{ .x = width, .y = height, .z = width }, .{ .x = 0, .y = 0, .z = 0 }, s.tint(c));
    }

    pub fn draw(s: *Scene, w: *const game.World, cam: rl.Camera3D, time: f32) void {
        s.dark = w.darkness();
        s.focus = .{ .x = cam.target.x, .y = cam.target.z };
        s.time = time;
        rl.beginMode3D(cam);
        defer rl.endMode3D();
        s.ground(w);
        for (w.nodes) |n| {
            if (s.visible(n.pos)) s.node(n);
        }
        for (w.pads) |p| {
            if (w.padVisible(p) and s.visible(p.pos)) s.pad(p);
        }
        s.depot(w);
        s.kiln(w);
        for (w.folk) |f| {
            if (s.visible(f.pos)) s.folk(f);
        }
        const p = &w.player;
        shadow(p.pos, 0.8, s.tint(slate));
        s.person(p.pos, p.yaw, p.walk, p.swing, p.working, rgb(226, 172, 58), teal, true, p.load[0..p.count]);
        for (w.flights) |f| {
            if (f.t >= 1 or !s.visible(f.from)) continue;
            const p0 = f.from.add(f.to.sub(f.from).mul(f.t));
            const h = f.from_h + (f.to_h - f.from_h) * f.t + @sin(f.t * std.math.pi) * 2.3;
            s.item(f.kind, p0, h, 0.75, f.t * 5);
        }
    }

    fn visible(s: *const Scene, p: V) bool {
        return @abs(p.x - s.focus.x) < 46 and @abs(p.y - s.focus.y) < 47;
    }

    fn ground(s: *Scene, w: *const game.World) void {
        rl.drawPlane(.{ .x = 0, .y = -0.09, .z = 0 }, .{ .x = 230, .y = 230 }, s.tint(rgb(169, 201, 218)));
        disk(.{}, 0, game.world_half, s.tint(rgb(193, 219, 231)));
        disk(.{}, 0.005, 12.6, s.tint(rgb(222, 234, 235)));
        const radius = w.kilnRadius();
        if (radius > 0) heat(.{}, 0, radius, s.dark);
        for (w.pads, 1..) |p, i| {
            // Each circle gets its own height so overlapping ones do not flicker.
            const lift = @as(f32, @floatFromInt(i)) * 0.0006;
            if (p.kind == .lantern and p.built() and s.visible(p.pos)) heat(p.pos, lift, game.World.lantern_radius, s.dark);
        }
        var rng: std.Random.DefaultPrng = .init(161);
        const r = rng.random();
        for (0..690) |_| {
            const p: V = .{ .x = (r.float(f32) - 0.5) * 154, .y = (r.float(f32) - 0.5) * 154 };
            const size = 0.1 + r.float(f32) * 0.3;
            const c = rl.fade(s.tint(if (size > 0.3) snow else slate), 0.35);
            if (!s.visible(p)) continue;
            rl.drawLine3D(v3(p, 0.04), v3(p.add(.{ .x = size * 2, .y = size }), 0.04), c);
        }
        for (0..80) |i| {
            const a = @as(f32, @floatFromInt(i)) * std.math.tau / 80;
            const p: V = .{ .x = @cos(a) * 61.5, .y = @sin(a) * 61.5 };
            if (!s.visible(p)) continue;
            const h = 1.8 + @sin(a * 91) * 0.9;
            s.gem(p, h * 0.12, h * 2.9, h * 1.3, h * 2.7, s.tint(slate));
            s.gem(p.add(.{ .x = 0.2, .y = -0.1 }), h * 0.45, h * 2.0, h * 0.75, h * 1.9, s.tint(snow));
        }
    }

    fn node(s: *Scene, n: game.Node) void {
        const a = n.size;
        const p = n.pos.add(.{ .x = @sin(s.time * 32) * n.shake * 0.21 });
        shadow(p, if (n.alive()) a * 1.55 else a * 0.65, s.tint(slate));
        if (!n.alive()) {
            s.box(p, 0.16, a * 0.7, 0.32, a * 0.7, 0.4, if (n.kind == .wood) wood else slate);
            return;
        }
        if (n.kind == .wood) {
            s.box(p, 0.7 * a, 0.43 * a, 1.4 * a, 0.43 * a, 0.2, wood);
            for (0..3) |i| {
                const k: f32 = @floatFromInt(i);
                const h = (0.75 + k * 1.02) * a;
                const width = (2.9 - k * 0.61) * a;
                s.cone(p, h, width, 2.05 * a, rl.colorLerp(pine, teal, k * 0.07));
                s.cone(p, h + 0.38 * a, width * 0.88, 1.75 * a, snow);
            }
        } else {
            s.gem(p, 0.5 * a, 2.3 * a, 1.54 * a, 1.85 * a, s.tint(slate));
            s.gem(p.add(.{ .x = -0.2 }), 1.03 * a, 1.7 * a, 0.61 * a, 1.36 * a, s.tint(snow));
            s.gem(p.add(.{ .x = 0.78 }), 0.24, 0.85, 0.62, 0.68, s.tint(ice));
        }
    }

    fn pad(s: *Scene, p: game.Pad) void {
        if (!p.done()) {
            tile(p.pos, if (p.kind == .kiln) amber else teal);
            const total: f32 = @floatFromInt(p.cost(.wood) + p.cost(.stone));
            const paid: f32 = @floatFromInt(p.paid[0] + p.paid[1]);
            if (paid > 0) rl.drawPlane(v3(p.pos.add(.{ .x = -1.38 + 1.38 * paid / total, .y = 1.25 }), 0.062), .{ .x = 2.76 * paid / total, .y = 0.19 }, teal);
        }
        if (!p.built()) return;
        const c = game.footprint(p) orelse return;
        const g = c.pos;
        shadow(g, c.radius + 0.5, s.tint(slate));
        switch (p.kind) {
            .hut, .lodge, .quarry, .yard => {
                const roof = switch (p.kind) {
                    .hut => rgb(167, 80, 67),
                    .lodge => pine,
                    else => slate,
                };
                s.box(g, 1.11, 3.5, 2.22, 2.7, 0, wood);
                for (0..5) |i| s.box(g.add(.{ .y = 1.36 }), 0.25 + @as(f32, @floatFromInt(i)) * 0.44, 3.55, 0.075, 0.09, 0, rgb(87, 55, 48));
                s.box(g.add(.{ .y = 1.37 }), 0.72, 0.67, 1.44, 0.07, 0, ink);
                for ([_]f32{ -1.1, 1.1 }) |x| {
                    s.box(g.add(.{ .x = x, .y = 1.4 }), 1.25, 0.7, 0.76, 0.12, 0, ink);
                    s.box(g.add(.{ .x = x, .y = 1.47 }), 1.25, 0.48, 0.54, 0.04, 0, amber);
                }
                for ([_]f32{ -1, 1 }) |side| {
                    const p0 = g.add(.{ .x = side * 1.03 });
                    s.mesh(s.box_mesh, v3(p0, 2.55), .{ .x = 2.47, .y = 0.27, .z = 3.38 }, .{ .x = 0, .y = 0, .z = -side * 0.55 }, s.tint(roof));
                    s.mesh(s.box_mesh, v3(p0, 2.73), .{ .x = 2.25, .y = 0.16, .z = 3.24 }, .{ .x = 0, .y = 0, .z = -side * 0.55 }, s.tint(snow));
                }
                s.box(g.add(.{ .x = 1.15, .y = -0.58 }), 3, 0.63, 1.68, 0.59, 0, slate);
            },
            .lantern => {
                s.box(g, 1.2, 0.26, 2.4, 0.28, 0, wood);
                s.box(g, 2.4, 0.8, 0.2, 0.82, 0, ink);
                s.box(g, 2.75, 0.54, 0.55, 0.53, 0.1, amber);
                s.cone(g, 3, 0.95, 0.47, pine);
            },
            .kettle => {
                s.gem(g, 0.85, 2.6, 1.4, 2.5, s.tint(ink));
                s.gem(g, 1.46, 2.17, 0.23, 2.1, amber);
                s.steam(g, 1.5, 3);
            },
            .pack, .axe, .cloak => {
                s.box(g, 0.5, 1.65, 0.99, 0.98, 0.1, wood);
                s.box(g, 1.04, 1.93, 0.18, 1.21, 0.1, pine);
                s.box(g, 1.31, 0.62, 0.39, 0.68, s.time, if (p.kind == .axe) ice else amber);
            },
            .kiln => unreachable,
        }
        if (p.age < 0.75) {
            const a = p.age / 0.75;
            for (0..10) |i| {
                const k: f32 = @floatFromInt(i);
                s.gem(g.add(.{ .x = @cos(k) * a * 3, .y = @sin(k) * a * 3 }), 0.4 + @sin(a * std.math.pi) * 2, 0.25, 0.35, 0.25, amber);
            }
        }
    }

    fn kiln(s: *Scene, w: *const game.World) void {
        if (!s.visible(.{})) return;
        const level: f32 = @floatFromInt(w.kiln().level);
        const height = 2.5 + level * 0.42;
        shadow(.{}, 3.4, s.tint(slate));
        s.gem(.{}, 0.2, 5.7, 0.8, 5.7, s.tint(slate));
        s.gem(.{}, 0.3, 4.9, height * 2, 4.6, s.tint(clay));
        s.box(.{ .y = 1.7 }, 0.95, 2.4, 1.5, 0.9, 0, copper);
        s.box(.{ .y = 1.76 }, 0.85, 1.8, 1.1, 0.9, 0, ink);
        s.box(.{}, height + 0.45, 1, 0.9, 1, 0, copper);
        s.box(.{}, height + 0.95, 1.3, 0.16, 1.3, 0, slate);
        for (0..w.kiln().level) |i| {
            const x = (@as(f32, @floatFromInt(i)) - (level - 1) / 2) * 0.46;
            s.gem(.{ .x = x, .y = 2.12 }, 1.95, 0.3, 0.42, 0.3, amber);
        }
        if (w.fuel > 0) {
            for (0..5) |i| {
                const k: f32 = @floatFromInt(i);
                const flicker = (0.77 + 0.17 * @sin(s.time * 11 + k * 7)) * (0.62 + 0.38 * w.fuel / w.maxFuel());
                s.gem(.{ .x = (k - 2) * 0.34, .y = 2.2 + @sin(k) * 0.1 }, 0.7, 0.48, flicker * 1.4, 0.34, if (i % 2 == 0) amber else ember);
            }
            s.steam(.{}, height + 1.2, 6);
        }
    }

    fn steam(s: *Scene, p: V, h: f32, count: usize) void {
        for (0..count) |i| {
            const t = @mod(s.time * 0.5 + @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(count)), 1);
            const size = 0.24 + t * 0.85;
            s.gem(p.add(.{ .x = t * t * 2, .y = t * -0.7 }), h + t * 3.9, size, size * 0.8, size, rl.fade(s.tint(snow), (1 - t) * 0.66));
        }
    }

    fn depot(s: *Scene, w: *const game.World) void {
        if (!s.visible(game.drop_pos)) return;
        tile(game.drop_pos, teal);
        for ([_]game.Resource{ .wood, .stone }) |r| {
            const p = game.pilePos(r);
            s.box(p, 0.12, 2.9, 0.24, 2.82, 0, wood);
            const count = @min(18, w.stock[@backingInt(r)]);
            for (0..count) |i| {
                const x: f32 = @floatFromInt(i % 3);
                const z: f32 = @floatFromInt(i / 3 % 2);
                const layer: f32 = @floatFromInt(i / 6);
                s.item(r, p.add(.{ .x = (x - 1) * 0.78, .y = (z - 0.5) * 1.14 }), 0.48 + layer * 0.42, 0.9, std.math.pi / 2.0);
            }
        }
    }

    fn item(s: *Scene, r: game.Resource, p: V, h: f32, size: f32, yaw: f32) void {
        if (r == .stone) {
            s.gem(p, h, size * 0.69, size * 0.45, size * 0.67, s.tint(ice));
        } else {
            s.box(p, h, size * 1.08, size * 0.3, size * 0.37, yaw, wood);
            const delta: V = .{ .x = @cos(yaw) * size * 0.53, .y = -@sin(yaw) * size * 0.53 };
            for ([_]f32{ -1, 1 }) |sign| s.box(p.add(delta.mul(sign)), h, 0.052, size * 0.25, size * 0.31, yaw, rgb(220, 170, 108));
        }
    }

    fn folk(s: *Scene, f: game.Folk) void {
        const coats = [_]C{ teal, rgb(203, 111, 124), rgb(222, 177, 92), rgb(138, 121, 197) };
        const load: [3]game.Resource = @splat(f.kind);
        shadow(f.pos, 0.72, s.tint(slate));
        s.person(f.pos, f.yaw, f.walk, f.timer, f.working, if (f.frozen) slate else coats[f.tint % coats.len], if (f.frozen) ice else snow, !f.frozen, load[0..f.carrying]);
        if (f.frozen) s.gem(f.pos, 1.3, 1.9, 3.3, 1.7, rl.fade(ice, 0.52 - f.thaw * 0.1));
    }

    fn person(s: *Scene, p: V, yaw: f32, walk: f32, swing: f32, working: bool, coat: C, scarf: C, lit: bool, load: []const game.Resource) void {
        const side: V = .{ .x = @cos(yaw), .y = -@sin(yaw) };
        const face: V = .{ .x = @sin(yaw), .y = @cos(yaw) };
        const bob = @sin(walk * 2) * 0.045;
        for ([_]f32{ -1, 1 }) |k| {
            const stride = @sin(walk) * k;
            const foot = p.add(side.mul(k * 0.25)).add(face.mul(stride * 0.21));
            s.box(foot, 0.23 + @max(0, stride) * 0.12, 0.35, 0.45, 0.47, yaw, ink);
            const arm = p.add(side.mul(k * 0.57)).add(face.mul(if (working and k > 0) -@cos(swing * std.math.tau) * 0.34 else -stride * 0.13));
            const h = 1.06 + (if (working and k > 0) @sin(swing * std.math.tau) * 0.43 else @as(f32, 0));
            s.box(arm, h, 0.28, 0.6, 0.34, yaw, coat);
            s.box(arm, h - 0.28, 0.28, 0.22, 0.32, yaw, ink);
            if (working and k > 0) {
                s.box(arm.add(face.mul(0.25)), h - 0.18, 0.13, 0.14, 0.68, yaw, wood);
                s.box(arm.add(face.mul(0.57)), h - 0.19, 0.18, 0.38, 0.28, yaw, ice);
            }
        }
        s.cone(p, 0.35 + bob, 1.5, 1.75, coat);
        s.box(p, 1.42 + bob, 0.66, 0.2, 0.62, yaw, scarf);
        s.gem(p, 1.78 + bob, 0.8, 0.8, 0.78, s.tint(wax));
        for ([_]f32{ -0.15, 0.15 }) |k| s.box(p.add(face.mul(0.36)).add(side.mul(k)), 1.76 + bob, 0.09, 0.15, 0.08, yaw, ink);
        s.cone(p, 1.98 + bob, 1.02, 0.85, copper);
        if (lit) s.gem(p, 2.95 + bob, 0.27, 0.48 + 0.08 * @sin(s.time * 13 + p.x), 0.27, amber);
        s.box(p.add(face.mul(-0.44)), 1.06, 0.68, 0.85, 0.4, yaw, wood);
        for (load, 0..) |r, i| {
            const row: f32 = @floatFromInt(i / 2);
            const col: f32 = @floatFromInt(i % 2);
            s.item(r, p.add(face.mul(-0.46)).add(side.mul((col - 0.5) * 0.57)), 1.26 + row * 0.19 + bob, 0.54, yaw + std.math.pi / 2.0);
        }
    }
};

fn disk(pos: V, y: f32, radius: f32, color: C) void {
    rl.drawCylinderEx(v3(pos, y - 0.04), v3(pos, y), radius, radius, 80, color);
}

fn heat(pos: V, lift: f32, radius: f32, dark: f32) void {
    disk(pos, 0.014 + lift, radius, rl.fade(amber, 0.16 + 0.12 * dark));
    disk(pos, 0.023 + lift, radius * 0.72, rl.fade(amber, 0.12 + 0.16 * dark));
    for (0..52) |i| {
        const a = @as(f32, @floatFromInt(i)) * std.math.tau / 52;
        const b = a + 0.07;
        rl.drawLine3D(v3(pos.add(.{ .x = @cos(a) * radius, .y = @sin(a) * radius }), 0.043), v3(pos.add(.{ .x = @cos(b) * radius, .y = @sin(b) * radius }), 0.043), rl.fade(amber, 0.8));
    }
}

fn shadow(p: V, radius: f32, c: C) void {
    rl.drawCylinderEx(v3(p.add(.{ .x = 0.18, .y = 0.14 }), 0.024), v3(p.add(.{ .x = 0.18, .y = 0.14 }), 0.035), radius, radius, 12, rl.fade(c, 0.3));
}

fn tile(p: V, color: C) void {
    rl.drawPlane(v3(p, 0.049), .{ .x = 3, .y = 3 }, rl.fade(ink, 0.74));
    for ([_]f32{ -1.45, 1.45 }) |k| {
        rl.drawPlane(v3(p.add(.{ .x = k }), 0.057), .{ .x = 0.12, .y = 3 }, color);
        rl.drawPlane(v3(p.add(.{ .y = k }), 0.057), .{ .x = 3, .y = 0.12 }, color);
    }
}

const vertex =
    \\#version 330
    \\in vec3 vertexPosition;
    \\in vec3 vertexNormal;
    \\uniform mat4 mvp;
    \\uniform mat4 matNormal;
    \\out vec3 normal;
    \\void main() {
    \\    normal = mat3(matNormal) * vertexNormal;
    \\    gl_Position = mvp * vec4(vertexPosition, 1.0);
    \\}
;

const fragment =
    \\#version 330
    \\in vec3 normal;
    \\uniform vec4 colDiffuse;
    \\out vec4 color;
    \\void main() {
    \\    float light = 0.62 + 0.38 * max(0.0, dot(normalize(normal), normalize(vec3(-0.6, 1.0, 0.38))));
    \\    color = vec4(colDiffuse.rgb * light, colDiffuse.a);
    \\}
;
