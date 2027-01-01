// Light, dust and energy. One instanced quad per particle, its look picked by `kind`, plus the ribbons of a sprint.
// Colours leave premultiplied; the additive pipeline also writes alpha, which feeds the bloom.
struct V {
    vp: mat4x4f,
    eye: vec4f,   // xyz, w = seconds
    right: vec4f,
    up: vec4f,
    light: vec4f, // rgb the unlit puffs and confetti are tinted with
};
@group(0) @binding(0) var<uniform> v: V;

struct FIn {
    @builtin(vertex_index) vi: u32,
    @location(0) a: vec4f, // position, size
    @location(1) b: vec4f, // axis, length
    @location(2) c: vec4f, // colour, opacity
    @location(3) d: vec4f, // kind, age 0..1, seed, orientation
};
struct FOut {
    @builtin(position) clip: vec4f,
    @location(0) uv: vec2f,
    @location(1) c: vec4f,
    @location(2) @interpolate(flat) d: vec4f,
};

@vertex fn vs(i: FIn) -> FOut {
    var q = array<vec2f, 6>(vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0),
                            vec2f(-1.0, -1.0), vec2f(1.0, 1.0), vec2f(-1.0, 1.0));
    let uv = q[i.vi];
    var w = i.a.xyz;
    let s = i.a.w;
    let o = i.d.w;
    if (o < 0.5) {
        // facing the camera, turned by the seed
        let r = i.b.x;
        let cs = cos(r);
        let sn = sin(r);
        let e = vec2f(uv.x * cs - uv.y * sn, uv.x * sn + uv.y * cs) * s;
        w += v.right.xyz * e.x + v.up.xyz * e.y;
    } else if (o < 1.5) {
        // flat on the grass
        w += vec3f(uv.x * s, 0.0, uv.y * s);
    } else if (o < 2.5) {
        // a streak along its axis; uv.y runs with it
        let ax = normalize(i.b.xyz + vec3f(1e-5, 0.0, 0.0));
        let side = normalize(cross(ax, v.eye.xyz - w) + vec3f(0.0, 1e-5, 0.0));
        w += side * (uv.x * s) + ax * (uv.y * i.b.w);
    } else {
        // a disc whose normal is the axis
        let ax = normalize(i.b.xyz + vec3f(1e-5, 0.0, 0.0));
        let t = normalize(cross(ax, vec3f(0.05, 1.0, 0.02)));
        let bt = cross(ax, t);
        w += (t * uv.x + bt * uv.y) * s;
    }
    var f: FOut;
    f.clip = v.vp * vec4f(w, 1.0);
    f.uv = uv;
    f.c = i.c;
    // nothing hangs on the lens
    if (i.d.x > 3.5 && i.d.x < 4.5) { f.c.a *= smoothstep(1.6, 4.5, f.clip.w); }
    f.d = i.d;
    return f;
}

fn hash(p: vec2f) -> f32 {
    var q = fract(p * vec2f(0.1031, 0.1130));
    q += dot(q, q.yx + 33.33);
    return fract((q.x + q.y) * q.x);
}
fn noise(p: vec2f) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2f(1.0, 0.0)), w.x),
               mix(hash(i + vec2f(0.0, 1.0)), hash(i + vec2f(1.0, 1.0)), w.x), w.y);
}
fn fb(p: vec2f) -> f32 { return noise(p) * 0.6 + noise(p * 2.3 + 4.0) * 0.4; }

// coverage (x) and how white-hot (y)
fn shape(uv: vec2f, k: i32, age: f32, seed: f32) -> vec2f {
    let r = length(uv);
    let a = atan2(uv.y, uv.x);
    switch k {
        case 0: { // glow
            let g = max(0.0, 1.0 - r);
            return vec2f(g * g, g * g * g);
        }
        case 1: { // shock ring: thins as it opens
            let w = mix(0.30, 0.02, age);
            let e = 0.94 - r;
            let g = smoothstep(0.0, 0.03, e) * (1.0 - smoothstep(w * 0.6, w, e));
            return vec2f(g * (1.0 - age * age), g * (1.0 - age));
        }
        case 2: { // star flash
            let sp = pow(abs(cos(a * 2.0 + seed)), 18.0) * 0.95 + pow(abs(cos(a * 3.0 + seed * 2.0)), 26.0) * 0.55;
            let e = (0.16 + sp * 0.8) * (1.0 - age * 0.6);
            let g = 1.0 - smoothstep(e * 0.75, e, r);
            return vec2f(g, 1.0 - smoothstep(e * 0.3, e * 0.7, r));
        }
        case 3: { // a filament of light: soft all round, brightest near its head
            let t = uv.y * 0.5 + 0.5;
            let env = smoothstep(0.0, 0.75, t) * smoothstep(1.0, 0.86, t);
            let g = exp(-uv.x * uv.x * 9.0) * env * (1.0 - smoothstep(0.8, 1.0, abs(uv.x)));
            return vec2f(g, exp(-uv.x * uv.x * 60.0) * env);
        }
        case 4: { // dust: a soft heap that thins from the inside
            let q = uv * 1.7 + vec2f(seed * 13.0, seed * 29.0);
            let n = fb(q + vec2f(0.0, age * 0.7)) * 0.65 + noise(q * 4.6) * 0.35;
            let g = smoothstep(0.02, 0.42, (1.0 - r) * 1.15 + (n - 0.5) * 0.85 - age * age * 0.75);
            let n2 = fb(q + vec2f(-0.22, 0.30)) * 0.65 + noise((q + vec2f(-0.10, 0.14)) * 4.6) * 0.35;
            return vec2f(g * (1.0 - smoothstep(0.72, 1.0, age)), clamp(0.62 + uv.y * 0.30 + (n - n2) * 2.2, 0.0, 1.0));
        }
        case 5: { // flame tongue
            let p = vec2f(uv.x, uv.y * 0.5 + 0.5);
            let n = fb(vec2f(uv.x * 2.2 + seed * 7.0, uv.y * 1.6 - age * 3.2 + seed * 11.0));
            let w = (1.0 - p.y) * 0.85 * smoothstep(0.0, 0.18, p.y) + 0.02;
            let e = w - abs(p.x) - (n - 0.42) * 0.55 * p.y - age * 0.35;
            return vec2f(smoothstep(0.0, 0.03, e), smoothstep(0.13, 0.18, e));
        }
        case 6: { // a leaf or a petal, turning over as it falls
            let t = abs(cos(age * 22.0 + seed * 20.0));
            let q = vec2f(uv.x, uv.y / (0.30 + 0.68 * t));
            let w = 0.50 * (1.0 - q.x * q.x) * (1.0 + 0.35 * q.x);
            let g = smoothstep(0.05, -0.05, abs(q.y) - w);
            return vec2f(g, clamp(0.35 + 0.55 * t - 0.45 * smoothstep(0.07, 0.0, abs(q.y)), 0.0, 1.0));
        }
        case 7: { // lightning along y
            let s = floor(age * 5.0) + seed * 31.0;
            let off = (noise(vec2f(uv.y * 3.5, s)) - 0.5) * 1.1 + (noise(vec2f(uv.y * 11.0, s + 5.0)) - 0.5) * 0.45;
            let d = abs(uv.x - off * (1.0 - uv.y * uv.y));
            let w = 0.10 * (1.0 - age);
            return vec2f(max(1.0 - smoothstep(w, w + 0.05, d), 0.35 * max(0.0, 1.0 - d * 2.2) * (1.0 - age)), 1.0 - smoothstep(0.0, w, d));
        }
        case 8: { // manga burst: wedges round an empty middle
            let n = 46.0;
            let id = floor((a / 6.28318 + 0.5) * n);
            let h = hash(vec2f(id, floor(seed * 90.0)));
            let f = abs(fract((a / 6.28318 + 0.5) * n) - 0.5) * 2.0;
            let inner = mix(0.25, 0.75, h) + age * 0.35;
            let g = step(0.3, h) * smoothstep(inner, inner + 0.05, r) * step(f, (r - inner) * 1.9) * (1.0 - smoothstep(0.92, 1.0, r));
            return vec2f(g * (1.0 - age), 0.7);
        }
        case 9: { // crescent slash
            let sweep = age * 2.6;
            let aa = a + 1.6;
            let on = smoothstep(sweep - 1.5, sweep - 0.2, aa) * (1.0 - smoothstep(sweep + 0.5, sweep + 0.9, aa));
            let w = 0.24 * on;
            let g = 1.0 - smoothstep(w * 0.7, w + 0.01, abs(r - 0.72));
            return vec2f(g * on, 1.0 - smoothstep(0.0, w * 0.6, abs(r - 0.76)));
        }
        case 10: { // the seal burned into the grass under a super shot
            let t = v.eye.w;
            let e1 = 1.0 - smoothstep(0.012, 0.03, abs(r - 0.93));
            let e2 = 1.0 - smoothstep(0.010, 0.025, abs(r - 0.66));
            let ticks = step(0.70, r) * step(r, 0.88) * step(0.72, fract((a + t * 1.3) * 24.0 / 6.28318));
            let b = a - t * 2.0;
            let tri = abs(cos(floor(0.5 + b / 2.0944) * 2.0944 - b) * r - 0.32);
            let e3 = 1.0 - smoothstep(0.012, 0.03, tri);
            let g = max(max(e1, e2), max(ticks * 0.8, e3 * step(r, 0.66)));
            return vec2f(g, g * 0.5);
        }
        case 11: { // twinkle
            let s = 0.05 / (abs(uv.x) * abs(uv.y) * 14.0 + 0.05) * max(0.0, 1.0 - r);
            return vec2f(smoothstep(0.25, 0.6, s), smoothstep(0.6, 1.0, s));
        }
        case 12: { // pillar of light
            let t = uv.y * 0.5 + 0.5;
            let w = (1.0 - age) * 0.8;
            let n = 0.8 + 0.2 * noise(vec2f(uv.x * 9.0, v.eye.w * 6.0));
            let g = (1.0 - smoothstep(w * 0.4, w + 0.05, abs(uv.x))) * (1.0 - t) * n;
            return vec2f(g, g * g);
        }
        default: { // 13: the marker ring under the chosen player
            let e = 1.0 - smoothstep(0.07, 0.10, abs(r - 0.80));
            let dash = smoothstep(0.12, 0.17, abs(fract((a + v.eye.w * 1.5) * 4.0 / 6.28318) - 0.5));
            return vec2f(e * dash, 0.2);
        }
    }
}

fn spinx(p: vec3f, a: f32) -> vec3f { let c = cos(a); let s = sin(a); return vec3f(p.x, p.y * c - p.z * s, p.y * s + p.z * c); }
fn spiny(p: vec3f, a: f32) -> vec3f { let c = cos(a); let s = sin(a); return vec3f(p.x * c + p.z * s, p.y, p.z * c - p.x * s); }
fn noise3(p: vec3f) -> f32 {
    let i = floor(p.z); let f = fract(p.z); let w = f * f * (3.0 - 2.0 * f);
    return mix(noise(p.xy + i * vec2f(37.0, 17.0)), noise(p.xy + (i + 1.0) * vec2f(37.0, 17.0)), w);
}
// a hoop of radius R whose axle is N, looked at down z: how bright here, and whether it passes in front (1) or behind (0)
fn hoop(uv: vec2f, N: vec3f, R: f32, w: f32) -> vec2f {
    let nz = select(-1.0, 1.0, N.z >= 0.0) * max(abs(N.z), 0.10);
    let z = -dot(N.xy, uv) / nz;
    let q = vec3f(uv, z);
    let d = (length(q) - R) * mix(1.0, abs(nz), 0.75);
    return vec2f(exp(-d * d / (w * w)) + 0.28 * exp(-abs(d) / (w * 3.5)), smoothstep(-0.08, 0.08, z));
}
fn hexes(p: vec2f) -> f32 { // distance to the nearest edge of a honeycomb
    let s = vec2f(1.0, 1.7320508);
    let a = (fract(p / s) - 0.5) * s; let b = (fract((p - s * 0.5) / s) - 0.5) * s;
    let g = abs(select(b, a, dot(a, a) < dot(b, b)));
    return 0.5 - max(dot(g, vec2f(0.5, 0.8660254)), g.x);
}
const ICE = vec3f(0.30, 0.86, 1.0);
const VIO = vec3f(0.55, 0.34, 1.0);
// The machines of light. Premultiplied: rgb is what they send out, a how much they hide and how strongly they bloom.
fn future(i: FOut, k: i32) -> vec4f {
    let uv = i.uv; let r = length(uv); let t = v.eye.w + i.d.z * 20.0; let c = i.c.rgb; let age = i.d.y;
    if (k == 14) {
        // a lamp in the night air: a hot core, a wide soft bloom, and the fine cross of light a lens gives it
        let a = atan2(uv.y, uv.x); let fl = 0.94 + 0.06 * sin(t * 2.3);
        let soft = pow(max(1.0 - r, 0.0), 2.6) * 0.42 + exp(-r * r * 26.0) * 0.55;
        let ray = (pow(abs(cos(a * 2.0 + 0.4)), 60.0) * 0.55 + pow(abs(cos(a * 2.0 + 1.2)), 130.0) * 0.30) * exp(-r * 3.6) * (1.0 - smoothstep(0.7, 1.0, r));
        let core = exp(-r * r * 190.0); let g = (soft + ray) * fl * i.c.a;
        return vec4f(c * g + vec3f(1.0, 0.95, 0.85) * core * i.c.a, g * 0.10);
    }
    if (k == 20) {
        // the light under a lamp, seen in the air: uv.y 1 at the lamp, -1 on the road
        let h = 0.5 - uv.y * 0.5; let half = mix(0.10, 0.92, h); let e = abs(uv.x) / half;
        let g = (1.0 - smoothstep(0.25, 1.0, e)) * pow(1.0 - h, 1.3) * smoothstep(0.0, 0.05, h) * i.c.a;
        return vec4f(c * g, 0.0);
    }
    if (k == 15) {
        // a cell of charge: a glass capsule, liquid light climbing in it, two hoops keeping it up
        let q0 = vec2f(uv.x * cos(0.22) - uv.y * sin(0.22), uv.x * sin(0.22) + uv.y * cos(0.22));
        let hw = 0.23; let hl = 0.34;
        let dy = q0.y - clamp(q0.y, -hl, hl); let d = length(vec2f(q0.x, dy)) - hw;
        var o = c * exp(-max(d, 0.0) * 7.0) * 0.40 * (1.0 - smoothstep(0.80, 1.0, r)); var a = exp(-max(d, 0.0) * 7.0) * 0.20 * (1.0 - smoothstep(0.80, 1.0, r));
        let inb = smoothstep(0.010, -0.010, d);
        let N1 = normalize(vec3f(0.22 + 0.10 * sin(t * 1.3), 1.0, 0.42)); let N2 = normalize(vec3f(0.22 - 0.10 * sin(t * 1.3), 1.0, 0.42 + 0.10 * cos(t)));
        let g1 = hoop(uv - vec2f(-0.05, 0.22 + 0.05 * sin(t * 1.7)), N1, 0.42, 0.016); let g2 = hoop(uv - vec2f(0.05, -0.22 - 0.05 * sin(t * 1.7)), N2, 0.42, 0.016);
        let back = g1.x * (1.0 - g1.y) + g2.x * (1.0 - g2.y); let front = g1.x * g1.y + g2.x * g2.y;
        o += mix(VIO, vec3f(1.0), 0.35) * back * (1.0 - inb); a += back * (1.0 - inb) * 0.7;
        if (d < 0.012) {
            let nx = clamp(q0.x / hw, -1.0, 1.0); let ny = clamp(dy / hw, -1.0, 1.0); let nz = sqrt(max(0.0, 1.0 - nx * nx - ny * ny));
            let flow = fb(vec2f(nx * 1.6 + 0.4 * sin(q0.y * 7.0 + t * 2.0), q0.y * 5.0 - t * 1.8));
            let wave = pow(0.5 + 0.5 * sin(q0.y * 16.0 - t * 5.5 + nx * nx * 2.2), 6.0);
            var s = mix(c * vec3f(0.05, 0.18, 0.34), c, smoothstep(0.30, 0.75, flow)) * (0.50 + 0.50 * nz) + vec3f(0.75, 0.97, 1.0) * wave * nz * 0.75;
            s = mix(s, vec3f(0.10, 0.12, 0.18) + vec3f(0.55, 0.62, 0.72) * smoothstep(0.35, 0.95, nz * 0.6 + 0.5 * smoothstep(0.7, 0.0, abs(nx + 0.45))), smoothstep(0.33, 0.345, abs(q0.y)));
            s += c * smoothstep(0.020, 0.006, abs(abs(q0.y) - 0.335)) * 1.4;
            s += mix(c, vec3f(1.0), 0.4) * pow(1.0 - nz, 2.6) * 0.9 + vec3f(1.0) * smoothstep(0.10, 0.03, abs(nx + 0.52)) * smoothstep(0.40, 0.20, abs(q0.y)) * 0.55;
            o = mix(o, s, inb); a = mix(a, 0.94, inb);
        }
        o += mix(VIO, vec3f(1.0), 0.45) * front; a = min(1.0, a + front * 0.8);
        return vec4f(o, a) * i.c.a;
    }
    if (k == 16) {
        // what is picked up comes apart: a shell of honeycomb runs outwards and fades cell by cell
        let e = 1.0 - pow(1.0 - age, 3.0); let front = 0.16 + 0.80 * e;
        let band = exp(-pow((r - front) / (0.045 + 0.05 * age), 2.0));
        let wake = smoothstep(front - 0.55, front, r) * (1.0 - smoothstep(front - 0.01, front + 0.02, r));
        let p = uv * 7.0; let edge = 1.0 - smoothstep(0.015, 0.075, hexes(p));
        let cell = noise(floor(p * 1.2) * 3.1 + i.d.z * 40.0);
        let on = smoothstep(age * 1.25 - 0.15, age * 1.25 + 0.15, cell);
        let fade = (1.0 - age) * (1.0 - age);
        let core = exp(-r * r * 26.0) * pow(1.0 - age, 5.0);
        let g = band * 0.9 * (1.0 - age) + wake * (0.10 + 0.85 * edge) * on * fade + core;
        return vec4f(mix(c, vec3f(1.0), clamp(band * 0.55 + core, 0.0, 1.0)) * g, g * 0.55) * i.c.a;
    }
    if (k == 17) {
        // a pulse over the ground: a bright front, two thin echoes, ticks turning slowly inside
        let e = 1.0 - pow(1.0 - age, 2.6); let f = 0.94 * e; let w = 0.010 + 0.035 * (1.0 - age);
        let l1 = exp(-pow((r - f) / w, 2.0)); let l2 = exp(-pow((r - f * 0.78) / 0.010, 2.0)) * 0.5; let l3 = exp(-pow((r - f * 0.58) / 0.008, 2.0)) * 0.35;
        let body = smoothstep(f - 0.45, f, r) * step(r, f) * 0.16;
        let an = atan2(uv.y, uv.x) + v.eye.w * 0.8; let tick = smoothstep(0.80, 0.92, cos(an * 36.0)) * smoothstep(0.045, 0.02, abs(r - f * 0.88)) * 0.7;
        let g = (l1 + l2 + l3 + body + tick) * (1.0 - age) * (1.0 - smoothstep(0.96, 1.0, r));
        return vec4f(mix(c, vec3f(1.0), l1 * 0.6) * g, g * 0.5) * i.c.a;
    }
    if (k == 18) {
        // the air parting round a sprinter: threads of light leaving the middle, never crossing it
        let dir = uv / max(r, 0.001);
        let thr = noise(dir * 17.0 + 40.0); let thr2 = noise(dir * 41.0 + 11.0);
        let run = noise(vec2f(thr * 60.0, log(max(r, 0.05)) * 2.6 - t * 3.4));
        let th = pow(smoothstep(0.45, 0.95, thr * 0.62 + thr2 * 0.38), 1.6);
        let ring = smoothstep(0.34, 0.62, r) * (1.0 - smoothstep(0.66, 1.0, r));
        let up = smoothstep(-0.75, -0.25, uv.y);
        let shell = exp(-pow((r - 0.60 - 0.02 * sin(t * 2.0)) / 0.055, 2.0)) * 0.10;
        let g = (th * smoothstep(0.30, 0.85, run) * 0.95 * ring + shell) * up;
        return vec4f(mix(ICE, VIO, smoothstep(0.45, 0.95, r)) * g, g * 0.35) * i.c.a;
    }
    // 19: a jet of ions, its nozzle at uv.y = -1
    let y = uv.y * 0.5 + 0.5;
    let w = mix(0.62, 0.16, pow(y, 0.7));
    let sway = (noise(vec2f(y * 3.0 - t * 5.0, i.d.z * 9.0)) - 0.5) * 0.5 * y;
    let x = (uv.x + sway) / w; let body = exp(-x * x * 2.6);
    let turb = 0.55 + 0.75 * fb(vec2f(uv.x * 2.2 + i.d.z * 5.0, y * 4.0 - t * 7.0));
    let shock = 0.80 + 0.35 * cos(y * 30.0 - t * 2.0) * exp(-y * 3.0);
    let env = smoothstep(0.0, 0.05, y) * pow(1.0 - y, 1.35);
    let g = body * turb * shock * env; let hot = exp(-x * x * 13.0) * pow(1.0 - y, 2.8);
    return vec4f(mix(ICE, VIO, smoothstep(0.10, 0.75, y)) * g * 1.15 + vec3f(1.0) * hot * 0.85, (g + hot) * 0.55) * i.c.a;
}
@fragment fn fs_add(i: FOut) -> @location(0) vec4f {
    let kind = i32(i.d.x + 0.5);
    if (kind >= 14) { return future(i, kind); }
    let s = shape(i.uv, kind, i.d.y, i.d.z);
    // soft glows and pillars stay tinted and let the scene through; only cores go white
    let soft = i.d.x < 0.5 || abs(i.d.x - 12.0) < 0.5;
    let c = mix(i.c.rgb, vec3f(1.0, 0.98, 0.92), s.y * select(0.72, 0.12, soft));
    let k = s.x * i.c.a * select(1.0, 0.62, soft);
    return vec4f(c * k, k * select(0.80, 0.55, soft));
}

// dust, confetti and petals: covered, not added, and lit by the hour
// Drawn with a pen, for a knock: 21 the burst of a comic, 22 a chip, 23 a splinter. Flat colours, an ink line round them, and
// nothing round about them: every edge is straight and every corner sharp.
// how far inside a burst of n spikes, long and short by turns, with its hollows at r = low
fn spikes(p: vec2f, n: f32, long: f32, short: f32, low: f32, seed: f32) -> f32 {
    let q = (atan2(p.y, p.x) / 6.2831853 + 0.5) * n; let id = floor(q); let f = (fract(q) - 0.5) * 6.2831853 / n; let b = 3.14159265 / n;
    let tip = mix(long, short, id - 2.0 * floor(id * 0.5)) * (0.80 + 0.20 * hash(vec2f(id, seed)));
    let e = normalize(vec2f(low * cos(b) - tip, low * sin(b))); let o = length(p) * vec2f(cos(f), abs(sin(f))) - vec2f(tip, 0.0);
    return -(o.x * e.y - o.y * e.x);
}
// how far inside a flat stone with n straight sides
fn chip(p: vec2f, n: i32, seed: f32) -> f32 {
    var d = 9.0;
    for (var k = 0; k < n; k++) { let a = (f32(k) + 0.55 * hash(vec2f(f32(k), seed))) * 6.2831853 / f32(n) + seed; d = min(d, 0.42 + 0.26 * hash(vec2f(seed, f32(k) + 4.0)) - dot(p, vec2f(cos(a), sin(a)))); }
    return d;
}
fn pen(i: FOut, k: i32, px: f32) -> vec4f {
    let p = i.uv; let age = i.d.y; let ink = vec3f(0.10, 0.07, 0.20); let seed = floor(i.d.z * 97.0);
    var c = i.c.rgb; var al = 0.0;
    if (k == 21) {
        // burst within burst, white hot in the middle; the hole that ends it is as sharp as the rest
        let d = spikes(p, 14.0, 0.99, 0.62, 0.36, seed);
        al = smoothstep(0.0, px, d);
        c = mix(ink, c, smoothstep(0.040, 0.040 + px, d));
        c = mix(c, vec3f(1.0, 0.82, 0.22), smoothstep(0.0, px, spikes(p / 0.68, 14.0, 0.99, 0.62, 0.36, seed)));
        c = mix(c, vec3f(1.0, 0.98, 0.90), smoothstep(0.0, px, spikes(p / 0.40, 14.0, 0.99, 0.62, 0.36, seed)));
        let h = max(0.001, (age - 0.45) / 0.55 * 1.05); let g = spikes(p / h, 14.0, 0.99, 0.62, 0.36, seed) * h;
        c = mix(c, ink, step(0.45, age) * smoothstep(-0.035 - px, -0.035, g)); al *= 1.0 - step(0.45, age) * smoothstep(-px, 0.0, g);
    } else if (k == 22) {
        let d = chip(p, 5, seed); al = smoothstep(0.0, px, d);
        // two faces, one in the light
        c = mix(c * vec3f(0.62, 0.56, 0.80), c, step(0.0, dot(p, vec2f(cos(seed), sin(seed))) + 0.10));
        c = mix(ink, c, smoothstep(0.11, 0.11 + px, d));
    } else {
        // long and thin, three corners
        let d = min(min(p.y + 0.42, 0.90 - abs(p.x) * 2.6 - p.y) * 0.62, 1.0); al = smoothstep(0.0, px, d);
        c = mix(ink, c, smoothstep(0.10, 0.10 + px, d));
    }
    al *= i.c.a; return vec4f(c * mix(vec3f(1.0), v.light.rgb, 0.35) * al, al);
}
@fragment fn fs_mix(i: FOut) -> @location(0) vec4f {
    let kd = i32(i.d.x + 0.5); let fw = max(length(vec2f(fwidth(i.uv.x), fwidth(i.uv.y))), 0.004); if (kd >= 21) { return pen(i, kd, fw); }
    let s = shape(i.uv, i32(i.d.x + 0.5), i.d.y, i.d.z);
    let a = s.x * i.c.a;
    let c = i.c.rgb * mix(select(vec3f(0.90), vec3f(0.80, 0.77, 0.72), i.d.x > 3.5 && i.d.x < 4.5), vec3f(1.0), s.y) * v.light.rgb;
    return vec4f(c * a, a);
}

// ---- the ball's ribbon ---------------------------------------------------------------------------
struct ROut {
    @builtin(position) clip: vec4f,
    @location(0) uv: vec2f,
    @location(1) c: vec4f,
};
@vertex fn vs_rib(@location(0) pos: vec3f, @location(1) uv: vec2f, @location(2) col: vec4f) -> ROut {
    var o: ROut;
    o.clip = v.vp * vec4f(pos, 1.0);
    o.uv = uv;
    o.c = col;
    return o;
}
@fragment fn fs_rib(i: ROut) -> @location(0) vec4f {
    // uv.x: 0 at the bike .. 1 at the tail, uv.y: -1..1 across. A soft sheet with a bright wire in it and light running back along it
    let t = i.uv.x; let y = i.uv.y; let tm = v.eye.w;
    let fade = pow(1.0 - t, 1.5) * smoothstep(0.0, 0.05, t);
    let bend = 0.34 * sin(t * 7.0 - tm * 5.0) * t;
    let wire = exp(-pow((y - bend) / 0.13, 2.0));
    let wire2 = exp(-pow((y + bend * 1.3) / 0.07, 2.0)) * 0.6;
    let sheet = exp(-y * y * 3.2) * (0.35 + 0.40 * fb(vec2f(t * 7.0 - tm * 6.0, y * 1.6 + 3.0)));
    let run = 0.65 + 0.60 * pow(0.5 + 0.5 * sin(t * 26.0 - tm * 20.0), 4.0);
    let g = (sheet * 0.75 + (wire + wire2) * run) * fade * (1.0 - smoothstep(0.86, 1.0, abs(y))) * i.c.a;
    let c = mix(mix(i.c.rgb, vec3f(0.55, 0.34, 1.0), smoothstep(0.15, 0.85, t)), vec3f(1.0), wire * 0.55 * (1.0 - t));
    return vec4f(c * g, g * 0.45);
}
