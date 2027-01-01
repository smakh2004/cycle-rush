// Bloom, then the finish: speed, vignette and grade.
struct P {
    a: vec4f, // texel x, texel y, blur direction x, y; in the finish: is the sun ahead, -, its place in the picture
    b: vec4f, // focus x, y (0..1), speed lines 0..1, aspect
    c: vec4f, // white flash, how far the lens is stretched, vignette, seconds
    d: vec4f, // warm light leak, night, zoom blur, saturation
};
@group(0) @binding(0) var<uniform> p: P;
@group(0) @binding(1) var sT: texture_2d<f32>;
@group(0) @binding(2) var bT: texture_2d<f32>;
@group(0) @binding(3) var sS: sampler;
@group(0) @binding(4) var wT: texture_2d<f32>; // the same light spread much wider

struct VOut {
    @builtin(position) clip: vec4f,
    @location(0) uv: vec2f,
};
@vertex fn vs(@builtin(vertex_index) i: u32) -> VOut {
    var q = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
    var o: VOut;
    o.clip = vec4f(q[i], 0.0, 1.0);
    o.uv = vec2f(q[i].x * 0.5 + 0.5, 0.5 - q[i].y * 0.5);
    return o;
}

@fragment fn fs_bright(i: VOut) -> @location(0) vec4f {
    var c = vec3f(0.0);
    let t = p.a.xy;
    var o = array<vec2f, 4>(vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0), vec2f(1.0, 1.0));
    for (var k = 0; k < 4; k++) {
        let s = textureSampleLevel(sT, sS, i.uv + o[k] * t, 0.0);
        let l = max(s.r, max(s.g, s.b));
        c += s.rgb * clamp(s.a + smoothstep(0.94, 1.0, l) * 0.10, 0.0, 1.0);
    }
    return vec4f(c * 0.25, 1.0);
}

@fragment fn fs_blur(i: VOut) -> @location(0) vec4f {
    var w = array<f32, 5>(0.227, 0.1946, 0.1216, 0.0541, 0.0162);
    let d = p.a.xy * p.a.zw;
    var c = textureSampleLevel(sT, sS, i.uv, 0.0).rgb * w[0];
    for (var k = 1; k < 5; k++) {
        let o = d * f32(k) * 1.4;
        c += (textureSampleLevel(sT, sS, i.uv + o, 0.0).rgb + textureSampleLevel(sT, sS, i.uv - o, 0.0).rgb) * w[k];
    }
    return vec4f(c, 1.0);
}

fn h2(p: vec2f) -> f32 { var q = fract(p * vec2f(0.1031, 0.1130)); q += dot(q, q.yx + 33.33); return fract((q.x + q.y) * q.x); }
fn vn(p: vec2f) -> f32 { let i = floor(p); let f = fract(p); let w = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2f(1.0, 0.0)), w.x), mix(h2(i + vec2f(0.0, 1.0)), h2(i + vec2f(1.0, 1.0)), w.x), w.y); }

@fragment fn fs_final(i: VOut) -> @location(0) vec4f {
    var uv = i.uv;
    let foc = p.b.xy;
    // in a sprint the lens stretches: the middle stays as it is, the sides are drawn out to twice their width
    { let e = uv - 0.5; uv = 0.5 + e * (1.0 - p.c.y * vec2f(0.68, 0.26) * e * e); }
    var c: vec3f;
    if (p.d.z > 0.001) {
        // a pull towards the focus, the middle kept sharp; light is spread as a lens spreads it, red least and blue most
        let far = smoothstep(0.24, 0.80, length((uv - foc) * vec2f(p.b.w, 1.0) * 0.8));
        let pull = p.d.z * 0.070 * far;
        c = vec3f(0.0); var sum = vec3f(0.0);
        // each pixel starts a little further on than the next, or the steps would show
        let j = fract(52.9829189 * fract(dot(i.clip.xy, vec2f(0.06711056, 0.00583715))));
        for (var k = 0; k < 9; k++) {
            let q = (f32(k) + j) / 9.0;
            let w = mix(vec3f(1.0), vec3f(1.0 - q, 1.0 - abs(q - 0.5) * 1.6, q) * 1.7, 0.75 * clamp(p.b.z, 0.0, 1.0));
            c += textureSampleLevel(sT, sS, mix(uv, foc, pull * q), 0.0).rgb * w; sum += w;
        }
        c /= sum;
    } else {
        c = textureSampleLevel(sT, sS, uv, 0.0).rgb;
    }
    let b = textureSampleLevel(bT, sS, uv, 0.0).rgb;
    let wide = textureSampleLevel(wT, sS, uv, 0.0).rgb;
    c += (b * (0.42 + 0.62 * p.d.y) + wide * (0.16 + 1.45 * p.d.y)) * (1.0 - 0.45 * c);
    // grade
    let l = dot(c, vec3f(0.30, 0.59, 0.11));
    c = mix(vec3f(l), c, p.d.w);
    // a little more snap in the middle tones
    c = mix(c, c * c * (3.0 - 2.0 * c), 0.16);
    // haze of light round the sun, laid over everything as it is on film
    let sunward = length((uv - p.a.zw) * vec2f(p.b.w * 0.8, 1.0));
    let leak = p.a.x * (0.60 * exp(-sunward * sunward * 9.0) + 0.55 * exp(-sunward * 2.6)) * p.d.x;
    c = c + (vec3f(1.05, 0.80, 0.50) - c * 0.55) * leak;
    // film: shadows lean to indigo, lights to honey, black is never quite black
    let l2 = dot(c, vec3f(0.30, 0.59, 0.11)); let k = 1.0 - 0.55 * p.d.y;
    c *= mix(vec3f(1.0), vec3f(0.92, 0.95, 1.15), k * (1.0 - smoothstep(0.02, 0.46, l2)));
    c *= mix(vec3f(1.0), vec3f(1.045, 1.00, 0.92), k * smoothstep(0.42, 0.95, l2));
    c = c * 0.975 + vec3f(0.018, 0.014, 0.030);
    let q = (uv - 0.5) * vec2f(1.0, 0.92);
    c *= 1.0 - p.c.z * smoothstep(0.30, 0.78, length(q));
    // speed: threads of light slipping past the lens, smooth and unbroken
    let r = (uv - foc) * vec2f(p.b.w, 1.0);
    let rad = length(r);
    if (p.b.z > 0.01) {
        let dir = r / max(rad, 0.001);
        let a = vn(dir * 31.0 + 50.0) * 0.6 + vn(dir * 73.0 + 9.0) * 0.4;
        let run = vn(vec2f(a * 90.0, log(max(rad, 0.02)) * 1.9 - p.c.w * 3.2));
        let g = smoothstep(0.60, 0.92, a) * smoothstep(0.35, 0.85, run) * smoothstep(0.42, 1.05, rad);
        c += mix(vec3f(0.35, 0.85, 1.0), vec3f(0.62, 0.45, 1.0), smoothstep(0.55, 1.05, rad)) * g * p.b.z * 0.60;
        c = mix(c, c * vec3f(0.90, 0.97, 1.10), p.b.z * 0.5 * smoothstep(0.4, 1.0, rad));
    }
    c = mix(c, vec3f(1.0), p.c.x);
    return vec4f(clamp(c, vec3f(0.0), vec3f(1.0)), 1.0);
}
