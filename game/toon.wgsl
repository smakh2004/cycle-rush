// Cycle Rush: the road, the land, the trees, the lake and the riders.
//
// The player is always at the world's origin and the course slides past underneath, so nothing here ever
// gets far from zero. q is the place on the course: across, up, along.
// The scene's alpha is not opacity: it carries how much a pixel glows, for the bloom in post.wgsl.
struct U {
    vp: mat4x4f,
    lvp: mat4x4f,
    eye: vec4f,      // xyz, w = seconds
    sun: vec4f,      // direction to the light, w = how dark its shadows are
    sunCol: vec4f,
    skyAmb: vec4f,
    gndAmb: vec4f,   // w = autumn
    fog: vec4f,      // rgb, w = density
    p: vec4f,        // x = night 0..1, y = outline px, z = canvas height px, w = crowd excitement
    rim: vec4f,
    blob: array<vec4f, 12>, // contact shadows: xyz, radius
    lamp: array<vec4f, 8>,  // xyz, w = intensity
    flashP: vec4f,   // the effects' own light: xyz, radius
    flashC: vec4f,   // w = which strip of the strips of land this is
    skyTop: vec4f,
    skyHor: vec4f,
    camR: vec4f,     // camera right, w = tan(half fov) * aspect
    camU: vec4f,     // camera up, w = tan(half fov)
    camF: vec4f,     // w = the road's height over the lake where the player is
    disc: vec4f,     // where the sun or moon hangs in the sky, w = size
    org: vec4f,      // the player's place along the course, the bend there and its slope, extra metres of land behind
    mvp: mat4x4f,    // the camera under the road, whose picture is reflT
    rain: vec4f,     // x = how wet the road is, y = PLACE, z = how hard it rains, w = how much snow there is
    fall: vec4f,     // x = how fast we ride through it, y = metres ridden since the start, z = the bend's lean
};
@group(0) @binding(0) var<uniform> u: U;
struct Body {
    bone: array<vec4f, 39>, // rows of 13 3x4 matrices
    col: array<vec4f, 7>,   // skin, hair, cap, tee, jeans, the red on the shoes, bag; the first's w: 1 on the bike
    q: vec4f,               // mood, blink, wind, how far the mouth is open
    s: vec4f,               // height, which body
    fg: array<vec4f, 3>,    // how far each finger is bent: the left hand's four, the right's; then thumbs and how far spread
};
@group(0) @binding(1) var<uniform> bd: Body;
@group(1) @binding(0) var shT: texture_depth_2d;
@group(1) @binding(1) var shS: sampler_comparison;
@group(1) @binding(2) var skyA: texture_2d<f32>; // the clouds as they were, and as they are becoming
@group(1) @binding(3) var skyB: texture_2d<f32>;
@group(1) @binding(4) var skyS: sampler;
@group(1) @binding(6) var reflT: texture_2d<f32>; // the road's mirror: everything seen from under it
@group(1) @binding(5) var airT: texture_2d<f32>; // the light scattered in the air, every way one can look (air.wgsl)

struct VIn {
    @location(0) pos: vec3f,
    @location(1) nrm: vec3f,
    @location(2) snrm: vec3f,
    @location(3) i0: vec4f, // column 0, w = material
    @location(4) i1: vec4f, // column 1, w = taper towards +y
    @location(5) i2: vec4f, // column 2, w = param 1
    @location(6) i3: vec4f, // position, w = param 2
    @location(7) colA: vec4f,
    @location(8) colB: vec4f,
};
struct VOut {
    @builtin(position) clip: vec4f,
    @location(0) w: vec3f,
    @location(1) n: vec3f,
    @location(2) l: vec3f,
    @location(3) colA: vec4f,
    @location(4) colB: vec4f,
    @location(5) @interpolate(flat) m: vec4f, // material, param 1, param 2, -
    @location(6) q: vec3f,
    @location(7) ao: f32,
    @location(8) @interpolate(flat) still: f32, // 1 on what stands by the road, where snow can stay
};

const M_PLAIN = 0.0;
const M_HEAD = 1.0;
const M_SHIRT = 2.0;
const M_PAINT = 3.0;
const M_LEAF = 4.0;
const M_TILE = 7.0;
const M_WALL = 18.0;
const M_LAMP = 5.0;
const M_HAIR = 6.0;
const M_FROND = 8.0;
const M_STRIPE = 9.0;
const M_GLOW = 10.0;
const M_ROCK = 11.0;
const M_WOOD = 12.0;
const M_PINE = 13.0;
const M_BARK = 14.0;
const M_CROWN = 15.0;
const M_WHEEL = 16.0;
const M_HOLO = 17.0;
const M_GRAF = 30.0;
const M_STONE = 19.0;
const M_GOLD = 20.0;
const M_NEON = 21.0;
const M_HULL = 22.0;
const M_TOWER = 23.0;
const M_CAR = 24.0;

// ---- the course; the same formulas as track.as
const LEN = 1080.0;
const K0 = 0.00581776417;
fn italy() -> bool { return abs(u.rain.y - 1.0) < 0.5; } // the narrow street, PLACE 1 in track.as
fn city() -> bool { return abs(u.rain.y - 2.0) < 0.5; } // PLACE 2
fn gorge() -> bool { return u.rain.y > 2.5; } // the road in the cliff, PLACE 3
fn bay() -> f32 { return 1.0 - min(u.rain.y, 1.0); }
fn bend(s: f32) -> f32 { return 30.0 * sin(2.0 * K0 * s) + 9.0 * sin(3.0 * K0 * s + 1.0) + 4.5 * sin(6.0 * K0 * s + 0.5) + 2.5 * sin(11.0 * K0 * s + 1.3) + select(0.0, 2.2 * sin(14.0 * K0 * s + 0.4), gorge()); }
fn rel(d: f32) -> f32 { return bend(u.org.x + d) - u.org.y - u.org.z * d; }
fn hill(s: f32) -> f32 { return 4.0 + 1.2 * sin(2.0 * K0 * s + 2.2) + 0.6 * sin(5.0 * K0 * s) + select(0.0, 8.0 * sin(K0 * s + 0.5) + 3.0 * sin(3.0 * K0 * s), gorge()); }
fn rise(d: f32) -> f32 { return hill(u.org.x + d) - u.camF.w; }
fn lake(s: f32) -> f32 { return smoothstep(-0.86, -0.66, cos(K0 * (s - 216.0))) * bay(); }
fn meadow(s: f32) -> f32 { return smoothstep(0.80, 0.93, cos(K0 * (s - 860.0))) * bay(); }
// golden country between the woods
fn field(s: f32) -> f32 { return smoothstep(0.15, 0.55, sin(3.0 * K0 * s + 2.6)) * bay(); }
fn pave(s: f32) -> f32 { if (gorge()) { return 0.0; } return max(1.0 - bay(), (1.0 - smoothstep(0.90, 0.96, cos(K0 * (s - 560.0)))) * (1.0 - smoothstep(0.90, 0.95, cos(K0 * (s - 310.0))))); }
// the street lamps: how far apart, how far out (left ones a hand further by the sea), how high
fn gap() -> f32 { return select(40.0, 20.0, italy()); }
fn lampAt(left: bool, town: f32) -> vec2f { if (italy()) { return vec2f(select(5.35, -5.35, left), 3.65); } return vec2f(select(6.4, -6.6, left), mix(5.2, 6.4, town)); }
// how far it is to the middle of the nearest wood and the nearest tunnel, as in track.as
fn off(s: f32, a: vec2f) -> f32 { let q = s - LEN * floor(s / LEN); return min(abs(q - a.x), abs(q - a.y)); }
fn wooded(s: f32) -> f32 { return select(0.0, 1.0 - smoothstep(48.0, 76.0, off(s, vec2f(150.0, 680.0))), gorge()); }
// the wood on the gorge's side is a round hill: the further from the road, the shorter
fn grove(x: f32, s: f32) -> f32 { return select(0.0, 1.0 - smoothstep(48.0, 76.0, off(s, vec2f(150.0, 680.0)) + 0.62 * max(x - 16.0, 0.0)), gorge()); }
fn bored(s: f32) -> f32 { return off(s, vec2f(525.0, 905.0)); }
fn ledge(x: f32, s: f32) -> f32 {
    let t = abs(x) - 6.6;
    if (t <= 0.0) { return 0.0; }
    let wd = grove(x, s); var h = open_(x, s, t);
    if (x > 0.0) { h = mix(h, 25.0 * smoothstep(1.0, 6.5, t) - 88.0 * smoothstep(14.0, 96.0, t + 7.0 * sin(41.0 * K0 * s)), 1.0 - smoothstep(35.0, 45.0, bored(s))) + yonder(s, t); }
    return mix(h, select(4.4 * smoothstep(0.8, 11.0, t) + 30.0 * smoothstep(13.0, 60.0, t), 3.6 * smoothstep(0.8, 13.0, t) + 15.0 * smoothstep(18.0, 70.0, t), x > 0.0) + 0.5 * sin(x * 0.35 + 36.0 * K0 * s) * smoothstep(3.0, 10.0, t), wd);
}
// the other side of the gorge: beyond the river a cliff, a green shelf and a cliff again, with buttresses; t as in ledge()
fn yonder(s: f32, t: f32) -> f32 {
    let q = t + 9.0 * sin(19.0 * K0 * s) + 5.0 * sin(47.0 * K0 * s + 1.0);
    return (0.86 + 0.20 * sin(7.0 * K0 * s + 2.0)) * (52.0 * smoothstep(138.0, 166.0, q) + 12.0 * smoothstep(166.0, 204.0, q) + 54.0 * smoothstep(204.0, 236.0, q));
}
fn open_(x: f32, s: f32, t: f32) -> f32 {
    if (x > 0.0) { return -3.0 * smoothstep(0.9, 1.5, t) - 60.0 * (1.0 - exp(-pow(t / 46.0, 1.6))) + 3.5 * sin(x * 0.11 + 14.0 * K0 * s) * sin(9.0 * K0 * s - x * 0.07) * smoothstep(8.0, 30.0, t); }
    let q = t - 1.9 - 0.7 * sin(23.0 * K0 * s) - 0.35 * sin(61.0 * K0 * s + 1.0);
    return (0.80 + 0.20 * sin(5.0 * K0 * s + 1.0)) * (22.0 * smoothstep(0.0, 5.5, q) + 19.0 * smoothstep(7.0, 12.5, q)) + 36.0 * smoothstep(14.0, 90.0, t);
}
fn ground(x0: f32, s: f32) -> f32 {
    if (gorge()) { return ledge(x0, s); }
    let x = lane(x0, s);
    let t = abs(x) - select(6.6, 4.1, italy());
    if (t <= 0.0) { return 0.0; }
    let sea = select(0.0, lake(s), x < 0.0);
    let pv = pave(s); let t0 = mix(1.5, 7.2, pv);
    let b = select(mix(2.0 + 1.8 * sin(4.0 * K0 * s + 2.0), -0.8, meadow(s)), 1.4 + 1.6 * sin(3.0 * K0 * s + 0.6), x < 0.0);
    let land = mix(b * smoothstep(t0, 24.0, t) + select(22.0 * smoothstep(40.0, 130.0, t), 34.0 * smoothstep(17.0, 96.0, t), x > 0.0),
        (1.1 - hill(s)) * smoothstep(t0, 14.0, t) - 2.6 * smoothstep(14.0, 38.0, t) - 5.0 * smoothstep(38.0, 90.0, t), sea);
    return select(0.15, 0.07, italy()) * pv * smoothstep(0.0, 0.3, t) - 0.35 * sin(clamp(t / 2.6, 0.0, 1.0) * 3.14159) * (1.0 - pv) + land
        + 0.5 * sin(x * 0.35 + s * 0.20943951) * sin(s * 0.13962634 - x * 0.2) * smoothstep(mix(2.0, 8.0, pv), mix(8.0, 16.0, pv), t) * (1.0 - 0.8 * sea);
}
// where the street splits, PLACE 4: split(), lane() and FORKS in track.as
fn forked() -> bool { return abs(u.rain.y - 1.25) < 0.1; }
fn part(q: f32, a: f32, b: f32, r: f32) -> f32 { return smoothstep(a, a + r, q) * (1.0 - smoothstep(b - r, b, q)); }
fn split(s: f32) -> f32 { let q = s - LEN * floor(s / LEN); return 13.0 * part(q, 120.0, 360.0, 70.0) + 21.0 * part(q, 440.0, 720.0, 95.0) + 13.0 * part(q, 800.0, 1010.0, 70.0); }
fn lane(x: f32, s: f32) -> f32 {
    if (!forked()) { return x; }
    let d = split(s); if (d < 0.01) { return x; }
    let q = s - LEN * floor(s / LEN); let a = abs(x) - d;
    if (q > 435.0 && q < 725.0 && abs(x) < abs(a)) { return x; }
    return select(a, -a, x < 0.0);
}
// x across from the middle of the (nearest) street
fn spot(w: vec3f) -> vec3f { let s = u.org.x - w.z; return vec3f(lane(w.x - rel(-w.z), s), w.y - rise(-w.z), s); }

fn is(m: f32, k: f32) -> bool { return abs(m - k) < 0.5; }

fn hash21(p: vec2f) -> f32 {
    var q = fract(p * vec2f(0.1031, 0.1130));
    q += dot(q, q.yx + 33.33);
    return fract((q.x + q.y) * q.x);
}
fn vnoise(p: vec2f) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2f(1.0, 0.0)), w.x),
               mix(hash21(i + vec2f(0.0, 1.0)), hash21(i + vec2f(1.0, 1.0)), w.x), w.y);
}
fn fbm(p: vec2f) -> f32 {
    return vnoise(p) * 0.55 + vnoise(p * 2.1 + 7.3) * 0.28 + vnoise(p * 4.3 + 3.1) * 0.17;
}

// Gusts cross the land in long fronts, one behind another, with calmer air between. 0 still, 1 blowing hard
fn wind(q: vec2f) -> f32 {
    let t = u.eye.w;
    let front = q.x * 0.10 + q.y * 0.075 + 2.4 * vnoise(q * 0.045 + 5.0) - t * 1.15;
    let roll = pow(0.5 + 0.5 * sin(front), 2.2);
    return clamp(0.16 + 0.84 * roll * (0.55 + 0.45 * vnoise(q * 0.16 - vec2f(t * 0.5, t * 0.3))) + 0.10 * vnoise(q * 0.7 - t), 0.0, 1.0);
}
fn place(v: VIn) -> vec3f {
    var p = v.pos;
    let t = mix(1.0, v.i1.w, p.y + 0.5);
    p = vec3f(p.x * t, p.y, p.z * t);
    var w = v.i0.xyz * p.x + v.i1.xyz * p.y + v.i2.xyz * p.z + v.i3.xyz;
    let time = u.eye.w;
    if (is(v.i0.w, M_PINE)) {
        let k = p.y + 0.5;
        w.x += sin(time * 1.1 + v.i3.x * 0.4 + v.i3.z * 0.2) * 0.012 * v.i3.w * k * k;
        w.y += sin(time * 2.3 + p.x * 9.0 + v.i3.x) * 0.03 * length(p.xz);
    } else if (is(v.i0.w, M_LEAF)) {
        // wind goes over the grass in waves; the tips give, the roots do not
        let k = p.y + 0.5;
        let gust = wind(vec2f(v.i3.x, -v.i3.z));
        let own = v.snrm.y * 5.0 + v.i3.x * 1.7 + v.i3.z * 1.3;
        // bowed over by the gust, springing back after it, shivering all the while
        let bow = gust * 1.55 + sin(time * 2.1 + own * 0.4) * (0.10 + 0.22 * gust) + sin(time * 6.5 + own) * 0.10 * gust;
        let a = v.i2.w * k * k * 2.1;
        w.x += bow * a; w.z -= bow * 0.62 * a + sin(time * 1.7 + own) * 0.18 * a;
        w.y -= bow * bow * a * 0.42;
    } else if (is(v.i0.w, M_ROCK) && v.i3.w > 0.5) {
        // a cliff: ledges and corners
        let k = v.i3.x * 0.7 + v.i3.z * 0.31;
        let j = vec3f(hash21(floor(p.xy * 5.0 + 9.0) + k), hash21(floor(p.yz * 5.0 + 9.0) + k + 3.0), hash21(floor(p.zx * 5.0 + 9.0) + k + 7.0)) - 0.5;
        w += (v.i0.xyz * j.x + v.i1.xyz * j.y * 0.6 + v.i2.xyz * j.z) * 0.24;
    } else if (is(v.i0.w, M_CROWN)) {
        // no two heads alike: knocked into lumps
        let k = v.i2.w * 3.7 + v.i3.x * 0.13;
        let lump = vnoise(p.xy * 5.0 + p.zz * 3.0 + k) * 0.6 + vnoise(p.zy * 11.0 + p.xx * 7.0 - k) * 0.4;
        w += (v.i0.xyz * p.x + v.i1.xyz * p.y + v.i2.xyz * p.z) * (lump - 0.5) * 0.62;
        let t = time * 1.3 + v.i2.w;
        w += vec3f(sin(t + p.y * 3.0), sin(t * 1.7 + p.x * 5.0) * 0.6, cos(t * 0.9 + p.x * 3.0)) * 0.07 * (0.6 + 0.4 * sin(time * 0.5 + v.i3.x * 0.1));
    } else if (is(v.i0.w, M_FROND)) {
        // the tip moves most
        w.y += sin(time * 1.9 + v.i3.x + v.i2.w * 3.0) * 0.16 * p.z * p.z;
        w.x += sin(time * 1.3 + v.i3.z + v.i2.w) * 0.12 * p.z * p.z;
    }
    return w;
}

// the roadside is stored at its place on the course and slid to where the player is
fn wayside(v: VIn) -> vec3f {
    var w = place(v);
    var d = -v.i3.z - u.org.x;
    d -= LEN * floor((d + 100.0) / LEN);
    if (is(v.i0.w, M_LEAF)) {
        // every blade stands on the ground, and sinks into it before the last of them are left out
        let lawn = is(v.i3.w, 1.0);
        if (lawn) { w.y += ground(w.x, -w.z) - ground(v.i3.x, -v.i3.z); }
        w.y -= v.i1.y * (v.pos.y + 0.55) * select(smoothstep(120.0, 165.0, d), smoothstep(62.0, 100.0, d), lawn);
    }
    // what stands on a way of its own is stored a thousand metres out for each, and bends with it
    if (forked()) { let k = round(v.i3.x / 1000.0); w.x += k * (split(-w.z) - 1000.0); }
    w.z = -d + (w.z - v.i3.z);
    w.x += rel(-w.z);
    w.y += rise(-w.z);
    if (is(v.i0.w, M_LEAF)) {
        // and whoever rides past parts it
        let k = v.pos.y + 0.5;
        for (var j = 0; j < 4; j++) {
            let b = u.blob[j]; let e = w - b.xyz;
            let f = (1.0 - smoothstep(0.4, 3.4, length(e.xz))) * step(0.1, b.w) * k * k;
            w += vec3f(sign(e.x) * 0.34, -0.16, 0.22) * f;
        }
    }
    return w;
}

// the inverse transpose, for columns that stay at right angles
fn turn(v: VIn, n: vec3f) -> vec3f {
    return normalize(v.i0.xyz * (n.x / max(dot(v.i0.xyz, v.i0.xyz), 1e-6))
        + v.i1.xyz * (n.y / max(dot(v.i1.xyz, v.i1.xyz), 1e-6))
        + v.i2.xyz * (n.z / max(dot(v.i2.xyz, v.i2.xyz), 1e-6)));
}

fn vout(v: VIn, w: vec3f) -> VOut {
    var o: VOut;
    o.clip = u.vp * vec4f(w, 1.0);
    o.w = w;
    o.n = turn(v, v.nrm);
    o.l = v.pos;
    o.colA = v.colA;
    o.colB = v.colB;
    o.m = vec4f(v.i0.w, v.i2.w, v.i3.w, v.snrm.x);
    o.ao = v.snrm.y;
    o.q = spot(w);
    return o;
}
@vertex fn vs(v: VIn) -> VOut { var o = vout(v, place(v)); o.still = 0.0; return o; }
@vertex fn vs_still(v: VIn) -> VOut { var o = vout(v, wayside(v)); o.still = 1.0; return o; }
@vertex fn vs_still_shadow(v: VIn) -> @builtin(position) vec4f { return u.lvp * vec4f(wayside(v), 1.0); }

@vertex fn vs_shadow(v: VIn) -> @builtin(position) vec4f {
    return u.lvp * vec4f(place(v), 1.0);
}
@fragment fn fs_shadow() {}

fn shadowAt(w: vec3f, bias: f32) -> f32 {
    let q = u.lvp * vec4f(w, 1.0);
    let uv = vec2f(q.x * 0.5 + 0.5, 0.5 - q.y * 0.5);
    let e = 0.7 / 2048.0;
    let z = q.z - bias;
    var s = textureSampleCompareLevel(shT, shS, uv + vec2f(-e, -e), z);
    s += textureSampleCompareLevel(shT, shS, uv + vec2f(e, -e), z);
    s += textureSampleCompareLevel(shT, shS, uv + vec2f(-e, e), z);
    s += textureSampleCompareLevel(shT, shS, uv + vec2f(e, e), z);
    let edge = max(abs(q.x), abs(q.y));
    let inside = 1.0 - smoothstep(0.92, 1.0, edge);
    return mix(1.0, s * 0.25, inside * u.sun.w);
}

// the cars at the crossings (cab() in forest.as): headlamps down the side street and across the avenue, coloured light under the racers
fn cars(w: vec3f, n: vec3f) -> vec3f {
    let q = spot(w); let cs = q.z - 120.0 * floor(q.z / 120.0) - 110.0; if (abs(cs) > 9.0 || abs(q.x) > 32.0) { return vec3f(0.0); }
    let f = select(-1.0, 1.0, q.x > 0.0); let ax = abs(q.x); let up = smoothstep(-0.2, 0.6, n.y); var c = vec3f(0.0); let on = max(u.p.x, 0.0);
    // the first car's nose is at 10.15, in the lane at -2
    for (var e = -1; e < 2; e += 2) {
        let a = 10.1 - ax; let b = cs + f * 2.0 - 0.56 * f32(e); let wide = 0.35 + a * 0.22;
        c += vec3f(1.0, 0.90, 0.70) * on * 1.5 * smoothstep(0.0, 0.9, a) * exp(-a * 0.24) * exp(-b * b / (wide * wide)) * exp(-max(q.y, 0.0) * 0.9) * step(0.0, a);
    }
    let n0 = i32(floor(((q.z - 100.0) / 120.0) - 9.0 * floor((q.z - 100.0) / 1080.0)) + 0.5) * 2 + select(1, 0, f > 0.0);
    let gas = array<vec3f, 3>(vec3f(0.05, 0.75, 1.0), vec3f(1.0, 0.06, 0.40), vec3f(0.38, 0.12, 1.0));
    for (var k = 0; k < 5; k++) {
        let away = k > 2; let j = k - 3; let kind = select((n0 + k) % 3, (n0 + 1 + j) % 3, away); let id = select(n0 + k * 2, n0 + 3 + j, away);
        let p = vec2f(ax - select(12.3 + 5.4 * f32(k), 15.0 + 7.5 * f32(j), away), cs + select(f, -f, away) * 2.0);
        if (kind == 1) { let d = length(max(abs(p) - vec2f(1.7, 0.62), vec2f(0.0))); c += gas[id % 3] * (0.10 + 1.5 * on) * exp(-d * 2.1) * exp(-max(q.y, 0.0) * 3.0) * up; }
        c -= vec3f(0.62) * exp(-pow(length(max(abs(p) - vec2f(1.75, 0.55), vec2f(0.0))) * 3.0, 2.0)) * step(q.y, 0.05) * select(1.0, 0.45, kind == 1);
        let t = p.x - select(2.3, -2.3, away); c += vec3f(1.0, 0.08, 0.06) * on * 0.55 * exp(-(t * t + p.y * p.y * 0.7) * 1.1) * exp(-max(q.y, 0.0) * 1.2) * up;
    }
    return c;
}
fn lamps(w: vec3f, n: vec3f) -> vec3f {
    var c = vec3f(0.0);
    if (u.p.x > 0.01) {
        // a lamp every 40 m
        let q = spot(w);
        let k = (floor(q.z / gap()) + 0.5) * gap(); let far = select(19.0, 11.5, italy());
        let town = smoothstep(0.4, 0.6, pave(k));
        for (var e = 0; e < 2; e++) {   // on the land side, and along the promenade
            let d = vec3f(lampAt(e == 1, town) - q.xy, q.z - k);
            let r = length(d);
            let a = max(0.0, 1.0 - r / far);
            c += vec3f(1.0, 0.66, 0.32) * (a * a * u.p.x * 1.7 * smoothstep(-0.1, 0.4, dot(n, d) / r) * select(1.0, town, e == 1));
        }
    }
    if (u.p.x > 0.01) {
        // the signs over the shops colour the wall and the pavement under them
        let q = spot(w); let k = smoothstep(0.4, 0.6, pave(q.z)) * u.p.x * select(bay(), 1.35, city());
        if (k > 0.0) { let h = vnoise(vec2f(q.z * 0.11, 5.0)); let hue = mix(mix(vec3f(1.0, 0.16, 0.50), vec3f(0.10, 0.75, 1.0), smoothstep(0.35, 0.50, h)), vec3f(1.0, 0.55, 0.12), smoothstep(0.55, 0.68, h)); c += hue * k * 0.42 * exp(-abs(select(q.x, abs(q.x), city()) - 11.5) * 0.30) * exp(-abs(q.y - 4.0) * 0.22); }
    }
    let d = u.flashP.xyz - w;
    let r = length(d);
    let a = max(0.0, 1.0 - r / max(u.flashP.w, 0.01));
    c += u.flashC.rgb * (a * a * smoothstep(-0.2, 0.25, dot(n, d) / max(r, 0.01)));
    return c / (1.0 + 0.75 * max(c.r, max(c.g, c.b))); // levels off where lights add up, so pale sand keeps its colour
}

// sun reaching the ground: the shadow map near by, painted dapple beyond it
fn sunOn(w: vec3f, p: vec2f, wood: f32) -> f32 {
    let q = u.lvp * vec4f(w, 1.0);
    let e = max(abs(q.x), abs(q.y));
    let far = smoothstep(0.80, 0.98, e);
    let dap = smoothstep(0.40, 0.60, vnoise(p * vec2f(0.24, 0.30)) * 0.62 + vnoise(p * vec2f(0.8, 0.9) + 5.0) * 0.38);
    return mix(shadowAt(w, 0.0010), mix(1.0, dap, wood * u.sun.w), far);
}
// dabs of a small flat brush, one per leaf or two: xy a lean for the normal, z this dab's own number
fn dabs(p: vec2f) -> vec3f {
    let c = floor(p);
    var best = 9.0;
    var o = vec3f(0.0);
    for (var i = 0; i < 4; i++) {
        let g = c + vec2f(f32(i & 1), f32(i >> 1u));
        let h = hash21(g);
        let h2 = hash21(g + 31.7);
        let d = p - g - vec2f(h, h2) * 0.8 + 0.4;
        // longer one way than the other, turned at random
        let a = h * 6.28;
        let e = vec2f(d.x * cos(a) + d.y * sin(a), (d.y * cos(a) - d.x * sin(a)) * 1.7);
        let l = dot(e, e) + h2 * 0.25;
        if (l < best) { best = l; o = vec3f(h - 0.5, h2 - 0.5, fract(h * 13.7 + h2)); }
    }
    return o;
}
// summer's greens or autumn's fire; h picks which tree this is
fn season(c: vec3f, h: f32) -> vec3f {
    // by evening the green goes to old gold, never further than that
    let g = dot(c, vec3f(0.3, 0.6, 0.1));
    let gold = mix(vec3f(1.45, 1.10, 0.42), vec3f(1.10, 1.12, 0.48), h) * g;
    return mix(c, gold, u.gndAmb.w * 0.62);
}
// inside the tunnels it is dark but for the lamps in the roof, one every ten metres
var<private> roof: f32 = 0.0; // 1 in a tunnel
var<private> snowy: f32 = 0.0; // how much snow may lie on the thing being painted
var<private> dim: vec3f = vec3f(1.0); // that, for the point being painted: worked out once, for foggy() is called in thirty places
fn inside(w: vec3f) -> vec3f {
    if (!gorge()) { return vec3f(1.0); }
    let q = spot(w); let in_ = (1.0 - smoothstep(24.0, 36.0, bored(q.z))) * (1.0 - smoothstep(7.4, 7.6, abs(q.x))) * (1.0 - smoothstep(7.8, 8.0, q.y));
    let l = 0.5 + 0.5 * cos(q.z * 0.62831853); roof = in_;
    return mix(vec3f(1.0), (vec3f(0.62, 0.58, 0.68) + vec3f(1.35, 0.98, 0.58) * l * l * (0.55 + 0.45 * smoothstep(0.0, 6.0, q.y))) * mix(1.0, 1.7, u.p.x), in_);
}
fn foggy(c0: vec3f, w: vec3f) -> vec3f {
    let c = c0 * dim;
    var t = max(0.0, length(w - u.eye.xyz) - 45.0) * u.fog.w;
    // up in the pass the air is thin: what is near is never paler than the mountains behind it
    if (gorge()) { t = t / (1.0 + 2.0 * t * (1.0 - 0.15 * dull()) * (1.0 - u.p.x)); }
    return hazy(c, w, t);
}
// the light coming down the air from that way
fn air(r: vec3f) -> vec3f { let a = textureSampleLevel(airT, skyS, vec2f(atan2(r.x, -r.z) / 6.2831853, sqrt(max(r.y, 0.0))), 0.0).rgb; return mix(a * a, mix(u.skyHor.rgb, u.skyTop.rgb, sqrt(max(r.y, 0.0))), dull()); }
// how far the sky is shut
fn dull() -> f32 { return max(u.rain.z, u.rain.w * 0.82); }
// through t of air: what is behind it loses its blue first, and the air's own light comes in instead
fn hazy(c: vec3f, w: vec3f, t: f32) -> vec3f {
    let r = normalize(w - u.eye.xyz);
    let left = exp(-t * vec3f(0.78, 1.0, 1.30));
    return c * left + mix(u.fog.rgb, air(vec3f(r.x, max(r.y, 0.0) + 0.03, r.z)), 0.55) * (1.0 - left);
}
// and through the kilometres to the far side of the bay
fn distant(c: vec3f, w: vec3f) -> vec3f { return hazy(c, w, length(w - u.eye.xyz) * 0.00062 * sqrt(u.fog.w / 0.0045)); }
// Grounds laid over each other as they lie outdoors: each has a colour and, in w, a height of its own, and where two
// meet the higher grain shows, so sand fills the hollows between stones and grass comes up through sand
fn splat(a: vec4f, b: vec4f, c: vec4f, d: vec4f, w: vec4f) -> vec3f {
    let h = (vec4f(a.w, b.w, c.w, d.w) * 0.55 + w) * step(vec4f(0.004), w);
    let m = max(max(h.x, h.y), max(h.z, h.w)) - 0.16;
    let k = max(h - m, vec4f(0.0));
    return (a.rgb * k.x + b.rgb * k.y + c.rgb * k.z + d.rgb * k.w) / (k.x + k.y + k.z + k.w);
}

// a dry brush: long strokes with a finer grain in them, 0 to 1
fn brush(p: vec2f) -> f32 { return vnoise(p * vec2f(1.0, 2.6)) * 0.62 + vnoise(p * vec2f(2.7, 6.1) + 4.7) * 0.38; }
// Three flat tones, dark, middle and light, whose borders the brush breaks up. nl: how far it faces the sun, sh: 0 in shadow
fn tones(nl: f32, sh: f32, b: f32) -> f32 {
    let x = nl + (b - 0.5) * 0.13;
    let s = smoothstep(0.42, 0.58, sh + (b - 0.5) * 0.30);
    return (0.60 * smoothstep(0.03, 0.09, x) + 0.55 * smoothstep(0.52, 0.58, x)) * s;
}
// paint laid on: b breaks edges and mottles the colour; shade leans to violet
fn toon(alb0: vec3f, n: vec3f, w: vec3f, q: vec3f, soft: f32) -> vec3f {
    let b = brush(vec2f(q.x + q.z * 0.8, q.y * 1.1 + q.z * 0.35) * 3.4); var alb = alb0;
    // snow lies on whatever looks up, with an edge the brush has torn
    if (snowy > 0.01) {
        // and what is green goes grey with rime
        alb = mix(alb, vec3f(dot(alb, vec3f(0.3, 0.5, 0.2))) * vec3f(0.96, 1.02, 1.12) + 0.05, 0.42 * snowy * smoothstep(0.0, 0.12, alb.g - max(alb.r, alb.b) * 0.92));
        alb = mix(alb, vec3f(0.74, 0.79, 0.88), smoothstep(0.44, 0.54, n.y + (b - 0.5) * 0.60 - 0.45 * (1.0 - snowy)) * min(1.0, snowy * 1.6));
    }
    let lit = tones(dot(n, u.sun.xyz) + soft, shadowAt(w + n * 0.03, 0.0012), b);
    let amb = mix(u.gndAmb.rgb, u.skyAmb.rgb, n.y * 0.5 + 0.5) * mix(vec3f(0.98, 0.84, 1.08), vec3f(1.0), min(lit, 1.0));
    let v = normalize(u.eye.xyz - w);
    let fr = 1.0 - max(dot(n, v), 0.0);
    // a stroke of light along edges that catch the sky
    let edge = smoothstep(0.70, 0.76, fr + (b - 0.5) * 0.3) * smoothstep(-0.2, 0.3, n.y) * (0.25 + 0.75 * min(lit, 1.0));
    let c = alb * (0.86 + 0.28 * smoothstep(0.38, 0.62, b)) * (amb + u.sunCol.rgb * lit * 1.06 + lamps(w, n));
    return c + (u.rim.rgb * 0.55 + alb * u.sunCol.rgb * 0.30) * edge;
}

fn sdSeg(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    let pa = p - a;
    let ba = b - a;
    return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}
fn ink(d: f32, w: f32) -> f32 { return 1.0 - smoothstep(w - 0.02, w + 0.02, d); }

// pen strokes across the shaded side of a thing, 0 to 1
fn hatch(q: vec3f) -> f32 {
    let p = vec2f(q.x + q.z, q.y);
    return smoothstep(0.50, 0.66, abs(fract((p.x * 0.7 + p.y) * 5.5 + vnoise(p * 2.3) * 0.9) * 2.0 - 1.0) * (0.72 + 0.5 * vnoise(p * vec2f(3.1, 2.3) + 5.0)));
}
// ---- spray paint ----------------------------------------------------------------------------------
// A letter is one stroke of the can over a grid of nine places, numbered as on a keypad with 7 8 9 on top
fn letter(p: vec2f, code: u32) -> f32 {
    var c = code; var d = 9.0; var a = vec2f(9.0); var n = 0;
    loop {
        if (c == 0u || n > 8) { break; }
        let k = (c % 10u) - 1u; c = c / 10u;
        let b = vec2f((f32(k % 3u) - 1.0) * 0.235, (f32(k / 3u) - 1.0) * 0.36);
        if (n > 0) { d = min(d, seg2(p, a, b)); }
        a = b; n++;
    }
    return d;
}
// q: a place on the piece, its height 1; the word stands round mid, size high. which: 0 RUSH 1 ZOOM 2 RIDE 3 YEAH
fn graffiti(q: vec2f, mid: vec2f, size: f32, which: i32, px: f32, base: vec3f, hot: vec3f) -> vec3f {
    let ink = vec3f(0.075, 0.055, 0.13); let cream = vec3f(1.0, 0.96, 0.88);
    var pal = array<vec3f, 5>(hot, vec3f(1.0, 0.24, 0.52), vec3f(0.10, 0.80, 0.80), vec3f(1.0, 0.80, 0.16), vec3f(0.48, 0.30, 0.92));
    let sd = f32(which) * 7.3;
    var c = base;
    // clouds of colour, hard on one side and misty on the other
    for (var k = 0; k < 3; k++) {
        let f = f32(k); let v = vnoise(q * (1.9 + f * 0.5) + vec2f(sd + f * 11.0, f * 5.0 - sd));
        let mist = smoothstep(0.40, 0.60, v + (hash21(floor(q * 70.0) + f) - 0.5) * 0.28);
        c = mix(c, pal[(k + which + 1) % 5], select(mist * 0.75, fill(0.56 - v, px), k == 1));
    }
    // dots in rows, and a bolt of cream slashed across behind
    let dq = fract(q * 13.0) - 0.5; c = mix(c, ink, 0.55 * fill(length(dq) - 0.32 * smoothstep(0.55, 0.85, vnoise(q * 1.7 + 40.0 + sd)), px * 13.0));
    // the word: every letter leans its own way, runs over the next, and has its shadow, rim, ink and shine
    var words = array<vec4u, 4>(vec4u(346971u, 9317u, 136479u, 396417u), vec4u(3197u, 13971u, 13971u, 39571u), vec4u(346971u, 28u, 126871u, 3146479u), vec4u(25957u, 3146479u, 463971u, 396417u));
    let w = words[which % 4]; let z = size;
    var fat = 9.0; var drop = 9.0; var own = 0;
    for (var k = 0; k < 4; k++) {
        let f = f32(k); let h = hash21(vec2f(f + sd, 3.0)) - 0.5;
        var p = (q - mid) / z; p = vec2f(p.x - p.y * 0.16, p.y); p -= vec2f((f - 1.5) * 0.62, h * 0.16 + 0.05 * sin(f * 2.0 + sd));
        let co = cos(h * 0.5); let si = sin(h * 0.5); let r = vec2f(p.x * co + p.y * si, p.y * co - p.x * si) / (1.0 + 0.14 * h);
        let d = letter(r, w[k]); drop = min(drop, letter(r - vec2f(0.075, -0.085), w[k]));
        if (d < fat) { fat = d; own = k; }
    }
    let e = px / z;
    c = mix(c, ink, fill(drop - 0.190, e)); c = mix(c, cream, fill(fat - 0.215, e)); c = mix(c, ink, fill(fat - 0.170, e));
    let v = (q.y - mid.y) / z;
    var body = mix(pal[(own + which) % 5], pal[(own + which + 3) % 5], smoothstep(-0.25, 0.30, v + 0.05 * sin(q.x * 30.0)));
    body = mix(body, cream, fill(abs(fat - 0.055) - 0.012, e) * step(0.02, v) * 0.9);
    c = mix(c, body, fill(fat - 0.122, e));
    // paint that ran, and what flew off the can
    let col = floor(q.x * 11.0); let len = 0.10 + 0.34 * hash21(vec2f(col, sd)); let x = fract(q.x * 11.0) - 0.5;
    let top = mid.y - 0.42 * z; let run = max(abs(x) / 11.0 - 0.013, max(q.y - top, top - len * z * 1.4 - q.y));
    c = mix(c, cream, fill(run, px) * step(0.55, hash21(vec2f(col, sd + 5.0))) * step(abs(q.x - mid.x), 1.15 * z));
    let g = floor(q * 6.0); let gh = hash21(g + sd); let sp = length(fract(q * 6.0) - 0.5 - (vec2f(gh, fract(gh * 13.0)) - 0.5) * 0.6) - 0.16 * fract(gh * 31.0);
    c = mix(c, pal[i32(gh * 50.0) % 5], fill(sp, px * 6.0) * step(0.66, gh) * step(0.23, fat));
    return c;
}

// ---- lacquer ---------------------------------------------------------------------------------------
// what stands round about, for things that shine: sky and clouds over a dark road, a row of houses between, lamps at night
fn around(r: vec3f) -> vec3f {
    let up = max(r.y, 0.0); let sky = mix(mix(u.skyHor.rgb, u.skyTop.rgb, smoothstep(0.0, 0.5, up)), air(vec3f(r.x, up, r.z)), 0.6);
    let k = clouds(atan2(r.x, -r.z) + atan(u.org.z), max(up, 0.03)); var c = mix(sky, u.sunCol.rgb * 0.85 + u.skyAmb.rgb * 0.7, k.g * 0.85 * smoothstep(0.02, 0.15, up));
    let row = 0.10 + 0.16 * vnoise(vec2f(atan2(r.x, -r.z) * 5.0, 3.0)); c = mix(c, vec3f(0.34, 0.26, 0.26) * (u.skyAmb.rgb + u.sunCol.rgb * 0.5), (1.0 - smoothstep(row - 0.03, row + 0.03, r.y)) * smoothstep(0.12, 0.45, abs(r.x)));
    c = mix(c, vec3f(0.12, 0.115, 0.14) * (u.skyAmb.rgb + u.sunCol.rgb * 0.8), smoothstep(0.03, -0.03, r.y));
    // lamps in two rows, and the signs' colours low down on the land side
    let lamp = exp(-pow((r.y - 0.42) / 0.05, 2.0)) * smoothstep(0.80, 0.98, sin(atan2(r.z, r.x) * 9.0)); let glow = exp(-pow((r.y - 0.16) / 0.10, 2.0)) * smoothstep(0.2, 0.7, r.x);
    return c + u.p.x * (vec3f(1.0, 0.72, 0.40) * lamp * 1.6 + mix(vec3f(1.0, 0.2, 0.55), vec3f(0.2, 0.8, 1.0), 0.5 + 0.5 * sin(r.z * 9.0)) * glow * 0.8);
}
// Two coats, as a real one has. Under: colour with flakes of metal in it, each lying its own way, bright towards the light and
// deep at the edges. Over: clear lacquer, smooth but for a trace of orange peel, that mirrors the world more the flatter one looks.
// under and over are the normals of the two; w: rgb and how much of it blooms
// lit: toon() of alb and under
fn lacquer(lit: vec3f, alb: vec3f, under: vec3f, over: vec3f, w: vec3f, l: vec3f, q: vec3f, shade: f32) -> vec4f {
    let v = normalize(u.eye.xyz - w); let hv = normalize(v + u.sun.xyz); let sh = shadowAt(w + over * 0.03, 0.0012) * shade; let d = length(u.eye.xyz - w);
    let cell = floor(l * 900.0); let h = hash21(cell.xy + cell.z * 17.0); let g = hash21(cell.yz + cell.x * 31.0 + 5.0); let fine = 1.0 - smoothstep(1.6, 6.0, d);
    let fl = normalize(under + (vec3f(h, g, fract(h * 7.0 + g)) - 0.5) * 0.55); let nv = max(dot(over, v), 0.0);
    var c = lit * mix(0.66, 1.06, smoothstep(0.1, 0.85, nv)) * mix(0.55, 1.0, shade);
    c += alb * u.sunCol.rgb * sh * (pow(max(dot(under, hv), 0.0), 12.0) * 0.38 + fine * step(0.72, h) * pow(max(dot(fl, hv), 0.0), 60.0) * 1.7);
    c += (alb + 0.15) * lamps(w, fl) * fine * step(0.80, g) * 0.5;
    let peel = normalize(over + (vec3f(vnoise(l.yz * 210.0), vnoise(l.zx * 210.0), vnoise(l.xy * 210.0)) - 0.5) * 0.020 * fine);
    let r = reflect(-v, peel); let f = (0.055 + 0.945 * pow(1.0 - nv, 5.0)) * mix(0.35, 1.0, shade);
    c = c * (1.0 - f) + around(r) * min(f * 1.25, 0.92);
    let s = pow(max(dot(peel, hv), 0.0), 700.0) * 2.6 + pow(max(dot(peel, hv), 0.0), 90.0) * 0.30;
    return vec4f(c + u.sunCol.rgb * s * sh, min(s * sh * 0.35, 0.6));
}
// ---- what is cut into a shell ------------------------------------------------------------------------
fn bx(p: vec2f, h: vec2f) -> f32 { let q = abs(p) - h; return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0); }
fn groove(d: f32, w: f32) -> f32 { return 1.0 - smoothstep(w * 0.8, w * 1.9, abs(d)); }
// honeycomb: distance to the nearest wall
fn comb(p: vec2f, s: f32) -> f32 { let q = p / s; let r = vec2f(1.0, 1.7320508); let a = (fract(q / r) - 0.5) * r; let b = (fract(q / r + 0.5) - 0.5) * r; let g = select(b, a, dot(a, a) < dot(b, b)); let e = abs(g); return (0.5 - max(dot(e, vec2f(0.5, 0.8660254)), e.x)) * s; }
// q metres from the middle of a plate, x along it; h its half size. x: how deep it is cut there (metres), y: 1 where that is an opening
fn dig(q: vec2f, h: vec2f, which: i32) -> vec2f {
    var d = 0.0; var o = 0.0; let k = h.y / 0.085; let e = 0.0009;
    // the seam where the outer skin was let in
    d = max(d, 0.0022 * groove(bx(q, h - vec2f(0.017, 0.014) * k), 0.0017));
    if (which == 1) {
        // the body: louvres in front, honeycomb behind, a seam slantwise between, a row of bolts
        d = max(d, 0.0020 * groove(dot(q - vec2f(0.045, 0.0), vec2f(0.857, -0.515)), 0.0016)); d = max(d, 0.0020 * groove(dot(q - vec2f(-0.085, 0.0), vec2f(0.857, -0.515)), 0.0016) * step(q.y, h.y - 0.014));
        let p = vec2f(q.x - 0.150 - q.y * 0.60, q.y); let c = clamp(round(p.x / 0.0215), -3.0, 2.0); let s = bx(vec2f(p.x - c * 0.0215, p.y), vec2f(0.0052, 0.044)) - 0.0022;
        let v = smoothstep(e, -e, s); d = max(d, v * (0.0035 + 0.0095 * smoothstep(-0.006, 0.006, p.x - c * 0.0215))); o = max(o, v);
        let gq = q - vec2f(-0.185, 0.0); let gb = bx(vec2f(gq.x - gq.y * 0.60, gq.y), vec2f(0.052, 0.040)) - 0.004; d = max(d, 0.0022 * groove(gb - 0.005, 0.0016));
        let hx = smoothstep(e, -e, gb) * smoothstep(0.0015, 0.0030, comb(gq, 0.0185)); d = max(d, hx * 0.011); o = max(o, hx);
        let bp = vec2f(q.x - round(q.x / 0.09) * 0.09, abs(q.y) - (h.y - 0.0235)); let bd_ = length(bp); if (abs(q.x) < h.x - 0.05) { d = max(d, 0.0022 * groove(bd_ - 0.0050, 0.0013)); d = max(d, 0.0020 * smoothstep(0.0004, -0.0004, bx(bp, vec2f(0.0026, 0.0006)))); }
    } else if (which == 2) {
        // the tail: three long slots, one over another, and a line across
        for (var j = -1; j < 2; j++) { let s = bx(q - vec2f(-0.02 - 0.012 * f32(j), 0.0125 * f32(j) * k * 2.0), vec2f(h.x * 0.52, 0.0032)) - 0.0012; let v = smoothstep(e, -e, s); d = max(d, v * 0.009); o = max(o, v); }
        d = max(d, 0.0020 * groove(q.x - h.x * 0.68, 0.0016));
    } else if (which == 3) {
        // the nose: honeycomb in a frame
        let s = bx(q, h * vec2f(0.66, 0.56)) - 0.003; let v = smoothstep(e, -e, s) * smoothstep(0.0015, 0.0030, comb(q, 0.0165)); d = max(d, v * 0.011); o = v;
    } else if (which == 4) {
        // a clamp: a ring, a bore through it, four bolts
        let r = length(q); d = max(d, 0.0022 * groove(r - 0.030, 0.0017)); let v = smoothstep(e, -e, r - 0.013); d = max(d, v * 0.011); o = v;
        d = max(d, 0.0024 * smoothstep(e, -e, length(abs(q) - vec2f(0.0165)) - 0.0036));
    } else if (which == 6) {
        // a racer's tube: three slashes and two seams
        for (var j = 0; j < 3; j++) { let s = bx(vec2f(q.x + 0.055 + 0.024 * f32(j) - q.y * 0.7, q.y), vec2f(0.0050, h.y * 0.46)) - 0.0018; let v = smoothstep(e, -e, s); d = max(d, v * 0.009); o = max(o, v); }
        d = max(d, 0.0020 * groove(q.x - h.x * 0.55 - q.y * 0.7, 0.0016)); d = max(d, 0.0020 * groove(q.x + h.x * 0.62 - q.y * 0.7, 0.0016));
    } else {
        let bp = vec2f(abs(q.x) - h.x + 0.030, q.y); d = max(d, 0.0022 * groove(length(bp) - 0.0050, 0.0013)); d = max(d, 0.0018 * groove(q.y, 0.0014) * step(abs(q.x), h.x - 0.045));
    }
    return vec2f(d, o);
}

// ---- the car ---
// what is cut into its skin and let into it. face: 0 a flank (q along the car, nose at -; and up), 1 the nose, 2 the tail (across, up),
// 3 the top (across, along). x: how deep (metres), y: 0 paint, 1 an opening, 2 a headlamp, 3 a tail lamp, 4 a number plate, 5 black trim, 6 amber, 7 bright metal
fn panel(q: vec2f, face: i32) -> vec2f {
    var d = 0.0; var o = 0.0; let ax = abs(q.x); let e = 0.0022; let g = 0.0034;
    if (face == 0) {
        d = max(d, 0.007 * groove(bx(q - vec2f(0.02, 0.625), vec2f(0.485, 0.295)) - 0.03, g));                  // the door
        d = max(d, 0.006 * groove(q.y - 0.300, g) * step(ax, 0.90)); d = max(d, 0.006 * groove(ax - 1.775, g) * step(q.y, 0.66)); // the sill, the bumpers
        let h = bx(q - vec2f(0.375, 0.795), vec2f(0.082, 0.017)) - 0.008; if (h < 0.0) { d = max(d, 0.020 * smoothstep(0.0, -0.012, h)); o = select(o, 5.0, abs(q.y - 0.800) > 0.009); }
        d = max(d, 0.005 * groove(length(q - vec2f(1.32, 0.825)) - 0.052, g));                                  // the filler cap
        let vx = q.x + 0.695 - (q.y - 0.70) * 0.55; let vs_ = bx(vec2f(vx - clamp(round(vx / 0.050), -1.0, 1.0) * 0.050, q.y - 0.700), vec2f(0.0125, 0.058)) - 0.004; if (vs_ < 0.0) { d = max(d, 0.034 * smoothstep(0.0, -0.006, vs_)); o = 1.0; }
        d = max(d, 0.005 * groove(bx(vec2f(q.x + 0.695 - (q.y - 0.70) * 0.55, q.y - 0.700), vec2f(0.088, 0.078)) - 0.006, g));
        let s = bx(q - vec2f(-1.93, 0.525), vec2f(0.060, 0.015)) - 0.005; if (s < 0.0) { d = max(d, 0.006); o = 6.0; }
        if (q.y < 0.285) { o = 5.0; }
    } else if (face == 1) {
        let hq = vec2f(ax - 0.555, q.y - 0.680); let h = bx(hq, vec2f(0.165, 0.036)) - 0.008; d = max(d, 0.006 * groove(h - 0.010, g)); if (h < 0.0) { d = max(d, 0.045 * smoothstep(0.0, -0.010, h)); o = 2.0; }
        let gr = bx(vec2f(q.x, q.y - 0.680), vec2f(0.335, 0.032)) - 0.006; if (gr < 0.0) { let bar = abs(fract(q.y / 0.0165) - 0.5); d = max(d, 0.038 * smoothstep(0.16, 0.24, bar) * smoothstep(0.0, -0.005, gr)); o = select(5.0, 1.0, bar > 0.2); if (length(q - vec2f(0.0, 0.680)) < 0.030) { d = 0.0; o = 7.0; } }
        let lo = bx(vec2f(q.x, q.y - 0.400), vec2f(0.440 - (q.y - 0.400) * 0.5, 0.066)) - 0.012; d = max(d, 0.006 * groove(lo - 0.018, g)); if (lo < 0.0) { let c = smoothstep(0.0030, 0.0055, comb(q, 0.042)); d = max(d, 0.060 * c * smoothstep(0.0, -0.008, lo)); o = select(5.0, 1.0, c > 0.5); }
        let du = bx(vec2f(ax - 0.630 + (q.y - 0.4) * 0.35, q.y - 0.405), vec2f(0.075, 0.072)) - 0.010; if (du < 0.0) { d = max(d, 0.060 * smoothstep(0.0, -0.010, du)); o = select(1.0, 2.5, length(vec2f(ax - 0.630, q.y - 0.420)) < 0.034); }
        let pl = bx(q - vec2f(0.0, 0.530), vec2f(0.165, 0.040)); if (pl < 0.0) { d = 0.002; o = 4.0; }
        d = max(d, 0.006 * groove(q.y - 0.610, g)); if (q.y < 0.285) { o = 5.0; }
    } else if (face == 2) {
        let h = bx(vec2f(q.x, q.y - 0.765), vec2f(0.690, 0.044)) - 0.010; d = max(d, 0.006 * groove(h - 0.012, g)); if (h < 0.0) { d = max(d, 0.030 * smoothstep(0.0, -0.010, h)); o = select(3.0, 5.0, ax < 0.200); }
        let pl = bx(q - vec2f(0.0, 0.520), vec2f(0.165, 0.044)); d = max(d, 0.010 * groove(pl - 0.030, 0.006)); if (pl < 0.0) { d = 0.002; o = 4.0; }
        d = max(d, 0.006 * groove(q.y - 0.610, g)); d = max(d, 0.006 * groove(ax - 0.66, g) * step(0.61, q.y));
        let df = bx(vec2f(q.x, q.y - 0.330), vec2f(0.560 - (q.y - 0.33) * 0.8, 0.062)) - 0.010; if (df < 0.0) { let fin = abs(fract(q.x / 0.140) - 0.5); d = max(d, 0.060 * smoothstep(0.0, -0.010, df) * smoothstep(0.47, 0.44, fin)); o = select(5.0, 1.0, fin < 0.455); let r = length(vec2f(ax - 0.460, q.y - 0.330)); if (r < 0.052) { d = select(0.0, 0.060, r < 0.038); o = select(7.0, 1.0, r < 0.038); } }
        if (q.y < 0.265) { o = 5.0; }
    } else {
        if (q.y < -0.8) {
            let b = bx(q - vec2f(0.0, -1.490), vec2f(0.660 - 0.05 * (-1.49 - q.y), 0.500)) - 0.02; d = max(d, 0.008 * groove(b, 0.004));                                              // the bonnet, its crease and louvres
            d = max(d, 0.004 * groove(ax - 0.20 + (q.y + 1.0) * 0.10, 0.006) * step(b, -0.02));
            let lq = vec2f(ax - 0.400, q.y + 1.330); let c = clamp(round(lq.y / 0.052), -3.0, 3.0); let s = bx(vec2f(lq.x, lq.y - c * 0.052 - lq.x * 0.18), vec2f(0.105, 0.0130)) - 0.004; if (s < 0.0) { d = max(d, 0.004 + 0.034 * smoothstep(0.010, -0.012, lq.y - c * 0.052 - lq.x * 0.18)); o = 1.0; }
            if (q.y > -0.955 && ax < 0.70) { let k = abs(fract(q.x / 0.030) - 0.5); d = max(d, 0.012 * step(0.2, k)); o = 5.0; }                                                       // under the wipers
        } else if (q.y > 1.3) { d = max(d, 0.008 * groove(bx(q - vec2f(0.0, 1.790), vec2f(0.640, 0.285)) - 0.02, 0.004)); if (length(q - vec2f(0.0, 1.98)) < 0.024) { o = 7.0; } }
    }
    return vec2f(d, o);
}
fn auto_(i: VOut) {
    let part = i32(i.m.w * 10.0 + 0.5); let kind = i32(i.m.y + 0.5); let l = i.l; let v = normalize(u.eye.xyz - i.w); let on = u.p.x; let dist = length(u.eye.xyz - i.w);
    let black = vec3f(0.045, 0.047, 0.060); let ln = abs(cross(ldx, ldy)); let lk = ln / max(max(ln.x, max(ln.y, ln.z)), 1e-12);
    // every part says what its paint is, how deep it lies, what it gives off (e, and a how much of that blooms) and how much of it is glass or rubber;
    // the light falls on all of them in one place, at the end
    var under = n; var e = vec3f(0.0); var a = 0.0; var glass = 0.0; var within = vec3f(0.0); var flat_ = 0.0;
    if (part == 2) {
        let r = length(vec2f(l.y - 0.33, abs(l.z) - 1.32)); let t = atan2(l.y - 0.33, abs(l.z) - 1.32); flat_ = 1.0;
        alb = vec3f(0.075, 0.078, 0.092) * (1.0 - 0.45 * step(0.317, r) * step(0.55, fract(t * 11.0 + abs(l.x) * 9.0))); if (abs(r - 0.283) < 0.008 && kind == 1) { alb = vec3f(0.90, 0.88, 0.84); }
    } else if (part == 3) {
        // spokes in pairs, a dark well behind them with the disc in it, and a ring turned bright
        let p = vec2f(l.z - sign(l.z) * 1.32, l.y - 0.33); let r = length(p); let t = atan2(p.y, p.x); let N = select(5.0, 10.0, kind == 0); let s = (fract(t * N / 6.2831853) - 0.5) * 6.2831853 / N * r;
        let arm = abs(abs(s) - 0.012 - r * 0.10) - 0.012; let metal = max(smoothstep(0.003, -0.003, arm), max(step(r, 0.055), step(0.205, r)));
        let disc = step(0.06, r) * step(r, 0.165); let hole = step(0.45, fract(t * 5.0 + r * 40.0));
        let tint = select(vec3f(0.74, 0.76, 0.80), select(vec3f(0.80, 0.58, 0.24), vec3f(0.86, 0.87, 0.90), i.m.z % 2.0 > 0.5), kind == 1);
        let nut = step(length(vec2f(r - 0.036, (fract(t * 5.0 / 6.2831853) - 0.5) * 0.045)), 0.007);
        alb = mix(mix(black * 0.5, vec3f(0.34, 0.34, 0.37) * mix(0.7, 1.0, hole), disc), tint * mix(1.0, 0.4, nut), metal); shade = mix(0.35, 1.0, metal);
    } else if (part == 4) { alb = black; shade = 0.55;
    } else if (part == 6) { alb = vec3f(0.85, 0.14, 0.12); flat_ = 1.0;
    } else if (part == 5) { if (kind == 1) { alb = black; }
    } else if (part == 1) {
        // the cabin: panes let in flush, black round their edges, and somebody's seats behind them
        let t = (l.y - 0.90) / 0.435; let X = mix(0.765, 0.590, t); var g = -1.0; let side = lk.x > 0.7 && lk.z < 0.5;
        if (l.y < 1.333) {
            if (side) { let p = l.z - mix(-0.88, -0.26, t); let b = mix(1.44, 0.88, t) - l.z; g = min(min(p - 0.115, b - 0.20) * 0.82, min(l.y - 0.955, 1.312 - l.y)); g = min(g, abs(l.z - 0.46) - 0.030); }
            else if (lk.z > 0.35 && lk.x < 0.35) { g = min(X - abs(l.x) - 0.085, min(l.y - 0.945, 1.312 - l.y)); }
        } else if (kind == 2 && lk.y > 0.9) { g = 0.30 - max(abs(l.x) - 0.06, abs(l.z - 0.26) + 0.08); }
        let aa = 0.0015 + dist * 0.0004; glass = smoothstep(-aa, aa, g); let seal = smoothstep(-0.020 - aa, -0.020 + aa, g);
        alb = mix(alb, black, max(seal, select(0.0, 1.0, kind == 1 && l.y > 1.333)));
        // one looks in at an angle: a little further inside there are seats
        let q = select(vec2f(abs(l.x + v.x * 0.12) - 0.30, l.y - 1.04), vec2f(min(abs(l.z - 0.22 - (l.y - 1.0) * 0.25), abs(l.z - 0.92 - (l.y - 1.0) * 0.25)), l.y - 1.03), side);
        let seat = smoothstep(0.02, 0.0, bx(q, select(vec2f(0.13, 0.13), vec2f(0.05, 0.12), side)) - 0.04);
        within = mix(vec3f(0.055, 0.060, 0.080), vec3f(0.17, 0.12, 0.15), seat) * (u.skyAmb.rgb + u.sunCol.rgb * 0.35) + i.colB.rgb * on * 0.05 * (1.0 - t);
        if (!side && l.z > 0.0) { within += vec3f(0.10, 0.05, 0.03) * step(0.80, fract(l.y * 26.0)); }
        within += u.sunCol.rgb * 0.05 * smoothstep(0.02, 0.0, abs(fract((l.z + l.x) * 0.9 - l.y * 0.8) - 0.5) - 0.10);
    } else {
        // the body. Which way this facet looks, and where on that face we are
        var face = 3; var uv = l.xz; var du = ldx.xz; var dv = ldy.xz;
        if (lk.x >= lk.y && lk.x >= lk.z) { face = 0; uv = l.zy; du = ldx.zy; dv = ldy.zy; } else if (lk.z >= lk.y || (abs(l.z) > 2.1 && lk.z > 0.3)) { face = select(1, 2, l.z > 0.0); uv = l.xy; du = ldx.xy; dv = ldy.xy; }
        // the eye goes down into the cuts, as on the bikes
        var q = uv; var cut = vec2f(0.0); let det = du.x * dv.y - du.y * dv.x; let see = 1.0 - smoothstep(0.006, 0.030, max(length(du), length(dv)));
        if (abs(det) > 1e-14) {
            let ex = normalize((wx * dv.y - wy * du.y) / det); let ey = normalize((wy * du.x - wx * dv.x) / det); let st = vec2f(dot(v, ex), dot(v, ey)) / max(dot(v, n), 0.22);
            let h = 0.0015; var s0 = 0.0; var s1 = 0.0; var s2 = 0.0;
            // steps down, then how it slopes there and whether the sun gets in: one loop, so that all this is compiled once
            var down = 0.0; var stop = false;
            let turns = i32(11.5 + min(u.p.x, 0.0)); // 11, but not known until it runs: unrolled, this takes the compiler half a minute
            for (var k = 0; k < turns; k++) {
                var at = q; if (k == 8) { at = q + vec2f(h, 0.0); } else if (k == 9) { at = q + vec2f(0.0, h); } else if (k == 10) { at = q + vec2f(dot(u.sun.xyz, ex), dot(u.sun.xyz, ey)) * 0.018; }
                let p = panel(at, face);
                if (k < 7) { if (!stop) { if (p.x <= down + 0.0004) { stop = true; } else { let go = min(p.x - down, 0.009) * see; q -= st * go; down += go; } } }
                else if (k == 7) { cut = p; } else if (k == 8) { s0 = p.x; } else if (k == 9) { s1 = p.x; } else if (k == 10) { s2 = p.x; }
            }
            under = normalize(n + (ex * clamp((s0 - cut.x) / h, -1.5, 1.5) + ey * clamp((s1 - cut.x) / h, -1.5, 1.5)) * 0.55 * see);
            shade = mix(1.0, (1.0 - 0.75 * clamp(cut.x / 0.040, 0.0, 1.0)) * (1.0 - 0.45 * step(s2 + 0.004, cut.x)) * (1.0 - 0.35 * clamp(cut.x / 0.006, 0.0, 1.0) * step(cut.y, 0.5)), see);
        }
        let o = cut.y; let ax = abs(l.x);
        // paint: chequers down a taxi, a black bonnet and a slash on a racer, two tones on a saloon
        if (kind == 0) { if (face == 0 && abs(uv.y - 0.700) < 0.030 && uv.x > -0.55) { let ck = floor(uv.x / 0.030) + floor((uv.y - 0.700) / 0.030); alb = select(vec3f(0.97, 0.95, 0.90), black, fract(ck * 0.5) > 0.25); } }
        else if (kind == 1) {
            if (face == 3 && l.z < -0.96 && ax < 0.665 && l.z > -1.99) { alb = black * 1.4; }
            if (face == 0) {
                let s = uv.x * 0.55 + uv.y; if (uv.y < 0.60 && ((s > 0.30 && s < 0.62) || (s > 0.66 && s < 0.71))) { alb = i.colB.rgb * 0.9; }
                let m7 = uv - vec2f(0.02, 0.69); if (length(m7) < 0.105) { alb = vec3f(0.97, 0.95, 0.90); let sx = m7.x * -sign(l.x); if ((abs(m7.y - 0.045) < 0.013 && abs(sx) < 0.045) || (abs(sx - 0.020 - m7.y * 0.42) < 0.016 && m7.y < 0.05 && m7.y > -0.065)) { alb = black; } }
            }
        } else if (l.y < 0.610) { alb = mix(alb, vec3f(0.80, 0.80, 0.84), 0.85); }
        if (o > 0.5 && o < 1.5) { alb = black * 0.35; } else if (o > 4.5 && o < 5.5) { alb = black; } else if (o > 6.5) { alb = vec3f(0.80, 0.81, 0.85); }
        else if (o > 3.5 && o < 4.5) { alb = vec3f(0.94, 0.94, 0.90); let g = vec2f(q.x * select(-1.0, 1.0, face == 2) / 0.052, (q.y - select(0.530, 0.520, face == 2)) / 0.046); let id = hash21(floor(g + vec2f(0.5, 0.0)) + i.m.z * 7.0); let gl = abs(fract(g + vec2f(0.5, 0.0)) - 0.5); if (abs(g.x) < 2.5 && abs(g.y) < 0.62) { let ink = max(step(0.20, gl.x) * step(gl.x, 0.34), step(abs(g.y - (floor(id * 3.0) - 1.0) * 0.42), 0.12) * step(gl.x, 0.34)); alb = mix(alb, vec3f(0.08, 0.32, 0.22), ink); } }
        else if (o > 1.5 && o < 2.2) {
            // two projectors in a dark bowl, a line of light round them
            let hq = vec2f(abs(q.x) - 0.555, q.y - 0.680); let r = min(length(hq - vec2f(-0.080, 0.0)), length(hq - vec2f(0.055, 0.0))); let rim = smoothstep(0.004, 0.0, abs(r - 0.033)); let eye = smoothstep(0.030, 0.012, r); let line = smoothstep(0.004, 0.0015, abs(bx(hq, vec2f(0.157, 0.029))));
            alb = black + vec3f(0.6) * rim; keep = 1.0 - max(eye, line); e = vec3f(1.0, 0.93, 0.78) * (eye * (0.45 + 3.2 * on) + line * (0.75 + 1.8 * on) + 0.55 * on); a = clamp((eye + line * 0.9 + 0.35) * (0.15 + 0.85 * on), 0.0, 1.0);
        } else if (o > 2.2 && o < 2.8) { keep = 0.2; e = vec3f(1.0, 0.86, 0.55) * (0.55 + 1.2 * on); a = 0.6 * on + 0.1;
        } else if (o > 2.8 && o < 3.5) {
            // one bar across the tail, in cells, brighter where the bulbs are
            let cell = vec2f(fract(abs(q.x) / 0.0245) - 0.5, fract((q.y - 0.765) / 0.0245 + 0.5) - 0.5); let b = 1.0 - smoothstep(0.10, 0.48, length(cell)); let row = step(abs(q.y - 0.765), 0.0123); let lit = mix(0.35, 1.0, row);
            alb = vec3f(0.55, 0.04, 0.05); keep = 0.45; e = vec3f(1.0, 0.07, 0.06) * (0.22 + 0.25 * b + on * lit * (0.65 + 0.9 * b)) + vec3f(1.0, 0.5, 0.4) * b * row * on * 0.4; a = clamp(on * lit * 0.75 + 0.05, 0.0, 0.9);
        } else if (o > 5.5) { keep = 0.3; e = vec3f(1.0, 0.50, 0.08) * (0.50 + 0.75 * on); a = 0.5 * on; }
    }
    // the street's own light on the paint at night
    if (part < 2) { e += alb * vec3f(0.62, 0.50, 0.72) * on * (0.20 + 0.25 * max(n.y, 0.0)) * (1.0 - glass) * keep * shade; }
    if (flat_ > 0.5) { way = BLENT; return; }
    way = COAT; alb = mix(alb, vec3f(0.02), glass); over = normalize(mix(n, under, 0.75)); at = l; al = a;
    // a pane is clearer than lacquer and mirrors no less
    more = within * glass * max(dot(n, v), 0.0) + e; n = under;
}

// ---- what things are made of ----------------------------------------------------------------------
// Each material only says what its paint is. The light and the air are worked out in one place, in lit(): a browser has to
// compile every call of toon() or foggy() over again, and with one in each material that took it minutes.
// Which materials a program knows follows from the meshes it draws (see looks() in gfx.as): a new material, or an old one on
// another mesh, has to be added to that program below.
const LIT = 0;   // lit, darker near the ground, hatched: most things
const BLENT = 1; // lit, then over by much, and more on top
const COAT = 2;  // lit, then lacquered: over is the lacquer's normal, at the place on the thing
const DONE = 3;  // face_ is what it looks like already
var<private> way: i32 = 0;
var<private> alb: vec3f;
var<private> n: vec3f;
var<private> soft: f32 = 0.0;
var<private> pen: f32 = 0.0; // how much the pen is used on it
var<private> al: f32 = 0.0;  // how much it glows
var<private> close: f32 = 0.0;
var<private> over: vec3f = vec3f(0.0);
var<private> much: f32 = 0.0;
var<private> more: vec3f = vec3f(0.0);
var<private> keep: f32 = 1.0;
var<private> at: vec3f = vec3f(0.0);
var<private> shade: f32 = 1.0;
var<private> face_: vec3f = vec3f(0.0);
var<private> wx: vec3f; var<private> wy: vec3f; var<private> ldx: vec3f; var<private> ldy: vec3f; var<private> lw: vec3f;
var<private> fl: vec3f; // the triangle's own normal, for rock
fn begin(i: VOut) {
    dim = inside(i.w); snowy = u.rain.w * (1.0 - roof) * i.still;
    // derivatives have to be taken before any branch
    wx = dpdx(i.w); wy = dpdy(i.w); ldx = dpdx(i.l); ldy = dpdy(i.l);
    let fc = cross(wx, wy);
    fl = fc / max(length(fc), 1e-9);
    fl = select(-fl, fl, dot(fl, u.eye.xyz - i.w) > 0.0);
    n = normalize(i.n);
    alb = i.colA.rgb;
    lw = fwidth(i.l);
    close = 1.0 - smoothstep(16.0, 42.0, length(u.eye.xyz - i.w));
}
fn m_hull(i: VOut) {
    // the shell. On its flat sides the eye goes down into the cuts, step by step, to where it really meets something
    let v = normalize(u.eye.xyz - i.w); var under = n; var cut = vec2f(0.0);
    let det = ldx.x * ldy.y - ldx.y * ldy.x;
    let tx = (wx * ldy.y - wy * ldx.y) / select(det, 1.0, abs(det) < 1e-12); let ty = (wy * ldx.x - wx * ldy.x) / select(det, 1.0, abs(det) < 1e-12); let sx = length(tx); let sy = length(ty);
    // (at the very edge of a plate a pixel may not know how big the plate is: nothing is cut there)
    if (abs(i.l.z) > 0.485 && abs(det) > 1e-12 && sx > 0.004 && sy > 0.004) {
        let ex = tx / sx; let ey = ty / sy;
        let h = vec2f(sx, sy) * 0.5; let q0 = i.l.xy * vec2f(sx, sy); let which = i32(i.m.y + 0.5); let vt = vec3f(dot(v, ex), dot(v, ey), max(dot(v, n), 0.18));
        let see = 1.0 - smoothstep(0.0030, 0.0085, length(vec2f(length(ldx.xy * vec2f(sx, sy)), length(ldy.xy * vec2f(sx, sy))))); // none of it is wider than a pixel far away
        let step_ = vt.xy / vt.z * (0.0125 / 14.0); let e = 0.0008; let st = vec2f(dot(u.sun.xyz, ex), dot(u.sun.xyz, ey)) * 0.006;
        var q = q0; var stop = false; var gx = 0.0; var gy = 0.0; var sunk = 0.0;
        // steps down, then how it slopes there and whether the sun gets in: one loop, so that all this is compiled once
        let turns = i32(20.5 + min(u.p.x, 0.0)); // 20, but not known until it runs: unrolled, this takes the compiler very long
        for (var k = 0; k < turns; k++) {
            if (k < 14 && stop) { continue; }
            var o = q; if (k == 15) { o = q + vec2f(e, 0.0); } else if (k == 16) { o = q - vec2f(e, 0.0); } else if (k == 17) { o = q + vec2f(0.0, e); } else if (k == 18) { o = q - vec2f(0.0, e); } else if (k == 19) { o = q + st; }
            let p = dig(o, h, which);
            if (k < 14) { if (p.x <= f32(k) * 0.0125 / 14.0 + 0.0002) { stop = true; } else { q -= step_; } }
            else if (k == 14) { cut = p; } else if (k == 15) { gx = p.x; } else if (k == 16) { gx -= p.x; } else if (k == 17) { gy = p.x; } else if (k == 18) { gy -= p.x; } else { sunk = p.x; }
        }
        under = normalize(n + (ex * gx + ey * gy) / (2.0 * e) * 0.55 * see); let deep = clamp(cut.x / 0.011, 0.0, 1.0);
        // the lip throws a shadow, and little sky gets in
        shade = mix(1.0, (1.0 - 0.80 * deep) * (1.0 - 0.45 * step(sunk + 0.0012, cut.x)), see); cut.y *= see;
    }
    let far = clamp(cut.x / 0.004, 0.0, 1.0);
    way = COAT; alb = mix(alb, vec3f(0.030, 0.032, 0.042), cut.y * 0.92); over = normalize(mix(n, under, 0.75)); n = under; at = i.l;
    // light behind the openings, brightest at the bottom
    more = i.colB.rgb * cut.y * i.m.z * smoothstep(0.35, 1.0, far) * (0.95 + 0.25 * sin(u.eye.w * 3.0 + i.l.x * 14.0));
    al = cut.y * i.m.z * 0.55 * far;
}
fn m_neon(i: VOut) {
    // a glass tube: white in the middle where the gas is hottest, its colour round that. Lit from dusk on; one here and there stutters
    let on0 = max(u.p.x, smoothstep(0.5, 0.95, u.gndAmb.w) * 0.85); let id = hash21(vec2f(i.m.y * 3.0, floor(i.q.z * 0.1))); let bad = step(0.955, id) * step(0.60, vnoise(vec2f(u.eye.w * 9.0, id * 50.0)));
    let on = max(on0, 0.22) * (1.0 - 0.75 * bad); let v0 = normalize(u.eye.xyz - i.w); let core = pow(max(dot(n, v0), 0.0), 3.0);
    way = BLENT; over = mix(i.colB.rgb * (1.10 + 0.35 * on0), vec3f(1.0), core * 0.36); much = on; al = min(on * 1.05, 1.0);
}
fn m_holo(i: VOut) {
    // dark glass with light running in it. p1: 0 arrows along it, 1 a tube of plain light, 2 a banner, 3 a screen of hexagons
    let t = u.eye.w; let v0 = normalize(u.eye.xyz - i.w); let fr = pow(1.0 - max(dot(n, v0), 0.0), 3.0);
    let col = i.colA.rgb; let col2 = i.colB.rgb; var e = vec3f(0.0);
    if (i.m.y < 0.5) {
        let k = i.l.z * 3.0 - abs(i.l.x) * 1.5 - t * 1.1; let f = fract(-k);
        let a = smoothstep(0.02, 0.30, f) * (1.0 - smoothstep(0.52, 0.56, f)) * smoothstep(0.50, 0.42, abs(i.l.x));
        let rail = smoothstep(0.020, 0.008, abs(abs(i.l.x) - 0.465));
        let grid = smoothstep(0.96, 1.0, max(cos(i.l.x * 88.0), cos(i.l.z * 88.0))) * 0.10;
        e = mix(col2, col, smoothstep(-0.5, 0.5, i.l.z)) * (a * (0.75 + 0.25 * sin(t * 3.0)) + rail * 1.3 + grid) * smoothstep(0.2, 0.6, n.y);
    } else if (i.m.y < 1.5) {
        e = mix(col, vec3f(1.0), 0.55 * max(dot(n, v0), 0.0)) * (1.05 + 0.10 * sin(t * 5.0 + i.q.y * 2.0));
        way = DONE; face_ = e; al = 0.85; return;
    } else {
        let b = i.l.x * 9.0; let sq = step(0.5, fract((floor(b * 2.0) + floor(i.l.y * 2.0 + 1.0)) * 0.5));
        let sweep = smoothstep(0.25, 0.0, abs(fract(i.l.x * 0.7 - t * 0.35) - 0.5));
        e = mix(col2, col, i.l.x + 0.5) * (0.30 + 0.70 * sq) * (0.85 + 0.15 * sin(i.l.y * 130.0 + t * 6.0)) + vec3f(0.6, 0.9, 1.0) * sweep * 0.35;
    }
    let sh0 = shadowAt(i.w + n * 0.03, 0.0012);
    let base = vec3f(0.045, 0.055, 0.085) * (u.skyAmb.rgb + u.sunCol.rgb * max(dot(n, u.sun.xyz), 0.0) * sh0) + mix(u.skyHor.rgb, u.skyTop.rgb, 0.5) * (0.05 + 0.45 * fr);
    way = DONE; face_ = base + e; al = clamp(max(e.r, max(e.g, e.b)) * 0.75, 0.0, 1.0); return;
}
fn m_crown(i: VOut) {
    // clumps of leaves dabbed on, dark first, then light, ragged at the edge
    let v = normalize(u.eye.xyz - i.w);
    let dist = length(u.eye.xyz - i.w);
    let near = 1.0 - smoothstep(35.0, 95.0, dist);
    let flat2 = select(select(i.q.xy, i.q.zy, abs(n.x) > abs(n.z)), i.q.xz, abs(n.y) > 0.72);
    let lf = vnoise(flat2 * 1.5 + i.m.y) * 0.60 + vnoise(flat2 * 3.9 + 9.0) * 0.40;
    let da = dabs(flat2 * mix(3.2, 6.5, near));
    if (dot(n, v) < (0.20 + 0.42 * da.z) * lf * 1.35 * near) { discard; }
    let face = dot(n, u.sun.xyz) * 0.34 + n.y * 0.20;
    let tone = lf * 0.75 + face + (da.z - 0.5) * 0.42;
    alb = season(alb, fract(i.m.y * 0.37));
    let deep = season(i.colB.rgb, fract(i.m.y * 0.37)) * vec3f(0.78, 0.72, 0.82);
    var a = mix(deep, mix(deep, alb, 0.62), smoothstep(0.24, 0.28, tone));
    a = mix(a, alb, smoothstep(0.46, 0.50, tone));
    a = mix(a, alb * vec3f(1.20, 1.12, 0.80), smoothstep(0.76, 0.78, tone));
    if (close > 0.0) {
        // single leaves, near by
        let le = dabs(flat2 * 15.0);
        a *= 1.0 + close * (0.26 * step(0.74, le.z) - 0.26 * step(le.z, 0.24));
    }
    let bn = normalize(n + vec3f(da.x, da.y * 0.8, da.z - 0.5) * 1.1 + (lf - 0.5) * 0.7);
    let back = pow(max(0.0, dot(-v, u.sun.xyz) * 0.5 + 0.5), 2.0);
    more = a * u.sunCol.rgb * vec3f(0.9, 0.9, 0.4) * back * 0.45 * step(0.5, da.z + lf * 0.4);
    way = BLENT; alb = a; n = bn; soft = 0.10;
}
fn m_bark(i: VOut) {
    let a = atan2(i.l.x, i.l.z);
    if (i.m.y > 0.5) {
        // birch: paper white, black scars, rough at the foot
        let sc = vnoise(vec2f(a * 1.6, i.q.y * 5.0)) * 0.6 + vnoise(vec2f(a * 3.0, i.q.y * 13.0)) * 0.4;
        alb = mix(alb, i.colB.rgb, smoothstep(0.64, 0.70, sc + 0.25 * smoothstep(0.35, -0.5, i.l.y) * vnoise(vec2f(a * 5.0, i.q.y * 3.0))));
    } else {
        let g = vnoise(vec2f(a * 7.0, i.q.y * 2.2)) * 0.6 + vnoise(vec2f(a * 15.0, i.q.y * 5.0)) * 0.4;
        alb = mix(i.colB.rgb * 0.8, alb, smoothstep(0.42, 0.50, g));
        alb = mix(alb, alb * 1.35, smoothstep(0.66, 0.70, g));
        // plates of bark with deep cracks between them
        let cr = web(vec2f(a * 2.6, i.q.y * 1.15 + vnoise(vec2f(a * 3.0, i.q.y)) * 0.5));
        alb *= 1.0 - 0.55 * close * (1.0 - smoothstep(0.05, 0.11, cr));
        alb = mix(alb, alb * 1.30 + 0.02, close * smoothstep(0.11, 0.13, cr) * (1.0 - smoothstep(0.17, 0.20, cr)));
        pen = 1.0;
        // moss on the weather side
        alb = mix(alb, vec3f(0.30, 0.42, 0.16), smoothstep(0.55, 0.75, vnoise(i.q.xy * 2.0 + i.q.zz) + n.x * 0.15) * smoothstep(1.8, 0.2, i.q.y) * 0.7);
    }
}
fn m_wheel(i: VOut) {
    let r = length(i.l.yz);
    let spoke = step(r, 0.424);
    let turnd = i.m.y;
    if (i.m.z > 0.5 && i.m.z < 2.5 && r < 0.4145) { discard; }
    // spinning spokes melt into a shimmer
    if (spoke > 0.5 && r > 0.05 && hash21(floor(i.clip.xy) + 0.5) < turnd * 0.45) { discard; }
    alb = select(select(alb, vec3f(0.085, 0.09, 0.10), r > 0.4585), vec3f(0.80, 0.82, 0.84), spoke > 0.5);
    if (r > 0.462 && abs(i.l.x) > 0.012) { alb = mix(alb, i.colB.rgb, step(r, 0.482)); }
    if (i.m.z > 2.5 && r > 0.4585) { alb = mix(i.colB.rgb, i.colB.rgb * 0.82, step(0.488, r)); }
    if (i.m.z > 1.5 && i.m.z < 2.5) {
        // light runs round inside the tyre
        let a = atan2(i.l.y, i.l.z); let e = i.colA.rgb * (0.95 + 0.35 * smoothstep(0.55, 1.0, sin(a * 3.0 - u.eye.w * 5.0)));
        if (r < 0.4585) { way = DONE; face_ = mix(e, vec3f(1.0), 0.35 * step(abs(r - 0.430), 0.012)); al = 0.80; return; }
    }
}
fn m_graf(i: VOut) {
    // p1: which piece, plus ten times how it lies: 0 a disc, 1 a box, 2 the panel in a bike's frame; p2: how long for its height
    let how = i32(i.m.y / 10.0 + 0.01); let which = i32(i.m.y + 0.5) - how * 10;
    var q = i.l.xz * vec2f(sign(i.l.y), 1.0); var fw = max(lw.x, lw.z); var size = 0.39; var mid = vec2f(0.0); var face = step(0.40, abs(i.l.y));
    if (how == 1) {
        let al = abs(i.l); let sideways = al.x >= al.y && al.x >= al.z;
        q = select(vec2f(i.l.x * sign(i.l.z) * i.m.z, i.l.y), vec2f(-i.l.z * sign(i.l.x) * i.m.z, i.l.y), sideways); fw = lw.y; size = min(0.80, i.m.z * 0.37); face = step(al.y, max(al.x, al.z) - 0.0001);
    } else if (how == 2) { q = vec2f(-i.l.x * sign(i.l.z) * i.m.z, -i.l.y); fw = max(lw.x, lw.y); size = 0.42; mid = vec2f(0.0, 0.245); face = step(0.45, abs(i.l.z)); }
    alb = select(alb, graffiti(q, mid, size, which, clamp(fw * 0.8, 0.002, 0.2), i.colA.rgb, i.colB.rgb), face > 0.5);
    soft = 0.2;
}
fn m_gold(i: VOut) {
    // a star of gold: inked where it slopes away to its edge, lit in flat planes, a glint going over it now and then
    let v = normalize(u.eye.xyz - i.w); let hv = normalize(v + normalize(u.sun.xyz + vec3f(0.0, 0.3, 0.5)));
    let up = dot(n, normalize(vec3f(-0.45, 0.80, 0.42)));
    var o = mix(vec3f(0.90, 0.46, 0.08), vec3f(1.0, 0.75, 0.16), smoothstep(-0.02, 0.06, up)); o = mix(o, vec3f(1.0, 0.92, 0.55), smoothstep(0.58, 0.64, up));
    o += vec3f(1.0, 0.95, 0.75) * (smoothstep(0.90, 0.93, dot(n, hv)) * 0.55 + 0.5 * smoothstep(0.10, 0.0, abs(fract((i.l.x + i.l.y) * 0.45 - u.eye.w * 0.42 + i.m.y) - 0.5)));
    let edge = 1.0 - smoothstep(0.133, 0.137, abs(i.l.z));
    let side_ = 1.0 - smoothstep(0.098, 0.102, abs(i.l.z)); // the thickness of it is copper, the ink only a line round the face
    o = mix(o * (0.72 + 0.5 * u.skyAmb.rgb + 0.12 * u.sunCol.rgb), mix(vec3f(0.22, 0.10, 0.20), vec3f(0.80, 0.38, 0.08) * (0.75 + 0.45 * smoothstep(-0.2, 0.5, n.y)), side_), edge);
    way = DONE; face_ = o; al = (0.12 + 0.30 * u.p.x) * (1.0 - edge); return;
}
fn m_paint(i: VOut) {
    // lacquered tube: a lug at each end, with a groove where it was brazed on
    let en = abs(i.l.y); let lug = groove(en - 0.405, 0.010) * step(abs(i.n.y - n.y) + 0.0, 2.0) * close * 0.55;
    way = COAT; more = alb * i.m.z * 0.6; al = i.m.z; alb = alb * (1.0 - lug); over = n; at = i.l * vec3f(0.06, 0.5, 0.06); shade = 1.0 - lug * 0.6;
}
fn m_leaf(i: VOut) {
    // a blade: dark at the root, folded along its rib so that one half takes the light, bleached at the tip
    let t = i.l.y + 0.5;
    let own = i.ao / 0.6;
    let ac = i.m.w / 0.6;
    let v = normalize(i.w - u.eye.xyz);
    var bl = mix(i.colB.rgb * 0.75, i.colA.rgb, smoothstep(0.02, 0.52, t + (own - 0.5) * 0.24));
    bl *= 0.80 + 0.40 * fract(own * 7.3);
    bl = mix(bl, vec3f(0.70, 0.60, 0.34), step(0.86, fract(own * 3.9)) * 0.75);
    bl = mix(bl, bl * 1.25 + vec3f(0.10, 0.08, 0.02), smoothstep(0.70, 0.78, t + (own - 0.5) * 0.3));
    bl *= mix(1.0, mix(0.78, 1.12, smoothstep(-0.12, 0.12, ac)), 0.4 + 0.6 * close);
    bl *= 1.0 - 0.16 * close * step(0.60, vnoise(vec2f(own * 60.0, t * 11.0)));
    if (i.ao > 0.68) { bl = mix(vec3f(0.55, 0.38, 0.22), vec3f(0.86, 0.72, 0.44), step(0.42, vnoise(vec2f(ac * 6.0, t * 44.0)))); }
    alb = season(bl, 0.35);
    // sun coming through it, and the sheen that runs over a field as it bows
    let gw = wind(i.q.xz); let gust = 0.45 * smoothstep(0.40, 0.45, gw) + 0.55 * smoothstep(0.64, 0.69, gw);
    alb *= 1.0 + t * (0.55 * pow(max(dot(v, u.sun.xyz) * 0.5 + 0.5, 0.0), 3.0) + 0.42 * gust);
    n = normalize(vec3f(n.x, max(n.y, 0.35), n.z));
    soft = 0.10 + 0.16 * t;
}
fn m_frond(i: VOut) {
    let t = clamp(i.l.z, 0.0, 1.0);
    alb = season(mix(i.colB.rgb, alb, smoothstep(0.05, 0.5, abs(i.l.x) * 1.6 + t * 0.5)), 0.1);
    // each leaflet a stroke, lime where the sun comes through
    alb = mix(alb, alb * vec3f(1.45, 1.32, 0.70), 0.85 * step(0.52, vnoise(vec2f(i.l.z * 26.0, i.m.y * 3.0 + sign(i.l.x) * 5.0))));
    // under a shut sky no sun comes through; snow lies along the ribs
    alb = mix(alb, vec3f(dot(alb, vec3f(0.3, 0.5, 0.2))) * vec3f(0.92, 1.04, 1.0), 0.34 * dull());
    alb = mix(alb, vec3f(0.74, 0.79, 0.88), 0.92 * snowy * smoothstep(0.50, 0.58, vnoise(vec2f(i.l.z * 9.0, i.m.y * 3.0 + i.l.x * 6.0)) * 0.7 + 0.42 * (1.0 - t)) * step(-0.2, n.y));
    let back = max(0.0, dot(normalize(i.w - u.eye.xyz), u.sun.xyz)) * 0.5 + 0.55;
    let sh = shadowAt(i.w, 0.004);
    let c = alb * (u.skyAmb.rgb + u.sunCol.rgb * back * mix(0.55, 1.0, sh) + lamps(i.w, vec3f(0.0, 1.0, 0.0)));
    way = DONE; face_ = c; al = 0.0; return;
}
fn m_lamp(i: VOut) {
    let on = max(u.p.x, smoothstep(0.5, 0.95, u.gndAmb.w) * 0.70); // at dusk the first of them are on
    // bulbs are white hot in the middle; behind a window the room is brightest low down, where its lamp stands
    let hot = select(0.45 * smoothstep(0.55, 0.0, length(i.l.yz - vec2f(-0.18, 0.0))), pow(max(dot(n, normalize(u.eye.xyz - i.w)), 0.0), 1.5), i.m.y > 0.8);
    way = DONE; face_ = mix(alb * (u.skyAmb.rgb + u.sunCol.rgb * 0.6), mix(i.colB.rgb, vec3f(1.0, 0.93, 0.74), hot) * vec3f(1.0, 0.93, 0.82), on); al = on * min(1.0, i.m.y * 1.35 + 0.12); return;
}
fn m_glow(i: VOut) {
    way = BLENT; over = mix(alb, vec3f(1.0), 0.25); much = 0.45 + 0.3 * u.p.x; al = i.m.y;
}
fn m_stripe(i: VOut) {
    let t = select(i.l.x, atan2(i.l.x, i.l.z) / 0.7854, i.m.y > 90.0);
    alb = mix(alb, i.colB.rgb, step(0.5, fract(t * select(i.m.y, 1.0, i.m.y > 90.0))));
}
fn m_rock(i: VOut) {
    n = normalize(n * 0.25 + fl);
    let g = fbm(i.q.xy * 0.9 + i.q.zz * 0.7);
    alb = mix(alb, i.colB.rgb, smoothstep(0.58, 0.61, g * 0.8 + n.y * 0.30));
    alb *= 0.86 + 0.28 * smoothstep(0.44, 0.50, brush(i.q.xy * 2.2 + i.q.zz * 1.6));
    // beds of stone, rust run down from them, cracks, a pale chip along the breaks
    let bed = i.q.y + 0.9 * vnoise(i.q.xz * 0.35) + 0.12 * n.x;
    alb *= 0.84 + 0.13 * step(0.48, vnoise(vec2f(bed * 1.7, 3.0))) + 0.16 * step(0.55, vnoise(vec2f(bed * 4.6, 9.0)));
    alb = mix(alb, alb * vec3f(0.80, 0.62, 0.52), 0.75 * smoothstep(0.60, 0.64, vnoise(vec2f((i.q.x + i.q.z) * 1.5, i.q.y * 0.22))));
    if (close > 0.0) {
        let cr = web(vec2f(i.q.x + i.q.z, i.q.y * 1.4) * 0.75 + (g - 0.5) * 0.8);
        alb *= 1.0 - 0.50 * close * (1.0 - smoothstep(0.018, 0.045, cr));
        alb = mix(alb, alb * 1.28 + 0.03, close * smoothstep(0.045, 0.055, cr) * (1.0 - smoothstep(0.085, 0.10, cr)));
        alb = mix(alb, vec3f(0.62, 0.66, 0.42), 0.55 * close * step(0.80, dabs(vec2f(i.q.x + i.q.z, i.q.y) * 5.0).z) * step(i.q.y, 2.4));
    }
    // moss where it lies flat, near the ground
    alb = mix(alb, vec3f(0.33, 0.47, 0.19), smoothstep(0.58, 0.64, n.y * 0.7 + (g - 0.5) * 0.7) * (1.0 - smoothstep(0.8, 2.2, i.q.y - ground(i.q.x, i.q.z))));
    pen = 0.8;
    alb *= mix(0.55, 1.0, smoothstep(0.15, 0.7, i.q.y));
}
fn m_tile(i: VOut) {
    // rows of tiles, each its own shade, a dark lip under every row
    let row = i.q.y * 5.0; let id = floor(row);
    let col = (i.q.x * step(abs(n.x), 0.35) + i.q.z * step(0.35, abs(n.x))) * 3.2 + 0.5 * fract(id * 0.5) * 2.0;
    alb *= 0.80 + 0.34 * hash21(vec2f(floor(col), id));
    alb *= mix(1.0, mix(0.55, 1.0, smoothstep(0.02, 0.22, fract(row)) * smoothstep(0.02, 0.10, fract(col))), 0.35 + 0.65 * close);
    pen = 0.6;
}
fn m_stone(i: VOut) {
    // dressed stone in courses
    let row = floor(i.q.y * 2.6 + 0.2); let bx = (i.q.z + i.q.x * step(0.5, abs(n.z))) * 0.95 + 0.5 * fract(row * 0.5) * 2.0;
    alb *= 0.86 + 0.24 * hash21(vec2f(floor(bx), row)); alb *= 0.93 + 0.12 * smoothstep(0.44, 0.52, brush(vec2f(bx * 3.0, i.q.y * 4.0)));
    alb *= mix(1.0, 0.68, (1.0 - smoothstep(0.012, 0.030, min(fract(bx), 1.0 - fract(bx)))) * (0.3 + 0.7 * close));
    soft = 0.34;
}
fn m_wall(i: VOut) {
    // painted boards: a thin line under each, and patches where the sun has bleached them
    let pl = fract(i.q.y * 3.2);
    alb *= mix(0.80, 1.0, smoothstep(0.03, 0.09, pl)) * (0.95 + 0.09 * step(0.5, vnoise(vec2f((i.q.x + i.q.z) * 0.7, i.q.y * 1.6))));
    alb *= 1.12; soft = 0.42;
}
fn m_wood(i: VOut) {
    let pl = fract(i.q.y * 3.2);
    alb *= (0.90 + 0.14 * hash21(vec2f(floor(i.q.y * 3.2), 2.0))) * mix(0.72, 1.0, smoothstep(0.02, 0.10, pl));
    alb *= 0.92 + 0.14 * vnoise(vec2f((i.q.x + i.q.z) * 1.2, i.q.y * 14.0));
    alb *= 0.82 + 0.36 * smoothstep(0.45, 0.52, vnoise(vec2f((i.q.x + i.q.z) * 2.0, i.q.y * 22.0)));
    alb *= 1.0 - 0.35 * close * (1.0 - smoothstep(0.03, 0.07, abs(vnoise(vec2f((i.q.x + i.q.z) * 1.3, i.q.y * 9.0)) - 0.5)));
    pen = 1.0;
}
// the light on it
fn lit(i: VOut) -> vec3f {
    if (way == DONE) { return face_; }
    // things darken where they meet the ground
    if (way == LIT && abs(i.q.x) > 6.6) { alb *= mix(0.60, 1.0, smoothstep(-0.1, 1.0, i.q.y - ground(i.q.x, i.q.z))); }
    var c = toon(alb, n, i.w, i.q, soft);
    if (way == BLENT) { c = mix(c, over, much) + more; }
    if (way == LIT && pen * close > 0.0) { c *= 1.0 - 0.26 * pen * close * (1.0 - smoothstep(0.02, 0.12, dot(n, u.sun.xyz))) * hatch(i.q); }
    return c;
}
// and what lies over its paint: enamel has a sharp sun and a soft sky in it
fn varnished(i: VOut, c0: vec3f) -> vec3f {
    var c = c0;
    if (way == COAT) { let b = lacquer(c, alb, n, over, i.w, at, i.q, shade); al = clamp(b.a + al, 0.0, 1.0); c = b.rgb + more; }
    else if (is(i.m.x, M_GRAF) && i.m.y != 13.0) {
        let v = normalize(u.eye.xyz - i.w);
        let hv = normalize(v + u.sun.xyz);
        c += u.sunCol.rgb * (pow(max(dot(n, hv), 0.0), 60.0) * 0.9 + pow(max(dot(n, hv), 0.0), 9.0) * 0.12) * shadowAt(i.w + n * 0.03, 0.0012);
        c = mix(c, u.skyHor.rgb, pow(1.0 - max(dot(n, v), 0.0), 4.0) * 0.45);
    }
    return c;
}
// what moves: bikes, stars, pads, what lies on the road
@fragment fn fs_live(i: VOut) -> @location(0) vec4f {
    begin(i); let m = i.m.x;
    if (is(m, 0.0)) { if (abs(i.q.x) > 6.2) { soft = 0.34; } }
    else if (is(m, M_PAINT)) { m_paint(i); } else if (is(m, M_WHEEL)) { m_wheel(i); } else if (is(m, M_GOLD)) { m_gold(i); }
    else if (is(m, M_HOLO)) { m_holo(i); } else if (is(m, M_GRAF)) { m_graf(i); } else if (is(m, M_GLOW)) { m_glow(i); }
    else if (is(m, M_LAMP)) { m_lamp(i); } else if (is(m, M_STRIPE)) { m_stripe(i); } else if (is(m, M_WOOD)) { m_wood(i); }
    else if (is(m, M_BARK)) { m_bark(i); } else if (is(m, M_ROCK)) { m_rock(i); } else if (is(m, M_LEAF)) { m_leaf(i); }
    let c = varnished(i, lit(i)); return vec4f(foggy(c, i.w), al);
}
// what stands by the road; in the city towers too
fn built(i: VOut) {
    begin(i); let m = i.m.x;
    if (is(m, 0.0)) { if (abs(i.q.x) > 6.2) { soft = 0.34; } } // painted wood and plaster along the front
    else if (is(m, M_TILE)) { m_tile(i); } else if (is(m, M_WALL)) { m_wall(i); } else if (is(m, M_STONE)) { m_stone(i); }
    else if (is(m, M_WOOD)) { m_wood(i); } else if (is(m, M_PAINT)) { m_paint(i); } else if (is(m, M_LAMP)) { m_lamp(i); }
    else if (is(m, M_STRIPE)) { m_stripe(i); } else if (is(m, M_BARK)) { m_bark(i); } else if (is(m, M_ROCK)) { m_rock(i); }
    else if (is(m, M_GRAF)) { m_graf(i); } else if (is(m, M_NEON)) { m_neon(i); }
}
@fragment fn fs_still(i: VOut) -> @location(0) vec4f { built(i); let c = varnished(i, lit(i)); return vec4f(foggy(c, i.w), al); }
@fragment fn fs_city(i: VOut) -> @location(0) vec4f {
    built(i); if (is(i.m.x, M_TOWER)) { tower(i); }
    let c = varnished(i, lit(i)); return vec4f(foggy(c, i.w), al);
}
@fragment fn fs_crown(i: VOut) -> @location(0) vec4f { begin(i); if (is(i.m.x, M_ROCK)) { m_rock(i); } else { m_crown(i); } let c = lit(i); return vec4f(foggy(c, i.w), al); }
@fragment fn fs_grass(i: VOut) -> @location(0) vec4f { begin(i); if (is(i.m.x, M_FROND)) { m_frond(i); } else { m_leaf(i); } let c = lit(i); return vec4f(foggy(c, i.w), al); }
@fragment fn fs_hull(i: VOut) -> @location(0) vec4f {
    begin(i); m_hull(i); let b = lacquer(lit(i), alb, n, over, i.w, at, i.q, shade);
    return vec4f(foggy(b.rgb + more, i.w), clamp(b.a + al, 0.0, 0.9));
}
@fragment fn fs_car(i: VOut) -> @location(0) vec4f {
    begin(i); auto_(i); var c = lit(i);
    if (way == COAT) { let b = lacquer(c, alb, n, over, i.w, at, i.q, shade); al = clamp(max(b.a, al), 0.0, 1.0); c = b.rgb * keep + more; }
    return vec4f(foggy(c, i.w), al);
}

// ---- the riders ---------------------------------------------------------------------------------
struct BIn {
    @location(0) p: vec4i,  // twelve-thousandths of a metre, material
    @location(1) n: vec4f,  // w: how open to the sky
    @location(2) b: vec4u,
    @location(3) w: vec4f,
};
struct BOut {
    @builtin(position) clip: vec4f,
    @location(0) w: vec3f,
    @location(1) n: vec3f,
    @location(2) l: vec3f,  // where it was on the sculpture
    @location(3) a: f32,
    @location(4) @interpolate(flat) m: f32,
};
fn sculpt(v: BIn) -> vec3f { return vec3f(v.p.xyz) / 12000.0; }
fn posed(v: BIn, p: vec4f) -> vec3f {
    var o = vec3f(0.0);
    for (var k = 0; k < 4; k++) {
        let b = v.b[k] * 3u;
        o += v.w[k] * vec3f(dot(bd.bone[b], p), dot(bd.bone[b + 1u], p), dot(bd.bone[b + 2u], p));
    }
    return o;
}
const LIFT = 0.08422;  // tools/hero.py: how much higher the trunk stands than it is stored
// Bends a finger made straight, joint by joint from its tip: place and normal. The numbers are where tools/hero.py put it.
struct Bent { p: vec3f, n: vec3f };
fn swing2(v: vec2f, a: f32) -> vec2f { let c = cos(a); let s = sin(a); return vec2f(v.x * c + v.y * s, v.y * c - v.x * s); }
fn finger(v: BIn, l: vec3f, n0: vec3f) -> Bent {
    var o: Bent; o.p = l; o.n = n0;
    let f = v.p.w >> 5u;
    if (f == 0) { return o; }
    let e = sign(l.x); let left = e > 0.0;
    let W = vec3f(e * 0.46646, 0.95394, 0.0); let D = vec3f(e * 0.70710678, -0.70710678, 0.0); let U = vec3f(e * 0.70710678, 0.70710678, 0.0);
    var p = vec3f(dot(l - W, D), dot(l - W, U), l.z) / 1.12;
    var n = vec3f(dot(n0, D), dot(n0, U), n0.z);
    let fan = select(bd.fg[2].w, bd.fg[2].z, left);
    if (f < 5) {
        let bend = select(bd.fg[1], bd.fg[0], left)[f - 1];
        let ln = array<f32, 4>(0.080, 0.090, 0.084, 0.066)[f - 1]; let kz = array<f32, 4>(0.0385, 0.0130, -0.0125, -0.0370)[f - 1];
        let t0 = p.x;
        for (var j = 2; j >= 0; j--) {
            let J = 0.094 + ln * array<f32, 3>(0.0, 0.44, 0.74)[j];
            let a = bend * array<f32, 3>(1.35, 1.75, 1.10)[j] * smoothstep(J - 0.013, J + 0.013, t0);
            let q = swing2(vec2f(p.x - J, p.y - 0.001), a); p = vec3f(J + q.x, 0.001 + q.y, p.z);
            let m = swing2(n.xy, a); n = vec3f(m, n.z);
        }
        let a = -fan * kz * 7.0 * smoothstep(0.084, 0.108, t0);
        let q = swing2(vec2f(p.x - 0.094, p.z - kz), a); p = vec3f(0.094 + q.x, p.y, kz + q.y);
        let m = swing2(n.xz, a); n = vec3f(m.x, n.y, m.y);
    } else {
        // the thumb: folds at its middle, and swings in under the palm to lie across the others
        let bend = select(bd.fg[2].y, bd.fg[2].x, left);
        let b = vec3f(0.026, -0.010, 0.036); let way = vec3f(0.7219, -0.1203, 0.6818); let s0 = dot(p - b, way);
        let k = b + way * 0.040; var a = (bend * 1.15 - fan * 0.10) * smoothstep(0.026, 0.054, s0);
        var q = swing2(vec2f(p.z - k.z, p.x - k.x), -a * 1.0); p = vec3f(k.x + q.y, p.y, k.z + q.x);
        var m = swing2(vec2f(n.z, n.x), -a * 1.0); n = vec3f(m.y, n.y, m.x);
        a = (bend * 1.25 - fan * 0.25) * smoothstep(-0.006, 0.030, s0);
        q = swing2(vec2f(p.z - b.z, p.y - b.y), a); p = vec3f(p.x, b.y + q.y, b.z + q.x);
        m = swing2(vec2f(n.z, n.y), a); n = vec3f(n.x, m.y, m.x);
    }
    p *= 1.12;
    o.p = W + D * p.x + U * p.y + vec3f(0.0, 0.0, p.z); o.n = D * n.x + U * n.y + vec3f(0.0, 0.0, n.z);
    return o;
}
fn mat(v: BIn) -> i32 { return v.p.w & 31; }
fn round_y(l: vec3f, a: f32) -> vec3f { let c = cos(a); let s = sin(a); return vec3f(l.x * c + l.z * s, l.y, l.z * c - l.x * s); }
// on the bike the bag is pushed round to the small of the back, and its strap goes with it
fn slung(v: BIn, l: vec3f) -> f32 {
    let m = mat(v);
    if (bd.s.y > 2.5) { return 0.0; } // MILO and SKYE carry none: those numbers are gloves, a watch, chains and laces
    if (m == 10 || m == 17 || m == 20) { return 1.70 * bd.col[0].a; }
    if (m == 9) { return 1.70 * bd.col[0].a * (1.0 - smoothstep(1.06, 1.38, l.y + LIFT)); }
    return 0.0;
}
fn loose(v: BIn, l0: vec3f) -> vec3f {
    var l = round_y(l0, slung(v, l0));
    let m = mat(v);
    // the back is flatter than the hip: what is pushed round there lies closer in
    if (m == 9) { let k = mix(1.0, 0.68, slung(v, l0) / 1.70); l = vec3f(l.x * k, l.y, l.z * k); }
    if (bd.s.y < 2.5 && (m == 10 || m == 17 || m == 20)) { l += vec3f(-0.020, 0.030, 0.045) * bd.col[0].a; }
    if (m != 2 && m != 18) { return l; }
    // hair swings from under the cap, the more the lower it hangs
    let low = clamp((1.565 - LIFT - l.y) / 0.17, 0.0, 1.0);
    let t = u.eye.w;
    let g = bd.q.z;
    let k = low * low;
    return l + vec3f((sin(t * 9.0 + l.y * 22.0 + l.z * 9.0) * 0.016 * g + sin(t * 1.7 + l.z * 6.0) * 0.003) * k, 0.045 * g * k + sin(t * 13.0 + l.x * 26.0) * 0.010 * g * k, -0.070 * g * k);
}
@vertex fn vs_body(v: BIn) -> BOut {
    var o: BOut;
    let l = sculpt(v);
    let g = finger(v, l, v.n.xyz);
    let w = posed(v, vec4f(loose(v, g.p), 1.0));
    o.clip = u.vp * vec4f(w, 1.0);
    o.w = w;
    o.n = posed(v, vec4f(round_y(g.n, slung(v, l)), 0.0));
    o.l = l;
    o.a = v.n.w;
    o.m = f32(v.p.w);
    return o;
}
@vertex fn vs_body_shadow(v: BIn) -> @builtin(position) vec4f {
    return u.lvp * vec4f(posed(v, vec4f(loose(v, finger(v, sculpt(v), v.n.xyz).p), 1.0)), 1.0);
}
fn seg2(p: vec2f, a: vec2f, b: vec2f) -> f32 { let q = b - a; return length(p - a - q * clamp(dot(p - a, q) / dot(q, q), 0.0, 1.0)); }
fn fill(d: f32, px: f32) -> f32 { return 1.0 - smoothstep(-px, px, d); }
// the mouth, drawn straight on to the face. p: across and up, standing
fn mouth(c0: vec3f, p: vec2f, px: f32) -> vec3f {
    var c = c0; let plain = min(bd.s.y, 2.0) * select(0.55, 0.30, bd.s.y > 2.5); // his lips are nearer the colour of his skin
    // a soft pair of lips, shut, one corner up; a smile when things go well
    let joy = select(0.0, 1.0, abs(bd.q.x - 1.0) < 0.5);
    let mw = 0.0250 + 0.0065 * joy;
    let mx = clamp(p.x / mw, -1.0, 1.0);
    let mk = 1.0 - mx * mx;
    let my = 1.4895 + (0.0012 + 0.0045 * joy) * mx * mx + 0.0011 * mx;
    let mo = (abs(p.x) - mw);
    let upper = 0.0055 * pow(mk, 0.8) - 0.0015 * smoothstep(0.30, 0.0, abs(mx));
    c = mix(c, mix(vec3f(0.60, 0.235, 0.215), c0 * 0.80, plain), fill(max(max(p.y - my - upper, my - p.y), mo), px));
    // open to speak or shout: the lower lip goes down, dark behind it, and a row of teeth
    let op = 0.0125 * bd.q.w * pow(mk, 0.6); let ml = my - op;
    c = mix(c, mix(vec3f(0.80, 0.375, 0.330), c0 * 1.12, plain), fill(max(max(ml - 0.0079 * pow(mk, 0.7) - p.y, p.y - ml), mo), px));
    c = mix(c, vec3f(0.27, 0.07, 0.09), fill(max(max(ml - p.y, p.y - my), mo), px) * step(0.0004, op));
    c = mix(c, vec3f(0.93, 0.89, 0.84), fill(max(max(my - min(op * 0.45, 0.0042) - p.y, p.y - my), mo + 0.004), px) * step(0.003, op));
    c = mix(c, vec3f(0.30, 0.085, 0.095), fill(max(abs(p.y - my) - 0.0009 * (0.4 + 0.6 * mk) - 0.0010 * joy * mk, mo - 0.0015), px));
    return c;
}
// What MILO (3) and SKYE (4) wear, piece by piece: its colour in the light, what the shade does to it, how much low sun it takes, its seams
struct Wear { lit: vec3f, dark: vec3f, hot: f32, line: f32 }
fn wear(m: i32, l: vec3f, px: f32) -> Wear {
    var o: Wear; o.hot = 0.4; o.dark = vec3f(0.60, 0.56, 0.74); let y = l.y + LIFT; let ax = abs(l.x); let k = 0.1012 + (l.y - 0.1012) * 1.11; let near = 1.0 - smoothstep(0.0022, 0.0060, px);
    let big = vnoise(vec2f(l.x * 9.0 + l.z * 7.0 + 4.0, y * 8.0)); let fine = vnoise(vec2f(l.z * 17.0 + l.x * 9.0, l.y * 26.0 + 3.0)); let a = atan2(l.x, l.z - 0.018); let sx = l.x - select(-0.095, 0.095, l.x > 0.0);
    if (bd.s.y < 3.5) {
        switch (m) {
            case 3, 4: {
                // orange cotton, rows of stitching round the brim, a badge in front
                o.lit = bd.col[2].rgb; o.dark = vec3f(0.74, 0.50, 0.58); o.hot = 0.7; let r = length(vec2f(l.x, l.z - 0.018)); o.lit = mix(o.lit, vec3f(0.99, 0.56, 0.24), step(0.63, vnoise(vec2f(a * 3.0, y * 15.0))));
                if (m == 4) { o.lit *= vec3f(0.62, 0.50, 0.56); o.hot = 0.0; }
                if (r > 0.136) { o.line = near * 0.6 * fill(abs(fract(r * 72.0) - 0.5) / 72.0 - 0.0007, px); } else { o.line = near * fill(min(abs(y - 1.628), abs(y - 1.733)) - 0.0009, px); }
                if (l.z > 0.08 && m == 3 && y > 1.62) {
                    let q = vec2f(l.x, y - 1.680); let d = length(q); let e = vec2f(abs(q.x) - 0.0075, q.y - 0.0085);
                    o.lit = mix(o.lit, vec3f(0.98, 0.95, 0.90), fill(d - 0.0270, px)); o.lit = mix(o.lit, vec3f(0.86, 0.16, 0.16), fill(abs(d - 0.0215) - 0.0016, px));
                    o.lit = mix(o.lit, vec3f(0.86, 0.16, 0.16), fill(min(length(q * vec2f(1.0, 1.15)) - 0.0105, max(abs(e.x) + e.y * 0.55 - 0.0048, -e.y - 0.004)), px));
                }
            }
            case 5, 6: {
                // dyed in a knot: blue, with pale and violet rays
                let w = vnoise(vec2f(l.x * 26.0 + sin(y * 21.0) * 1.3, y * 7.0 + l.z * 5.0)); let v = vnoise(vec2f(l.x * 13.0 - 6.0, y * 17.0 + l.z * 9.0)); let low = smoothstep(1.34, 1.05, y);
                o.lit = mix(vec3f(0.14, 0.38, 0.86), bd.col[3].rgb, low); o.lit = mix(o.lit, vec3f(0.60, 0.84, 0.97), step(0.60, w) * low); o.lit = mix(o.lit, vec3f(0.56, 0.54, 0.95), step(0.64, v) * low); o.dark = vec3f(0.60, 0.66, 0.86); o.hot = 0.5;
                if (m == 6) { o.lit *= vec3f(0.50, 0.52, 0.72); o.hot = 0.0; } if (l.z > 0.0) { o.line = near * fill(abs(l.x - 0.004) - 0.0010, px); }
            }
            case 22, 23: {
                // raw denim, and a cross sprayed on the heart
                o.lit = mix(bd.col[6].rgb, bd.col[6].rgb * vec3f(1.5, 1.42, 1.30), step(0.60, big)); o.dark = vec3f(0.50, 0.50, 0.68); var st = 1.0;
                if (m == 22) {
                    st = min(abs(y - 1.322 + 0.10 * max(ax - 0.10, 0.0)), abs(y - 1.1020)); if (y < 1.322) { st = min(st, abs(ax - 0.128 - 0.06 * (y - 1.10))); }
                    if (l.z > 0.0 && l.x > 0.0) { let p = vec2f(l.x - 0.126, y - 1.215); let d = min(seg2(p, vec2f(-0.026, -0.024), vec2f(0.024, 0.030)), seg2(p, vec2f(-0.024, 0.022), vec2f(0.026, -0.020))); o.lit = mix(o.lit, vec3f(0.97, 0.36, 0.10), fill(min(d - 0.0075 - 0.003 * fine, seg2(p, vec2f(-0.018, -0.02), vec2f(-0.018, -0.046)) - 0.0028), px)); }
                }
                o.line = near * fill(st - 0.0011, px);
            }
            case 8: { o.lit = mix(vec3f(0.29, 0.37, 0.60), vec3f(0.38, 0.45, 0.72), step(0.6, big)); }
            case 7: {
                o.lit = bd.col[4].rgb; o.lit = mix(o.lit, o.lit * vec3f(0.62, 0.78, 0.92), step(0.60, big)); o.lit = mix(o.lit, vec3f(0.36, 0.72, 0.52), step(0.70, vnoise(vec2f(l.x * 11.0 - 7.0, y * 5.0 + l.z * 9.0)))); o.dark = vec3f(0.56, 0.66, 0.78); o.hot = 0.5;
                if (k < 0.92 && ax > 0.10) { o.line = near * fill(abs(l.z + 0.004 + 0.010 * sin(k * 26.0)) - 0.0011, px); }
            }
            case 25: { o.lit = vec3f(0.11, 0.25, 0.21); o.line = near * fill(abs(fract(atan2(sx, l.z + 0.011) * 3.6) - 0.5) * 0.015 - 0.0016, px); }
            case 20: { o.lit = mix(vec3f(0.98, 0.72, 0.20), vec3f(1.0, 0.92, 0.58), step(0.58, vnoise(vec2f(l.x * 90.0, y * 90.0)))); o.dark = vec3f(0.74, 0.52, 0.46); o.hot = 0.9; }
            case 29: { o.lit = vec3f(0.80, 0.78, 0.88); o.hot = 0.8; }
            case 9: { o.lit = vec3f(0.26, 0.12, 0.13); }
            case 11: { o.lit = mix(vec3f(0.95, 0.40, 0.13), vec3f(0.84, 0.31, 0.14), step(0.56, fine)); o.dark = vec3f(0.72, 0.50, 0.60); o.hot = 0.6; }
            case 12: { o.lit = mix(vec3f(0.76, 0.34, 0.26), vec3f(0.66, 0.26, 0.25), step(0.56, fine)); o.dark = vec3f(0.70, 0.52, 0.64); }
            case 13: { o.lit = vec3f(0.50, 0.19, 0.20); }
            case 14, 15, 21: { o.lit = bd.col[5].rgb; if (m == 15) { o.lit = mix(o.lit, o.lit * vec3f(0.80, 0.88, 0.80), step(0.55, fine)); } o.dark = vec3f(0.62, 0.72, 0.74); o.hot = 0.6; }
            default: { o.lit = vec3f(0.10, 0.10, 0.16); o.hot = 0.0; }
        }
        return o;
    }
    switch (m) {
        case 3, 4: {
            // thick black wool, in ribs, violet where the sky lies on it
            o.lit = mix(bd.col[2].rgb, vec3f(0.235, 0.215, 0.355), step(0.60, vnoise(vec2f(a * 2.6 + 3.0, y * 13.0)))); if (m == 4) { o.lit *= 1.14; } o.dark = vec3f(0.58, 0.54, 0.70); o.hot = 0.3;
            o.line = near * 0.9 * fill(abs(fract(a * select(6.0, 7.0, m == 4)) - 0.5) * 0.020 - 0.0016, px) * step(y, 1.775);
        }
        case 5, 6: { o.lit = mix(bd.col[3].rgb, vec3f(0.25, 0.24, 0.36), step(0.60, vnoise(vec2f(l.x * 14.0 + l.z * 6.0, y * 11.0)))); o.hot = 0.25; }
        case 22: {
            o.lit = bd.col[6].rgb; o.lit = mix(o.lit, vec3f(0.66, 0.67, 0.40), step(0.66, vnoise(vec2f(l.x * 8.0 + 2.0, y * 9.0 + l.z * 4.0)))); o.lit = mix(o.lit, o.lit * vec3f(0.80, 0.80, 0.70), step(0.60, big)); o.dark = vec3f(0.62, 0.62, 0.62); o.hot = 0.6;
            if (y < 1.146) { o.line = near * fill(abs(fract(atan2(l.x, l.z) * 11.0) - 0.5) * 0.013 - 0.0013, px); } else if (l.z < 0.0) { o.line = near * fill(abs(y - 1.320) - 0.0011, px); }
            if (l.z > 0.0) { o.lit = mix(o.lit, vec3f(0.17, 0.16, 0.15), fill(ax - 0.0036, px)); }
        }
        case 7: {
            // yellow, a dark stripe down the side, a print of small triangles that thins out upwards
            o.lit = mix(bd.col[4].rgb, vec3f(1.0, 0.93, 0.42), step(0.66, big)); o.dark = vec3f(0.74, 0.66, 0.46); o.hot = 0.6;
            let q = vec2f(atan2(sx, l.z + 0.006) * 4.2, k * 32.0); let f = vec2f(fract(q.x + 0.5 * floor(q.y)) - 0.5, fract(q.y)); let size = 0.44 * smoothstep(0.66, 0.40, k);
            if (k < 0.66) { o.lit = mix(o.lit, o.lit * vec3f(0.78, 0.76, 0.62), near * (1.0 - smoothstep(-0.05, 0.05, max(abs(f.x) - size * (1.0 - f.y) * 1.1, 0.08 - f.y)))); }
            if (ax > 0.11 && k < 1.02) { o.lit = mix(o.lit, vec3f(0.25, 0.23, 0.29), fill(abs(l.z - 0.030 - 0.02 * step(k, 0.52)) - 0.0125, px)); }
            if (l.z > 0.02 && y > 0.90) { o.line = near * fill(min(abs(l.x), seg2(vec2f(ax, y), vec2f(0.070, 1.035), vec2f(0.132, 0.950))) - 0.0012, px); }
        }
        case 27: { o.lit = vec3f(0.19, 0.17, 0.22); } case 29, 20: { o.lit = vec3f(0.80, 0.80, 0.86); o.hot = 0.8; if (m == 20 && y < 1.15) { o.lit = vec3f(0.30, 0.28, 0.36); } }
        case 17: { o.lit = vec3f(0.50, 0.44, 0.90); o.hot = 0.5; } case 10: { o.lit = mix(vec3f(0.47, 0.44, 0.31), vec3f(0.38, 0.35, 0.27), step(0.56, fine)); }
        case 30: { o.lit = mix(vec3f(0.09, 0.10, 0.16), vec3f(0.36, 0.85, 0.90), step(0.62, fract((l.x + l.y) * 40.0))); }
        case 25: { o.lit = vec3f(0.17, 0.16, 0.21); o.line = near * fill(abs(fract(atan2(sx, l.z + 0.011) * 3.6) - 0.5) * 0.015 - 0.0018, px); }
        case 9: { o.lit = vec3f(0.33, 0.31, 0.43); } case 11: { o.lit = mix(vec3f(0.23, 0.21, 0.28), vec3f(0.31, 0.29, 0.40), step(0.56, fine)); } case 12: { o.lit = vec3f(0.29, 0.27, 0.36); } case 13: { o.lit = vec3f(0.17, 0.16, 0.22); }
        case 14, 15, 21: { o.lit = bd.col[5].rgb; o.dark = vec3f(0.68, 0.72, 0.86); o.hot = 0.6; }
        default: { o.lit = vec3f(0.11, 0.10, 0.15); o.hot = 0.0; }
    }
    return o;
}
// Flat colour, plane by plane: each piece has a colour in the light, and turns towards violet, or on skin towards brown, in the shade.
@fragment fn fs_body(i: BOut) -> @location(0) vec4f {
    dim = inside(i.w);
    let px = clamp(length(fwidth(i.l)) * 0.55, 0.00025, 0.02);
    let id = i32(i.m + 0.5);
    let m = id & 31;
    let n = normalize(i.n);
    let v = normalize(u.eye.xyz - i.w);
    let l = i.l;
    let y = l.y + LIFT;
    let ax = abs(l.x);
    var lit = bd.col[0].rgb;
    var dark = vec3f(0.53, 0.70, 0.76);  // what the shade does to it
    var line = 0.0;                      // a seam
    var hot = 0.55;                      // how much of the yellow light it takes at its edges
    let skin = m == 1 || m == 19 || m == 16;
    let near = 1.0 - smoothstep(0.0022, 0.0060, px);
    let nyx = bd.s.y > 1.5 && bd.s.y < 2.5;
    if (bd.s.y > 2.5 && !(skin || m == 2 || m == 18)) {
        let w = wear(m, l, px); lit = w.lit; dark = w.dark; hot = w.hot; line = w.line;
    } else if (nyx && !(m == 1 || m == 19 || m == 2 || m == 18)) {
        // the one with headphones: old leather with orange stitching, scuffed to the hide at its edges; lilac plastic; black cotton
        let leather = m == 22 || m == 23; let scuff = vnoise(vec2f(l.x * 31.0 + l.z * 19.0, y * 27.0)) * 0.6 + vnoise(vec2f(l.x * 80.0 - l.z * 40.0, y * 70.0)) * 0.4;
        dark = vec3f(0.60, 0.54, 0.74); hot = 0.30;
        if (leather) {
            lit = bd.col[6].rgb; let big = vnoise(vec2f(l.x * 9.0 + l.z * 7.0 + 4.0, y * 8.0)); lit = mix(lit, lit * vec3f(1.42, 1.28, 1.22), smoothstep(0.60, 0.62, big)); lit = mix(lit, lit * vec3f(0.62, 0.60, 0.74), smoothstep(0.36, 0.34, big));
            var st = 1.0;
            if (m == 22) {
                st = min(st, abs(y - 0.892)); st = min(st, max(abs(y - 1.196 - 0.05 * ax), 0.0));
                if (l.z > 0.0) { st = min(st, max(abs(ax - 0.128 - 0.05 * (1.1 - y)), max(y - 1.19, 0.0))); st = min(st, max(abs(ax - 0.074), max(y - 1.12, 0.0))); } else { st = min(st, max(abs(l.x), max(y - 1.19, 0.0))); }
            } else { let t = ((ax - 0.118) - (l.y - 1.3024)) * 0.7071; let over = ((ax - 0.118) + (l.y - 1.3024)) * 0.7071; st = min(abs(t - 0.045), abs(t - 0.420)); st = min(st, max(abs(over) - 0.0002, max(-l.z, 0.0))); st = min(st, max(abs(t - 0.255 - over * 0.4), 0.0)); }
            let dash = step(0.30, fract((l.x + l.y * 1.3 + l.z) * 46.0));
            let thread = fill(st - 0.0021, px) * mix(1.0, dash, near); lit = mix(lit, vec3f(0.98, 0.52, 0.20), thread * 0.95); lit = mix(lit, vec3f(0.95, 0.50, 0.24), step(0.735, scuff) * (0.4 + 0.6 * step(st, 0.030)) * 0.85);
        } else if (m == 3) { lit = bd.col[2].rgb; dark = vec3f(0.68, 0.58, 0.82); hot = 0.7; lit = mix(lit, lit * 1.16, step(0.62, vnoise(vec2f(l.z * 26.0, y * 22.0))));
        } else if (m == 7) {
            // the cap: coral cotton, six panels, a stitched peak
            lit = vec3f(0.98, 0.43, 0.25); dark = vec3f(0.70, 0.50, 0.62); hot = 0.45; lit = mix(lit, lit * vec3f(1.0, 1.22, 1.25), step(0.64, vnoise(vec2f(l.x * 17.0 + l.z * 9.0, y * 19.0))));
            let r = length(vec2f(l.x, l.z - 0.020));
            if (y > 1.612) { line = near * fill(abs(sin(atan2(l.x, l.z - 0.020) * 3.0)) * r / 3.0 - 0.0010, px); }
            else if (l.z > 0.10) { line = near * 0.6 * fill(abs(fract(r * 48.0) - 0.5) / 48.0 - 0.0007, px) * step(0.165, r); }
        } else if (m == 4) { lit = vec3f(0.29, 0.22, 0.32);
        } else if (m == 16 || m == 30) { lit = vec3f(0.99, 0.72, 0.28); dark = vec3f(0.86, 0.60, 0.62); hot = 0.5; if (m == 30) { lit = mix(vec3f(0.97, 0.94, 0.95), select(vec3f(0.98, 0.56, 0.24), vec3f(0.62, 0.50, 0.80), fract(l.y * 21.0) > 0.5), step(0.35, vnoise(vec2f(l.x * 60.0, l.y * 90.0 + l.z * 50.0)))); }
        } else if (m == 5) { lit = bd.col[3].rgb; dark = vec3f(0.86, 0.72, 0.84); lit = mix(lit, vec3f(0.97, 0.66, 0.42), 0.75 * step(0.68, vnoise(vec2f(l.x * 15.0 + 2.0, y * 12.0))));
        } else if (m == 24 || m == 27) {
            lit = bd.col[4].rgb; let k = 0.1012 + (l.y - 0.1012) * 1.11; hot = 0.25; lit = mix(lit, lit * 1.35, step(0.62, vnoise(vec2f(l.x * 10.0 + l.z * 8.0, y * 7.0))));
            if (m == 24 && ax > 0.10) { let q = l.z - 0.012; lit = mix(lit, vec3f(0.96, 0.90, 0.84), fill(abs(q) - 0.0155, px)); lit = mix(lit, bd.col[5].rgb, fill(abs(abs(q) - 0.0085) - 0.0035, px)); }
            if (k < 0.66) { line = near * fill(abs(k - 0.628) - 0.0011, px); }
        } else if (m == 25) { lit = vec3f(0.98, 0.91, 0.76); dark = vec3f(0.84, 0.70, 0.76); let k = 0.1012 + (l.y - 0.1012) * 1.11; line = near * 0.45 * fill(abs(fract(atan2(l.x - select(-0.09, 0.09, l.x > 0.0), l.z + 0.012) * 3.2) - 0.5) * 0.02 - 0.0016, px) * step(0.325, k);
        } else if (m == 20) { lit = vec3f(0.80, 0.76, 0.86); dark = vec3f(0.60, 0.54, 0.76); hot = 0.8;
        } else if (m == 29) { lit = vec3f(0.78, 0.72, 0.88); dark = vec3f(0.70, 0.62, 0.84); hot = 0.8;
        } else if (m == 9) { lit = vec3f(0.23, 0.18, 0.24); lit = mix(lit, lit * 1.6, step(0.72, scuff)); hot = 0.2;
        } else if (m == 10 || m == 17) { lit = select(vec3f(0.19, 0.16, 0.22), vec3f(0.25, 0.20, 0.27), m == 17); lit = mix(lit, lit * vec3f(1.6, 1.4, 1.5), step(0.60, vnoise(vec2f(l.z * 13.0, y * 16.0)))); hot = 0.35;
        } else if (m == 6 || m == 26) { lit = vec3f(0.17, 0.12, 0.17); hot = 0.0;
        } else {
            // boots: black hide that shines plum and copper where it bends
            lit = vec3f(0.21, 0.16, 0.20); if (m == 15) { lit = vec3f(0.33, 0.25, 0.32); } if (m == 14) { lit = vec3f(0.27, 0.20, 0.27); }
            let w = vnoise(vec2f(l.z * 15.0 + l.x * 7.0, l.y * 24.0 + 3.0)); lit = mix(lit, vec3f(0.52, 0.34, 0.38), step(0.62, w)); lit = mix(lit, vec3f(0.86, 0.50, 0.36), step(0.76, w) * step(0.03, l.z)); dark = vec3f(0.55, 0.48, 0.66); hot = 0.5;
        }
    } else if (skin) {
        if (m == 16) { lit *= select(vec3f(0.80, 0.52, 0.56), vec3f(0.84, 0.64, 0.60), bd.s.y > 0.5); }
        if (m == 19) {
            // blood in the cheeks and the tip of the nose
            lit = mix(lit, lit * vec3f(1.05, 0.84, 0.80), 0.55 * smoothstep(0.030, 0.012, length((vec2f(ax, y) - vec2f(0.072, 1.492)) * vec2f(1.0, 1.35))));
        }
        hot = 0.75; if (bd.s.y > 2.5) { dark = vec3f(0.66, 0.66, 0.71); }
    } else if (m == 2) {
        lit = bd.col[1].rgb; dark = vec3f(0.80, 0.62, 0.90); hot = 1.0;
        // a broad band of coral where the light catches it
        lit = mix(lit, min(lit * vec3f(1.10, 1.45, 1.40) + vec3f(0.0, 0.08, 0.0) * lit.r, vec3f(1.0)), step(0.66, vnoise(vec2f(atan2(l.x, l.z - 0.02) * 4.5, y * 7.0 + 2.0))));
        if (nyx) { hot = 0.0; }
        if (bd.s.y > 2.5) { hot = 0.35; dark = vec3f(0.60, 0.62, 0.86); lit = mix(bd.col[1].rgb, mix(bd.col[1].rgb, vec3f(0.66, 0.97, 0.84), 0.55), step(0.64, vnoise(vec2f(atan2(l.x, l.z - 0.02) * 5.5, y * 9.0 + 2.0)))); }
    } else if (m == 18) { lit = bd.col[1].rgb * 0.16 + vec3f(0.12, 0.055, 0.030); hot = 0.0;
    } else if (m == 3 || m == 4) {
        lit = bd.col[2].rgb; dark = vec3f(0.74, 0.83, 0.90); hot = 0.95;
        if (m == 4) { lit *= vec3f(0.62, 0.64, 0.76); hot = 0.0; }
        // the seams between the panels, rows of stitching on the peak
        let a = atan2(l.x, l.z - 0.020) / 1.0472;
        if (y > 1.628) { line = max(line, near * fill(abs(fract(a) - 0.5) * 0.12 * smoothstep(1.765, 1.70, y) - 0.0008, px)); }
    } else if (m == 5) {
        lit = bd.col[3].rgb; dark = vec3f(0.88, 0.80, 1.03); hot = 0.85;
        line = near * fill(abs(y - 1.4025 + 0.020 * smoothstep(0.0, 0.05, l.z)) - 0.0010, px) * step(ax, 0.10);
    } else if (m == 6) { lit = bd.col[3].rgb * vec3f(0.62, 0.42, 0.52); hot = 0.0;
    } else if (m == 7 || m == 8) {
        lit = bd.col[4].rgb; dark = vec3f(0.66, 0.79, 0.86); hot = 0.60;
        if (m == 8) { lit *= vec3f(0.42, 0.45, 0.60); hot = 0.0; }
        // here and there a warm dab, as if the wall opposite shone on it
        let d = vnoise(vec2f(l.x * 9.0 + l.z * 7.0 + 3.0, y * 7.5));
        lit = mix(lit, vec3f(0.98, 0.70, 0.62), 0.55 * smoothstep(0.735, 0.750, d) * smoothstep(0.70, 0.80, y));
        // seams: the fly, the pockets, down the outside of each leg, stitching round the turn-ups and the band
        var s = 1.0;
        let w = 0.0011;
        if (l.z > 0.02) {
            s = min(s, seg2(vec2f(l.x, y), vec2f(0.0, 1.085), vec2f(0.0, 0.900)));
            s = min(s, seg2(vec2f(l.x, y), vec2f(0.028, 1.085), vec2f(0.027, 0.975)));
            s = min(s, seg2(vec2f(l.x, y), vec2f(0.027, 0.975), vec2f(0.0, 0.945)));
            s = min(s, seg2(vec2f(ax, y), vec2f(0.060, 1.085), vec2f(0.082, 1.018)));
            s = min(s, seg2(vec2f(ax, y), vec2f(0.082, 1.018), vec2f(0.140, 0.985)));
        }
        if (l.z < -0.085 && y > 0.90) {
            // back pockets: a line of stitches inside the edge, and the yoke above
            let q = vec2f(ax - 0.080, y - 0.985);
            s = min(s, abs(max(abs(q.x) - 0.034, abs(q.y + abs(q.x) * 0.25) - 0.040)));
            s = min(s, abs(y - 1.048 + ax * 0.25));
            s = min(s, abs(l.x) + 0.0002);
        }
        if (y > 1.07) { s = min(s, abs(y - 1.0905)); }
        // legs are stored a little short
        let k = select(select(0.1012 + (l.y - 0.1012) * 1.11, l.y, l.y < 0.1012), y, l.y > 0.8668);
        if (k < 0.90 && ax > 0.10) { s = min(s, max(abs(l.z + 0.004 + 0.010 * sin(k * 30.0)), 0.0)); }
        if (k < 0.355) { s = min(s, abs(k - 0.266 - 0.05 * (ax - 0.09))); }
        let pk = vec2f(l.z + 0.006, k);
        if (ax > 0.16 && k > 0.60 && k < 0.80) { s = min(s, abs(max(abs(pk.x) - 0.056, max(0.622 - pk.y, pk.y - 0.735)))); s = min(s, abs(max(abs(pk.x) - 0.062, max(0.743 - pk.y, pk.y - 0.780)))); }
        line = near * fill(s - w, px);
    } else if (m == 22) {
        // the vest: butter in the sun, olive in the shade; stitched between the rolls, zips down the front and at the pockets
        lit = bd.col[3].rgb; dark = vec3f(0.74, 0.62, 0.50); hot = 0.8;
        lit = mix(lit, min(lit * vec3f(1.06, 1.10, 1.5) + 0.02, vec3f(1.0)), step(0.62, vnoise(vec2f(atan2(l.x, l.z) * 5.0, y * 17.0))));
        let k = (y - 1.086) / 0.062;
        if (k > 0.3 && k < 4.6 && l.z > -0.09) { line = near * fill(abs(fract(k + 0.5) - 0.5) * 0.062 - 0.0011, px); }
        if (l.z > 0.0) {
            lit = mix(lit, vec3f(0.17, 0.13, 0.14), fill(ax - 0.0042, px));
            let zp = seg2(vec2f(ax, y), vec2f(0.086, 1.165), vec2f(0.104, 1.255));
            lit = mix(lit, lit * vec3f(0.62, 0.52, 0.42), fill(zp - 0.0085, px)); lit = mix(lit, vec3f(0.15, 0.12, 0.13), fill(zp - 0.0040, px));
        }
    } else if (m == 23) {
        lit = bd.col[6].rgb; dark = vec3f(0.55, 0.48, 0.66); hot = 0.45;
        lit = mix(lit, lit * vec3f(1.35, 1.20, 1.15), step(0.66, vnoise(l.xy * 21.0 + l.z * 13.0)));
        if (y > 1.04 && y < 1.11 && ax < 0.16) { line = near * 0.6 * fill(abs(fract(atan2(l.x, l.z) * 14.0) - 0.5) * 0.010 - 0.0012, px); }
    } else if (m == 24) {
        lit = bd.col[4].rgb; dark = vec3f(0.60, 0.50, 0.68); hot = 0.55;
        lit = mix(lit, min(lit * vec3f(1.22, 1.12, 1.08), vec3f(1.0)), smoothstep(0.62, 0.64, vnoise(vec2f(l.x * 11.0 + l.z * 9.0, y * 9.0))));
        if (l.z > 0.0 && y > 0.86) { line = near * fill(min(abs(l.x), seg2(vec2f(ax, y), vec2f(0.075, 1.02), vec2f(0.135, 0.955))) - 0.0011, px); }
        let k = 0.1012 + (l.y - 0.1012) * 1.11;
        if (k < 0.66) { line = max(line, near * fill(abs(k - 0.628) - 0.0011, px)); }
    } else if (m == 25) {
        lit = vec3f(0.98, 0.94, 0.88); dark = vec3f(0.82, 0.70, 0.86); let k = 0.1012 + (l.y - 0.1012) * 1.11;
        lit = mix(lit, bd.col[5].rgb, max(fill(abs(k - 0.303) - 0.0085, px), fill(abs(k - 0.276) - 0.0040, px)));
    } else if (m == 26) { lit = vec3f(0.20, 0.13, 0.17); dark = vec3f(0.6, 0.55, 0.7); hot = 0.0;
    } else if (m == 27) { lit = vec3f(0.26, 0.17, 0.23); dark = vec3f(0.6, 0.55, 0.7); hot = 0.35;
    } else if (m == 28) {
        // cropped hair: a stubble of short strokes, the skin showing through at its edges
        lit = mix(bd.col[1].rgb, bd.col[0].rgb, 0.18); dark = vec3f(0.72, 0.58, 0.60); hot = 0.7;
        lit *= 1.0 + near * 0.22 * (vnoise(vec2f(atan2(l.x, l.z) * 95.0, y * 210.0)) - 0.5);
    } else if (m == 29) { lit = vec3f(1.0, 0.97, 0.92); dark = vec3f(0.80, 0.74, 0.88);
    } else if (m == 9) { lit = vec3f(0.16, 0.12, 0.13); dark = vec3f(0.6, 0.55, 0.7); hot = 0.25;
    } else if (m == 10) { lit = bd.col[6].rgb; dark = vec3f(0.48, 0.42, 0.50); hot = 0.35;
    } else if (m == 17) { lit = bd.col[6].rgb * 1.22; dark = vec3f(0.50, 0.44, 0.50); hot = 0.5;
    } else if (m == 20) { lit = vec3f(0.96, 0.90, 0.78);
    } else {
        // the trainers
        let wine = bd.col[5].rgb;
        lit = vec3f(0.985, 0.955, 0.900); dark = vec3f(0.80, 0.70, 0.93); hot = 0.55;
        if (m == 11) { lit = vec3f(0.970, 0.790, 0.655); dark = vec3f(0.82, 0.78, 0.88); }
        if (m == 12) { lit = mix(wine, vec3f(0.97, 0.76, 0.72), 0.62); dark = vec3f(0.80, 0.72, 0.90); }
        if (m == 13) { lit = wine * vec3f(1.04, 1.10, 1.10); dark = vec3f(0.80, 0.72, 0.88); }
        if (m == 15) { lit = mix(wine, vec3f(0.80, 0.16, 0.20), 0.4); dark = vec3f(0.60, 0.42, 0.62); }
        if (bd.s.y > 0.5) {
            // his are in camouflage: sand, bark and smoke
            if (m == 11 || m == 12 || m == 13 || m == 15) {
                let f = vnoise(vec2f(l.z * 17.0 + l.x * 9.0, l.y * 26.0 + 3.0)); let g = vnoise(vec2f(l.z * 25.0 + 9.0, l.y * 31.0 - l.x * 11.0));
                lit = vec3f(0.90, 0.74, 0.52); lit = select(lit, vec3f(0.58, 0.50, 0.46), g > 0.62); lit = select(lit, vec3f(0.24, 0.17, 0.17), f > 0.60); dark = vec3f(0.66, 0.58, 0.72);
                if (m == 15) { lit = vec3f(0.27, 0.19, 0.20); }
            }
        } else if (m == 14 || m == 21) {
            // the letter on its plate, leaning forward, and the squiggle on the tongue
            let q = vec2f(-l.z - 0.018, l.y - 0.134) * vec2f(select(-1.0, 1.0, l.x * 0.0 + (l.x - select(-0.092, 0.092, m == 21)) > 0.0), 1.0);
            let k = vec2f(q.x - q.y * 0.28, q.y);
            let d = min(min(seg2(k, vec2f(-0.0185, -0.0185), vec2f(-0.0185, 0.0185)), seg2(k, vec2f(0.0185, -0.0185), vec2f(0.0185, 0.0185))), seg2(k, vec2f(-0.0185, 0.0185), vec2f(0.0185, -0.0185))) - 0.0062;
            let there = step(abs(ax - 0.090), 0.10) * step(0.066, abs(ax - 0.090)) * step(abs(l.y - 0.134), 0.031) * step(abs(l.z + 0.018), 0.036);
            lit = mix(lit, wine * 0.92, fill(d, px) * there);
            let t = vec2f(ax - 0.092, l.y - 0.286);
            let tag = step(abs(t.x), 0.016) * step(abs(t.y), 0.010) * step(0.05, l.z);
            lit = mix(lit, vec3f(0.80, 0.14, 0.18), tag * fill(abs(abs(t.y - 0.4 * abs(abs(t.x) - 0.007) + 0.001) - 0.003) - 0.0016, px));
        }
    }
    // the light: three flat tones and no more, so that neighbouring planes run together into big simple shapes
    let sun = u.sun.xyz;
    let b = brush(vec2f(l.x + l.z * 0.7, l.y * 0.6 + l.z * 0.3) * 15.0);
    let sh = smoothstep(0.40, 0.60, shadowAt(i.w + n * 0.022 + sun * 0.014, 0.0012) + (b - 0.5) * 0.10);
    var x = dot(n, sun) * mix(0.10, 1.0, sh) + (b - 0.5) * 0.03;
    if (m == 19) {
        // the peak (or the fringe) keeps the sun off all of the face but the cheek beside the ear
        x = mix(-0.2, x + 0.48, smoothstep(0.0, 0.003, min(ax - 0.0925 + 0.55 * max(0.0, 1.500 - y), 1.5560 - y - 0.25 * (ax - 0.08))) * step(0.0, ax - 0.050));
    }
    let deep = lit * dark;
    var at = 0.20; // where the light gives out
    if (skin) { at = 0.34; if (m == 1 && n.y < -0.30) { x = -0.2; } }
    if (m == 7 && bd.s.y < 2.5) { at = 0.36; x += (vnoise(vec2f(l.x * 7.0 - l.z * 5.0 + 9.0, y * 4.5)) - 0.5) * 0.55; }
    var c = mix(deep, lit, smoothstep(at, at + 0.035, x));
    if (!skin) { c = mix(c, mix(deep, lit, 0.55), (1.0 - smoothstep(at + 0.20, at + 0.235, x)) * smoothstep(at, at + 0.035, x)); }
    // folds, and what lies underneath something
    let edge = select(select(0.32, 0.47, m == 7), 0.16, m == 1);
    let under = 1.0 - smoothstep(edge, edge + 0.05, i.a + (b - 0.5) * 0.06);
    c = mix(c, deep * select(vec3f(0.72, 0.74, 0.80), vec3f(0.66, 0.58, 0.56), skin), under * select(1.0, 0.0, m == 19));
    if (m == 19) {
        // there are no eyes to see: the shade of the cap, or of the fringe, lies over them, flat and sharp-edged, a deeper one inside it
        let brim = 1.5165 + 0.0100 * smoothstep(0.030, 0.085, ax) + 0.55 * max(0.0, ax - 0.086);
        c = mix(c, deep * vec3f(0.64, 0.55, 0.60), fill(brim - y, px) * step(0.0, l.z));
        c = mix(c, deep * vec3f(0.44, 0.35, 0.42), fill(brim + 0.0270 - 0.10 * ax - y, px) * step(0.0, l.z));
        if (l.z > 0.06) { c = mouth(c, vec2f(l.x, y), px); }
    }
    c = mix(c, deep * 0.60, line * 0.70);
    // a low yellow light from behind, on whatever faces it; before it turns yellow, cloth goes coral
    let back = normalize(u.camR.xyz * 0.80 + vec3f(0.0, 0.55, 0.0) - v * 0.42);
    let gl = dot(n, back) + (b - 0.5) * 0.05;
    let free = smoothstep(0.30, 0.50, i.a) * select(1.0, 0.0, m == 19) * select(1.0, smoothstep(0.60, 0.72, i.a), m == 1);
    if (m == 3 || m == 7 || m == 24) { c = mix(c, vec3f(0.98, 0.60, 0.53), smoothstep(0.640, 0.655, gl) * free * 0.85); }
    c = mix(c, vec3f(1.0, 0.91, 0.36), smoothstep(0.755, 0.770, gl) * min(1.0, hot * 1.3) * free);
    // the hour: these colours are for noon
    let day = u.sunCol.rgb * 0.62 + u.skyAmb.rgb * 0.62;
    let lum = dot(day, vec3f(0.33));
    let hour = mix(vec3f(lum), day, 0.45) * 1.42;
    c *= hour + lamps(i.w, n) * 0.9;
    return vec4f(foggy(c, i.w), 0.0);
}

// ---- the lake ------------------------------------------------------------------------------------
fn blobs(w: vec3f) -> f32 {
    var ao = 1.0;
    for (var k = 0; k < 12; k++) {
        let b = u.blob[k];
        ao *= 1.0 - 0.45 * (1.0 - smoothstep(0.30, 1.0, length(w - b.xyz) / max(b.w, 0.01)));
    }
    return ao;
}
// cells of foam: distance to the nearest wall between them, 0 on it
fn web(p: vec2f) -> f32 {
    let c = floor(p);
    var a = 9.0;
    var b = 9.0;
    for (var i = -1; i <= 1; i++) { for (var j = -1; j <= 1; j++) {
        let o = c + vec2f(f32(i), f32(j));
        let h = hash21(o);
        let d = length(p - o - vec2f(h, hash21(o + 17.3)));
        if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
    } }
    return b - a;
}
var<private> depthW: f32 = 9.0; // metres of water under this point
// p: metres across and along the water, n: its normal, up: how far round the face (radians), foam0: how white already
fn water(p: vec2f, n0: vec3f, w: vec3f, up: f32, foam0: f32) -> vec4f {
    let time = u.eye.w;
    let d = length(w - u.eye.xyz);
    let near = 1.0 - smoothstep(10.0, 60.0, d);
    let night = u.p.x;
    let wall = smoothstep(0.10, 0.9, up);
    let v = normalize(u.eye.xyz - w);
    // the sea is drawn up the face, so everything on it stretches that way
    // (one speed and one scale along the course everywhere: any that varied would shear without end)
    let flow = vec2f(p.x + time * 0.4, p.y);
    let q = vec2f(p.x * mix(0.75, 0.34, wall) + time * 0.30, p.y * 0.62);
    let e = 0.14;
    let r0 = fbm(q * 1.15);
    let gx = fbm((q + vec2f(e, 0.0)) * 1.15) - r0;
    let gz = fbm((q + vec2f(0.0, e)) * 1.15) - r0;
    var fx = 0.0;
    var fz = 0.0;
    if (near > 0.0) {
        let f0 = vnoise(q * 7.0 + time * 0.7);
        fx = vnoise(q * 7.0 + vec2f(0.5, 0.0) + time * 0.7) - f0;
        fz = vnoise(q * 7.0 + vec2f(0.0, 0.5) + time * 0.7) - f0;
    }
    let side = vec3f(n0.y, -n0.x, 0.0);
    let n = normalize(n0 - side * (gx * 1.7 + fx * 0.20 * near) * mix(0.35, 1.0, near) + vec3f(0.0, 0.0, 1.0) * (gz * 1.9 + fz * 0.20 * near) * mix(0.35, 1.0, near));
    // sapphire where it is deep, jade where it is thin
    let shore = 1.0 - smoothstep(0.1, 1.6, depthW);
    var c = mix(vec3f(0.03, 0.24, 0.36), vec3f(0.08, 0.40, 0.48), smoothstep(0.28, 0.72, r0));
    c = mix(c, vec3f(0.36, 0.70, 0.62), shore * 0.85);
    let thin = smoothstep(0.30, 1.42, up);
    let strand = vnoise(vec2f(p.y * 2.6, flow.x * 0.16)) * 0.6 + vnoise(vec2f(p.y * 6.5, flow.x * 0.30)) * 0.4;
    c = mix(c, mix(vec3f(0.0, 0.44, 0.52), vec3f(0.05, 0.70, 0.66), strand), thin * 0.85);
    let sh = shadowAt(w, 0.0015);
    let ndl = clamp(dot(n, u.sun.xyz) * 0.55 + 0.50, 0.0, 1.0);
    let ao = blobs(w);
    var o = c * ao * (u.skyAmb.rgb * 1.05 + u.sunCol.rgb * (0.30 + 0.70 * sh) * mix(ndl, 0.95, thin * 0.6) * 1.12 + lamps(w, n));
    // the sun behind the wall lights it from inside
    let through = pow(max(dot(-v, normalize(u.disc.xyz + vec3f(0.0, 0.15, 0.0))), 0.0), 2.0);
    o += vec3f(0.05, 0.46, 0.36) * thin * thin * (0.45 + 0.75 * through) * (0.70 + 0.55 * strand) * mix(vec3f(1.0), u.sunCol.rgb * 1.6, 0.5) * (1.0 - night * 0.55);
    // the sky in it
    let rf = reflect(-v, n);
    let fr = 0.03 + 0.97 * pow(1.0 - max(dot(n, v), 0.0), 5.0);
    let sky = mix(mix(u.skyHor.rgb, u.skyTop.rgb, smoothstep(0.0, 0.65, abs(rf.y))), air(vec3f(rf.x, abs(rf.y), rf.z)), 0.6);
    o = mix(o, mix(sky, sky * vec3f(0.40, 0.52, 0.42), smoothstep(0.42, 0.20, abs(rf.y))), clamp(fr, 0.0, 1.0) * 0.85);
    var glow = 0.0;
    // glitter
    let sun = normalize(vec3f(u.disc.x, max(u.disc.y, 0.12), u.disc.z));
    let hv = normalize(v + sun);
    let g0 = dot(n, hv);
    let sp = smoothstep(0.970, 0.992, g0 + (vnoise(flow * 9.0 + time * 1.3) - 0.5) * 0.035);
    o += (u.sunCol.rgb * 1.2 + 0.2) * (sp * 0.85 + pow(max(g0, 0.0), 40.0) * 0.12);
    glow += sp * 0.35;
    // foam: a web of cells that closes up where there is more of it
    let patches = smoothstep(0.45, 0.78, fbm(vec2f(p.x * 0.16 + time * 0.05, p.y * 0.075) + 3.0));
    let warp = vec2f(fbm(p * 0.9 + time * 0.10), fbm(p * 0.9 + 9.0 - time * 0.08)) - 0.5;
    let wp = vec2f(p.x * mix(0.95, 0.36, wall) + time * 0.55, p.y * 0.95) + warp * 0.9;
    var den = -0.06 + 0.05 * patches;
    den += 0.12 * smoothstep(0.56, 0.80, vnoise(vec2f(p.y * 0.55, flow.x * 0.10) + 5.0)) * wall;
den += foam0 * 1.15;
    den *= 1.0 - 0.75 * smoothstep(35.0, 120.0, d) * (1.0 - clamp(foam0, 0.0, 1.0));
    let c1 = web(wp * 1.15);
    // the small cells cannot be told apart far off
    var c2 = 0.36;
    if (d < 60.0) { c2 = mix(web(wp * 3.1 + 4.0), c2, smoothstep(35.0, 60.0, d)); }
    let cell = c1 * 0.68 + c2 * 0.32 + (0.5 - fbm(p * 3.0)) * 0.10;
    let aa = 0.035 + d * 0.0022;
    let foam = 1.0 - smoothstep(den - aa, den + aa, cell);
    // it has body: lit bubbles, blue in the hollows, a shadow on the water under its edge
    let under = 1.0 - smoothstep(den, den + 0.16, cell);
    o *= 1.0 - 0.22 * under * (1.0 - foam);
    if (foam <= 0.002) { return vec4f(o, glow); }
    let bub = fbm(p * vec2f(3.4, 3.4) + time * 0.15);
    let body = smoothstep(0.25, 0.75, bub) * 0.30 + 0.72 + 0.14 * clamp(gx * 3.0, -1.0, 1.0);
    let fc = mix(vec3f(0.70, 0.90, 0.95), vec3f(1.0, 0.995, 0.98), smoothstep(0.62, 0.98, body)) * ao * (u.skyAmb.rgb * 1.02 + u.sunCol.rgb * mix(0.42, 0.95, sh) * mix(0.75, 1.0, ndl) + lamps(w, n));
    o = mix(o, fc, foam * mix(0.62, 0.97, clamp(den * 1.6, 0.0, 1.0)));
    return vec4f(o, glow * (1.0 - foam));
}

const WCOL = 60u;
const WROW = 320u;
struct WOut {
    @builtin(position) clip: vec4f,
    @location(0) w: vec3f,
    @location(1) n: vec3f,
    @location(2) p: vec2f, // across, along
};
fn along(k: f32) -> f32 { return -14.0 - u.org.w + (32.0 + u.org.w * 2.0) * k + 390.0 * k * k * k; }
fn across(k: f32) -> f32 { let c = k * 2.0 - 1.0; return 14.0 * c + 46.0 * c * c * c + 230.0 * c * c * c * c * c; }
@vertex fn vs_land(@builtin(vertex_index) vi: u32) -> WOut {
    let c = vi / 6u;
    var qx = array<u32, 6>(0u, 1u, 1u, 0u, 1u, 0u);
    var qy = array<u32, 6>(0u, 0u, 1u, 0u, 1u, 1u);
    let x = across(f32(c % WCOL + qx[vi % 6u]) / f32(WCOL));
    // the net moves with us, its knots do not: they lie at fixed places along the course, and none of those may be left out (so ceil), or cliffs would heave like the sea
    let k = f32(c / WCOL + qy[vi % 6u]) / f32(WROW); let knot = exp2(ceil(log2((32.0 + u.org.w * 2.0 + 1170.0 * k * k) / f32(WROW))));
    let s = floor((u.org.x + along(k)) / knot) * knot;
    let d = s - u.org.x;
    let h = ground(x, s);
    var o: WOut;
    o.w = vec3f(x + rel(d), h + rise(d), -d);
    let gx = (ground(x + 0.4, s) - ground(x - 0.4, s)) / 0.8;
    let gs = (ground(x, s + 0.5) - ground(x, s - 0.5)) + rise(d + 0.5) - rise(d - 0.5);
    o.n = normalize(vec3f(-gx, 1.0, gs));
    o.clip = u.vp * vec4f(o.w, 1.0);
    o.p = vec2f(x, s);
    return o;
}
// Sand. rgb its colour; sandG the slope of its ripples, for the light
var<private> sandG: vec2f;
// The height of the sand, in metres: low heaps, the wind's ripples (a long back, a steep face, crests that fork and die
// out), a few footprints pressed in with a rim pushed up round them, and the tracks of wheels beside the road
fn dune(p: vec2f, fine: f32) -> f32 {
    var h = vnoise(p * 0.38 + 5.0) * 0.16 + vnoise(p * 1.1 + 2.0) * 0.050 + vnoise(p * 3.3) * 0.012;
    if (fine <= 0.0) { return h; }
    let warp = vnoise(p * 0.8 + 9.0) * 9.0 + vnoise(p * 2.6) * 2.6 + vnoise(p * 7.0 + 3.0) * 0.55;
    let f = fract((p.x * 0.50 + p.y * 0.86) * 7.4 + warp * 0.34);
    let ridge = (0.5 - 0.5 * cos(6.28318 * pow(f, 1.35)));
    let calm = smoothstep(0.28, 0.60, vnoise(p * 0.33 + 21.0));
    h += ridge * 0.0120 * calm * fine;
    // feet, in no hurry
    let c = floor(p * 1.25); let r = hash21(c + 3.0); let a = (r - 0.5) * 1.1;
    let q = (fract(p * 1.25) - 0.5 - (vec2f(r, fract(r * 9.0)) - 0.5) * 0.35) / 1.25;
    let e = length(vec2f(q.x * cos(a) - q.y * sin(a), (q.x * sin(a) + q.y * cos(a)) * 0.46) * vec2f(1.0, 1.0)) / 0.062;
    h += step(0.70, fract(r * 5.0)) * fine * (0.006 * exp(-(e - 1.30) * (e - 1.30) * 5.0) - 0.022 * smoothstep(1.25, 0.25, e));
    // wheels
    let ax = abs(p.x); let w = ax - 5.72 - 0.10 * sin(p.y * 0.21 + sign(p.x)) - 0.05 * sin(p.y * 0.63);
    let t = min(abs(w), abs(w - 0.17 - 0.05 * sin(p.y * 0.37)));
    h += fine * (0.007 * exp(-(t - 0.045) * (t - 0.045) * 2600.0) - 0.013 * smoothstep(0.050, 0.008, t)) * step(ax, 6.4);
    return h;
}
fn sandy(p: vec2f, d: f32) -> vec4f {
    let near = 1.0 - smoothstep(14.0, 42.0, d);
    let close = 1.0 - smoothstep(3.0, 14.0, d);
    let e = mix(0.09, 0.014, near);
    let h0 = dune(p, near);
    sandG = vec2f(dune(p + vec2f(e, 0.0), near) - h0, dune(p + vec2f(0.0, e), near) - h0) / e * 0.80;
    // pale gold, rosier where it is packed, with long soft stains of damp
    let broad = fbm(p * 0.22 + 17.0);
    var c = mix(vec3f(0.735, 0.615, 0.450), vec3f(0.835, 0.730, 0.570), smoothstep(0.28, 0.72, broad));
    c *= mix(vec3f(1.0), vec3f(0.80, 0.755, 0.74), smoothstep(0.60, 0.80, fbm(p * vec2f(0.16, 0.10) + 71.0)));
    // the lee of each ripple keeps the heavy dark grains, the crest is bleached
    let sl = sandG.x * 0.50 + sandG.y * 0.86;
    c *= 1.0 - clamp(sl * 0.42, -0.07, 0.14) * near;
    if (close > 0.0) {
        // grain by grain: three sizes, no two alike
        let g = vnoise(p * 210.0) * 0.5 + vnoise(p * 390.0 + 7.0) * 0.5;
        c *= 1.0 + (g - 0.5) * 0.13 * close;
        let k = dabs(p * 92.0);
        c = mix(c, mix(vec3f(0.36, 0.25, 0.19), vec3f(0.62, 0.40, 0.27), fract(k.z * 7.0)), step(0.94, k.z) * 0.20 * close);
        c = mix(c, vec3f(1.0, 0.97, 0.91), step(k.z, 0.040) * 0.28 * close);
        sandG += k.xy * 0.025 * close;
        // now and then a pebble or a bit of shell, with its own small shadow
        let b = p * 2.6; let bc = floor(b); let bh = hash21(bc + 51.0);
        let bq = (fract(b) - 0.5 - (vec2f(bh, fract(bh * 17.0)) - 0.5) * 0.7) / 2.6; let br = 0.010 + 0.016 * fract(bh * 41.0);
        let on1 = step(0.93, fract(bh * 5.0));
        let bl = length(bq * vec2f(1.0, 0.72 + 0.5 * bh));
        c *= 1.0 - 0.45 * on1 * smoothstep(br * 1.7, br * 0.8, length((bq + u.sun.xz * vec2f(0.5, -0.5) * br) * vec2f(1.0, 0.72 + 0.5 * bh)));
        c = mix(c, mix(vec3f(0.95, 0.90, 0.84), vec3f(0.55, 0.47, 0.42), step(0.5, fract(bh * 77.0))), on1 * smoothstep(br, br * 0.8, bl));
        sandG = mix(sandG, -bq / br * 0.8, on1 * smoothstep(br, br * 0.8, bl));
    }
    return vec4f(c, h0);
}
// What lies on the ground, lit: sun, lamps, wet stone and what is mirrored in it
// rings where drops have just fallen: a lean for the water, and in z the white of the splash
fn rings(p: vec2f) -> vec3f {
    var o = vec3f(0.0);
    for (var k = 0; k < 2; k++) {
        let q = p * (3.4 + 1.7 * f32(k)) + f32(k) * 13.7; let g = floor(q); let h = hash21(g + 3.0); let t = u.eye.w * (1.5 + 0.6 * h) + h * 7.0; let a = fract(t);
        let e = fract(q) - 0.5 - (vec2f(hash21(g + floor(t) + 19.0), hash21(g - floor(t) + 57.0)) - 0.5) * 0.5; let r = length(e); let x = (r - a * 0.42) * 26.0;
        let s = exp(-x * x * 0.5) * (1.0 - a) * step(0.35, fract(h * 17.0 + floor(t) * 0.37)); o += vec3f(e / max(r, 0.01) * s, s);
    }
    return o;
}
fn laid(i: WOut, p: vec2f, c0: vec3f, n0: vec3f, v: vec3f, ax: f32, d: f32, n1: f32, n2: f32, tar0: f32, gloss0: f32, lay0: f32, wet0: f32, open: f32) -> vec4f {
    var c = c0; var n = n0; var tar = tar0; var gloss = gloss0; var lay = lay0; var wet = wet0; var drop = 0.0;
    if (u.rain.z > 0.01) {
        // earth and sand drink the rain and go dark; the road runs with it
        c *= 1.0 - 0.30 * u.rain.z * (1.0 - tar) * (1.0 - roof); lay *= 1.0 - 0.8 * u.rain.z; gloss = max(gloss, 0.32 * u.rain.z * tar);
        let o = rings(p) * u.rain.z * (1.0 - roof) * (1.0 - smoothstep(9.0, 26.0, d)) * (0.35 + 0.65 * tar);
        n = normalize(n + vec3f(o.x, 0.0, -o.y) * 0.30); drop = o.z * tar;
    }
    if (u.rain.w > 0.01) {
        // snow: whole on the verges, on the road worn through where wheels run, lying in soft low drifts
        let side = select(select(5.3, 6.4, city()), 4.0, italy()); let e = 0.12;
        let a = fbm(p * vec2f(0.75, 0.30) + 7.0); let hx = vnoise((p + vec2f(e, 0.0)) * vec2f(1.9, 1.1)); let hz = vnoise((p + vec2f(0.0, e)) * vec2f(1.9, 1.1)); let h0 = vnoise(p * vec2f(1.9, 1.1));
        let run = min(abs(ax - 1.9), abs(ax - 0.35)); let worn = (1.0 - smoothstep(0.30, 0.85, run + (n2 - 0.5) * 0.5)) * 0.16;
        let much = a * 0.80 + h0 * 0.14 + 0.05 * n2 - worn + 0.62 * smoothstep(side * 0.62, side * 1.02, ax + (n1 - 0.5) * 1.2) + 0.30 * (u.rain.w - 1.0);
        let on_ = smoothstep(0.535, 0.575, much) * smoothstep(0.50, 0.66, i.n.y + (n2 - 0.5) * 0.25) * (1.0 - roof) * smoothstep(0.0, 0.3, u.rain.w);
        // a thin grey slush runs before the snow itself
        c = mix(c, vec3f(0.50, 0.55, 0.64), 0.55 * smoothstep(0.43, 0.54, much) * (1.0 - roof) * u.rain.w);
        c = mix(c, mix(vec3f(0.62, 0.68, 0.80), vec3f(0.73, 0.77, 0.85), smoothstep(0.42, 0.58, h0 * 0.6 + n2 * 0.4)), on_);
        n = normalize(mix(n, normalize(i.n + vec3f(h0 - hx, 0.0, hz - h0) * 1.5 + vec3f(n2 - 0.5, 0.0, n1 - 0.5) * 0.10), on_));
        tar *= 1.0 - on_; gloss *= 1.0 - on_; lay *= 1.0 - on_; wet *= 1.0 - on_;
        // a crystal here and there
        let gl = hash21(floor(p * 90.0)); drop = on_ * step(0.9965, fract(gl + 0.06 * dot(v, vec3f(3.0, 1.0, 5.0)))) * (1.0 - smoothstep(6.0, 22.0, d)) * 1.6;
    }
    let wood = 0.22 * (1.0 - open) * bay();
    let sh = sunOn(i.w, p, wood) * (1.0 - 0.25 * smoothstep(0.52, 0.66, fbm(p * 0.03 + u.eye.w * 0.012)) * (1.0 - u.p.x));
    let bb = brush(p * vec2f(1.7, 0.9));
    let ndl = mix(clamp(dot(n, u.sun.xyz) * 1.15, 0.0, 1.0), 0.45 + 0.55 * smoothstep(0.50, 0.56, dot(n, u.sun.xyz) + (bb - 0.5) * 0.5), 0.6 * (1.0 - tar) * (1.0 - lay));
    let ao = blobs(i.w) * mix(1.0, mix(0.72, 1.0, open), smoothstep(8.0, 16.0, ax));
    var o = c * ao * (u.skyAmb.rgb * 1.05 * mix(vec3f(1.0, 0.92, 1.06), vec3f(1.0), sh) + u.sunCol.rgb * sh * ndl * 1.22 + lamps(i.w, n));
    if (lay > 0.0) {
        // light goes a little way into sand and comes out warm; here and there a grain of quartz flashes
        o += c * u.sunCol.rgb * vec3f(0.16, 0.09, 0.045) * sh * (1.0 - ndl) * lay * ao;
        let gl = floor(p * 170.0); let gh = hash21(gl); let ga = gh * 6.283; let gn = normalize(vec3f(cos(ga) * 0.55, 1.0, sin(ga) * 0.55 + 0.4 * (fract(gh * 91.0) - 0.5)));
        o += u.sunCol.rgb * pow(max(dot(gn, normalize(v + u.sun.xyz)), 0.0), 260.0) * step(0.75, fract(gh * 37.0)) * 0.6 * lay * sh * (1.0 - smoothstep(5.0, 18.0, d));
    }
    if (gloss > 0.0) {
        let rf = reflect(-v, n);
        let fr = 0.03 + 0.97 * pow(1.0 - max(dot(n, v), 0.0), 5.0);
        // sky overhead, a dark band of trees below it
        let tree = smoothstep(0.30, 0.55, abs(rf.x) + 0.35 * vnoise(vec2f(p.y * 0.6, 2.0))) * (1.0 - open);
        let sky = mix(mix(u.skyHor.rgb, u.skyTop.rgb, smoothstep(0.0, 0.6, rf.y)), u.fog.rgb * vec3f(0.42, 0.48, 0.40), tree * 0.6);
        o = mix(o, sky, min(0.75, (fr * 0.9 + 0.12 * step(0.5, gloss)) * gloss));
        let hv = normalize(v + normalize(vec3f(u.disc.x, max(u.disc.y, 0.2), u.disc.z)));
        o += u.sunCol.rgb * pow(max(dot(n, hv), 0.0), 220.0) * gloss * sh * 0.8;
    }
    if (tar > 0.0 && u.rain.x > 0.01 && ax < 5.6) {
        // the water is a mirror, and the damp stone round it a blurred one: the picture taken from under the road, looked up
        // where the light that comes to the eye from here was going
        let film = 0.55 * u.rain.x * tar * (1.0 - lay); let pool = wet * tar * (1.0 - lay); let calm = normalize(i.n);
        let rip = vec3f(vnoise(p * vec2f(3.1, 2.1) + vec2f(0.0, u.eye.w * 0.9)) - 0.5, 0.0, vnoise(p * vec2f(2.3, 3.3) - vec2f(u.eye.w * 0.7, 0.0)) - 0.5) * 0.012;
        let rough = mix(0.055, 0.004, pool); var r = vec4f(0.0); let j = hash21(floor(i.clip.xy));
        for (var k = 0; k < 5; k++) {
            let t = (f32(k) + j) / 5.0 - 0.5; let m = normalize(calm + rip * pool + vec3f((fract(j * 7.0 + f32(k) * 0.618) - 0.5) * rough * 0.35, 0.0, t * rough * 2.0) + vec3f(n.x - i.n.x, 0.0, n.z - i.n.z) * 0.05 * (1.0 - pool));
            let to = reflect(-v, m); let c4 = u.mvp * vec4f(i.w + vec3f(to.x, max(to.y, 0.01), to.z) * 9.0, 1.0); let uv = vec2f(c4.x / c4.w * 0.5 + 0.5, 0.5 - c4.y / c4.w * 0.5);
            r += textureSampleLevel(reflT, skyS, clamp(uv, vec2f(0.002), vec2f(0.998)), 0.0);
        }
        r = r / 5.0; let fl = pow(1.0 - max(dot(calm, v), 0.0), 3.0);
        o = mix(o, r.rgb * (0.94 + 0.5 * r.a), max(pool * (0.38 + 0.58 * fl), film * (0.10 + 0.62 * fl)) * ao);
    }
    o += (u.skyAmb.rgb * 0.55 + u.sunCol.rgb * 0.45 + lamps(i.w, vec3f(0.0, 1.0, 0.0)) * 0.6) * drop * 0.55;
    var shine = 0.0;
    if (u.p.x > 0.01 && tar > 0.0) {
        // the lamps ahead stand in the road as long streaks of light
        let rf = reflect(-v, normalize(vec3f(n.x * 0.5, n.y, n.z * 0.5))); let q = spot(i.w);
        for (var k = 0; k < 6; k++) {
            let s = (floor(q.z / gap()) + 0.5 + f32(k / 2)) * gap(); let left = k % 2 == 1; let town = smoothstep(0.4, 0.6, pave(s));
            let lp = lampAt(left, town); let e = vec3f(lp.x - q.x, lp.y, q.z - s); let t = max(dot(e, rf), 0.0); let m = e - rf * t;
            shine += exp(-m.x * m.x * 0.85 - (m.y * m.y + m.z * m.z) * 0.030) * step(1.0, t) * exp(-t * 0.018) * select(1.0, town, left);
        }
        shine *= u.p.x * tar * (1.0 - lay) * (0.10 + 0.80 * gloss) * (0.7 + 0.6 * n2);
        o += vec3f(1.0, 0.70, 0.36) * shine;
    }
    return vec4f(foggy(o, i.w), min(shine * 0.5, 0.6));
}

// The avenue in the city: dark even asphalt with white paint on it, blue arrows for bicycles, a crossing of broad stripes every
// 120 m with a side street through it, and grey paving with a yellow line of studs to feel the way by
fn avenue(i: WOut) -> vec4f {
    let p = i.p; let ax = abs(p.x); let d = length(i.w - u.eye.xyz); let v = normalize(u.eye.xyz - i.w); let aw = 0.012 + d * 0.0016;
    let n1 = fbm(p * 0.35); let n2 = vnoise(p * 3.1); let n3 = vnoise(p * 11.0 + 3.0); let near = 1.0 - smoothstep(6.0, 22.0, d);
    let cs = p.y - 120.0 * floor(p.y / 120.0) - 110.0; let side = 1.0 - smoothstep(4.2 - aw, 4.2 + aw, abs(cs)); // the side street
    let tarmac = max(1.0 - smoothstep(6.48, 6.52, ax), side);
    let gr = hash21(floor(p * 46.0)); var a = mix(vec3f(0.235, 0.25, 0.30), vec3f(0.30, 0.31, 0.36), smoothstep(0.42, 0.56, n1)) * (0.94 + 0.12 * n2) * mix(1.0, 0.80 + 0.40 * gr, near);
    a *= 1.0 - 0.14 * smoothstep(0.5, 0.0, abs(abs(p.x) - 2.2)); // where the wheels run
    let worn = 0.80 + 0.20 * smoothstep(0.30, 0.42, vnoise(p * 6.0)); var w = 0.0; let zebra = step(5.6, abs(cs)) * step(abs(cs), 8.6);
    let open = 1.0 - step(abs(cs), 9.4);
    w = max(w, (1.0 - smoothstep(0.06, 0.06 + aw, abs(ax - 5.25))) * open);
    w = max(w, (1.0 - smoothstep(0.06, 0.06 + aw, ax)) * step(0.5, fract(p.y / 8.0)) * open);
    w = max(w, smoothstep(0.25 - aw, 0.25 + aw, abs(fract(p.x / 1.05) - 0.5)) * zebra * step(ax, 6.0));
    w = max(w, (1.0 - smoothstep(0.18, 0.18 + aw, abs(abs(cs) - 9.6))) * step(ax, 5.2));
    // two chevrons and then a gap, along both edges
    let ch = p.y + abs(ax - 4.45) * 1.1; let cf = fract(ch / 1.5); let blue = step(cf, 0.5) * step(abs(ax - 4.45), 0.42) * step(fract(p.y / 12.0), 0.36) * open;
    a = mix(a, vec3f(0.16, 0.42, 0.78), blue * worn * 0.92); a = mix(a, vec3f(0.93, 0.93, 0.90), w * worn);
    // paving
    let q = p * vec2f(1.0 / 0.6, 1.0 / 0.6) + vec2f(0.0, 0.5 * floor(fract(floor(ax / 0.6) * 0.5) * 2.0)); let f = fract(q); let h = hash21(floor(q) + 5.0); let cn = 1.0 - smoothstep(12.0, 34.0, d);
    let j = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
    var g = mix(mix(vec3f(0.60, 0.60, 0.63), vec3f(0.72, 0.70, 0.69), h), vec3f(0.52, 0.42, 0.42), step(0.84, fract(h * 13.0))) * (0.92 + 0.16 * n2); g *= mix(0.94, mix(0.66, 1.0, smoothstep(0.015, 0.05, j)), cn);
    let stud = 1.0 - smoothstep(0.15, 0.15 + aw, abs(ax - 8.75)); let sf = length(fract(p * vec2f(13.3, 13.3)) - 0.5);
    g = mix(g, vec3f(0.95, 0.74, 0.16) * mix(1.0, 0.82 + 0.34 * smoothstep(0.36, 0.24, sf), near), stud);
    g = mix(g, vec3f(0.78, 0.78, 0.80), (1.0 - smoothstep(6.74, 6.78, ax))); g *= 1.0 - 0.45 * (1.0 - smoothstep(0.02, 0.05, abs(ax - 6.78)));
    // petals from the cherry trees, in drifts along the kerb
    let pc = p * 7.0; let ph = hash21(floor(pc) + 77.0); let pd = length((fract(pc) - 0.5 - (vec2f(ph, fract(ph * 31.0)) - 0.5) * 0.6) * vec2f(1.0, 1.6)); let many = smoothstep(0.45, 0.65, fbm(p * 0.22 + 4.0)) * (0.3 + 0.7 * smoothstep(2.2, 1.0, abs(ax - 7.0)));
    var c = mix(g, a, tarmac); c = mix(c, vec3f(0.98, 0.72, 0.82), step(1.0 - 0.45 * many, fract(ph * 9.0)) * step(pd, 0.24) * (1.0 - smoothstep(10.0, 26.0, d)));
    c = mix(c, vec3f(0.42, 0.44, 0.48), smoothstep(24.0, 30.0, ax) * (1.0 - side));
    let line = p.y - LEN * floor(p.y / LEN + 0.5);
    if (abs(line) < 1.0 && ax < 5.2) { c = mix(c * 0.35, vec3f(0.95), step(0.5, fract((floor(p.x * 2.0) + floor(line * 2.0)) * 0.5))); }
    let lies = mix(0.76, 0.42, u.rain.x); let wet = smoothstep(lies, lies + 0.045, vnoise(p * vec2f(0.45, 0.26) + 40.0) + 0.03 * (n1 - 0.5)) * smoothstep(6.5, 6.2, ax) * smoothstep(0.05, 0.3, u.rain.x);
    c *= (1.0 - 0.28 * u.rain.x) * (1.0 - 0.40 * wet);
    let tilt = vec2f(gr - 0.5, fract(gr * 31.0) - 0.5) * 0.12 * near * tarmac * (1.0 - wet) + (vec2f(n1 - 0.5, vnoise(p * 1.3 + u.eye.w * 0.3) - 0.5) * 0.02) * wet;
    return laid(i, p, c, normalize(vec3f(i.n.x + tilt.x, i.n.y, i.n.z - tilt.y)), v, ax, d, n1, n2, tarmac, mix(0.10, 0.45, wet), 0.0, wet, 0.0) + vec4f(c * cars(i.w, i.n), 0.0);
}
// The fronts of tall buildings. Panes that each hang a little differently and so catch another piece of the sky; after dark
// some rooms are lit, whole floors where people work late. A screen shows one thing after another
fn screen(q: vec2f, id: f32) -> vec3f {
    let t = u.eye.w; let n = floor(t / 5.0 + id * 0.37); let k = i32(fract(hash21(vec2f(n, id)) * 7.0) * 5.0); let h = hash21(vec2f(n, id + 3.0)); let tt = fract(t / 5.0 + id * 0.37) * 5.0;
    let a = 0.5 + 0.5 * cos(6.28318 * (h + vec3f(0.0, 0.33, 0.67))); let b = 0.5 + 0.5 * cos(6.28318 * (h + 0.42 + vec3f(0.0, 0.33, 0.67))); var c = mix(a, b, smoothstep(-0.5, 0.5, q.y));
    if (k == 0) {
        // a cat, which waves
        let m = vec2f(q.x * 1.4, q.y); let hd = length((m + vec2f(0.0, 0.05)) * vec2f(0.86, 1.0)); let ear = max(abs(abs(m.x) - 0.19) * 1.5 + (m.y - 0.36) * 0.9, -(m.y - 0.02)); let paw = length(m - vec2f(0.45, 0.10 + 0.10 * sin(t * 5.0)));
        c = mix(vec3f(1.0, 0.46, 0.42), vec3f(1.0, 0.62, 0.50), step(0.5, fract((m.x + m.y) * 4.0 - t * 0.3)));
        c = mix(c, vec3f(1.0, 0.97, 0.90), max(max(step(hd, 0.28), step(ear, 0.0)), step(paw, 0.09)));
        c = mix(c, vec3f(0.13, 0.10, 0.20), max(step(length((vec2f(abs(m.x), m.y) - vec2f(0.12, 0.0)) * vec2f(1.3, 1.0)), 0.040), step(abs(length(vec2f(abs(m.x) - 0.045, m.y + 0.10)) - 0.045), 0.010) * step(m.y, -0.10)));
        c = mix(c, vec3f(1.0, 0.45, 0.50), step(length(vec2f(abs(m.x) - 0.20, m.y + 0.10)), 0.035));
    }
    else if (k == 1) { let l = q.y + 0.08 * sin(q.x * 9.0 + t * 2.0); c = mix(vec3f(0.06, 0.14, 0.38), vec3f(0.15, 0.80, 0.92), step(0.5, fract(l * 5.0 - t * 0.35))); c = mix(c, vec3f(1.0, 0.82, 0.30), step(length(vec2f((q.x - 0.2) * 1.4, q.y - 0.22)), 0.13)); }
    else if (k == 2) { let e = floor((q.x + 0.5) * 14.0); let y = 0.15 + 0.75 * vnoise(vec2f(e * 3.7, t * 3.0)); c = mix(vec3f(0.07, 0.05, 0.16), mix(vec3f(0.15, 0.95, 0.85), vec3f(1.0, 0.20, 0.60), q.y + 0.5), step(q.y + 0.5, y) * step(0.18, fract((q.x + 0.5) * 14.0)) * step(0.25, fract((q.y + 0.5) * 16.0))); }
    else if (k == 3) { let r = length(vec2f(q.x * 1.4, q.y)); c = mix(a, vec3f(1.0, 0.96, 0.88), step(0.5, fract(r * 5.0 - t * 0.8))); }
    else { let g = floor(vec2f(q.x * 1.4 + q.y * 0.5, q.y) * 5.0 + vec2f(t * 0.6, 0.0)); c = mix(mix(a, b, hash21(g)), vec3f(1.0), 0.7 * step(0.86, hash21(g + 9.0))); }
    return c * smoothstep(0.0, 0.25, tt) * smoothstep(5.0, 4.8, tt);
}
fn tower(i: VOut) {
    let v = normalize(u.eye.xyz - i.w); let d = length(u.eye.xyz - i.w); let side = abs(i.n.x) > abs(i.n.z); let night = max(u.p.x, smoothstep(0.5, 0.95, u.gndAmb.w) * 0.7); let kind = i.m.y; let id = i.m.z;
    if (kind > 4.5) {
        let q = vec2f(select(i.l.x, i.l.z, side), i.l.y); if (n.y > 0.5 || n.y < -0.5) { way = DONE; face_ = vec3f(0.12); return; }
        let px = 0.86 + 0.14 * mix(1.0, step(0.3, fract(i.q.y * 14.0)), close); way = DONE; face_ = screen(q, id) * px * mix(0.92, 1.12, night); al = mix(0.06, 0.42, night); return;
    }
    let wall = i.colA.rgb; if (n.y > 0.5) { way = BLENT; alb = mix(wall, vec3f(0.5), 0.6); return; }
    var bay_ = vec2f(1.65, 3.4); var edge = vec4f(0.035, 0.035, 0.02, 0.16);                    // glass from floor to floor
    if (kind > 0.5) { bay_ = vec2f(3.1, 3.4); edge = vec4f(0.012, 0.012, 0.36, 0.10); }          // bands of windows
    if (kind > 1.5) { bay_ = vec2f(2.45, 3.4); edge = vec4f(0.20, 0.20, 0.28, 0.16); }           // flats
    if (kind > 2.5) { bay_ = vec2f(2.4, 5.0); edge = vec4f(0.03, 0.03, 0.10, 0.02); }            // a shop
    let g = vec2f(select(i.q.x, i.q.z, side) / bay_.x + id * 0.37, i.q.y / bay_.y); let c = floor(g); let f = g - c; let aa = vec2f(0.004) + d * vec2f(0.0011) / bay_ / max(abs(dot(n, v)), 0.15) * 0.7;
    let e4 = vec4f(f.x - edge.x, 1.0 - f.x - edge.y, f.y - edge.z, 1.0 - f.y - edge.w); let win = clamp(min(e4.x, e4.y) / aa.x + 0.5, 0.0, 1.0) * clamp(min(e4.z, e4.w) / aa.y + 0.5, 0.0, 1.0);
    let h = hash21(c + vec2f(id * 7.0, select(0.0, 31.0, side))); let h2 = fract(h * 91.7); let late = hash21(vec2f(c.y, id + 5.0));
    // the wall: a joint between the slabs, a shadow under each sill, streaks where the rain runs
    var wa = wall * (0.95 + 0.08 * vnoise(vec2f(g.x * 9.0, i.q.y * 0.5))) * mix(1.0, 0.86, step(f.y, 0.03)); wa *= mix(1.0, 0.80, smoothstep(0.10, 0.0, e4.z + 0.10) * step(e4.z, 0.0) * step(0.5, kind));
    way = BLENT; alb = wa;
    // the glass: the sky where nothing stands before it, the houses over the way where they do
    let nn = normalize(n + (vec3f(h, h2, fract(h * 37.0)) - 0.5) * 0.05); let r = reflect(-v, nn); let up = max(r.y, 0.0); let fr = 0.32 + 0.68 * pow(1.0 - max(dot(nn, v), 0.0), 3.0);
    let sky = mix(u.skyHor.rgb, u.skyTop.rgb, smoothstep(0.0, 0.6, up)); let line = 0.24 + 0.34 * hash21(vec2f(floor(atan2(r.x, r.z) * 5.0 + i.q.z * 0.03), id)); let houses = mix(u.fog.rgb * vec3f(0.42, 0.48, 0.60), sky * 1.05, smoothstep(line - 0.02, line + 0.02, up + i.q.y * 0.006));
    var gl = mix(i.colB.rgb * (u.skyAmb.rgb * 0.75 + 0.10) * (0.75 + 0.35 * h2), houses, fr); gl += u.sunCol.rgb * pow(max(dot(r, u.sun.xyz), 0.0), 60.0) * 0.9 * (1.0 - u.p.x);
    gl = mix(gl, gl * 0.72 + 0.10, step(0.80, h2) * step(f.y, 0.55) * step(0.5, kind)); // a blind half down
    var on = step(select(0.62, 0.30, late > 0.72), h) * night; var warm = mix(vec3f(1.0, 0.80, 0.50), vec3f(0.82, 0.92, 1.0), step(0.60, h2)); var e = 0.85 * (0.55 + 0.45 * smoothstep(0.1, 0.9, f.y)) * (0.75 + 0.5 * h2);
    if (kind > 2.5) {
        // goods on shelves, in the light of the shop, by day too
        on = mix(0.55, 1.0, night); let s = vec2f(g.x * 7.0, i.q.y * 2.2); let sh = hash21(floor(s) + id); let up1 = clamp(i.q.y / 4.4, 0.0, 1.0);
        warm = mix(vec3f(0.42, 0.30, 0.26), vec3f(1.0, 0.86, 0.64), smoothstep(0.15, 0.95, up1)); warm = mix(warm, vec3f(1.0, 0.97, 0.86), step(length((fract(vec2f(g.x * 2.0, 0.0)) - 0.5) * vec2f(1.0, 0.0) + vec2f(0.0, (i.q.y - 3.55) * 1.6)), 0.20));
        let tall = 0.35 + 0.5 * fract(sh * 23.0); let good = step(fract(s.y), tall) * step(0.14, fract(s.x)) * step(i.q.y, 2.7) * step(0.15, fract(sh * 7.0)); let hue = fract(sh * 5.0);
        let tint = mix(mix(vec3f(0.86, 0.30, 0.28), vec3f(0.96, 0.76, 0.36), step(0.3, hue)), mix(vec3f(0.24, 0.50, 0.56), vec3f(0.95, 0.90, 0.82), step(0.8, hue)), step(0.55, hue));
        // every other shop keeps no shelves in its window but a poster on some of the panes
        let shelf = step(0.5, fract(id * 0.61803)); let po = max(abs(f.x - 0.5) * 2.9, abs(i.q.y - 2.0) * 0.95);
        let ph = fract(h * 3.7); let paint = mix(mix(vec3f(0.90, 0.30, 0.26), vec3f(0.98, 0.78, 0.34), step(0.4, ph)), vec3f(0.18, 0.44, 0.58), step(0.7, ph));
        warm = mix(warm, mix(paint, vec3f(0.98, 0.95, 0.88), step(length(vec2f(f.x - 0.5, (i.q.y - 2.2) * 0.42)), 0.17)), (1.0 - shelf) * step(po, 1.0) * step(0.45, h2));
        warm = mix(warm, tint, shelf * good * mix(0.35, 0.95, close)); warm *= mix(1.0, 0.55, step(0.90, fract(s.y)) * step(i.q.y, 2.9) * close * shelf); e = 0.85;
    }
    let glass = mix(gl, warm * e + gl * 0.25, on); over = glass; much = win; al = win * on * 0.22;
}

// The street in Italy: river stones of every colour set by hand, a gutter of dark stone down each side, and long pale slabs
// up to the doors
fn street(i: WOut) -> vec4f {
    let p = vec2f(lane(i.p.x, i.p.y), i.p.y); let ax = abs(p.x); let d = length(i.w - u.eye.xyz); let v = normalize(u.eye.xyz - i.w);
    let n1 = fbm(p * 0.35); let n2 = vnoise(p * 3.1); let n3 = vnoise(p * 11.0 + 3.0);
    let cn = 1.0 - smoothstep(16.0, 44.0, d); let near = 1.0 - smoothstep(6.0, 22.0, d);
    var c = vec3f(0.62, 0.53, 0.43); var tilt = vec2f(0.0);
    if (ax < 4.0) {
        // the nearest and the next nearest stone; the joint runs where they are equally far
        // (i.p: the stones do not care which way they lie on, so there is no seam where the ways part)
        let q = i.p * vec2f(2.35, 2.05) + vec2f(vnoise(i.p * 0.7) - 0.5, vnoise(i.p * 0.7 + 9.0) - 0.5) * 0.7; let g = floor(q); let f = q - g;
        var a = 9.0; var b = 9.0; var id = vec2f(0.0); var to = vec2f(0.0);
        for (var y = -1; y <= 1; y++) { for (var x = -1; x <= 1; x++) {
            let o = vec2f(f32(x), f32(y)); let h = vec2f(hash21(g + o + 3.0), hash21(g + o + 47.0)); let r = o + 0.5 + (h - 0.5) * 0.62 - f;
            let l = mix(length(r), max(abs(r.x), abs(r.y)), 0.55);
            if (l < a) { b = a; a = l; id = g + o; to = r; } else if (l < b) { b = l; }
        } }
        let h = hash21(id + 11.0); let h2 = fract(h * 57.0);
        var st = mix(vec3f(0.90, 0.77, 0.57), vec3f(0.83, 0.62, 0.38), step(0.34, h));
        st = mix(st, vec3f(0.49, 0.53, 0.61), step(0.56, h)); st = mix(st, vec3f(0.71, 0.43, 0.32), step(0.76, h)); st = mix(st, vec3f(0.67, 0.61, 0.55), step(0.89, h));
        st *= 0.84 + 0.30 * h2;
        // a few strokes of the brush on each, worn pale on top where everybody walks
        st *= 0.90 + 0.22 * smoothstep(0.44, 0.52, vnoise(p * 7.5 + h * 40.0));
        st = mix(st, st * 0.6 + vec3f(0.36, 0.31, 0.24), 0.35 * smoothstep(0.42, 0.10, a) * (1.0 - smoothstep(1.5, 3.4, ax)));
        let j = smoothstep(0.02, 0.13, b - a);
        c = mix(c * (0.9 + 0.2 * n2), mix(mix(vec3f(0.25, 0.21, 0.19), vec3f(0.30, 0.35, 0.17), smoothstep(0.52, 0.66, fbm(p * 0.6 + 8.0)) * smoothstep(1.5, 3.2, ax)), st, j), cn);
        tilt = (-to * 0.42 * smoothstep(0.20, 0.55, a) + (vec2f(h2, fract(h * 91.0)) - 0.5) * 0.16) * cn;
    } else {
        // slabs, each as long as the mason found it
        let row = floor((ax - 4.18) / 0.78); let q = vec2f(fract((ax - 4.18) / 0.78), p.y / 1.35 + 0.37 * row + select(0.0, 5.0, p.x > 0.0) + 0.16 * sin(p.y * 0.9 + row)); let f = vec2f(q.x, fract(q.y));
        let h = hash21(vec2f(row + select(0.0, 40.0, p.x > 0.0), floor(q.y)));
        let j = min(min(f.x, 1.0 - f.x) * 0.78, min(f.y, 1.0 - f.y) * 1.35);
        let sl = mix(mix(vec3f(0.80, 0.70, 0.56), vec3f(0.90, 0.82, 0.68), h), vec3f(0.62, 0.62, 0.64), step(0.80, fract(h * 13.0))) * (0.90 + 0.20 * smoothstep(0.42, 0.55, vnoise(p * vec2f(5.0, 2.2) + h * 9.0)));
        c = mix(vec3f(0.80, 0.72, 0.59), mix(sl * 0.42, sl, smoothstep(0.012, 0.035, j)), cn);
        tilt = (vec2f(h, fract(h * 7.0)) - 0.5) * 0.10 * cn;
        // behind the square the grass begins
        c = mix(c, mix(vec3f(0.36, 0.48, 0.17), vec3f(0.52, 0.62, 0.24), smoothstep(0.42, 0.56, n1)) * (0.8 + 0.4 * n3), smoothstep(12.5, 13.5, ax + n1 * 2.0));
    }
    let gut = smoothstep(3.84, 3.88, ax) * (1.0 - smoothstep(4.12, 4.16, ax));
    let gs = fract(p.y / 0.55); c = mix(c, mix(vec3f(0.36, 0.39, 0.46), vec3f(0.50, 0.52, 0.57), hash21(vec2f(floor(p.y / 0.55), 2.0))) * mix(1.0, smoothstep(0.0, 0.08, min(gs, 1.0 - gs)) * 0.5 + 0.5, cn), gut);
    c *= (0.88 + 0.24 * n2) * mix(1.0, 0.90 + 0.20 * n3, near) * (0.88 + 0.24 * smoothstep(0.30, 0.70, n1));
    // petals and scraps of coloured paper from the last feast
    let pc = p * 5.0; let ph = hash21(floor(pc) + 77.0); let pd = length((fract(pc) - 0.5 - (vec2f(ph, fract(ph * 31.0)) - 0.5) * 0.6) * vec2f(1.0, 1.7));
    c = mix(c, mix(vec3f(0.86, 0.22, 0.20), vec3f(0.97, 0.78, 0.25), step(0.5, fract(ph * 71.0))), step(0.965 - 0.05 * smoothstep(2.6, 3.8, ax), fract(ph * 9.0)) * step(pd, 0.17) * near);
    let line = p.y - LEN * floor(p.y / LEN + 0.5);
    if (abs(line) < 1.0 && ax < 3.9) { c = mix(c * 0.35, vec3f(0.95), step(0.5, fract((floor(p.x * 2.0) + floor(line * 2.0)) * 0.5))); }
    let lies = mix(0.76, 0.42, u.rain.x); let wet = smoothstep(lies, lies + 0.045, vnoise(p * vec2f(0.45, 0.26) + 40.0) + 0.03 * (n1 - 0.5) + 0.10 * gut) * smoothstep(4.15, 3.9, ax) * smoothstep(0.05, 0.3, u.rain.x);
    c *= (1.0 - 0.28 * u.rain.x) * (1.0 - 0.40 * wet);
    let rip = vec2f(n1 - 0.5, vnoise(p * 1.3 + u.eye.w * 0.3) - 0.5) * 0.02; let t = mix(tilt, rip, wet);
    let n = normalize(vec3f(i.n.x + t.x, i.n.y, i.n.z - t.y));
    return laid(i, p, c, n, v, ax, d, n1, n2, 1.0, mix(0.10, 0.45, wet), 0.0, wet, 0.0);
}
// the cliff over the road: slate and red rock in tilted beds, split from top to bottom, wet and black here and there, green where something can hold on
fn crag(p: vec2f, y: f32, up: f32, d: f32) -> vec4f {
    let a = p.y + p.x * select(0.35, 0.85, p.x > 0.0); let near = 1.0 - smoothstep(18.0, 60.0, d);
    let big = fbm(vec2f(a * 0.055, y * 0.085) + 3.0); let bedy = y + a * 0.13 + 1.6 * vnoise(vec2f(a * 0.16, 2.0));
    let split = vnoise(vec2f(a * 0.95, y * 0.15 + 5.0)) * 0.66 + vnoise(vec2f(a * 2.9, y * 0.42)) * 0.34;
    let bed = vnoise(vec2f(bedy * 1.15, a * 0.06)); let fine = vnoise(vec2f(bedy * 4.2, a * 0.8));
    var c = mix(vec3f(0.33, 0.33, 0.38), vec3f(0.62, 0.39, 0.28), smoothstep(0.44, 0.56, big));
    c = mix(c, vec3f(0.80, 0.63, 0.47), 0.75 * smoothstep(0.60, 0.66, big + (fine - 0.5) * 0.2));
    c *= 0.74 + 0.22 * step(0.40, split) + 0.24 * step(0.56, split);
    c *= mix(1.0, 0.86 + 0.20 * step(0.48, bed) + 0.14 * near * step(0.55, fine), select(1.0, 0.25, p.x > 0.0)); // on the round flank by the tunnels beds would lie in rings
    c *= 1.0 - 0.55 * smoothstep(0.045, 0.015, abs(split - 0.46)) * (0.4 + 0.6 * near);
    c *= 1.0 - 0.38 * smoothstep(0.62, 0.70, vnoise(vec2f(a * 0.42, y * 0.03 + 8.0)));
    let moss = smoothstep(0.545, 0.60, fbm(vec2f(a * 0.17, y * 0.24) + 9.0) + (up - 0.42) * 0.45 + (split - 0.5) * 0.30 + (vnoise(vec2f(a, y) * 2.3) - 0.5) * 0.24);
    let leaf = dabs(vec2f(a, y) * 8.5); let clump = vnoise(vec2f(a, y * 1.3) * 0.9 + 4.0);
    c = mix(c, mix(vec3f(0.09, 0.22, 0.12), vec3f(0.36, 0.52, 0.18), smoothstep(0.35, 0.62, clump + (leaf.z - 0.5) * 0.30 * (0.3 + 0.7 * near))) * (1.0 - 0.18 * near * step(leaf.z, 0.35)), moss);
    return vec4f(c, split);
}
// a program for each kind of road: a browser builds only what it is asked for, and needs only the one we ride on to begin
@fragment fn fs_street(i: WOut) -> @location(0) vec4f { return street(i); }
@fragment fn fs_avenue(i: WOut) -> @location(0) vec4f { return avenue(i); }
@fragment fn fs_land(i: WOut) -> @location(0) vec4f {
    if (gorge()) { dim = inside(i.w); }
    let p = i.p;
    let ax = abs(p.x);
    let d = length(i.w - u.eye.xyz);
    let near = 1.0 - smoothstep(12.0, 55.0, d);
    var n = normalize(i.n);
    let v = normalize(u.eye.xyz - i.w);
    let open = select(meadow(p.y), lake(p.y), p.x < 0.0);
    let pv = pave(p.y);
    let au = u.gndAmb.w;
    let n1 = fbm(p * 0.35);
    let n2 = vnoise(p * 3.1);
    let n3 = vnoise(p * 11.0 + 3.0);
    // grass by the road and in the meadow, needles and moss under the trees
    let grass = mix(mix(vec3f(0.25, 0.42, 0.14), vec3f(0.42, 0.60, 0.20), smoothstep(0.3, 0.7, n1)), vec3f(0.62, 0.68, 0.28), open * 0.45 * smoothstep(0.35, 0.65, fbm(p * 0.09)));
    let floor1 = mix(mix(vec3f(0.33, 0.24, 0.15), vec3f(0.24, 0.17, 0.11), n2), vec3f(0.26, 0.38, 0.14), smoothstep(0.42, 0.62, n1 + 0.15 * (n3 - 0.5)));
    var c = grass;
    // dry gold in the verge, and dabs of a flat brush over everything
    let dry = smoothstep(0.42 - 0.16 * max(field(p.y), open), 0.50 - 0.16 * max(field(p.y), open), vnoise(p * vec2f(0.5, 0.22) + 11.0) * 0.6 + n1 * 0.4 - 0.13 * (1.0 - max(field(p.y), open))) * (1.0 - smoothstep(11.0, 16.0, ax) * (1.0 - open) * (1.0 - field(p.y)));
    // four grounds: turf, bare earth, straw and, where it is steep, the rock underneath in its beds
    let steep = smoothstep(0.13, 0.30, 1.0 - n.y + (n2 - 0.5) * 0.10) * smoothstep(9.0, 13.0, ax);
    let bed = vnoise(vec2f(p.x * 0.4 + p.y * 0.15, (i.w.y + u.camF.w) * 2.6 + n1 * 3.0));
    let stone = mix(vec3f(0.44, 0.38, 0.33), vec3f(0.70, 0.60, 0.48), smoothstep(0.35, 0.65, bed)) * (0.85 + 0.3 * n3);
    let earth = 0.50 * smoothstep(0.50, 0.72, fbm(p * 0.16 + 31.0)) * smoothstep(8.0, 13.0, ax) * (1.0 - 0.6 * open);
    c = splat(vec4f(grass, n3 * 0.7 + n2 * 0.3), vec4f(floor1, 1.0 - n2), vec4f(mix(vec3f(0.70, 0.50, 0.21), vec3f(0.79, 0.58, 0.26), step(0.5, n2)), n3), vec4f(stone, bed * 0.6 + n2 * 0.4),
        vec4f(max(0.02, 1.0 - max(max(earth, dry * 0.90), steep)), earth, dry * 0.90 * (1.0 - steep), steep));
    // far hills: two greens in broad patches, like the ones painted behind them
    c = mix(c, mix(vec3f(0.22, 0.36, 0.20), vec3f(0.36, 0.48, 0.24), smoothstep(0.46, 0.52, fbm(p * 0.045))), 0.85 * smoothstep(55.0, 85.0, ax + (n1 - 0.5) * 30.0));
    let db = dabs(vec2f(p.x * 2.3 + n2, p.y * 1.3));
    c *= mix(1.0, 0.72 + 0.56 * db.z, 1.0 - smoothstep(30.0, 120.0, d));
    let woods = 0.0;
    if (near > 0.0 && ax > 5.5) {
        // under the trees: litter leaf by leaf, moss in cushions, twigs. In the open: the grass itself, stroke by stroke
        let li = dabs(p * 6.5);
        let litter = mix(mix(vec3f(0.36, 0.22, 0.12), vec3f(0.55, 0.36, 0.18), step(0.35, li.z)), vec3f(0.68, 0.52, 0.28), step(0.78, li.z)) * (0.88 + 0.5 * (li.x + 0.5) * 0.5);
        let moss = smoothstep(0.52, 0.55, fbm(p * 0.8 + 21.0) + 0.05 * li.y);
        let tw = p * 1.3; let tc = floor(tw); let th = hash21(tc + 5.0);
        let ta = th * 6.28; let td = fract(tw) - 0.5;
        let twig = step(0.45, fract(th * 9.0)) * (1.0 - smoothstep(0.012, 0.030, abs(td.x * cos(ta) + td.y * sin(ta) + 0.05 * sin(td.x * 9.0)))) * step(length(td), 0.40);
        var fl = mix(litter, vec3f(0.27, 0.42, 0.15) * (0.75 + 0.6 * step(0.5, li.z)), moss);
        fl = mix(fl, vec3f(0.20, 0.13, 0.09), twig);
        let b1 = vnoise(vec2f(p.x * 30.0 + p.y * 7.0, p.y * 8.0)); let b2 = vnoise(vec2f(p.x * 27.0 - p.y * 9.0, p.y * 7.0) + 31.0);
        let gr2 = c * (0.70 + 0.34 * step(0.46, b1) + 0.30 * step(0.62, b2));
        c = mix(c, mix(gr2, fl, woods), near * 0.92);
    }
    // the same gusts, seen on the turf further off
    let gw = wind(p);
    c *= 1.0 + 0.20 * (0.5 * smoothstep(0.40, 0.45, gw) + 0.5 * smoothstep(0.64, 0.69, gw)) * smoothstep(7.0, 9.0, ax);
    // fallen leaves
    let lt = floor(p * 6.0);
    let lh = hash21(lt);
    let leafy = step(0.62 - 0.25 * smoothstep(7.0, 12.0, ax), lh) * au * step(6.0, ax + 1.5 * n2);
    c = mix(c, mix(vec3f(0.78, 0.36, 0.10), vec3f(0.88, 0.62, 0.18), fract(lh * 17.0)), leafy * 0.85);
    c = mix(c, c * vec3f(1.25, 0.92, 0.60), au * 0.55);
    c *= mix(1.0, 0.78 + 0.44 * n3, near) * (0.86 + 0.28 * n2);
    n = normalize(n + vec3f(n2 - 0.5, 0.0, n3 - 0.5) * 0.35 * near);
    // mud at the lake's edge
    let abs_y = i.w.y + u.camF.w;
    if (gorge()) {
        let wd = grove(p.x, p.y); let rock_ = 1.0 - smoothstep(35.0, 45.0, bored(p.y));
        if (p.x < 0.0 || (rock_ > 0.02 && p.x < 62.0)) {
            // the cliff
            let r = crag(p, i.w.y - rise(p.y - u.org.x), i.n.y, d); let on_ = smoothstep(7.7, 8.5, ax + (n2 - 0.5) * 0.8) * (1.0 - smoothstep(0.35, 0.65, wd + (n2 - 0.5) * 0.4));
            c = mix(c, r.rgb, on_); n = normalize(mix(n, normalize(i.n + vec3f((r.w - 0.5) * 0.8, 0.0, (vnoise(vec2f(p.y * 1.3, i.w.y * 0.2)) - 0.5) * 1.5)), on_));
        } else {
            // the wall the road stands on, and below it the tops of the woods
            // measured along the slope and not on the map, or on steep ground they would be drawn out into waves
            let foot = i.w.y + u.camF.w + 60.0; let down = vec2f(p.x + select(-foot, foot, ax > 118.0), p.y);
            let tops = dabs(down * 0.36 + (vec2f(vnoise(down * 0.21), vnoise(down * 0.21 + 7.0)) - 0.5) * 1.6); let wood = mix(vec3f(0.10, 0.25, 0.15), vec3f(0.34, 0.52, 0.20), smoothstep(0.30, 0.70, tops.z * 0.55 + vnoise(down * 0.045) * 0.60)) * (0.84 + 0.32 * vnoise(down * 1.3));
            c = mix(c, wood, smoothstep(9.0, 13.0, ax) * (1.0 - wd)); n = normalize(n + vec3f(tops.x, 0.0, tops.y) * 0.7 * smoothstep(9.0, 13.0, ax));
            // the river at the bottom, white where it runs over stones, with pale banks; then the far side
            let t = ax - 6.6; let mid = abs(t - 112.0 - 9.0 * sin(13.0 * K0 * p.y) - 5.0 * sin(31.0 * K0 * p.y)) + (n1 - 0.5) * 5.0;
            c = mix(c, vec3f(0.66, 0.60, 0.50) * (0.85 + 0.3 * n2), (1.0 - smoothstep(15.0, 17.0, mid)) * (1.0 - wd));
            let run = vnoise(vec2f(t * 0.55, p.y * 0.10 + u.eye.w * 0.5)) * 0.6 + vnoise(vec2f(t * 1.3, p.y * 0.24 + u.eye.w * 0.9)) * 0.4;
            c = mix(c, mix(mix(vec3f(0.05, 0.30, 0.36), vec3f(0.14, 0.48, 0.50), smoothstep(0.35, 0.55, run)), vec3f(0.88, 0.95, 0.95), smoothstep(0.62, 0.68, run)), (1.0 - smoothstep(10.5, 11.5, mid)) * (1.0 - wd));
            let wall = smoothstep(0.30, 0.48, 1.0 - i.n.y + (n1 - 0.5) * 0.16) * smoothstep(14.0, 22.0, t);
            if (wall > 0.0) { c = mix(c, walls(p, i.w.y + u.camF.w, 1.0, 0.0, vec3f(fbm(p * 0.03), vnoise(p * 0.10), vnoise(p * 0.31 + 9.0)), tops.z), wall); }
            c = mix(c, vec3f(0.46, 0.38, 0.33) * (0.7 + 0.5 * n3), smoothstep(7.2, 7.5, ax) * (1.0 - smoothstep(8.2, 9.2, ax)) * (1.0 - smoothstep(0.2, 0.6, wd)));
        }
    } else { c = mix(vec3f(0.34, 0.29, 0.20), c, smoothstep(0.05, 0.9, abs_y)); }
    var lay = 0.0; // how much of what lies here is sand
    var wet = 0.0; // and of water
    let beach0 = select(0.0, lake(p.y), p.x < 0.0) * smoothstep(mix(15.0, 13.7, pv), mix(17.5, 13.9, pv), ax + (n1 - 0.5) * 5.0 * (1.0 - pv)) * (1.0 - smoothstep(55.0, 85.0, ax + (n1 - 0.5) * 30.0)); // the hills behind the bay are green
    let beach = smoothstep(0.30, 0.70, beach0 + (0.5 - n3) * 0.45 * (1.0 - abs(beach0 * 2.0 - 1.0))); // sand fills the hollows first
    let flags = pv * smoothstep(6.42, 6.48, ax) * (1.0 - smoothstep(13.55, 13.65, ax));
    var sn = vec4f(0.0); if (beach > 0.0 || flags > 0.0 || (pv > 0.0 && ax < 6.6)) { sn = sandy(p, d); }
    if (beach > 0.0) {
        // sand: combed into ripples by the wind, trodden, with shells and weed, dark and shining where the last wave reached
        var sand = sn.rgb;
        let weed = smoothstep(0.60, 0.70, vnoise(p * vec2f(5.0, 1.7)) * 0.6 + n3 * 0.4) * (1.0 - smoothstep(0.0, 0.10, abs(abs_y - 0.78 - 0.10 * n1)));
        sand = mix(sand, vec3f(0.34, 0.29, 0.17), weed * 0.7);
        n = normalize(mix(n, normalize(vec3f(i.n.x - sandG.x, i.n.y, i.n.z + sandG.y)), beach)); lay = beach;
        let wetline = 0.42 + 0.16 * sin(u.eye.w * 0.9 + p.y * 0.12) + 0.12 * (n1 - 0.5);
        sand = mix(sand, sand * vec3f(0.62, 0.56, 0.52), 1.0 - smoothstep(wetline, wetline + 0.05, abs_y));
        c = mix(c, sand, beach);
    }
    if (flags > 0.0) {
        // the promenade is laid by hand in small cubes of limestone and basalt: long waves by the sea, a knotted border
        // and fans by the houses
        let st4 = p * 9.5; let ci = floor(st4 + vec2f(0.0, 0.5 * fract(floor(st4.x) * 0.5) * 2.0)); let cf = fract(st4 + vec2f(0.0, 0.5 * fract(floor(st4.x) * 0.5) * 2.0));
        let h = hash21(ci); let ctr = mix(p, (ci + 0.5 - vec2f(0.0, 0.5 * fract(ci.x * 0.5) * 2.0)) / 9.5, 1.0 - smoothstep(10.0, 22.0, d));
        let wave = fract(ctr.x / 1.9 + 0.30 * sin(ctr.y * 1.2566) + 0.06 * sin(ctr.y * 2.5133));
        let fanp = vec2f(fract(ctr.x / 2.4 + 0.5 * floor(fract(ctr.y / 2.4) * 2.0)) - 0.5, fract(ctr.y / 1.2)); let fr0 = length(fanp * vec2f(2.0, 1.0));
        let aw = 0.02 + d * 0.0016;
        var dark = smoothstep(0.5 - aw, 0.5 + aw, abs(wave * 2.0 - 1.0));
        if (p.x > 0.0) { dark = smoothstep(0.5 - aw, 0.5 + aw, abs(fract(fr0 * 2.5) * 2.0 - 1.0)) * 0.55; }
        let rim2 = min(abs(ax - 7.25), abs(ax - 12.95));
        dark = mix(dark, 1.0 - smoothstep(0.10, 0.12 + aw, rim2), 1.0 - smoothstep(0.30, 0.34 + aw, rim2));
        let pale = mix(vec3f(0.80, 0.74, 0.65), vec3f(0.94, 0.89, 0.80), h);
        let basalt = select(mix(vec3f(0.20, 0.23, 0.30), vec3f(0.31, 0.34, 0.41), h), mix(vec3f(0.62, 0.38, 0.30), vec3f(0.74, 0.49, 0.38), h), p.x > 0.0);
        var sl = mix(pale, basalt, dark) * (0.90 + 0.16 * n2);
        let jn = min(min(cf.x, 1.0 - cf.x), min(cf.y, 1.0 - cf.y)); let cn = 1.0 - smoothstep(9.0, 20.0, d);
        sl *= mix(0.88, mix(0.52, 1.0, smoothstep(0.03, 0.13, jn)), cn);
        // sand in the joints and swept into drifts
        let dr = smoothstep(0.55, 0.66, fbm(p * vec2f(0.30, 0.17) + 31.0) + 0.10 * (n3 - 0.5) - 0.05 * smoothstep(0.05, 0.2, jn) * cn);
        sl = mix(sl, sn.rgb, 0.85 * dr); 
        c = mix(c, sl, flags);
        // each cube is a little proud of its neighbours, and worn round at the edges
        let tilt = (vec2f(h, fract(h * 13.7)) - 0.5) * 0.22 + (cf - 0.5) * 0.35 * smoothstep(0.30, 0.02, jn);
        let sg = mix(vec2f(tilt.x, tilt.y) * cn, -sandG, dr);
        n = normalize(mix(n, normalize(vec3f(i.n.x + sg.x, i.n.y, i.n.z - sg.y)), flags));
    }
    // gravel, then tarmac
    let wob = (vnoise(vec2f(p.y * 0.9, 3.0)) - 0.5) * 0.5 + (n3 - 0.5) * 0.25 * near;
    let gr = 1.0 - smoothstep(6.15, 6.45, ax + wob);
    let st = vnoise(p * 17.0);
    // gravel, stone by stone near by
    let pb = dabs(p * 27.0);
    let grav = mix(mix(vec3f(0.48, 0.36, 0.25), vec3f(0.70, 0.55, 0.39), mix(0.5, st, near)), mix(vec3f(0.40, 0.33, 0.29), vec3f(0.78, 0.68, 0.55), floor(pb.z * 4.0) / 3.0), 0.60 * (1.0 - smoothstep(6.0, 24.0, d)));
    c = mix(c, grav * (0.85 + 0.3 * n2), gr);
    let tar = 1.0 - smoothstep(5.28, 5.36, ax + wob * 0.25);
    var gloss = 0.0;
    if (tar > 0.0) {
        // Asphalt: chippings of many greys pressed into black binder. Traffic polishes them bare in the wheel tracks,
        // frost cracks it, and somebody comes round with a bucket of tar.
        let nr = 1.0 - smoothstep(7.0, 20.0, d);
        let grain = mix(0.5, vnoise(p * 38.0) * 0.6 + vnoise(p * 21.0) * 0.4, near);
        var chipn = vec2f(0.0); var a = vec3f(0.155, 0.157, 0.168) * (0.80 + 0.44 * grain);
        let lane = abs(ax - 2.55);
        let track = 1.0 - smoothstep(0.22, 0.62, abs(lane - 0.80));
        if (nr > 0.0) {
            let g1 = dabs(p * 66.0); let g2 = dabs(p * 121.0 + 5.0);
            let big = step(0.50, g1.z); let hue = fract(g1.z * 13.7);
            var stn = mix(mix(vec3f(0.21, 0.21, 0.23), vec3f(0.35, 0.34, 0.335), hue), vec3f(0.31, 0.26, 0.23), step(0.90, hue));
            stn = mix(stn, vec3f(0.47, 0.46, 0.45), step(0.965, fract(hue * 7.7)));
            var fine = mix(vec3f(0.075, 0.075, 0.085), vec3f(0.24, 0.235, 0.24), g2.z * g2.z);
            fine = mix(fine, stn, big * (0.62 + 0.30 * track));
            a = mix(a, fine * 0.98, nr * 0.85);
            chipn = mix(g2.xy * 0.30, g1.xy * 0.55, big) * nr;
        }
        let stain = fbm(p * vec2f(0.55, 0.16) + 60.0);
        a *= 0.82 + 0.38 * smoothstep(0.25, 0.75, stain);
        // pale where wheels run, black down the middle of each lane where engines drip
        a *= 1.0 + 0.20 * track - 0.20 * (1.0 - smoothstep(0.10, 0.55, lane)) * smoothstep(0.35, 0.6, vnoise(vec2f(ax * 3.0, p.y * 0.5)));
        let oil = smoothstep(0.80, 0.86, vnoise(p * vec2f(1.7, 1.2) + 70.0) + 0.08 * (n3 - 0.5)) * (1.0 - smoothstep(0.3, 0.8, lane));
        a *= 1.0 - 0.45 * oil;
        // trenches cut and filled again, darker and finer, sealed along the edge
        let pc = floor(vec2f(p.x / 2.65, p.y / 9.0)); let pf = (fract(vec2f(p.x / 2.65, p.y / 9.0)) - 0.5) * vec2f(2.65, 9.0);
        let ph = hash21(pc + 7.0); let half2 = vec2f(0.70 + 0.5 * fract(ph * 31.0), 1.2 + 2.4 * fract(ph * 57.0));
        let pe = max(abs(pf.x) - half2.x, abs(pf.y) - half2.y) + (n3 - 0.5) * 0.03;
        let has = step(0.84, ph);
        a = mix(a, a * vec3f(0.70, 0.71, 0.75), has * step(pe, 0.0));
        var seal = has * (1.0 - smoothstep(0.022, 0.034 + d * 0.001, abs(pe)));
        // cracks: some across, some along, a few poured full of tar
        var crack = 0.0; let cf2 = 1.0 - smoothstep(16.0, 42.0, d);
        if (cf2 > 0.0) {
            let cy = floor(p.y / 7.0); let hh = hash21(vec2f(cy, 3.0));
            let y0 = (cy + 0.3 + 0.4 * hh) * 7.0 + (vnoise(vec2f(p.x * 0.9, cy * 3.1)) - 0.5) * 1.5 + (vnoise(vec2f(p.x * 4.5, cy)) - 0.5) * 0.32 + (vnoise(vec2f(p.x * 17.0, cy)) - 0.5) * 0.07;
            let reach2 = step(p.x * select(-1.0, 1.0, hh > 0.5), -4.0 + 9.0 * fract(hh * 17.0)) * step(0.30, fract(hh * 7.0));
            let e1 = abs(p.y - y0);
            let sg = select(-1.0, 1.0, p.x > 0.0);
            let x0 = sg * (2.55 + (vnoise(vec2f(p.y * 0.28, sg)) - 0.5) * 1.1 + (vnoise(vec2f(p.y * 1.6, sg + 4.0)) - 0.5) * 0.22 + (vnoise(vec2f(p.y * 7.0, sg + 9.0)) - 0.5) * 0.06);
            let e2 = abs(p.x - x0) + 9.0 * step(vnoise(vec2f(p.y * 0.045, sg * 7.0)), 0.52);
            let poured = step(0.62, fract(hh * 29.0));
            let e3 = min(e1 + 9.0 * (1.0 - reach2), e2);
            crack = (1.0 - smoothstep(0.004, 0.016 + d * 0.0012, e3)) * cf2 * (0.55 + 0.45 * n3);
            seal = max(seal, (1.0 - smoothstep(0.030, 0.042 + d * 0.001, e1 + 9.0 * (1.0 - reach2 * poured) + 0.02 * n3)) * cf2);
        }
        a *= 1.0 - 0.72 * crack;
        a *= vec3f(1.06, 1.02, 1.26); // slate, leaning to violet
        a = mix(a, vec3f(0.060, 0.060, 0.070), seal * 0.88);
        // black rubber where somebody braked late
        let sk = floor(p.y / 38.0); let sh2 = hash21(vec2f(sk, 12.0)); let sy = fract(p.y / 38.0);
        let sx = p.x - (sh2 - 0.5) * 6.0 - 2.2 * (sy - 0.3) * (sy - 0.3) * (sh2 - 0.4) * 6.0;
        a *= 1.0 - 0.42 * step(0.45, fract(sh2 * 9.0)) * (1.0 - smoothstep(0.03, 0.09, abs(abs(sx) - 0.05))) * smoothstep(0.10, 0.22, sy) * smoothstep(0.50, 0.40, sy) * (0.6 + 0.4 * grain);
        // paint, worn through to the stones: a lane for cyclists in brick red, white lines, long dashes in the middle
        let aa = 0.012 + d * 0.0009;
        let worn = smoothstep(0.26, 0.46, vnoise(p * vec2f(1.3, 0.5) + 14.0) * 0.55 + grain * 0.45 + 0.06 - 0.10 * track);
        let chip = mix(0.92, worn, near);
        let lanep = smoothstep(3.72 - aa, 3.72 + aa, ax) * (1.0 - smoothstep(4.72 - aa, 4.72 + aa, ax)) * select(1.0, 0.0, gorge());
        a = mix(a, mix(vec3f(0.60, 0.235, 0.175), vec3f(0.72, 0.31, 0.22), grain) * (0.80 + 0.34 * stain), lanep * mix(0.90, smoothstep(0.14, 0.34, vnoise(p * vec2f(2.3, 0.8)) * 0.5 + grain * 0.5), near) * 0.90);
        let white = mix(vec3f(0.78, 0.77, 0.73), vec3f(0.95, 0.94, 0.90), grain);
        let edge = 1.0 - smoothstep(0.060, 0.060 + aa, min(abs(ax - 4.80), select(abs(ax - 3.66), 9.0, gorge())));
        let dash = (1.0 - smoothstep(0.075, 0.075 + aa, ax)) * smoothstep(0.0, 0.012, fract(p.y / 7.5)) * max(1.0 - smoothstep(0.50, 0.512, fract(p.y / 7.5)), select(0.0, 1.0, gorge()));
        a = mix(a, white, max(edge, dash) * chip * 0.95);
        chipn *= 1.0 - 0.6 * max(max(edge, dash) * chip, seal);
        // the start and finish
        let sl = p.y - LEN * floor(p.y / LEN + 0.5);
        if (abs(sl) < 1.0) { a = mix(vec3f(0.10, 0.11, 0.12), vec3f(0.95), step(0.5, fract((floor(p.x * 2.0) + floor(sl * 2.0)) * 0.5))); }
        // last night's rain
        let lies = mix(0.76, 0.40, u.rain.x); wet = smoothstep(lies, lies + 0.045, vnoise(p * vec2f(0.45, 0.26) + 40.0) + 0.03 * (n1 - 0.5) + 0.07 * track) * smoothstep(4.75, 4.3, ax) * smoothstep(0.05, 0.3, u.rain.x);
        a *= 1.0 - 0.30 * u.rain.x * (1.0 - wet);
        a *= 1.0 - 0.45 * wet;
        gloss = max(mix(0.10 + 0.10 * track, 0.45, wet), max(seal * 0.45, oil * 0.55)) * tar;
        let dry = vec3f(i.n.x + chipn.x + (grain - 0.5) * 0.10 * near, i.n.y, i.n.z - chipn.y);
        let rip = vec3f(i.n.x + (n1 - 0.5) * 0.02, i.n.y, i.n.z + (vnoise(p * 1.3 + u.eye.w * 0.3) - 0.5) * 0.02);
        n = normalize(mix(n, mix(dry, rip, wet), tar));
        c = mix(c, a, tar);
    }
    if (pv > 0.0 && ax < 6.6) {
        // sand blown over the edges of the road: it lies in low fans with a soft lip, and thins to a veil that the wind draws
        // out along the tarmac before it stops
        let side = select(0.0, 40.0, p.x > 0.0);
        let fan = vnoise(vec2f(p.y * 0.055, side + 3.0)) * 0.62 + vnoise(vec2f(p.y * 0.19, side + 8.0)) * 0.28 + vnoise(vec2f(p.y * 0.7, side)) * 0.10;
        let reach = 5.40 - 2.6 * smoothstep(0.38, 0.80, fan) + (sn.a - 0.10) * 1.6;
        let deep = smoothstep(reach - 0.20, reach + 0.60, ax);
        // the veil: streaks along the wind, settling between the stones first
        let streak = fbm(vec2f(p.x * 5.5 + p.y * 1.3, p.y * 0.75 - p.x * 0.3 + side));
        let grit = mix(0.5, vnoise(p * 95.0) * 0.5 + vnoise(p * 41.0) * 0.5, 1.0 - smoothstep(7.0, 22.0, d));
        let veil = smoothstep(reach - 1.7, reach + 0.10, ax) * smoothstep(0.30, 0.72, streak);
        let thin = smoothstep(0.62, 0.30, grit + 0.55 * (1.0 - veil) - 0.10) * veil * 0.80;
        let on_ = pv * max(deep, thin * (1.0 - deep));
        // where the lip stands up it shades the road beside it
        c *= 1.0 - 0.28 * pv * smoothstep(reach - 0.16, reach - 0.02, ax) * (1.0 - deep);
        c = mix(c, sn.rgb * mix(0.90, 1.0, deep), on_); gloss *= 1.0 - on_;
        let lip = 0.45 * sign(p.x) * smoothstep(reach - 0.05, reach + 0.10, ax) * (1.0 - smoothstep(reach + 0.10, reach + 0.42, ax));
        n = normalize(mix(n, normalize(vec3f(i.n.x - sandG.x - lip, i.n.y, i.n.z + sandG.y)), on_ * max(deep, 0.35)));
        lay = max(lay, on_ * deep);
    }
    return laid(i, p, c, n, v, ax, d, n1, n2, tar, gloss, lay, wet, open);
}

// ---- the sea: a sum of Gerstner's waves. Water goes round in circles, so crests are drawn up sharp and troughs lie
// wide; where it gets shallow the long waves lose their height, and turn to breakers in fs_ground
const SCOL = 104u;
const SROW = 220u;
struct GOut {
    @builtin(position) clip: vec4f,
    @location(0) w: vec3f,
    @location(1) q: vec2f, // where this water would be if it lay still: across, along
    @location(2) up: f32,  // how high the wave stands here
};
struct Swell { p: vec3f, n: vec3f, fold: f32 };
// the waves: how many to a metre across and along (whole numbers round the loop), height in metres, how steep
fn gerstner(q: vec2f, deep: f32, d: f32) -> Swell {
    var W = array<vec4f, 8>(vec4f(0.172, 9.0, 0.300, 1.0), vec4f(0.236, -19.0, 0.240, 1.0), vec4f(0.345, 38.0, 0.185, 1.0), vec4f(0.560, -44.0, 0.130, 1.0),
        vec4f(0.800, 107.0, 0.085, 1.0), vec4f(1.310, -160.0, 0.050, 1.0), vec4f(2.050, 262.0, 0.028, 1.0), vec4f(3.200, -350.0, 0.015, 1.0));
    var o: Swell; o.p = vec3f(0.0); var gx = 0.0; var gz = 0.0; var jx = 0.0; var jz = 0.0; var jc = 0.0;
    // sets of bigger waves, with quieter water between
    let set_ = 0.65 + 0.7 * vnoise(q * vec2f(0.021, 0.013) + vec2f(-u.eye.w * 0.05, 0.0));
    for (var k = 0; k < 8; k++) {
        let kv = vec2f(W[k].x, W[k].y * K0); let kl = length(kv);
        let a = W[k].z * set_ * smoothstep(0.10, 0.35 + 2.2 / (1.0 + kl * 2.0), deep) * (1.0 - smoothstep(60.0 / kl, 190.0 / kl, d));
        let f = dot(kv, q) - sqrt(9.81 * kl * tanh(kl * max(deep, 0.3))) * u.eye.w * 0.8 + f32(k) * 1.7;
        let co = cos(f); let si = sin(f); let dir = kv / kl; let q_ = W[k].w;
        o.p += vec3f(-dir.x * a * q_ * si, a * co, -dir.y * a * q_ * si);
        gx += kv.x * a * si; gz += kv.y * a * si; jx += dir.x * kv.x * a * q_ * co; jz += dir.y * kv.y * a * q_ * co; jc += dir.x * kv.y * a * q_ * co;
    }
    o.n = normalize(vec3f(gx, 1.0, -gz)); // along runs away from us
    o.fold = (1.0 - jx) * (1.0 - jz) - jc * jc; // under 1 the surface is being squeezed together
    return o;
}
@vertex fn vs_ground(@builtin(vertex_index) i: u32) -> GOut {
    let c = i / 6u;
    var qx = array<u32, 6>(0u, 1u, 1u, 0u, 1u, 0u);
    var qy = array<u32, 6>(0u, 0u, 1u, 0u, 1u, 1u);
    let col = c % SCOL + qx[i % 6u]; let a = f32(col) / f32(SCOL); let b = f32(c / SCOL + qy[i % 6u]) / f32(SROW) * 2.0 - 1.0; let b2 = b * b;
    var w = vec3f(select(24.0 - 130.0 * a - 1450.0 * a * a * a * a, 1200.0, col == 0u), -u.camF.w, -(150.0 * b + 1450.0 * b * b2 * b2));
    let q = spot(w);
    let g = gerstner(q.xz, -(ground(q.x, q.z) + hill(q.z)), length(w - u.eye.xyz));
    var o: GOut;
    o.q = q.xz; o.up = g.p.y;
    w += vec3f(g.p.x, g.p.y, -g.p.z);
    o.w = w;
    o.clip = u.vp * vec4f(w, 1.0);
    return o;
}
@fragment fn fs_ground(i: GOut) -> @location(0) vec4f {
    let q = vec3f(i.q.x, 0.0, i.q.y); let d = length(i.w - u.eye.xyz);
    depthW = -(ground(q.x, q.z) + hill(q.z));
    let g = gerstner(i.q, depthW, d);
    // breakers roll in, one behind another, and lie down on the sand
    let swell = depthW * 3.2 + u.eye.w * 0.75 + 0.9 * vnoise(vec2f(q.z * 0.07, 2.0)) + 0.35 * vnoise(vec2f(q.z * 0.4, 7.0));
    let crest = smoothstep(0.80, 0.97, fract(swell)) * (1.0 - smoothstep(0.98, 1.0, fract(swell)));
    let caps = smoothstep(0.72, 0.42, g.fold) * smoothstep(0.08, 0.34, i.up) * 0.55;
    let foam = max(caps, max(0.62 * (1.0 - smoothstep(0.0, 0.22, depthW + 0.09 * sin(u.eye.w * 0.9 + q.z * 0.12))), 0.55 * crest * (1.0 - smoothstep(0.7, 1.9, depthW))));
    var c = water(q.xz, g.n, i.w, 0.0, foam);
    // the sun comes green through the thin tops of the waves
    // the faces turned to us are deep, the backs hold the sky: two flat tones, as everywhere else
    let face = dot(g.n.xz, normalize(u.eye.xz - i.w.xz));
    c = vec4f(c.rgb * (1.0 + 0.16 * smoothstep(-0.05, -0.10, face) - 0.22 * smoothstep(0.07, 0.13, face) * (1.0 - foam)), c.a);
    c = vec4f(c.rgb + vec3f(0.03, 0.26, 0.20) * smoothstep(0.08, 0.55, i.up) * (u.sunCol.rgb * 0.9 + 0.08) * (1.0 - smoothstep(60.0, 260.0, d)), c.a);
    return vec4f(mix(foggy(c.rgb, i.w), distant(c.rgb, i.w), smoothstep(40.0, 160.0, d)), c.a);
}

// ---- the far side of the bay: mountains worn down by rain and a town at their feet, both made by tools/terrain.py
struct RIn { @location(0) p: vec4<i32>, @location(1) n: vec4f, @location(2) d: vec4f };
struct ROut {
    @builtin(position) clip: vec4f,
    @location(0) w: vec3f,
    @location(1) n: vec3f,
    @location(2) l: vec3f,
    @location(3) d: vec4f,
    @location(4) @interpolate(flat) kind: i32,
};
@vertex fn vs_range(v: RIn) -> ROut {
    // it turns with the course, as the clouds do
    let c = 1.0 / sqrt(1.0 + u.org.z * u.org.z); let s = u.org.z * c;
    var o: ROut;
    o.l = vec3f(v.p.xyz) * 0.05;
    o.w = vec3f(o.l.x * c + o.l.z * s, o.l.y - u.camF.w, o.l.z * c - o.l.x * s);
    o.n = vec3f(v.n.x * c + v.n.z * s, v.n.y, v.n.z * c - v.n.x * s);
    o.clip = u.vp * vec4f(o.w, 1.0);
    o.d = v.d; o.kind = v.p.w;
    return o;
}
// the sides of the gorge: pale and rusty beds with dark streaks washed down them, and a wet green on whatever is not sheer
fn walls(p: vec2f, y: f32, steep: f32, wet: f32, f: vec3f, leaf: f32) -> vec3f {
    let a = p.x * 0.6 + p.y; let yb = y + a * 0.03 + f.x * 22.0;
    let bed = vnoise(vec2f(yb * 0.11, 3.0)) * 0.6 + vnoise(vec2f(yb * 0.42, a * 0.012)) * 0.4;
    var c = mix(vec3f(0.40, 0.37, 0.42), vec3f(0.80, 0.63, 0.52), smoothstep(0.38, 0.60, bed));
    c = mix(c, vec3f(0.72, 0.44, 0.30), 0.5 * smoothstep(0.54, 0.66, f.x));
    let run = vnoise(vec2f(a * 0.11, y * 0.012)) * 0.6 + vnoise(vec2f(a * 0.33, y * 0.03)) * 0.4;
    c *= 0.70 + 0.22 * step(0.40, run) + 0.20 * step(0.56, run);
    let green = mix(vec3f(0.12, 0.30, 0.17), vec3f(0.42, 0.60, 0.22), 0.25 + 0.45 * leaf + 0.35 * smoothstep(0.4, 0.6, f.x)) * (0.82 + 0.36 * f.z);
    return mix(green * mix(1.0, 0.72, smoothstep(0.3, 0.8, wet)), c, smoothstep(0.56, 0.70, steep + (f.y - 0.5) * 0.25 + (run - 0.5) * 0.2 - 0.42 * smoothstep(0.48, 0.62, f.x + (f.y - 0.5) * 0.2)));
}
@fragment fn fs_range(i: ROut) -> @location(0) vec4f {
    let night = u.p.x; let px = fwidth(i.l.y);
    var n = normalize(i.n); var glow = 0.0; var alb = i.d.rgb; var lit = 0.0; var ao = 1.0;
    let b = brush(vec2f(i.l.x + i.l.z * 0.7, i.l.y * 1.6 + i.l.z * 0.3) * 0.05);
    // clouds go over, and their shadows with them
    let shade = smoothstep(0.48, 0.60, fbm(i.l.xz * 0.0032 + vec2f(u.eye.w * 0.006, 0.0)) + (b - 0.5) * 0.05);
    if (i.kind == 0) {
        let wet = i.d.x; let laid = i.d.y; let steep = i.d.z; let y = i.l.y; let p = i.l.xz;
        let f1 = fbm(p * 0.011); let f2 = vnoise(p * 0.10); let f3 = vnoise(p * 0.31 + 9.0); let da = dabs(p * 0.13);
        // rock, bed upon bed, tipped a little
        let bed = vnoise(vec2f((y + p.x * 0.10 + f1 * 26.0) * 0.15, f1 * 4.0)) * 0.65 + vnoise(vec2f((y + p.x * 0.10) * 0.52, f2)) * 0.35;
        let rock = mix(mix(vec3f(0.36, 0.33, 0.38), vec3f(0.62, 0.52, 0.45), smoothstep(0.36, 0.60, bed)), vec3f(0.74, 0.52, 0.36), 0.35 * smoothstep(0.55, 0.7, f1));
        let scree = mix(vec3f(0.60, 0.52, 0.43), vec3f(0.72, 0.64, 0.52), f3);
        let meadow_ = mix(vec3f(0.36, 0.52, 0.22), vec3f(0.66, 0.66, 0.32), smoothstep(0.42, 0.62, f1 + (f2 - 0.5) * 0.2));
        let wood = mix(vec3f(0.12, 0.27, 0.17), vec3f(0.27, 0.44, 0.20), step(0.45, da.z)) * (0.85 + 0.3 * f3);
        let high = select(smoothstep(120.0, 215.0, y + (f1 - 0.5) * 110.0), 0.0, gorge());
        let crag_ = smoothstep(0.40, 0.66, steep + high * 0.18 + (bed - 0.5) * 0.14);
        let trees = smoothstep(0.42, 0.54, fbm(p * 0.017 + 5.0) + 0.22 * wet + 0.05) * (1.0 - high) * (1.0 - smoothstep(0.62, 0.80, steep));
        alb = splat(vec4f(meadow_, f3), vec4f(wood, 0.35 + 0.65 * da.z), vec4f(scree, 1.0 - f2), vec4f(rock, bed),
            vec4f(max(0.02, (1.0 - crag_) * (1.0 - trees) * (1.0 - high * 0.7)), trees * (1.0 - crag_), max(smoothstep(0.35, 0.8, laid) * 0.8, high * 0.75) * (1.0 - crag_), crag_));
        // where the water ran the ground is darker, and greener low down
        alb *= mix(vec3f(1.0), mix(vec3f(0.62, 0.80, 0.62), vec3f(0.72, 0.72, 0.80), high), smoothstep(0.35, 0.85, wet) * 0.75);
        // snow lies on what is not too steep, and longest in the gullies
        let snow = select(1.0, 0.0, gorge()) * smoothstep(0.0, 9.0, y - 238.0 + 46.0 * (f1 - 0.5) + 26.0 * wet - 60.0 * max(0.0, steep - 0.55) + 10.0 * (b - 0.5));
        alb = mix(alb, vec3f(0.93, 0.95, 1.0), snow);
        alb = mix(alb, vec3f(0.80, 0.70, 0.52), smoothstep(5.0, 1.0, y) * (1.0 - steep) * select(1.0, 0.0, gorge()));
        if (gorge()) { alb = walls(p, y, steep, wet, vec3f(f1, f2, f3), da.z); }
        alb = season(alb, 0.5 + 0.5 * f2);
        n = normalize(n + vec3f(da.x, 0.0, da.y) * 0.45 * trees * (1.0 - snow) + vec3f(f2 - 0.5, 0.0, f3 - 0.5) * 0.5 * crag_);
        ao = 0.62 + 0.38 * smoothstep(0.15, 0.62, i.d.w);
    } else if (i.kind == 1) { alb *= 0.92 + 0.16 * smoothstep(0.4, 0.6, b); }
    else if (i.kind == 2) { alb *= 0.86 + 0.20 * step(0.5, fract(i.l.y * 1.6)); }
    else if (i.kind == 4) { let on_ = max(step(0.12, i.d.a) * night, step(0.55, i.d.a) * smoothstep(0.5, 0.95, u.gndAmb.w) * 0.7); alb = mix(alb * 0.75, vec3f(1.0), 0.0); glow = on_; }
    alb = mix(alb, vec3f(0.76, 0.81, 0.90), u.rain.w * 0.92 * smoothstep(0.34, 0.52, n.y + (b - 0.5) * 0.35));
    let x = dot(n, u.sun.xyz) + (b - 0.5) * 0.16;
    lit = (0.45 * smoothstep(0.10, 0.17, x) + 0.40 * smoothstep(0.42, 0.50, x) + 0.25 * smoothstep(0.74, 0.80, x)) * mix(1.0, 0.35, shade * (1.0 - night));
    var c = alb * ao * (mix(u.gndAmb.rgb, u.skyAmb.rgb, n.y * 0.5 + 0.5) * mix(vec3f(0.92, 0.88, 1.12), vec3f(1.0), min(lit, 1.0)) + u.sunCol.rgb * lit);
    c = distant(c, i.w);
    c += vec3f(1.0, 0.72, 0.36) * glow * 1.15;
    return vec4f(c, glow * 0.95);
}

// ---- the sky -----------------------------------------------------------------------------------
struct SOut {
    @builtin(position) clip: vec4f,
    @location(0) uv: vec2f,
};
@vertex fn vs_sky(@builtin(vertex_index) i: u32) -> SOut {
    var p = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
    var o: SOut;
    o.clip = vec4f(p[i], 1.0, 1.0);
    o.uv = p[i];
    return o;
}

// The clouds' picture (clouds.wgsl) looked up towards az, y. It is a little soft this close, so the smallest curls are put
// back here, where they can also move every frame.
fn clouds(az: f32, y: f32) -> vec4f {
    let t = u.eye.w;
    let g = vec2f(az * 5.0, sqrt(y) * 9.0);
    let c1 = vec2f(vnoise(g * 3.1 + vec2f(t * 0.05, 0.0)), vnoise(g * 3.1 + vec2f(9.0, -t * 0.06))) - 0.5;
    let c2 = vec2f(vnoise(g * 9.0 + c1 * 3.0 + vec2f(0.0, t * 0.13)), vnoise(g * 9.0 + c1 * 3.0 + vec2f(-t * 0.12, 5.0))) - 0.5;
    let c3 = vec2f(vnoise(g * 27.0 + c2 * 3.0), vnoise(g * 27.0 + c2 * 3.0 + vec2f(7.0, t * 0.3))) - 0.5;
    let q = vec2f(az / 6.2831853, sqrt(y)) + (c1 * 0.0030 + c2 * 0.0026 + c3 * 0.0013) * vec2f(1.0, 3.2);
    var c = mix(textureSampleLevel(skyA, skyS, q, 0.0), textureSampleLevel(skyB, skyS, q, 0.0), u.flashC.w);
    // threads eaten out of the edge
    let th = vnoise(g * vec2f(16.0, 13.0) + c2 * 6.0) * 0.6 + vnoise(g * vec2f(41.0, 34.0) + c3 * 5.0) * 0.4;
    c.g = clamp(c.g - (th - 0.40) * 0.50 * c.g * (1.0 - c.g) * 2.2, 0.0, 1.0);
    return c;
}
@fragment fn fs_sky(i: SOut) -> @location(0) vec4f {
    let r = normalize(u.camF.xyz + u.camR.xyz * (i.uv.x * u.camR.w) + u.camU.xyz * (i.uv.y * u.camU.w));
    let night = u.p.x;
    let time = u.eye.w;
    let h = max(r.y, 0.0);
    let sky = air(vec3f(r.x, h, r.z));
    var c = mix(mix(u.skyHor.rgb, u.skyTop.rgb, pow(smoothstep(0.0, 0.55, h), 0.75)), sky, 0.68);
    var glow = 0.0;
    // stars
    let az = atan2(r.x, -r.z) + atan(u.org.z);
    let sp = vec2f(az * 46.0, r.y * 52.0);
    let st = hash21(floor(sp) + 3.0);
    let tw = 0.6 + 0.4 * sin(time * 3.0 + st * 90.0);
    let star = (1.0 - smoothstep(0.03, 0.13, length(fract(sp) - 0.5))) * step(0.93, st) * night * tw * smoothstep(0.02, 0.2, h);
    c += vec3f(star);
    glow += star * 0.6;
    // sun or moon
    let sd = dot(r, u.disc.xyz);
    let ang = acos(clamp(sd, -1.0, 1.0));
    let body = 1.0 - smoothstep(u.disc.w, u.disc.w + 0.004, ang);
    let dc = mix(vec3f(1.0, 0.96, 0.72), vec3f(0.95, 0.96, 1.0), night);
    c += dc * (0.20 * exp(-ang * 7.0) + 0.20 * exp(-ang * 22.0)) * mix(1.0, 0.55, night);
    let shut = dull();
    c = mix(c, dc, body * (1.0 - shut));
    glow += (body * 0.45 + 0.08 * exp(-ang * 12.0)) * (1.0 - shut);
    // clouds: a high thin sheet, and heaped ones standing round the horizon, lit from the sun's side
    let toward = dot(r, normalize(vec3f(u.disc.x, max(u.disc.y, 0.12), u.disc.z)));
    if (r.y > 0.004) {
        let k = clouds(az, r.y);
        // white in the sun, cream as it goes, lilac in the hollows and the blue of the sky in the bellies
        let bright = min(u.sunCol.rgb * vec3f(1.12, 1.16, 1.20) + u.skyAmb.rgb * 0.62, vec3f(1.04));
        let cream = bright * mix(vec3f(0.99, 0.90, 0.82), vec3f(0.86, 0.90, 1.0), night);
        let hollow = mix(mix(u.skyHor.rgb, u.skyTop.rgb, 0.40), vec3f(0.74, 0.68, 0.84) * (u.skyAmb.rgb + u.sunCol.rgb * 0.50), 0.60 * (1.0 - night));
        // two soft steps, as if blended wet
        let l = k.r + (k.b - 0.42) * 0.62;
        let lt = mix(l, 0.5 * smoothstep(0.20, 0.34, l) + 0.5 * smoothstep(0.44, 0.62, l), 0.45);
        var cc = mix(hollow * (0.98 + 0.34 * k.b), cream, smoothstep(0.08, 0.60, lt));
        cc = mix(cc, bright, smoothstep(0.48, 0.86, lt));
        // thin smoke lights up in front of the sun
        cc += dc * pow(max(toward, 0.0), 9.0) * k.a * 0.45 * (1.0 - 0.5 * night);
        let far = smoothstep(0.004, 0.10, r.y);
        // the further off, the more air in front of them
        cc = mix(mix(cc, mix(u.skyHor.rgb, sky, 0.5), 0.50), cc, smoothstep(0.02, 0.24, r.y));
        // under a shut sky there is one ceiling of cloud, darker in the bellies, drifting
        let roll = fbm(vec2f(az * 2.6, 1.7 / (r.y + 0.16)) + vec2f(u.eye.w * 0.012, 0.0)); let belly = smoothstep(0.28, 0.72, roll);
        let closed = min(1.0, shut * 1.25); cc = mix(cc, mix(mix(u.skyTop.rgb, u.skyHor.rgb, 0.30 + 0.25 * u.rain.w) * 0.86, u.skyHor.rgb * 1.06, belly), closed);
        let a = mix(k.g * far * mix(1.0, 0.80, night), 0.96 * smoothstep(0.0, 0.10, r.y), closed);
        c = mix(c, cc, a);
        glow *= 1.0 - a * 0.85;
    }
    c = mix(c, mix(u.fog.rgb, sky, 0.55), (1.0 - smoothstep(-0.02, 0.05, r.y)) * 0.75);
    return vec4f(c, glow);
}

// ---- what falls ----------------------------------------------------------------------------------
// Drops or flakes in a box of air round the camera. Each has its own place in the world; when the box moves on past it, it
// comes in again on the other side. After the FALLN of them come the splashes on the road.
const FALLN = 3000u;
struct FallOut { @builtin(position) clip: vec4f, @location(0) uv: vec2f, @location(1) c: vec4f };
@vertex fn vs_fall(@builtin(vertex_index) vi: u32) -> FallOut {
    var o: FallOut; o.clip = vec4f(2.0, 2.0, 2.0, 1.0); o.uv = vec2f(0.0); o.c = vec4f(0.0);
    var quad = array<vec2f, 6>(vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0), vec2f(-1.0, -1.0), vec2f(1.0, 1.0), vec2f(-1.0, 1.0));
    let id = vi / 6u; let k = quad[vi % 6u]; let f = f32(id); let t = u.eye.w;
    let h = vec4f(hash21(vec2f(f, 1.0)), hash21(vec2f(f, 23.0)), hash21(vec2f(f, 47.0)), hash21(vec2f(f, 71.0)));
    let snow = u.rain.w > u.rain.z; let much = max(u.rain.z, u.rain.w); if (h.w > much) { return o; }
    let light = u.skyAmb.rgb * 0.75 + u.sunCol.rgb * 0.35;
    if (id >= FALLN) {
        // a crown of water thrown up where a drop has struck
        if (snow) { return o; }
        let life = t * 3.4 + h.z * 9.0; let n = floor(life); let a = fract(life);
        let x = (hash21(vec2f(f, n)) - 0.5) * 13.0; let z = u.eye.z - 1.5 - 22.0 * pow(hash21(vec2f(n, f + 5.0)), 1.6);
        let s = u.org.x - z; if (gorge() && bored(s) < 36.0) { return o; }
        let size = 0.05 + 0.05 * h.x; let w = vec3f(x + rel(-z), rise(-z) + ground(x, s) + size * 0.8, z);
        o.clip = u.vp * vec4f(w + u.camR.xyz * k.x * size * (0.5 + a) + vec3f(0.0, k.y * size, 0.0), 1.0);
        o.uv = vec2f(k.x, k.y + 6.0 + floor(a * 8.0) * 0.0); o.c = vec4f(light + lamps(w, vec3f(0.0, 1.0, 0.0)) * 0.8, 0.60 * (1.0 - a)); return o;
    }
    let box = select(vec3f(22.0, 13.0, 26.0), vec3f(20.0, 11.0, 22.0), snow);
    let v = select(vec3f(1.3, -12.5 - 3.0 * h.w, 0.4), vec3f(0.9, -1.25 - 0.7 * h.w, 0.3), snow);
    // where it is in the world: across, up, and along the road, which comes towards us
    var q = h.xyz * box + v * t; q.z += u.fall.y;
    if (snow) { q.x += 0.45 * sin(t * (0.7 + h.x) + f); q.z += 0.40 * cos(t * (0.6 + h.y) + f * 1.7); }
    let c = u.eye.xyz + u.camF.xyz * vec3f(9.0, 0.0, 9.0) + vec3f(0.0, 1.5, 0.0);
    let p = c + (fract((q - c) / box) - 0.5) * box;
    let e = p - u.eye.xyz; let d = length(e); let g = spot(p);
    if (gorge() && bored(g.z) < 37.0 && abs(g.x) < 8.0) { return o; }
    let rel_ = v + vec3f(0.0, 0.0, u.fall.x); // as it goes past us
    let edge = smoothstep(0.7, 2.0, d) * (1.0 - smoothstep(9.0, 13.5, d));
    let near = lamps(p, normalize(-e));
    if (snow) {
        let size = 0.016 + 0.030 * h.w * h.w; let trail = rel_ * 0.010; let along_ = dot(trail, u.camR.xyz); let up_ = dot(trail, u.camU.xyz);
        let dir = vec2f(along_, up_); let l = length(dir); let a = select(vec2f(0.0, 1.0), dir / max(l, 1e-5), l > 1e-4); let m = vec2f(k.x * size, k.y * (size + l * 0.5));
        let s = vec2f(m.x * a.y + m.y * a.x, m.y * a.y - m.x * a.x);
        o.clip = u.vp * vec4f(p + u.camR.xyz * s.x + u.camU.xyz * s.y, 1.0);
        o.uv = k; o.c = vec4f(min(light * 1.15 + near * 0.8, vec3f(1.05)), 0.92 * edge * min(1.0, size / (size + l * 0.35)));
    } else {
        let run = rel_ * 0.030; let side = normalize(cross(run, e)) * (0.0045 + 0.0011 * d);
        o.clip = u.vp * vec4f(p + run * k.y * 0.5 + side * k.x, 1.0);
        o.uv = vec2f(k.x, k.y + 3.0); o.c = vec4f(light * 1.05 + near * 0.9 + 0.05, 0.40 * edge);
    }
    return o;
}
@fragment fn fs_fall(i: FallOut) -> @location(0) vec4f {
    var a = 0.0;
    if (i.uv.y > 4.5) { let q = vec2f(i.uv.x, i.uv.y - 6.0); let r = abs(abs(q.x) - 0.45 - 0.30 * (q.y + 1.0) * 0.5); a = smoothstep(0.24, 0.08, r) * smoothstep(1.0, -0.6, q.y); }
    else if (i.uv.y > 1.5) { a = (1.0 - i.uv.x * i.uv.x) * smoothstep(1.0, 0.2, abs(i.uv.y - 3.0)); }
    else { a = smoothstep(1.0, 0.55, length(i.uv)); }
    a *= i.c.a; return vec4f(i.c.rgb * a, a);
}
