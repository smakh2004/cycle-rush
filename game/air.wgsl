// The air: sunlight scattered once on its way through the atmosphere, by the air itself (Rayleigh: blue most, so the
// sky is blue and a low sun red), by haze (Mie: forward, so the sky is white round the sun) and dimmed by ozone.
// Painted every frame into a small picture of the sky, u once round from straight ahead, v the root of the height;
// toon.wgsl looks the colour of the sky, of the haze and of reflections up in it. The picture holds square roots.
struct A { sun: vec4f, k: vec4f }; // direction to the sun or moon, how strong; how hazy, how much bounced light, -, -
@group(0) @binding(0) var<uniform> a: A;
struct VOut { @builtin(position) clip: vec4f, @location(0) uv: vec2f };
@vertex fn vs(@builtin(vertex_index) i: u32) -> VOut {
    var q = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
    var o: VOut;
    o.clip = vec4f(q[i], 0.0, 1.0);
    o.uv = vec2f(q[i].x * 0.5 + 0.5, 0.5 - q[i].y * 0.5);
    return o;
}
// kilometres
const EARTH = 6371.0;
const RAY = vec3f(0.0058, 0.0135, 0.0331);
const OZONE = vec3f(0.00065, 0.00188, 0.00008);
fn out(h: f32, mu: f32, r: f32) -> f32 { let b = r * mu; return -b + sqrt(max(b * b - r * r + (EARTH + 80.0) * (EARTH + 80.0), 0.0)); }
// air, haze and ozone at height h
fn thick(h: f32) -> vec3f { return vec3f(exp(-h / 8.0), exp(-h / 1.2), max(0.0, 1.0 - abs(h - 25.0) / 15.0)); }
@fragment fn fs(i: VOut) -> @location(0) vec4f {
    let az = i.uv.x * 6.2831853; let y = max(i.uv.y * i.uv.y, 0.002); let f = sqrt(1.0 - y * y);
    let dir = vec3f(sin(az) * f, y, -cos(az) * f);
    let mie = 0.0045 * a.k.x;
    let far = out(0.0, y, EARTH + 0.1);
    let mu = dot(dir, a.sun.xyz);
    let g = 0.78;
    let pr = 0.0596831 * (1.0 + mu * mu); let pm = 0.1193662 * (1.0 - g * g) * (1.0 + mu * mu) / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * mu, 1.5));
    var od = vec3f(0.0); var L = vec3f(0.0); var t = 0.0;
    for (var k = 0; k < 20; k++) {
        // short steps where the air is thick
        let q = (f32(k) + 1.0) / 20.0; let t1 = far * q * q * q; let dt = t1 - t; let p = vec3f(0.0, EARTH + 0.1, 0.0) + dir * (t + dt * 0.5); t = t1;
        let r = length(p); let h = r - EARTH; let d = thick(h) * dt; od += d;
        let ms = dot(p, a.sun.xyz) / r; let e = out(h, ms, r); var os = vec3f(0.0); var s = 0.0;
        for (var j = 0; j < 6; j++) { let z = (f32(j) + 1.0) / 6.0; let s1 = e * z * z; let ds = s1 - s; os += thick(length(p + a.sun.xyz * (s + ds * 0.5)) - EARTH) * ds; s = s1; }
        let o = od - d * 0.5 + os;
        let T = exp(-(RAY * o.x + vec3f(mie * 1.1) * o.y + OZONE * o.z));
        // light that has bounced more than once comes from everywhere
        L += T * (d.x * RAY * (pr + a.k.y) + d.y * mie * (pm + a.k.y));
    }
    let c = 1.0 - exp(-L * a.sun.w);
    let dither = (fract(52.9829189 * fract(dot(i.clip.xy, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0;
    return vec4f(sqrt(c) + dither, 1.0);
}
