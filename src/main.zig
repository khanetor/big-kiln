const std = @import("std");
const builtin = @import("builtin");
const rl = @import("raylib");
const game = @import("big_kiln");
const scene = @import("scene.zig");
const hud = @import("hud.zig");
const sound = @import("sound.zig");

pub fn main() !void {
    rl.setConfigFlags(.{ .window_highdpi = true, .window_resizable = true, .msaa_4x_hint = true, .vsync_hint = true });
    rl.initWindow(1280, 800, game.title);
    defer rl.closeWindow();
    if (!rl.isWindowReady()) return error.WindowNotReady;
    rl.setWindowMinSize(1100, 680);
    rl.setTargetFPS(60);
    rl.setExitKey(.null);

    var art = try scene.Scene.init();
    defer art.deinit();
    const overlay = try hud.Hud.init();
    defer overlay.deinit();
    var sounds: sound.Sounds = .init();
    defer sounds.deinit();
    var valley: game.Valley = .pinehollow;
    var world = newWorld(valley);
    var mode: hud.Mode = .intro;
    var tick: f32 = 0;
    var camera_pos = world.player.pos;
    var zoom: f32 = 33;
    const step = game.simulation_step;

    while (!rl.windowShouldClose()) {
        const dt = @min(0.1, rl.getFrameTime());
        const time: f32 = @floatCast(rl.getTime());
        if (rl.isKeyPressed(.f)) toggleFullscreen();
        const enter = rl.isKeyPressed(.enter) or rl.isKeyPressed(.space);
        const cancel = rl.isKeyPressed(.escape) or rl.isKeyPressed(.p);
        switch (mode) {
            .intro => {
                const prev = rl.isKeyPressed(.left) or rl.isKeyPressed(.a);
                const next = rl.isKeyPressed(.right) or rl.isKeyPressed(.d);
                if (prev != next) {
                    const valleys = std.enums.values(game.Valley);
                    valley = valleys[(@as(usize, @backingInt(valley)) + if (next) @as(usize, 1) else valleys.len - 1) % valleys.len];
                    world = newWorld(valley);
                    camera_pos = world.player.pos;
                }
                if (enter) mode = .play;
            },
            .play => if (cancel or rl.isKeyPressed(.f1) or !rl.isWindowFocused()) {
                mode = .pause;
            },
            .pause => if (rl.isKeyPressed(.q)) {
                break;
            } else if (enter or cancel or rl.isKeyPressed(.f1)) {
                mode = .play;
            },
            .end => if (enter and world.phase == .won) {
                world.phase = .playing;
                mode = .play;
            } else if (enter or rl.isKeyPressed(.r)) {
                world = newWorld(valley);
                tick = 0;
                camera_pos = world.player.pos;
                mode = .intro;
            },
        }
        if (mode == .play) {
            if (world.dilemma != null) {
                if (rl.isKeyPressed(.one)) world.choose(0) else if (rl.isKeyPressed(.two)) world.choose(1);
            }
            const move = movement();
            tick += dt;
            while (tick >= step) : (tick -= step) world.update(move, step);
            if (world.phase != .playing) mode = .end;
            camera_pos = camera_pos.add(world.player.pos.sub(camera_pos).mul(@min(1, dt * 5)));
            zoom = std.math.clamp(zoom - rl.getMouseWheelMove() * 2, 24, 46);
        }
        sounds.update(&world);
        const camera: rl.Camera3D = .{
            .position = scene.v3(camera_pos.add(toward_camera.mul(23)), 29),
            .target = scene.v3(camera_pos, 0.8),
            .up = .{ .x = 0, .y = 1, .z = 0 },
            .fovy = zoom,
            .projection = .orthographic,
        };
        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(scene.ink);
        art.draw(&world, camera, time);
        overlay.draw(&world, camera, mode, time, sounds.ready);
    }
}

const toward_camera: game.Vec2 = .{ .x = @sin(scene.view_yaw), .y = @cos(scene.view_yaw) };

extern "c" fn objc_msgSend() void;
extern "c" fn sel_registerName(name: [*:0]const u8) *anyopaque;

/// On macOS raylib's own toggle drops the display to a blurry non-Retina mode, so use the system's fullscreen.
fn toggleFullscreen() void {
    if (builtin.os.tag != .macos) return rl.toggleBorderlessWindowed();
    const send: *const fn (*anyopaque, *anyopaque, ?*anyopaque) callconv(.c) void = @ptrCast(&objc_msgSend);
    send(rl.getWindowHandle(), sel_registerName("toggleFullScreen:"), null);
}

fn newWorld(valley: game.Valley) game.World {
    // Raylib overflows on the full i32 range.
    return .init(@intCast(rl.getRandomValue(0, 1_000_000)), valley);
}

fn movement() game.Vec2 {
    const x = axis(.d, .right) - axis(.a, .left);
    const y = axis(.s, .down) - axis(.w, .up);
    // Up on the keyboard is up on the screen, whatever way the camera faces.
    const right: game.Vec2 = .{ .x = toward_camera.y, .y = -toward_camera.x };
    return right.mul(x).add(toward_camera.mul(y));
}

fn axis(a: rl.KeyboardKey, b: rl.KeyboardKey) f32 {
    return if (rl.isKeyDown(a) or rl.isKeyDown(b)) 1 else 0;
}

test {
    _ = sound;
    _ = scene;
}
