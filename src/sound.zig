//! Every sound is synthesised at startup, so the game ships no audio files.
const std = @import("std");
const rl = @import("raylib");
const game = @import("whiteout_survival");

const rate = 22050;
const tau = std.math.tau;
const music_len = 32;

var samples: [rate * music_len]f32 = undefined;
var pcm: [rate * music_len]i16 = undefined;

pub const Sounds = struct {
    effects: std.EnumArray(game.Event, rl.Sound) = undefined,
    music: rl.Sound = undefined,
    wind: rl.Sound = undefined,
    fire: rl.Sound = undefined,
    ready: bool = false,
    muted: bool = false,

    pub fn init() Sounds {
        rl.initAudioDevice();
        var s: Sounds = .{ .ready = rl.isAudioDeviceReady() };
        // Without an audio device the game stays playable, just silent.
        if (!s.ready) return s;
        for (std.enums.values(game.Event)) |e| s.effects.set(e, load(renderEffect(e)));
        s.music = load(renderMusic());
        s.wind = load(renderWind());
        s.fire = load(renderFire());
        return s;
    }

    pub fn deinit(s: *Sounds) void {
        if (s.ready) {
            for (s.effects.values) |e| rl.unloadSound(e);
            for ([_]rl.Sound{ s.music, s.wind, s.fire }) |e| rl.unloadSound(e);
        }
        rl.closeAudioDevice();
    }

    /// Plays what happened since the last frame and keeps the background going.
    pub fn update(s: *Sounds, w: *game.World) void {
        defer w.loud = .initFill(0);
        if (!s.ready) return;
        if (rl.isKeyPressed(.m)) {
            s.muted = !s.muted;
            rl.setMasterVolume(if (s.muted) 0 else 1);
        }
        const fill = @as(f32, @floatFromInt(w.player.count)) / @as(f32, @floatFromInt(w.capacity()));
        for (std.enums.values(game.Event)) |e| {
            const loud = w.loud.get(e);
            if (loud <= 0) continue;
            const sound = s.effects.get(e);
            const jitter = @as(f32, @floatFromInt(rl.getRandomValue(-8, 8))) / 100;
            rl.setSoundPitch(sound, switch (e) {
                // A fuller pack pops higher, so you can hear it filling up.
                .pickup => 0.85 + 0.7 * fill,
                .chop, .mine, .dig, .craft, .fell, .step, .deposit, .feed => 1 + jitter,
                else => 1,
            });
            rl.setSoundVolume(sound, loud * loud);
            rl.playSound(sound);
        }
        const dark = w.darkness();
        const near_fire = std.math.clamp(1 - w.player.pos.len() / 24, 0, 1);
        loop(s.music, 0.4);
        const storm = w.fury();
        loop(s.wind, @max(storm, (0.22 + 0.4 * dark) * (1 - 0.7 * near_fire)));
        loop(s.fire, if (w.fuel > 0) 0.7 * near_fire else 0);
    }
};

fn loop(sound: rl.Sound, volume: f32) void {
    rl.setSoundVolume(sound, volume);
    if (!rl.isSoundPlaying(sound)) rl.playSound(sound);
}

fn load(wave: []f32) rl.Sound {
    limit(wave);
    for (pcm[0..wave.len], wave) |*out, in| out.* = @intFromFloat(in * 32000);
    return rl.loadSoundFromWave(.{ .frameCount = @intCast(wave.len), .sampleRate = rate, .sampleSize = 16, .channels = 1, .data = &pcm });
}

/// Turns a wave down if its peak would distort.
fn limit(wave: []f32) void {
    var peak: f32 = 0.9;
    for (wave) |v| peak = @max(peak, @abs(v));
    for (wave) |*v| v.* *= 0.9 / peak;
}

fn clear(seconds: f32) []f32 {
    const out = samples[0..@intFromFloat(seconds * rate)];
    @memset(out, 0);
    return out;
}

/// Mixes in a tone gliding from one pitch to another; `ring` is how fast it dies away.
fn tone(out: []f32, start: f32, from: f32, to: f32, len: f32, ring: f32, volume: f32) void {
    const first: usize = @intFromFloat(start * rate);
    const count: usize = @intFromFloat(len * rate);
    var phase: f32 = 0;
    for (0..count) |i| {
        if (first + i >= out.len) return;
        const t = @as(f32, @floatFromInt(i)) / rate;
        phase = @mod(phase + (from + (to - from) * t / len) / rate, 1);
        const edge = @min(1, @min(t * 300, (len - t) * 60));
        const wave = @sin(phase * tau) + 0.3 * @sin(phase * tau * 2) * @exp(-t * ring) + 0.12 * @sin(phase * tau * 3);
        out[first + i] += wave * volume * edge * @exp(-t * ring);
    }
}

/// Mixes in filtered noise; a small `bright` sounds like a rumble, near 1 like a hiss.
fn noise(out: []f32, start: f32, len: f32, ring: f32, bright: f32, volume: f32) void {
    var rng: std.Random.DefaultPrng = .init(@intFromFloat(start * 1000 + bright * 7919));
    const first: usize = @intFromFloat(start * rate);
    const count: usize = @intFromFloat(len * rate);
    var low: f32 = 0;
    for (0..count) |i| {
        if (first + i >= out.len) return;
        const t = @as(f32, @floatFromInt(i)) / rate;
        low += ((rng.random().float(f32) * 2 - 1) - low) * bright;
        const edge = @min(1, @min(t * 400, (len - t) * 60));
        out[first + i] += low * volume * edge * @exp(-t * ring);
    }
}

fn tune(out: []f32, notes: []const f32, step: f32, volume: f32) void {
    for (notes, 0..) |n, i| tone(out, @as(f32, @floatFromInt(i)) * step, n, n, 0.7, 6, volume);
}

fn renderEffect(e: game.Event) []f32 {
    const out = clear(switch (e) {
        .won, .lost, .storm => 2.2,
        .build, .rescue, .nightfall, .dawn, .fell, .faint, .low_fuel, .trouble, .supper => 1.3,
        else => 0.4,
    });
    switch (e) {
        .crack => {
            noise(out, 0, 0.32, 30, 0.8, 2);
            tone(out, 0.04, 185, 65, 0.28, 12, 0.6);
        },
        .relic => tone(out, 0, 950, 1220, 0.35, 9, 0.4),
        .gather_round => tone(out, 0, 580, 580, 0.35, 8, 0.45),
        .chop => {
            noise(out, 0, 0.07, 45, 0.7, 0.9);
            tone(out, 0, 210, 120, 0.2, 24, 0.75);
            tone(out, 0.005, 640, 480, 0.06, 60, 0.35);
        },
        .mine => {
            noise(out, 0, 0.03, 80, 0.95, 0.6);
            for ([_]f32{ 1730, 2790, 4120 }) |f| tone(out, 0, f, f, 0.35, 17, 0.2);
        },
        .dig => {
            noise(out, 0, 0.13, 26, 0.3, 1.2);
            tone(out, 0, 130, 90, 0.12, 30, 0.4);
        },
        .craft => {
            noise(out, 0, 0.16, 9, 0.8, 0.5);
            tone(out, 0, 520, 340, 0.16, 12, 0.22);
            tone(out, 0.17, 300, 260, 0.08, 40, 0.4);
        },
        .storm => {
            noise(out, 0, 2.1, 1, 0.07, 3);
            tone(out, 0, 150, 310, 1, 0.8, 0.2);
            tone(out, 1, 310, 120, 1.1, 1.2, 0.2);
        },
        .trouble => tune(out, &.{ 392, 370, 294 }, 0.19, 0.36),
        .supper => tune(out, &.{ 523, 659, 523, 784 }, 0.13, 0.26),
        .fell => {
            noise(out, 0, 0.45, 2, 0.12, 0.9);
            noise(out, 0.4, 0.6, 7, 0.25, 1.4);
            tone(out, 0.4, 95, 45, 0.5, 8, 0.8);
        },
        .pickup => tone(out, 0, 480, 860, 0.1, 14, 0.4),
        .full => {
            tone(out, 0, 330, 330, 0.12, 8, 0.5);
            tone(out, 0.14, 235, 225, 0.22, 7, 0.55);
        },
        .deposit => {
            tone(out, 0, 390, 280, 0.1, 30, 0.45);
            noise(out, 0, 0.03, 70, 0.5, 0.35);
        },
        .feed => {
            noise(out, 0, 0.38, 7, 0.2, 1.1);
            tone(out, 0, 150, 230, 0.25, 9, 0.35);
        },
        .build => {
            for (0..3) |i| noise(out, @as(f32, @floatFromInt(i)) * 0.11, 0.06, 45, 0.5, 0.7);
            for ([_]f32{ 392, 494, 587, 784 }, 0..) |f, i| tone(out, 0.33 + @as(f32, @floatFromInt(i)) * 0.09, f, f, 0.6, 6, 0.3);
        },
        .rescue => tune(out, &.{ 440, 554, 659, 880, 1109 }, 0.1, 0.28),
        .step => noise(out, 0, 0.09, 30, 0.45, 0.22),
        .faint => tone(out, 0, 440, 110, 1.1, 2, 0.45),
        .nightfall => tune(out, &.{ 220, 208, 165 }, 0.28, 0.42),
        .dawn => tune(out, &.{ 330, 440, 554 }, 0.2, 0.34),
        .low_fuel => tune(out, &.{ 698, 523, 698, 523 }, 0.17, 0.32),
        .won => tune(out, &.{ 392, 494, 587, 784, 587, 784, 988, 1175 }, 0.17, 0.3),
        .lost => tune(out, &.{ 330, 294, 247, 220, 165 }, 0.32, 0.38),
    }
    return out;
}

/// A slow music-box wander over four chords, composed by a seeded random walk.
fn renderMusic() []f32 {
    const out = clear(music_len);
    const roots = [_]f32{ 146.8, 196.0, 123.5, 164.8, 146.8, 110.0, 196.0, 146.8 };
    const scale = [_]f32{ 293.7, 329.6, 370.0, 440.0, 493.9, 587.3, 659.3, 740.0 };
    var rng: std.Random.DefaultPrng = .init(2024);
    const r = rng.random();
    var at: usize = 3;
    for (roots, 0..) |root, bar| {
        const start = @as(f32, @floatFromInt(bar)) * 4;
        for ([_]f32{ 1, 1.5, 2 }) |k| tone(out, start, root * k, root * k, 3.9, 0.7, 0.07);
        for (0..8) |beat| {
            if (beat > 0 and r.float(f32) < 0.38) continue;
            at = std.math.clamp(at + r.uintLessThan(usize, 4), 1, scale.len) - 1;
            tone(out, start + @as(f32, @floatFromInt(beat)) * 0.5, scale[at], scale[at], 1.4, 3, 0.15);
        }
    }
    return out;
}

fn renderWind() []f32 {
    const out = clear(16);
    noise(out, 0, 16, 0, 0.035, 4);
    for (out, 0..) |*v, i| {
        const t = @as(f32, @floatFromInt(i)) / rate;
        // Gusts rise and fall to silence at both ends, which also hides the loop.
        v.* *= @sin(t / 16 * std.math.pi) * (0.6 + 0.4 * @sin(t * 1.9));
    }
    return out;
}

fn renderFire() []f32 {
    const out = clear(8);
    noise(out, 0, 8, 0, 0.02, 1);
    var rng: std.Random.DefaultPrng = .init(5);
    const r = rng.random();
    for (0..70) |_| noise(out, r.float(f32) * 7.8, 0.02 + r.float(f32) * 0.03, 90, 0.8, 0.15 + r.float(f32) * 0.5);
    return out;
}

test "every sound is audible and never clips" {
    for (std.enums.values(game.Event)) |e| try expectHealthy(renderEffect(e), @tagName(e));
    try expectHealthy(renderMusic(), "music");
    try expectHealthy(renderWind(), "wind");
    try expectHealthy(renderFire(), "fire");
}

fn expectHealthy(wave: []f32, name: []const u8) !void {
    limit(wave);
    var peak: f32 = 0;
    for (wave) |v| peak = @max(peak, @abs(v));
    errdefer std.debug.print("{s}: peak {d:.2}\n", .{ name, peak });
    try std.testing.expect(peak > 0.05 and peak <= 1);
    try std.testing.expect(@abs(wave[0]) < 0.02 and @abs(wave[wave.len - 1]) < 0.02);
}
