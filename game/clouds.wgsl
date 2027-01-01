// The clouds: smoke in a slab of air, marched through ray by ray into a picture of the whole sky.
// u goes once round the horizon, v up from it. gfx.as paints the picture in upright strips, a few a frame, and
// fs_sky in toon.wgsl fades from the last finished picture to the next, so a costly march costs next to nothing.
//   r  how much sun gets through to what is seen    g  how much of the sky it hides
//   b  light from above, 0 in the bellies           a  how thin it is: thin smoke glows with the sun behind it
struct C { a: vec4f, sun: vec4f }; // seconds, cover, -, -; direction to the sun
@group(0) @binding(0) var<uniform> c: C;
struct VOut { @builtin(position) clip: vec4f, @location(0) uv: vec2f };
@vertex fn vs(@builtin(vertex_index) i: u32) -> VOut {
    var q = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
    var o: VOut;
    o.clip = vec4f(q[i], 0.0, 1.0);
    o.uv = vec2f(q[i].x * 0.5 + 0.5, 0.5 - q[i].y * 0.5);
    return o;
}
fn hash3(p: vec3f) -> f32 {
    var q = fract(p * vec3f(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
fn noise(p: vec3f) -> f32 {
    let i = floor(p); let f = p - i; let w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    let a = mix(mix(hash3(i), hash3(i + vec3f(1.0, 0.0, 0.0)), w.x), mix(hash3(i + vec3f(0.0, 1.0, 0.0)), hash3(i + vec3f(1.0, 1.0, 0.0)), w.x), w.y);
    let b = mix(mix(hash3(i + vec3f(0.0, 0.0, 1.0)), hash3(i + vec3f(1.0, 0.0, 1.0)), w.x), mix(hash3(i + vec3f(0.0, 1.0, 1.0)), hash3(i + vec3f(1.0, 1.0, 1.0)), w.x), w.y);
    return mix(a, b, w.z);
}
fn n3(p: vec3f) -> vec3f { return vec3f(noise(p), noise(p + vec3f(31.4, 7.7, 12.1)), noise(p + vec3f(5.3, 41.9, 23.7))) - 0.5; }
fn hash33(p: vec3f) -> vec3f { var q = fract(p * vec3f(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.xxy + q.yxx) * q.zyx); }
// Worley's noise turned over: 1 in the middle of a cell and falling away, so that sums of it heap up like cauliflower
fn puff(p: vec3f) -> f32 {
    let i = floor(p - 0.5); var m = 1.0;
    for (var k = 0; k < 8; k++) {
        let g = i + vec3f(f32(k & 1), f32((k >> 1u) & 1), f32(k >> 2u));
        let d = g + 0.18 + hash33(g) * 0.64 - p; m = min(m, dot(d, d));
    }
    return 1.0 - sqrt(m);
}
fn remap(x: f32, a: f32, b: f32) -> f32 { return clamp((x - a) / (b - a), 0.0, 1.0); }

const LOW = 1.0;
const TOP = 2.75;
// p in kilometres; fine: with the small curls, or without them for the light
fn density(p0: vec3f, fine: bool) -> f32 {
    let h = (p0.y - LOW) / (TOP - LOW);
    if (h <= 0.0 || h >= 1.0) { return 0.0; }
    let t = c.a.x;
    // the wind is stronger higher up, so tops lean away and trail
    var p = p0 + vec3f(t * 0.012 + h * 0.40, 0.0, t * 0.005 - h * 0.10);
    let where_ = noise(vec3f(p.x * 0.42, 3.0, p.z * 0.48)) * 0.60 + noise(vec3f(p.x * 1.05, 9.0, p.z * 1.15)) * 0.40;
    let cover = smoothstep(0.44 - c.a.y, 0.74 - c.a.y, where_);
    if (cover <= 0.0) { return 0.0; }
    // flat underneath, heaped where there is most of it: from low rolls to towers
    let tall = 0.22 + 0.78 * cover;
    let shape = smoothstep(0.0, 0.07, h) * (1.0 - smoothstep(tall * 0.35, tall, h));
    if (shape <= 0.0) { return 0.0; }
    p += (n3(p * 1.3 + vec3f(0.0, -t * 0.012, 0.0))) * 0.30;
    // Perlin's noise swollen by Worley's: heads growing out of heads
    let heads = puff(p * 1.55) * 0.60 + puff(p * 3.4 + 7.0) * 0.28 + puff(p * 7.3 + 3.0) * 0.12;
    let base = remap(noise(p * 1.1) * 0.30 + heads * 0.86, 1.0 - shape * (0.30 + 0.52 * cover), 1.0);
    if (!fine || base <= 0.0) { return base * 2.6; }
    // the edges are eaten away: into wisps underneath, into small round heads on top
    let q = p + n3(p * 4.6 + vec3f(0.0, -t * 0.05, t * 0.02)) * 0.16;
    let small = puff(q * 9.0 + vec3f(t * 0.03, 0.0, 0.0)) * 0.62 + puff(q * 19.0) * 0.38;
    let bite = mix(small, 1.0 - small, smoothstep(0.05, 0.35, h));
    return remap(base, bite * 0.34, 1.0) * 2.9;
}
@fragment fn fs(i: VOut) -> @location(0) vec4f {
    let az = i.uv.x * 6.2831853; let y = i.uv.y * i.uv.y;
    let f = sqrt(max(0.0, 1.0 - y * y));
    let dir = vec3f(sin(az) * f, y, -cos(az) * f);
    // the layers curve down to the horizon with the earth, though a good deal sooner
    let R = 34.0;
    let t0 = R * (sqrt(y * y + 2.0 * LOW / R) - y); let t1 = R * (sqrt(y * y + 2.0 * TOP / R) - y);
    let N = 46;
    let dt = (t1 - t0) / f32(N);
    var t = t0 + dt * fract(52.9829189 * fract(dot(i.clip.xy, vec2f(0.06711056, 0.00583715))));
    var left = 1.0; var sun = 0.0; var sky = 0.0; var w = 0.0;
    let s = c.sun.xyz;
    let near = max(dot(dir, s), 0.0);
    for (var k = 0; k < N; k++) {
        var p = dir * t; p.y += t * t / (2.0 * R);
        let d = density(p, true);
        if (d > 0.002) {
            // how much smoke lies between here and the sun
            var o = 0.0; var st = 0.07; var q = p;
            for (var j = 0; j < 5; j++) { q += s * st; o += density(q, j == 0) * st; st *= 1.65; }
            // light that has bounced about inside reaches further than light that came straight
            let through = 0.46 * exp(-o * 1.9) + 0.32 * exp(-o * 0.62) + 0.22 * exp(-o * 0.15);
            let powder = 1.0 - 0.55 * exp(-d * 5.0);
            let h = (p.y - LOW) / (TOP - LOW);
            let a = 1.0 - exp(-d * dt * 7.5);
            sun += through * mix(powder, 1.0, near * near) * a * left; sky += clamp(0.36 + 0.95 * h + 0.42 * (1.0 - smoothstep(0.05, 0.75, density(p + vec3f(0.0, -0.10, 0.0) + s * 0.10, false))) - 0.30, 0.0, 1.0) * a * left; w += a * left;
            left *= 1.0 - a;
            if (left < 0.02) { break; }
        }
        t += dt;
    }
    // a high sheet of ice, combed out by the wind
    let tc = 40.0 * (sqrt(y * y + 2.0 * 5.0 / 40.0) - y); let e = dir.xz * tc + vec2f(c.a.x * 0.02, 0.0);
    let bend = n3(vec3f(e * 0.16, 2.0)).xy * 5.0;
    let r = vec2f(e.x * 0.80 + e.y * 0.60, e.y * 0.80 - e.x * 0.60) + bend;
    let comb = noise(vec3f(r.x * 0.35, r.y * 2.6, 1.0)) * 0.5 + noise(vec3f(r.x * 0.8, r.y * 6.5, 4.0)) * 0.3 + noise(vec3f(r.x * 1.7, r.y * 15.0, 8.0)) * 0.2;
    let ci = smoothstep(0.50, 0.86, comb) * smoothstep(0.46, 0.70, noise(vec3f(e * 0.11, 6.0))) * 0.55 * smoothstep(0.03, 0.22, y);
    sun += 0.92 * ci * left; sky += ci * left; w += ci * left; left *= 1.0 - ci;
    let a = 1.0 - left;
    let g = max(w, 0.0001);
    return vec4f(clamp(sun / g, 0.0, 1.0), a, clamp(sky / g, 0.0, 1.0), 1.0 - smoothstep(0.15, 0.95, a));
}
