const rl = @import("raylib");

pub fn main() !void {
    rl.setConfigFlags(.{ .window_highdpi = true, .msaa_4x_hint = true, .vsync_hint = true });
    rl.initWindow(1280, 800, "raylib");
    defer rl.closeWindow();

    while (!rl.windowShouldClose()) {
        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(.black);
        rl.drawText("raylib is wired up", 40, 40, 20, .white);
    }
}
