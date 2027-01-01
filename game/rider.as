// The riders and their bikes: sculpted bodies on a skeleton solved from the feet, hips and hands, so shoes stay
// on the pedals and mitts on the bars whatever the pose.
import { Bone, clamp, iff, lerp, PI, TAU } from "./util";
import { Gfx, M_GLOW, M_GRAF, M_PAINT, M_PLAIN, M_WHEEL, M_HOLO, M_WOOD, M_HULL } from "./gfx";
import { BOX, CYL, GABLE, LIMB, SPHERE, WHEEL, BLOB, STARM, HULL } from "./mesh";
import { BikeDef, RIDERS } from "./state";
import { AL, B1, B2, BF, BR, EL, HEAD, HL, HR, KL, SL, SR, TL, WL } from "./rag";

// How a body is held. Lengths are metres in the bike's frame: x to the left of travel, y up from the road, z forward.
export class Pose {
    hx: f32 = 0; hy: f32 = 0.8; hz: f32 = -0.05;      // hips
    bend: f32 = 0.5;   // chest over the toes
    fwd: f32 = 0.2;    // chest towards the nose
    face: f32 = -1;    // which way the toes point: -1 right, 1 left, 0 the nose
    feet: f32 = 0.38;  // half the stance
    footX: f32 = 0;
    lx: f32 = 0; ly: f32 = 0; lz: f32 = 0;  // leading hand, from its shoulder
    rx: f32 = 0; ry: f32 = 0; rz: f32 = 0;
    lo: f32 = 0; ro: f32 = 0;                // and away from the body's side
    look: f32 = 0;     // head turned from the nose towards the left
    nod: f32 = 0;
    mood: f32 = 0; blink: f32 = 0; say: f32 = 0; // say: the mouth open
    wind: f32 = 0;     // hair blown back
    ride: f32 = 0;     // 1 feet on the pedals and hands on the bars, 0 on foot
    crank: f32 = 0;    // the left pedal's angle from the top
    free: f32 = 0;     // hands off the bars
    legs: f32 = 0;     // feet off the pedals, to:
    kick: f32 = 0;     //   or stretched out behind
    knee: f32 = 0;     // knees fallen outwards
    up: f32 = 0;       // feet off the ground
    roll: f32 = 0;     // chest tipped to the right
    twist: f32 = 0;    // shoulders turned to the left
    tilt: f32 = 0;     // pelvis rocking
    fist: f32 = 0;     // fingers curled
    le: f32 = 0; re: f32 = 0;  // elbows pushed out from the body
    stride: f32 = 0;   // the left foot before the right
    sign: f32 = 0;     // two fingers up on the right hand
    drop: f32 = 0;     // hands on the hoods 0, down in the drops 1
    stand: f32 = 0;    // out of the saddle
    open: f32 = 0;     // one knee dropped into the bend: the right one above 0, the left below
    dab: f32 = 0;      // left foot on the road, waiting for the start
    can: f32 = 0;      // the right leg over the frame and out on the other side
    // the fingers, 0 straight and 1 folded: index, middle, ring, little, thumb; then how far they are spread
    cl: StaticArray<f32> = [0.5, 0.5, 0.5, 0.5, 0.5, 0]; cr: StaticArray<f32> = [0.5, 0.5, 0.5, 0.5, 0.5, 0];
    // all ten: c folded, th the thumbs, fan spread; a ripple of size a runs through them from the index to the little one
    fingers(c: f32, th: f32, fan: f32, a: f32, t: f32): void {
        for (let i = 0; i < 4; i++) { this.cl[i] = clamp(c + 0.03 * <f32>i + a * Mathf.sin(t - <f32>i * 0.75), 0, 1); this.cr[i] = clamp(c + 0.03 * <f32>i + a * Mathf.sin(t * 0.93 + 1.7 - <f32>i * 0.75), 0, 1); }
        this.cl[4] = clamp(th + a * 0.6 * Mathf.sin(t + 0.9), 0, 1); this.cr[4] = clamp(th + a * 0.6 * Mathf.sin(t * 0.93 + 2.6), 0, 1);
        this.cl[5] = fan; this.cr[5] = fan;
    }
    now: bool = false; // take the next pose at once
    private vel: StaticArray<f32> = new StaticArray<f32>(40);
    private at: i32 = 0;
    // one step of a spring: w how quick, z how soon it settles (1 without overshoot)
    private s(x: f32, to: f32, w: f32, z: f32, dt: f32): f32 {
        let i = this.at++, v = this.vel[i];
        if (this.now) { this.vel[i] = 0; return to; }
        for (let k = 0; k < 2; k++) { v += ((to - x) * w * w - 2 * z * w * v) * dt * 0.5; x += v * dt * 0.5; }
        this.vel[i] = v;
        return x;
    }
    // Moves towards pose o. The trunk leads, arms swing after it and overshoot a little, the head comes last.
    follow(o: Pose, q: f32, dt: f32): void {
        this.at = 0;
        let t = 13 * q, a = 10 * q, l = 12 * q;
        this.hx = this.s(this.hx, o.hx, t, 0.85, dt); this.hy = this.s(this.hy, o.hy, t, 0.72, dt); this.hz = this.s(this.hz, o.hz, t, 0.85, dt);
        this.bend = this.s(this.bend, o.bend, t * 0.85, 0.78, dt); this.fwd = this.s(this.fwd, o.fwd, t, 0.9, dt); this.face = this.s(this.face, o.face, t, 1, dt);
        this.feet = this.s(this.feet, o.feet, l, 0.9, dt); this.footX = this.s(this.footX, o.footX, l, 0.9, dt);
        this.lx = this.s(this.lx, o.lx, a, 0.66, dt); this.ly = this.s(this.ly, o.ly, a, 0.66, dt); this.lz = this.s(this.lz, o.lz, a, 0.66, dt);
        this.rx = this.s(this.rx, o.rx, a * 0.93, 0.66, dt); this.ry = this.s(this.ry, o.ry, a * 0.93, 0.66, dt); this.rz = this.s(this.rz, o.rz, a, 0.66, dt);
        this.lo = this.s(this.lo, o.lo, a, 0.70, dt); this.ro = this.s(this.ro, o.ro, a * 0.93, 0.70, dt);
        this.look = this.s(this.look, o.look, a * 0.85, 0.80, dt); this.nod = this.s(this.nod, o.nod, a, 0.75, dt);
        this.ride = this.s(this.ride, o.ride, l, 1, dt); this.free = this.s(this.free, o.free, l, 1, dt); this.legs = this.s(this.legs, o.legs, l, 1, dt);
        this.kick = this.s(this.kick, o.kick, l, 0.9, dt); this.knee = this.s(this.knee, o.knee, l, 0.9, dt);
        this.up = this.s(this.up, o.up, t, 0.85, dt); this.roll = this.s(this.roll, o.roll, a, 0.72, dt); this.twist = this.s(this.twist, o.twist, a, 0.72, dt);
        this.tilt = this.s(this.tilt, o.tilt, t, 0.85, dt); this.fist = this.s(this.fist, o.fist, a, 1, dt);
        this.le = this.s(this.le, o.le, a, 0.9, dt); this.re = this.s(this.re, o.re, a, 0.9, dt); this.stride = this.s(this.stride, o.stride, l, 1, dt);
        this.drop = this.s(this.drop, o.drop, 7, 1, dt); this.stand = this.s(this.stand, o.stand, 7, 1, dt); this.open = this.s(this.open, o.open, 7, 1, dt); this.dab = this.s(this.dab, o.dab, 9, 1, dt);
        this.can = this.s(this.can, o.can, l, 0.85, dt);
        // each finger closes a little after the one before it
        for (let i = 0; i < 6; i++) { let e = this.now ? 1 as f32 : 1 - Mathf.exp(-(17 - 2 * <f32>i) * dt); this.cl[i] = lerp(this.cl[i], o.cl[i], e); this.cr[i] = lerp(this.cr[i], o.cr[i], e); }
        this.sign = o.sign; this.now = false;
        this.wind = lerp(this.wind, o.wind, 1 - Mathf.exp(-5 * dt)); this.mood = o.mood; this.say = o.say; this.blink = o.blink; this.crank = o.crank;
    }
}

const m = new Bone();
const n = new Bone();
const chest = new Bone();
const A: StaticArray<f32> = [0, 0, 0];
const J: StaticArray<f32> = [0, 0, 0];

// world point of a place in frame b
function pt(b: Bone, x: f32, y: f32, z: f32, o: StaticArray<f32>): void {
    o[0] = b.x + b.ax * x + b.bx * y + b.cx * z;
    o[1] = b.y + b.ay * x + b.by * y + b.cy * z;
    o[2] = b.z + b.az * x + b.bz * y + b.cz * z;
}
// the middle joint of a two-part limb from a to b, bowed towards (px, py, pz)
function joint(ax: f32, ay: f32, az: f32, bx: f32, by: f32, bz: f32, l1: f32, l2: f32, px: f32, py: f32, pz: f32): void {
    let x = bx - ax, y = by - ay, z = bz - az;
    let d = Mathf.sqrt(x * x + y * y + z * z) + 0.0001;
    x /= d; y /= d; z /= d;
    let dd = Mathf.min(d, (l1 + l2) * 0.995);
    let a = clamp((l1 * l1 - l2 * l2 + dd * dd) / (2 * dd), -l1, l1);
    let h = Mathf.sqrt(Mathf.max(0, l1 * l1 - a * a));
    let k = px * x + py * y + pz * z;
    px -= x * k; py -= y * k; pz -= z * k;
    let q = Mathf.sqrt(px * px + py * py + pz * pz) + 0.0001;
    J[0] = ax + x * a + px / q * h; J[1] = ay + y * a + py / q * h; J[2] = az + z * a + pz / q * h;
}

// a round bar from one point of frame b to another
const T: StaticArray<f32> = [0, 0, 0];
const v = new Bone();
function bar(g: Gfx, b: Bone, x0: f32, y0: f32, z0: f32, x1: f32, y1: f32, z1: f32, r: f32, c: u32, mat: f32, glow: f32 = 0, flat: f32 = 1, taper: f32 = 1, p1: f32 = 0): void {
    pt(b, x0, y0, z0, A); pt(b, x1, y1, z1, T);
    let x = T[0] - A[0], y = T[1] - A[1], z = T[2] - A[2];
    let l = Mathf.sqrt(x * x + y * y + z * z) + 0.0001;
    x /= l; y /= l; z /= l;
    // across the bar as near to the bike's own sideways as can be
    let k = b.ax * x + b.ay * y + b.az * z;
    let px = b.ax - x * k, py = b.ay - y * k, pz = b.az - z * k;
    let q = Mathf.sqrt(px * px + py * py + pz * pz);
    if (q < 0.05) { px = b.cx; py = b.cy; pz = b.cz; q = 1; }
    v.ax = px / q; v.ay = py / q; v.az = pz / q; v.bx = x; v.by = y; v.bz = z;
    v.cx = v.ay * z - v.az * y; v.cy = v.az * x - v.ax * z; v.cz = v.ax * y - v.ay * x;
    v.x = (A[0] + T[0]) / 2; v.y = (A[1] + T[1]) / 2; v.z = (A[2] + T[2]) / 2;
    g.add(CYL, v, r * 2 * flat, l, r * 2, c, 0, mat, taper, p1, glow);
}
// Where things are on a bike for somebody a metre and three quarters tall; s scales it to its rider.
const BB: f32 = 0.285, BBZ: f32 = -0.02, ARM: f32 = 0.168;
const REAR: f32 = -0.45, FRONT: f32 = 0.56;

// a line of light from one point to another
function lit(g: Gfx, b: Bone, x0: f32, y0: f32, z0: f32, x1: f32, y1: f32, z1: f32, r: f32, c: u32): void { bar(g, b, x0, y0, z0, x1, y1, z1, r, c, M_HOLO, 0, 1, 1, 1); }
// a shell from one point to another in the bike's plane: tall across that line, thick from side to side
function shell(g: Gfx, b: Bone, x: f32, y0: f32, z0: f32, y1: f32, z1: f32, tall: f32, thick: f32, c: u32, c2: u32, which: f32, glow: f32): void {
    let y = y1 - y0, z = z1 - z0, l = Mathf.sqrt(y * y + z * z); y /= l; z /= l;
    pt(b, x, (y0 + y1) / 2, (z0 + z1) / 2, A); v.x = A[0]; v.y = A[1]; v.z = A[2];
    v.ax = b.bx * y + b.cx * z; v.ay = b.by * y + b.cy * z; v.az = b.bz * y + b.cz * z;
    v.bx = b.bx * z - b.cx * y; v.by = b.by * z - b.cy * y; v.bz = b.bz * z - b.cz * y;
    v.cx = -b.ax; v.cy = -b.ay; v.cz = -b.az;
    g.add(HULL, v, l, tall, thick, c, c2, M_HULL, 1, which, glow);
}
// a hoop's part about (0, cy, cz), from angle a0 to a1, 0 straight up and rising forwards; flat times as wide as thick
function hoop(g: Gfx, b: Bone, x: f32, cy: f32, cz: f32, r: f32, a0: f32, a1: f32, n: i32, th: f32, flat: f32, c: u32, mat: f32, p1: f32 = 0): void {
    for (let k = 0; k < n; k++) {
        let a = lerp(a0, a1, <f32>k / <f32>n), e = lerp(a0, a1, (<f32>k + 1.12) / <f32>n);
        bar(g, b, x, cy + r * Mathf.cos(a), cz + r * Mathf.sin(a), x, cy + r * Mathf.cos(e), cz + r * Mathf.sin(e), th, c, mat, 0, flat, 1, p1);
    }
}
function wheel(g: Gfx, d: BikeDef, blur: f32): void {   // in frame m, its axle along x
    let R = d.wheel, art = d.art;
    let rim: u32 = art == 1 ? 0xFF3D85 : (art == 0 || art == 5 ? 0xD9DEE2 : (art == 2 ? d.a : d.b)), wall: u32 = art == 0 || art == 5 ? d.b : (art == 1 ? 0xE8C48A : (art == 2 ? 0xF8F6F0 : 0x2A2E3E));
    g.add(WHEEL, m, R * 2 * d.fat, R * 2, R * 2, rim, wall, M_WHEEL, 1, blur, iff(art == 0, 3, iff(art == 1 || art >= 4, 0, iff(art == 2, 1, 2))));
    if (art == 4) for (let j = 0; j < 22; j++) { // blocks of rubber, left and right in turn
        v.from(m).rx(<f32>j * TAU / 22).move(j % 2 == 0 ? 0.024 : -0.024, R - 0.002, 0); g.add(BOX, v, 0.050, 0.020, 0.048, 0x1C1D22);
    }
    if (art != 2) return;
    // three broad blades to the rim
    for (let k = 0; k < 3; k++) {
        let a = <f32>k * TAU / 3, y = Mathf.cos(a), z = Mathf.sin(a);
        bar(g, m, 0, 0, 0, 0, R * 0.84 * y, R * 0.84 * z, 0.044, d.b, M_PAINT, 0, 0.34); bar(g, m, 0, R * 0.50 * y, R * 0.50 * z, 0, R * 0.62 * y, R * 0.62 * z, 0.046, d.a, M_PAINT, 0, 0.36);
    }
    hoop(g, m, 0, 0, 0, R * 0.815, 0, TAU, 14, 0.022, 0.7, d.b, M_PAINT);
}

// a tube bent from one point to another, pulled towards (yc, zc)
function bow(g: Gfx, b: Bone, x0: f32, y0: f32, z0: f32, yc: f32, zc: f32, x1: f32, y1: f32, z1: f32, n: i32, r: f32, c: u32, mat: f32, glow: f32 = 0): void {
    for (let i = 0; i < n; i++) {
        let u = <f32>i / <f32>n, e = Mathf.min(1, (<f32>i + 1.12) / <f32>n), p = 1 - u, q = 1 - e;
        bar(g, b, lerp(x0, x1, u), p * p * y0 + 2 * p * u * yc + u * u * y1, p * p * z0 + 2 * p * u * zc + u * u * z1, lerp(x0, x1, e), q * q * y0 + 2 * q * e * yc + e * e * y1, q * q * z0 + 2 * q * e * zc + e * e * z1, r, c, mat, glow);
    }
}
// a coil spring round the line between two points: n turns of it
function coil(g: Gfx, b: Bone, x: f32, y0: f32, z0: f32, y1: f32, z1: f32, r: f32, n: i32, c: u32): void {
    bar(g, b, x, y0, z0, x, y1, z1, r * 0.55, 0x2A2C33, M_PLAIN);
    for (let i = 0; i < n; i++) { let u = (<f32>i + 0.2) / <f32>n, e = (<f32>i + 0.72) / <f32>n; bar(g, b, x, lerp(y0, y1, u), lerp(z0, z1, u), x, lerp(y0, y1, e), lerp(z0, z1, e), r, c, M_PLAIN); }
}
// art 4, what does not steer: folded tubes, a back end on a hinge, and the spring that holds it up
function trailFrame(g: Gfx, b: Bone, a: u32, c: u32, R: f32, rz: f32, bb: f32, sy: f32, sz: f32, hy: f32, hz: f32, ly: f32, lz: f32, glow: f32): void {
    let ink: u32 = 0x23242E, gold: u32 = 0xE0A94A, jy = sy - 0.215, jz = sz + 0.085, ky = bb + 0.290, kz = BBZ + 0.060;
    shell(g, b, 0, bb - 0.005, BBZ - 0.02, ly + 0.030, lz + 0.005, 0.108, 0.070, a, 0x160A30, 6, 0);
    shell(g, b, 0, jy, jz - 0.02, hy + 0.005, hz + 0.010, 0.072, 0.056, a, 0x160A30, 5, 0);
    shell(g, b, 0, ly - 0.03, lz + 0.020, hy + 0.03, hz - 0.005, 0.078, 0.066, a, c, 5, 0);
    shell(g, b, 0, bb + 0.01, BBZ - 0.01, jy + 0.02, jz - 0.065, 0.070, 0.054, a, 0x160A30, 5, 0);
    bar(g, b, 0, jy - 0.02, jz - 0.065, 0, sy - 0.01, sz, 0.021, a, M_PAINT, glow); bar(g, b, 0, jy + 0.03, jz, 0, sy - 0.065, sz + 0.01, 0.014, a, M_PAINT, glow);
    bar(g, b, 0, sy - 0.03, sz, 0, sy + 0.005, sz, 0.026, c, M_PAINT);
    for (let e = -1; e <= 1; e += 2) {
        let f = <f32>e;
        bar(g, b, f * 0.040, bb + 0.055, BBZ - 0.02, f * 0.078, bb + 0.060, BBZ - 0.13, 0.022, c, M_PAINT, glow, 0.7); bar(g, b, f * 0.078, bb + 0.060, BBZ - 0.12, f * 0.078, R, rz, 0.022, c, M_PAINT, glow, 0.7);
        bar(g, b, f * 0.040, ky + 0.010, kz - 0.145, f * 0.078, R + 0.020, rz, 0.016, c, M_PAINT, glow, 0.7);
        shell(g, b, f * 0.044, ky - 0.005, kz - 0.165, ky + 0.018, kz + 0.022, 0.050, 0.014, ink, c, 5, 0);
        bar(g, b, f * 0.030, ky + 0.006, kz - 0.072, f * 0.056, ky + 0.006, kz - 0.072, 0.015, gold, M_PLAIN); bar(g, b, f * 0.030, bb + 0.055, BBZ - 0.02, f * 0.056, bb + 0.055, BBZ - 0.02, 0.018, gold, M_PLAIN);
        bar(g, b, f * 0.060, R, rz, f * 0.096, R, rz, 0.020, gold, M_PLAIN);
    }
    coil(g, b, 0, ky + 0.010, kz + 0.012, bb + 0.115, BBZ + 0.150, 0.034, 5, c);
    bar(g, b, 0.050, R, rz, 0.056, R, rz, 0.088, 0xB9BEC6, M_PLAIN); bar(g, b, 0.049, R, rz, 0.058, R, rz, 0.050, ink, M_PLAIN);
    m.from(b).move(0.056, R + 0.072, rz + 0.045); g.add(BOX, m, 0.030, 0.045, 0.050, ink);
}
// and what does: a fork with two crowns, a guard like a beak, wide bars
function trailFront(g: Gfx, k: Bone, a: u32, c: u32, R: f32, fz0: f32, hy: f32, ly: f32, lz: f32, s: f32): void {
    let ink: u32 = 0x23242E, gold: u32 = 0xE0A94A, lean = (lz + 0.030 - fz0) / (ly - R), at = (y: f32, R: f32, fz0: f32, lean: f32): f32 => fz0 + (y - R) * lean;
    let y1 = lerp(R, ly, 0.60), y2 = hy + 0.050;
    for (let e = -1; e <= 1; e += 2) {
        let f = <f32>e * 0.082;
        bar(g, k, f, y1 - 0.05, at(y1 - 0.05, R, fz0, lean), f, y2, at(y2, R, fz0, lean), 0.019, gold, M_PAINT);
        bar(g, k, f, R - 0.02, fz0 + 0.008, f, y1, at(y1, R, fz0, lean), 0.030, c, M_PAINT); bar(g, k, f, y1 - 0.01, at(y1 - 0.01, R, fz0, lean), f, y1 + 0.016, at(y1 + 0.016, R, fz0, lean), 0.033, ink, M_PLAIN);
        bar(g, k, f * 0.75, R, fz0, f * 1.45, R, fz0, 0.018, ink, M_PLAIN);
        bar(g, k, 0, ly + 0.005, lz + 0.005, f, ly + 0.005, at(ly + 0.005, R, fz0, lean), 0.026, ink, M_PLAIN); bar(g, k, 0, hy + 0.030, at(hy + 0.03, R, fz0, lean) - 0.02, f, hy + 0.030, at(hy + 0.03, R, fz0, lean), 0.022, ink, M_PLAIN);
        // bars: up from the stem, then straight out to soft grips, a lever before each
        let h = <f32>e * s;
        bar(g, k, 0, 0.930 * s, 0.425 * s, h * 0.06, 0.930 * s, 0.425 * s, 0.015, ink, M_PLAIN); bar(g, k, h * 0.055, 0.930 * s, 0.425 * s, h * 0.140, 0.965 * s, 0.418 * s, 0.014, ink, M_PLAIN);
        bar(g, k, h * 0.135, 0.965 * s, 0.418 * s, h * 0.290, 0.965 * s, 0.400 * s, 0.013, ink, M_PLAIN); bar(g, k, h * 0.180, 0.965 * s, 0.413 * s, h * 0.292, 0.965 * s, 0.400 * s, 0.019, c, M_PLAIN);
        bar(g, k, h * 0.150, 0.960 * s, 0.430 * s, h * 0.245, 0.945 * s, 0.470 * s, 0.007, 0xC9CED2, M_PLAIN);
    }
    bar(g, k, -0.082, y1 + 0.005, at(y1, R, fz0, lean) + 0.030, 0.082, y1 + 0.005, at(y1, R, fz0, lean) + 0.030, 0.018, c, M_PAINT);
    bar(g, k, 0, hy, at(hy, R, fz0, lean) - 0.02, 0, 0.935 * s, 0.425 * s, 0.019, ink, M_PLAIN);
    hoop(g, k, 0, R, fz0, R + 0.060, -0.62, 0.62, 5, 0.008, 6.5, a, M_PAINT);
    bar(g, k, 0.050, R, fz0, 0.056, R, fz0, 0.098, 0xB9BEC6, M_PLAIN); bar(g, k, 0.049, R, fz0, 0.058, R, fz0, 0.055, ink, M_PLAIN);
    m.from(k).move(0, 0.855 * s, at(0.855 * s, R, fz0, lean) + 0.050).rx(-0.32); g.add(BOX, m, 0.165, 0.155, 0.014, c); m.move(0, 0, 0.003); g.add(BOX, m, 0.135, 0.125, 0.014, a);
    m.move(0, 0.020, 0.010); g.add(SPHERE, m, 0.075, 0.055, 0.030, 0xFFF6DC, 0x5A5030, M_GLOW, 1, 0.45);
}
// art 5: two tubes that never run straight, a tank between them, deep guards, chrome, a long seat with a rail behind
function lowFrame(g: Gfx, b: Bone, a: u32, c: u32, R: f32, rz: f32, bb: f32, sy: f32, sz: f32, hy: f32, hz: f32, ly: f32, lz: f32, s: f32, glow: f32): void {
    let chrome: u32 = 0xB4BEC8, hide: u32 = 0x7A3A22, ty = sy - 0.215, tz = sz + 0.01;
    bow(g, b, 0, hy, hz, sy + 0.030, 0.06, 0, ty, tz, 8, 0.024, a, M_PAINT, glow); bow(g, b, 0, ly + 0.01, lz, bb - 0.075, lz - 0.13, 0, bb, BBZ, 9, 0.026, a, M_PAINT, glow);
    bow(g, b, 0, hy - 0.095, hz + 0.02, sy - 0.120, 0.08, 0, ty - 0.10, tz + 0.02, 7, 0.015, c, M_PAINT, glow);
    bar(g, b, 0, bb, BBZ, 0, sy, sz, 0.024, a, M_PAINT, glow); bar(g, b, 0, ly - 0.03, lz + 0.005, 0, hy + 0.02, hz, 0.033, a, M_PAINT, glow);
    shell(g, b, 0, ty + 0.035, tz + 0.09, hy - 0.055, hz - 0.035, 0.128, 0.086, a, 0x081A48, 5, 0); shell(g, b, 0, ty + 0.045, tz + 0.12, hy - 0.060, hz - 0.055, 0.048, 0.094, c, a, 5, 0);
    for (let e = -1; e <= 1; e += 2) {
        let f = <f32>e;
        bow(g, b, f * 0.020, ty, tz, ty - 0.02, rz + 0.06, f * 0.080, R, rz, 6, 0.016, a, M_PAINT, glow); bow(g, b, f * 0.032, bb, BBZ - 0.03, bb - 0.045, rz + 0.18, f * 0.080, R, rz, 5, 0.017, a, M_PAINT, glow);
        bar(g, b, f * 0.060, R, rz, f * 0.100, R, rz, 0.020, chrome, M_PAINT);
        // the rail behind the seat
        bar(g, b, f * 0.092, R, rz, f * 0.078, 1.020 * s, rz - 0.050, 0.009, chrome, M_PAINT); bar(g, b, f * 0.078, 1.015 * s, rz - 0.050, f * 0.045, 1.095 * s, rz - 0.062, 0.009, chrome, M_PAINT);
        coil(g, b, f * 0.060, 0.885 * s, -0.285 * s, (0.972 + RAISE) * s, -0.300 * s, 0.024, 5, chrome);
        bar(g, b, f * 0.060, (0.985 + RAISE) * s, -0.370 * s, f * 0.078, (0.990 + RAISE) * s, rz - 0.048, 0.008, chrome, M_PAINT); bar(g, b, f * 0.088, R * 2 + 0.03, rz - 0.018, f * 0.030, R * 2 + 0.035, rz - 0.018, 0.007, chrome, M_PAINT);
    }
    bar(g, b, -0.046, 1.094 * s, rz - 0.062, 0.046, 1.094 * s, rz - 0.062, 0.009, chrome, M_PAINT);
    bar(g, b, -0.060, 0.885 * s, -0.275 * s, 0.060, 0.885 * s, -0.275 * s, 0.010, chrome, M_PAINT); bar(g, b, 0, 0.885 * s, -0.275 * s, 0, 0.890 * s, sz, 0.012, chrome, M_PAINT);
    hoop(g, b, 0, R, rz, R + 0.036, -2.15, 0.95, 10, 0.008, 7.0, a, M_PAINT); hoop(g, b, 0, R, rz, R + 0.045, -2.10, 0.90, 10, 0.004, 3.4, c, M_PAINT);
    m.from(b).move(0, R + (R + 0.05) * Mathf.cos(-1.72), rz + (R + 0.05) * Mathf.sin(-1.72)); g.add(SPHERE, m, 0.060, 0.060, 0.045, 0xFF3B30, 0x5A0A08, M_GLOW, 1, 0.5);
    shell(g, b, -0.0655, R + 0.004, rz + 0.035, bb + 0.002, BBZ + 0.085, 0.108, 0.012, c, 0x14306E, 6, 0);
    // the seat: broad, buttoned, dipping in the middle and up at the back
    m.from(b).move(0, (0.992 + RAISE) * s, -0.265 * s); g.add(SPHERE, m, 0.215, 0.070, 0.22, hide); m.from(b).move(0, (0.990 + RAISE) * s, -0.155 * s).rx(PI / 2 + 0.05); g.add(LIMB, m, 0.070, 0.25, 0.055, hide);
    m.from(b).move(0, (1.006 + RAISE) * s, -0.365 * s).rx(0.35); g.add(SPHERE, m, 0.190, 0.075, 0.15, hide);
}
function lowFront(g: Gfx, k: Bone, a: u32, c: u32, R: f32, fz0: f32, hy: f32, hz: f32, ly: f32, lz: f32, s: f32): void {
    let chrome: u32 = 0xB4BEC8, hide: u32 = 0x7A3A22;
    for (let e = -1; e <= 1; e += 2) {
        let f = <f32>e, h = f * s;
        // a girder fork: a leg, a thinner one before it, a link, and a spring over the top
        bar(g, k, f * 0.082, R, fz0, f * 0.060, hy + 0.045, hz + 0.015, 0.017, chrome, M_PAINT); bar(g, k, f * 0.084, R + 0.050, fz0 + 0.040, f * 0.060, hy + 0.030, hz + 0.075, 0.011, chrome, M_PAINT); bar(g, k, f * 0.083, R - 0.01, fz0 - 0.01, f * 0.084, R + 0.055, fz0 + 0.046, 0.014, a, M_PAINT);
        bar(g, k, f * 0.060, R, fz0, f * 0.105, R, fz0, 0.020, chrome, M_PAINT); coil(g, k, f * 0.032, ly + 0.03, lz + 0.055, hy + 0.030, hz + 0.060, 0.021, 5, c);
        // high bars: out, up, and back to the hands, with ribbons at the ends
        bow(g, k, 0, 0.885 * s, 0.420 * s, 0.860 * s, 0.475 * s, h * 0.150, 0.930 * s, 0.500 * s, 5, 0.013, chrome, M_PAINT); bow(g, k, h * 0.148, 0.928 * s, 0.500 * s, 1.000 * s, 0.515 * s, h * 0.205, 0.975 * s, 0.450 * s, 5, 0.013, chrome, M_PAINT);
        bar(g, k, h * 0.203, 0.977 * s, 0.455 * s, h * 0.250, 0.962 * s, 0.350 * s, 0.020, hide, M_PLAIN); bar(g, k, h * 0.249, 0.963 * s, 0.353 * s, h * 0.252, 0.961 * s, 0.345 * s, 0.023, chrome, M_PAINT);
        for (let i = 0; i < 3; i++) bar(g, k, h * 0.252, 0.958 * s, 0.345 * s, h * (0.262 + 0.012 * <f32>i), (0.868 - 0.018 * <f32>(i % 2)) * s, (0.322 - 0.022 * <f32>i) * s, 0.005, i == 1 ? a : c, M_PLAIN);
    }
    bar(g, k, -0.064, hy + 0.030, hz + 0.045, 0.064, hy + 0.030, hz + 0.045, 0.019, chrome, M_PAINT); bar(g, k, -0.064, ly + 0.010, lz + 0.055, 0.064, ly + 0.010, lz + 0.055, 0.017, chrome, M_PAINT);
    bar(g, k, 0, hy, hz, 0, 0.890 * s, 0.420 * s, 0.017, chrome, M_PAINT);
    m.from(k).move(0, 0.790 * s, lz + 0.150); g.add(SPHERE, m, 0.140, 0.140, 0.155, chrome, 0, M_PAINT); m.move(0, 0, 0.055); g.add(SPHERE, m, 0.115, 0.115, 0.060, 0xFFF6DC, 0x5A5030, M_GLOW, 1, 0.45); bar(g, k, 0, 0.790 * s, lz + 0.05, 0, 0.790 * s, lz + 0.11, 0.014, chrome, M_PAINT);
    hoop(g, k, 0, R, fz0, R + 0.036, -1.20, 0.60, 7, 0.008, 7.0, a, M_PAINT); hoop(g, k, 0, R, fz0, R + 0.045, -1.15, 0.55, 7, 0.004, 3.4, c, M_PAINT);
}

// b: on the road between the wheels, y up through the bike, z forward
export function drawBike(g: Gfx, b: Bone, d: BikeDef, s: f32, roll: f32, crank: f32, turn: f32, blur: f32, glow: f32): void {
    let R = d.wheel, a = d.a, c = d.b, steel: u32 = 0xC9CED2, dark: u32 = 0x1B1D21, art = d.art;
    let old = art == 0, race = art == 2, next = art == 3, trail = art == 4, low = art == 5, own = trail || low, wood: u32 = 0x9C5E34, fat: f32 = race ? 0.55 : 1;
    let y = R - 0.34, k: Bone = q;
    let bb = (BB + y), sy = 0.83 * s, sz = -0.185 * s, hy = 0.845 * s, hz = 0.375 * s, ly = 0.700 * s, lz = 0.425 * s, rz = REAR * s, fz0 = (low ? FRONT + 0.13 : FRONT) * s;
    // the back wheel and everything that does not steer
    m.from(b).move(0, R, rz).rx(roll);
    wheel(g, d, blur);
    if (!next) {
        bar(g, b, -0.07, R, rz, 0.07, R, rz, 0.016, steel, M_PLAIN);
        if (!own) for (let e = -1; e <= 1; e += 2) {
            let f = <f32>e;
            bar(g, b, f * 0.062, R, rz, f * 0.030, bb, BBZ - 0.03, 0.014, a, M_PAINT, glow);
            bar(g, b, f * 0.062, R, rz, f * 0.018, sy - 0.05, sz, 0.012, a, M_PAINT, glow);
        }
        if (!own) bar(g, b, 0, bb, BBZ, 0, sy, sz, 0.025, a, M_PAINT, glow, fat);
        if (!own) bar(g, b, 0, bb, BBZ, 0, ly + 0.02, lz, race ? 0.048 : 0.032 as f32, a, M_PAINT, glow, fat);
        if (!own) bar(g, b, 0, ly - 0.01, lz, 0, hy + 0.01, hz, 0.030, c, M_PAINT, glow);
        bar(g, b, -0.050, bb + 0.082, BBZ, -0.050, R + 0.034, rz, 0.005, 0x55585C, M_PLAIN);
        bar(g, b, -0.050, bb - 0.082, BBZ, -0.050, R - 0.040, rz, 0.005, 0x55585C, M_PLAIN);
        bar(g, b, -0.044, R, rz, -0.056, R, rz, 0.042, steel, M_PLAIN);
    }
    if (old) {
        // two tubes in one long curve, mudguards, a rug rolled up on the rack, a leather saddle on springs
        for (let i = 0; i < 6; i++) for (let j = 0; j < 2; j++) {
            let u0 = <f32>i / 6, u1 = (<f32>i + 1.1) / 6, dy = 0.052 * <f32>j, y0 = lerp(hy - 0.02, sy - 0.15, u0) - 0.055 * Mathf.sin(u0 * PI) - dy, y1 = lerp(hy - 0.02, sy - 0.15, u1) - 0.055 * Mathf.sin(u1 * PI) - dy;
            bar(g, b, 0, y0, lerp(hz, sz + 0.02, u0), 0, y1, lerp(hz, sz + 0.02, u1), 0.017, j == 0 ? a : c, M_PAINT, glow);
        }
        hoop(g, b, 0, R, rz, R + 0.032, -2.0, 0.95, 9, 0.007, 6.5, a, M_PAINT); hoop(g, b, 0, R, rz, R + 0.040, -1.95, 0.90, 9, 0.004, 2.6, c, M_PAINT);
        for (let e = -1; e <= 1; e += 2) { bar(g, b, <f32>e * 0.07, R, rz, <f32>e * 0.07, R * 2 + 0.09, rz - 0.02, 0.006, steel, M_PLAIN); bar(g, b, <f32>e * 0.07, R * 2 + 0.095, rz - 0.17, <f32>e * 0.07, R * 2 + 0.095, rz + 0.17, 0.008, steel, M_PLAIN); bar(g, b, <f32>e * 0.045, 0.900 * s, sz - 0.09, <f32>e * 0.045, 0.975 * s, sz - 0.09, 0.014, steel, M_PLAIN); }
        for (let i = 0; i < 4; i++) { m.from(b).move(0, R * 2 + 0.106, rz - 0.135 + 0.09 * <f32>i); g.add(BOX, m, 0.19, 0.014, 0.055, wood, 0x6E3E20, M_WOOD); }
        bar(g, b, -0.17, R * 2 + 0.180, rz, 0.17, R * 2 + 0.180, rz, 0.070, 0xD9583C, M_PLAIN);
        for (let e = -1; e <= 1; e += 2) { bar(g, b, <f32>e * 0.115, R * 2 + 0.180, rz, <f32>e * 0.085, R * 2 + 0.180, rz, 0.073, 0x5A2E1C, M_PLAIN); bar(g, b, <f32>e * 0.02, R * 2 + 0.180, rz, <f32>e * 0.045, R * 2 + 0.180, rz, 0.0715, c, M_PLAIN); }
        // a pressed chain guard with slots in it, and a lamp bracket
        shell(g, b, -0.0655, R + 0.004, rz + 0.035, bb + 0.002, BBZ + 0.085, 0.108, 0.012, c, 0x0E3A34, 6, 0);
    } else if (trail) trailFrame(g, b, a, c, R, rz, bb, sy, sz, hy, hz, ly, lz, glow);
    else if (low) lowFrame(g, b, a, c, R, rz, bb, sy, sz, hy, hz, ly, lz, s, glow);
    else if (!next) {
        if (!race) { shell(g, b, 0, bb + 0.01, BBZ - 0.01, ly + 0.025, lz + 0.005, 0.082, 0.054, a, 0x1A0A2A, 6, 0); shell(g, b, 0, bb + 0.05, BBZ - 0.012, sy - 0.03, sz, 0.064, 0.046, a, c, 5, 0); shell(g, b, 0, ly + 0.012, lz - 0.055, hy - 0.005, hz - 0.035, 0.075, 0.050, c, 0x1A0A2A, 4, 0); }
        bar(g, b, 0, sy - 0.03, sz, 0, hy - 0.02, hz, 0.025, a, M_PAINT, glow, fat);
        if (race) { shell(g, b, 0, bb - 0.01, BBZ - 0.03, ly + 0.035, lz + 0.015, 0.115, 0.062, a, 0x30060C, 6, 0); shell(g, b, 0, bb + 0.03, BBZ - 0.02, sy - 0.02, sz, 0.084, 0.050, a, 0x30060C, 5, 0); }
        if (race) for (let i = 0; i < 3; i++) {
            // bands round the tubes, broad to narrow
            let t0 = 0.40 + 0.13 * <f32>i, t1 = t0 + 0.085 - 0.022 * <f32>i;
            bar(g, b, 0, lerp(sy - 0.03, hy - 0.02, t0), lerp(sz, hz, t0), 0, lerp(sy - 0.03, hy - 0.02, t1), lerp(sz, hz, t1), 0.0270, c, M_PAINT, 0, 0.60);
        }
    } else {
        // plates of dark metal, folded, with light along every fold; the wheels run in clamps at their rims
        shell(g, b, 0, bb - 0.03, BBZ - 0.09, hy - 0.045, hz + 0.02, 0.170, 0.105, a, c, 1, 1); shell(g, b, 0, bb + 0.02, BBZ - 0.02, sy + 0.02, sz, 0.090, 0.066, 0x262B3E, c, 5, 0); shell(g, b, 0, sy - 0.045, sz - 0.03, hy + 0.005, hz + 0.02, 0.066, 0.058, a, c, 5, 0);
        shell(g, b, 0, R * 2 + 0.115, rz - 0.15, sy - 0.055, sz + 0.03, 0.082, 0.088, a, 0xFF3A5C, 2, 1); shell(g, b, 0, ly - 0.09, lz + 0.055, hy + 0.05, hz + 0.055, 0.092, 0.118, 0x262B3E, c, 3, 0.8);
        bar(g, b, 0, ly - 0.02, lz, 0, hy + 0.02, hz, 0.040, 0x262B3E, M_PAINT);
        for (let e = -1; e <= 1; e += 2) {
            let f = <f32>e;
            bar(g, b, f * 0.050, bb, BBZ - 0.02, f * 0.056, R + 0.03, rz + R * 0.86, 0.034, a, M_PAINT, 0, 0.6); bar(g, b, f * 0.030, sy - 0.07, sz, f * 0.056, R + 0.17, rz + R * 0.80, 0.022, a, M_PAINT, 0, 0.7);
            hoop(g, b, f * 0.052, R, rz, R * 0.885, 0.55, 2.0, 5, 0.026, 0.5, 0x262B3E, M_PAINT); shell(g, b, f * 0.058, R - 0.045, rz + R * 0.865, R + 0.055, rz + R * 0.865, 0.088, 0.034, a, c, 4, 1);
            lit(g, b, f * 0.046, bb + 0.055, BBZ - 0.115, f * 0.046, hy + 0.028, hz - 0.055, 0.0050, c); lit(g, b, f * 0.030, sy - 0.028, sz + 0.03, f * 0.030, hy + 0.012, hz - 0.03, 0.0050, 0x8A6BFF);
            lit(g, b, f * 0.072, bb + 0.004, BBZ - 0.05, f * 0.078, R + 0.03, rz + R * 0.90, 0.0050, c);
        }
        hoop(g, b, 0, R, rz, R + 0.036, -1.15, 0.80, 6, 0.010, 4.6, a, M_PAINT); hoop(g, b, 0, R, rz, R + 0.048, -1.15, 0.80, 6, 0.0045, 1.6, c, M_HOLO, 1);
        lit(g, b, -0.045, R + (R + 0.04) * 0.40, rz - (R + 0.04) * 0.92, 0.045, R + (R + 0.04) * 0.40, rz - (R + 0.04) * 0.92, 0.012, 0xFF3A5C);
    }
    if (!next) bar(g, b, -0.045, bb, BBZ, 0.045, bb, BBZ, 0.024, dark, M_PLAIN);
    // saddle on its post
    let hide: u32 = old ? 0x8A4B28 : dark;
    bar(g, b, 0, sy - 0.02, sz, 0, (0.970 + RAISE) * s, -0.225 * s, 0.013, old ? steel : dark, M_PLAIN);
    if (!low) { m.from(b).move(0, (0.990 + RAISE) * s, -0.265 * s); g.add(SPHERE, m, old ? 0.185 : 0.150 as f32, 0.055, 0.17, hide);
    m.from(b).move(0, (0.990 + RAISE) * s, -0.160 * s).rx(PI / 2 + 0.05); g.add(LIMB, m, 0.055, 0.24, 0.045, hide); }
    if (next) lit(g, b, 0, (0.968 + RAISE) * s, -0.330 * s, 0, (0.968 + RAISE) * s, -0.09 * s, 0.006, c);
    m.from(b).move(0, 0.90 * s, -0.228 * s); if (!next && !low) g.add(BOX, m, 0.04, 0.05, 0.025, 0xFF3B30, 0x5A0A08, M_GLOW, 1, 0.5);
    // cranks and ring
    bar(g, b, -0.052, bb, BBZ, -0.058, bb, BBZ, old ? 0.075 : 0.088 as f32, old ? steel : (race ? c : dark), M_PLAIN);
    if (next) hoop(g, b, -0.060, bb, BBZ, 0.074, 0, TAU, 10, 0.005, 1, c, M_HOLO, 1);
    for (let e = -1; e <= 1; e += 2) {
        let f = <f32>e, w = crank + (e > 0 ? 0 : PI) as f32;
        let py = bb + ARM * Mathf.cos(w), pz = BBZ + ARM * Mathf.sin(w);
        bar(g, b, f * 0.070, bb, BBZ, f * 0.078, py, pz, 0.013, next ? 0x3A4058 : steel, M_PAINT);
        m.from(b).move(f * 0.128, py, pz); g.add(BOX, m, 0.105, 0.020, 0.075, old ? wood : dark);
    }
    if (art == 1) {
        // the frame is filled in, and somebody has been at it with a can
        let y0 = sy - 0.045, z0 = sz + 0.020, y1 = hy - 0.050, z1 = hz - 0.030, y2 = bb + 0.045, z2 = BBZ + 0.015;
        let my = (y0 + y1) / 2, mz = (z0 + z1) / 2, sp = Mathf.sqrt((y1 - y0) * (y1 - y0) + (z1 - z0) * (z1 - z0));
        pt(b, 0, (my + y2) / 2, (mz + z2) / 2, A);
        m.x = A[0]; m.y = A[1]; m.z = A[2];
        let ey = y1 - y0, ez = z1 - z0, fy = y2 - my, fz = z2 - mz;
        m.ax = b.bx * ey + b.cx * ez; m.ay = b.by * ey + b.cy * ez; m.az = b.bz * ey + b.cz * ez;
        m.bx = b.bx * fy + b.cx * fz; m.by = b.by * fy + b.cy * fz; m.bz = b.bz * fy + b.cz * fz;
        m.cx = b.ax; m.cy = b.ay; m.cz = b.az;
        g.add(GABLE, m, 1, 1, 0.034, a, c, M_GRAF, 1, 23, sp / Mathf.sqrt(fy * fy + fz * fz));
    }
    // what turns with the bars, about the head tube
    n.from(b).move(0, hy, hz).ry(turn).move(0, -hy, -hz);
    k.from(n);
    m.from(k).move(0, R, fz0).rx(roll);
    wheel(g, d, blur);
    if (art == 1) { m.from(k).move(0, R, fz0).rx(roll + 0.6).move(0, R * 0.52, 0); g.add(BOX, m, 0.022, R * 0.62, R * 0.62, c, a, M_GRAF, 1, 12, 1); } // a card in the spokes
    if (trail) { trailFront(g, k, a, c, R, fz0, hy, ly, lz, s); return; }
    if (low) { lowFront(g, k, a, c, R, fz0, hy, hz, ly, lz, s); return; }
    if (!next) {
        bar(g, k, -0.055, R, fz0, 0.055, R, fz0, 0.014, steel, M_PLAIN);
        for (let e = -1; e <= 1; e += 2) bar(g, k, <f32>e * 0.045, R, fz0, <f32>e * 0.036, ly - 0.01, lz + 0.012, race ? 0.024 : 0.018 as f32, old ? a : c, M_PAINT, glow, race ? 0.5 : 1 as f32);
        bar(g, k, -0.040, ly - 0.01, lz + 0.012, 0.040, ly - 0.01, lz + 0.012, 0.018, c, M_PAINT);
    } else {
        // two blades that hold the wheel by its rim
        for (let e = -1; e <= 1; e += 2) {
            let f = <f32>e;
            bar(g, k, f * 0.036, ly - 0.02, lz, f * 0.054, R + R * 0.80, fz0 - R * 0.42, 0.028, a, M_PAINT, 0, 0.6); hoop(g, k, f * 0.054, R, fz0, R * 0.885, -1.75, 0.10, 6, 0.026, 0.5, 0x262B3E, M_PAINT);
            shell(g, k, f * 0.060, R + R * 0.70, fz0 - R * 0.62, R + R * 0.88, fz0 - R * 0.28, 0.080, 0.032, a, c, 4, 1);
            hoop(g, k, f * 0.068, R, fz0, R * 0.885, -1.70, 0.05, 6, 0.0045, 1, c, M_HOLO, 1);
        }
    }
    bar(g, k, 0, hy, hz, 0, 0.955 * s, 0.405 * s, 0.014, old ? steel : dark, M_PLAIN);
    if (old) {
        // wide bars swept back to leather grips, a bell, a round lamp, and a basket with the shopping in it
        bar(g, k, -0.13 * s, 0.975 * s, 0.455 * s, 0.13 * s, 0.975 * s, 0.455 * s, 0.012, steel, M_PLAIN);
        for (let e = -1; e <= 1; e += 2) { let f = <f32>e * s; bar(g, k, f * 0.13, 0.975 * s, 0.455 * s, f * 0.215, 0.975 * s, 0.440 * s, 0.012, steel, M_PLAIN); bar(g, k, f * 0.205, 0.975 * s, 0.445 * s, f * 0.262, 0.965 * s, 0.375 * s, 0.019, hide, M_PLAIN); }
        m.from(k).move(0.11 * s, 1.000 * s, 0.440 * s); g.add(SPHERE, m, 0.055, 0.045, 0.055, steel);
        m.from(k).move(0, 0.835 * s, 0.590 * s).rx(0.06); g.add(BOX, m, 0.34, 0.20, 0.23, 0xD9A860, 0xA9743A, M_WOOD, 1); m.move(0, 0.105, 0); g.add(BOX, m, 0.37, 0.030, 0.26, wood); m.move(0, -0.10, 0); g.add(BOX, m, 0.355, 0.022, 0.245, wood);
        m.from(k).move(-0.07, 0.965 * s, 0.60 * s).rz(0.5).rx(0.3); g.add(LIMB, m, 0.065, 0.32, 0.065, 0xE0A050); m.from(k).move(0.08, 0.955 * s, 0.61 * s); g.add(BLOB, m, 0.15, 0.13, 0.14, 0x5C9A48);
        for (let i = 0; i < 3; i++) { m.from(k).move(0.04 + 0.05 * <f32>i, 1.000 * s + 0.02 * <f32>(i % 2), 0.585 * s).ry(0.4 * <f32>i - 0.4); g.add(STARM, m, 0.085, 0.085, 0.085, i == 1 ? 0xFFF3DC : 0xFF6F8E); }
        m.from(k).move(0, 0.700 * s, 0.505 * s); g.add(SPHERE, m, 0.105, 0.105, 0.11, steel, 0, M_PAINT); m.move(0, 0, 0.040); g.add(SPHERE, m, 0.085, 0.085, 0.045, 0xFFF6DC, 0x5A5030, M_GLOW, 1, 0.45);
        hoop(g, k, 0, R, fz0, R + 0.032, -1.75, 0.75, 8, 0.007, 6.5, a, M_PAINT); hoop(g, k, 0, R, fz0, R + 0.040, -1.70, 0.70, 8, 0.004, 2.6, c, M_PAINT);
        return;
    }
    bar(g, k, -0.205 * s, 0.965 * s, 0.410 * s, 0.205 * s, 0.965 * s, 0.410 * s, next ? 0.017 : 0.013 as f32, dark, M_PLAIN);
    for (let e = -1; e <= 1; e += 2) {
        let f = <f32>e * 0.205 * s;
        if (next) {
            bar(g, k, f, 0.965 * s, 0.410 * s, f * 1.05, 0.975 * s, 0.520 * s, 0.018, 0x262B3E, M_PAINT); bar(g, k, f * 1.05, 0.975 * s, 0.515 * s, f, 0.915 * s, 0.555 * s, 0.016, 0x262B3E, M_PAINT);
            lit(g, k, f * 1.05, 0.982 * s, 0.525 * s, f, 0.912 * s, 0.572 * s, 0.006, c); continue;
        }
        let tape: u32 = race ? 0xF8F6F0 : c;
        bar(g, k, f, 0.965 * s, 0.410 * s, f, 0.958 * s, 0.500 * s, 0.015, tape, M_PLAIN);
        bar(g, k, f, 0.958 * s, 0.495 * s, f, 0.880 * s, 0.535 * s, 0.015, tape, M_PLAIN);
        bar(g, k, f, 0.880 * s, 0.535 * s, f, 0.820 * s, 0.470 * s, 0.015, tape, M_PLAIN);
        bar(g, k, f, 0.955 * s, 0.500 * s, f, 1.000 * s, 0.530 * s, 0.014, dark, M_PLAIN);
    }
    if (art == 1) { m.from(k).move(0, 0.865 * s, 0.452 * s).rx(-0.18); g.add(BOX, m, 0.20, 0.15, 0.014, a, c, M_GRAF, 1, 10, 1.33); }
    if (race) {
        // number 7
        m.from(k).move(0, 0.860 * s, 0.470 * s).rx(-0.18); g.add(BOX, m, 0.19, 0.17, 0.014, 0xF8F6F0); m.move(0, 0, 0.004); g.add(BOX, m, 0.205, 0.185, 0.008, 0x1B1D21);
        bar(g, m, -0.040, 0.050, 0.008, 0.040, 0.050, 0.008, 0.010, dark, M_PLAIN); bar(g, m, 0.036, 0.050, 0.008, -0.012, -0.055, 0.008, 0.010, dark, M_PLAIN);
    }
    if (next) {
        m.from(k).move(0, 1.005 * s, 0.430 * s).rx(-0.75); g.add(BOX, m, 0.15, 0.09, 0.010, c, 0x8A6BFF, M_HOLO, 1, 2);
        lit(g, k, -0.060, 0.800 * s, 0.452 * s, 0.060, 0.800 * s, 0.452 * s, 0.011, 0xE8FBFF); return;
    }
    m.from(k).move(0, 0.945 * s, 0.445 * s); g.add(BOX, m, 0.05, 0.04, 0.05, 0xFFF6DC, 0x5A5030, M_GLOW, 1, 0.45);
}
const q = new Bone();

// turns the frame b by the least that carries (ax, ay, az) onto (tx, ty, tz), both unit
function swing(b: Bone, ax: f32, ay: f32, az: f32, tx: f32, ty: f32, tz: f32): void {
    let x = ay * tz - az * ty, y = az * tx - ax * tz, z = ax * ty - ay * tx;
    let c = ax * tx + ay * ty + az * tz;
    let k = 1 / Mathf.max(0.02, 1 + c);
    let r00 = c + x * x * k, r01 = x * y * k - z, r02 = x * z * k + y;
    let r10 = x * y * k + z, r11 = c + y * y * k, r12 = y * z * k - x;
    let r20 = x * z * k - y, r21 = y * z * k + x, r22 = c + z * z * k;
    let p = b.ax, q = b.ay, s = b.az;
    b.ax = r00 * p + r01 * q + r02 * s; b.ay = r10 * p + r11 * q + r12 * s; b.az = r20 * p + r21 * q + r22 * s;
    p = b.bx; q = b.by; s = b.bz;
    b.bx = r00 * p + r01 * q + r02 * s; b.by = r10 * p + r11 * q + r12 * s; b.bz = r20 * p + r21 * q + r22 * s;
    p = b.cx; q = b.cy; s = b.cz;
    b.cx = r00 * p + r01 * q + r02 * s; b.cy = r10 * p + r11 * q + r12 * s; b.cz = r20 * p + r21 * q + r22 * s;
}
// n becomes a leg bone from (ax, ay, az) down to b, its knee side towards (px, py, pz)
function shank(ax: f32, ay: f32, az: f32, bx: f32, by: f32, bz: f32, px: f32, py: f32, pz: f32): void {
    let x = ax - bx, y = ay - by, z = az - bz;
    let l = Mathf.sqrt(x * x + y * y + z * z) + 0.0001;
    x /= l; y /= l; z /= l;
    let k = px * x + py * y + pz * z;
    px -= x * k; py -= y * k; pz -= z * k;
    l = Mathf.sqrt(px * px + py * py + pz * pz) + 0.0001;
    px /= l; py /= l; pz /= l;
    n.bx = x; n.by = y; n.bz = z; n.cx = px; n.cy = py; n.cz = pz;
    n.ax = y * pz - z * py; n.ay = z * px - x * pz; n.az = x * py - y * px;
    n.x = ax; n.y = ay; n.z = az;
}

// What a hand may not go into, as capsules: ends, and how thick. Filled in as the body is put together
const solid: StaticArray<f32> = new StaticArray<f32>(7 * 8);
let solids: i32 = 0;
function wall(ax: f32, ay: f32, az: f32, bx: f32, by: f32, bz: f32, r: f32): void { let o = solids * 7; solid[o] = ax; solid[o + 1] = ay; solid[o + 2] = az; solid[o + 3] = bx; solid[o + 4] = by; solid[o + 5] = bz; solid[o + 6] = r; solids++; }
const HAND: StaticArray<f32> = [0, 0, 0];
// moves the wrist HAND until the hand beyond it, going on from the elbow e, is clear of everything; k how much it has to
function clear(ex: f32, ey: f32, ez: f32, s: f32, k: f32): void {
    let dx = HAND[0] - ex, dy = HAND[1] - ey, dz = HAND[2] - ez, l = Mathf.sqrt(dx * dx + dy * dy + dz * dz) + 0.0001; dx /= l; dy /= l; dz /= l;
    for (let j = 0; j < 4; j++) {
        // the wrist, the knuckles, the fingers' middle and their tips
        let f = (j == 0 ? -0.03 : 0.015 + 0.055 * <f32>j) as f32 * s, thick = (j == 3 ? 0.022 : 0.036) as f32 * s;
        for (let i = 0; i < solids; i++) {
            let o = i * 7, px = HAND[0] + dx * f, py = HAND[1] + dy * f, pz = HAND[2] + dz * f, vx = solid[o + 3] - solid[o], vy = solid[o + 4] - solid[o + 1], vz = solid[o + 5] - solid[o + 2];
            let q = clamp(((px - solid[o]) * vx + (py - solid[o + 1]) * vy + (pz - solid[o + 2]) * vz) / (vx * vx + vy * vy + vz * vz + 0.00001), 0, 1);
            let nx = px - solid[o] - vx * q, ny = py - solid[o + 1] - vy * q, nz = pz - solid[o + 2] - vz * q, m = Mathf.sqrt(nx * nx + ny * ny + nz * nz) + 0.0001, deep = solid[o + 6] + thick - m;
            if (deep <= 0) continue;
            deep *= k / m; HAND[0] += nx * deep; HAND[1] += ny * deep; HAND[2] += nz * deep;
        }
    }
}
const grip = new Bone(); // what turns with the bars
// b: what the body is balanced on, or the ground for somebody on foot. k: the bike, which may swing about under it, its
// bars turned by turn: hands and feet stay on that. slot: which of the frame's bodies.
// The numbers are where tools/hero.py put each joint.
// Half the distance between the hips, the ankles and the shoulders, as in tools/hero.py
const HIPX: f32 = 0.085, FOOTX: f32 = 0.088, SHX: f32 = 0.118;
// Legs are drawn this much longer than they were sculpted, and the saddle stands higher to suit
const LONG: f32 = 1.11;
export const RAISE: f32 = 0.058;
function stretch(): void { n.bx *= LONG; n.by *= LONG; n.bz *= LONG; }
export function drawRider(g: Gfx, slot: i32, b: Bone, which: i32, p: Pose, far: bool, k: Bone, turn: f32): void {
    let r = RIDERS[which];
    let s = r.tall;
    let o = g.bodies[slot], bike = k;
    grip.from(bike).move(0, 0.845 * s, 0.375 * s).ry(turn).move(0, -0.845 * s, -0.375 * s);
    o.model = r.body; o.far = far;
    for (let k = 0; k < 7; k++) o.colour(k, r.c[k]);
    o.f[39 * 4 + 3] = p.ride;
    o.set(46, p.mood, p.blink, p.wind, p.say);
    o.set(47, s, <f32>r.body, 0, 0);
    o.set(48, p.cl[0], p.cl[1], p.cl[2], p.cl[3]); o.set(49, p.cr[0], p.cr[1], p.cr[2], p.cr[3]); o.set(50, p.cl[4], p.cr[4], p.cl[5], p.cr[5]);
    let f = p.face;
    let nose = Mathf.sqrt(Mathf.max(0, 1 - f * f)); // how far the toes point at the nose
    let fx = b.ax * f + b.cx * nose, fy = b.ay * f + b.cy * nose, fz = b.az * f + b.cz * nose;
    solids = 0;
    // hips
    pt(b, p.hx, (p.hy + lerp(0.87 * (LONG - 1), RAISE, p.ride)) * s, p.hz, A);
    m.from(b);
    m.cx = fx; m.cy = fy; m.cz = fz;
    m.ax = m.by * fz - m.bz * fy; m.ay = m.bz * fx - m.bx * fz; m.az = m.bx * fy - m.by * fx;
    m.x = A[0]; m.y = A[1]; m.z = A[2];
    let hy0 = 0.985 * s + 0.03;
    // leading side of the body: +1 when it is the body's left
    let lead: f32 = f <= 0.2 ? 1 : -1;
    // the pelvis tips with the back
    n.from(m).rz(lead * -p.fwd * 0.35 + p.tilt).rx(p.bend * 0.42);
    o.bone(0, n, 0, hy0, 0);
    let hx = m.x, hy = m.y, hz = m.z;
    for (let k = 0; k < 2; k++) {
        let e: f32 = k == 0 ? 1 : -1; // leading, trailing
        let sd = e * lead;            // +1 the body's left
        pt(m, sd * HIPX, -0.03, 0, A);
        let ix = A[0], iy = A[1], iz = A[2];
        pt(b, p.footX, 0.115 * s, e * p.feet, A);
        if (nose > 0.9) pt(b, sd * p.feet, 0.115 * s + p.up, p.footX + sd * p.stride, A);
        let heel: f32 = -p.up * 2.5;
        if (p.ride > 0.001) {
            let a = p.crank + iff(sd > 0, 0, PI), hl: f32 = 0.16 + 0.22 * Mathf.sin(a + 0.6), u = p.ride;
            let fx0 = A[0], fy0 = A[1], fz0 = A[2];
            pt(bike, sd * 0.150, BB + ARM * Mathf.cos(a) + 0.115 * s + 0.105 * Mathf.sin(hl), BBZ + ARM * Mathf.sin(a) - 0.105 * Mathf.cos(hl), A);
            A[0] = lerp(fx0, A[0], u); A[1] = lerp(fy0, A[1], u); A[2] = lerp(fz0, A[2], u); heel = lerp(heel, hl, u);
            if (p.dab > 0.001 && sd > 0) {
                fx0 = A[0]; fy0 = A[1]; fz0 = A[2];
                pt(b, 0.27, 0.118 * s, 0.04, A);
                A[0] = lerp(fx0, A[0], p.dab); A[1] = lerp(fy0, A[1], p.dab); A[2] = lerp(fz0, A[2], p.dab); heel = lerp(heel, 0, p.dab);
            }
        }
        let off = clamp(p.legs, 0, 1);
        if (off > 0.001) {
            let fx0 = A[0], fy0 = A[1], fz0 = A[2];
            // flung out behind
            let ki = clamp(p.kick, 0, 1);
            pt(m, sd * lerp(0.11, 0.15, ki) * s, lerp(-0.48, -0.10, ki) * s, lerp(0.10, -0.80, ki) * s, A);
            A[0] = lerp(fx0, A[0], off); A[1] = lerp(fy0, A[1], off); A[2] = lerp(fz0, A[2], off); heel = lerp(heel, 1.2 * ki, off);
        }
        if (p.can > 0.001 && sd < 0) {
            let fx0 = A[0], fy0 = A[1], fz0 = A[2];
            pt(m, 0.46 * s, lerp(-0.02, -0.20, p.can) * s, 0.52 * s, A);
            A[0] = lerp(fx0, A[0], p.can); A[1] = lerp(fy0, A[1], p.can) + 0.34 * p.can * (1 - p.can) * 4 * s; A[2] = lerp(fz0, A[2], p.can); heel = lerp(heel, -0.6, p.can);
        }
        let ax = A[0], ay = A[1], az = A[2];
        // knees go over the toes, the leading one opened towards the nose
        let out: f32 = (k == 0 ? 0.55 : -0.05) * Mathf.abs(f), side = sd * (p.knee * 0.9 + Mathf.max(0, -sd * p.open));
        let px = fx + b.cx * out + m.ax * side, py = fy + b.cy * out + m.ay * side, pz = fz + b.cz * out + m.az * side;
        joint(ix, iy, iz, ax, ay, az, 0.44 * s * LONG, 0.43 * s * LONG, px, py, pz);
        let kx = J[0], ky = J[1], kz = J[2];
        shank(ix, iy, iz, kx, ky, kz, px, py, pz); stretch();
        o.bone(sd > 0 ? 3 : 4, n, sd * HIPX, 0.985 * s, 0);
        wall(ix, iy, iz, kx, ky, kz, (r.body == 0 ? 0.108 : 0.122) as f32 * s);
        shank(kx, ky, kz, ax, ay, az, px, py, pz); stretch();
        o.bone(sd > 0 ? 5 : 6, n, sd * FOOTX, 0.545 * s, 0);
        n.from(m); n.x = ax; n.y = ay; n.z = az;
        n.ry((k == 0 ? 0.42 : 0.10) * Mathf.abs(f) * lead).ry(nose > 0.9 ? sd * (0.22 + 0.35 * p.knee) * (1 - p.ride) : 0).rx(heel);
        o.bone(sd > 0 ? 7 : 8, n, sd * FOOTX, 0.115 * s, 0);
    }
    // chest: up from the hips, over the toes and towards the nose
    chest.from(m).rz(lead * -p.fwd + p.roll).rx(p.bend).ry(p.twist);
    // shoulders turn part of the way to where the head looks
    chest.ry(clamp(p.look, -1, 1) * 0.12 + lead * -0.30 * Mathf.abs(f));
    o.bone(1, chest, 0, hy0, 0);
    // the trunk, as thick as what they wear; the head with its ears; her bag
    let wide0: f32 = r.body == 0 ? 0.108 : (r.body == 1 ? 0.150 : (r.body == 4 ? 0.140 : 0.165) as f32);
    for (let e = -1; e <= 1; e += 2) { let q = <f32>e * (r.body == 0 ? 0.045 : 0.030) as f32; pt(chest, q, 1.02 * s - hy0, 0, A); let x0 = A[0], y0 = A[1], z0 = A[2]; pt(chest, q, 1.34 * s - hy0, 0, A); wall(x0, y0, z0, A[0], A[1], A[2], wide0 * s); }
    pt(chest, 0, 1.55 * s - hy0, 0.03, A); { let x0 = A[0], y0 = A[1], z0 = A[2]; pt(chest, 0, 1.68 * s - hy0, 0.03, A); wall(x0, y0, z0, A[0], A[1], A[2], 0.165 * s); }
    if (r.body == 2) { pt(m, 0.262, 0.905 * s - hy0 + 0.02, -0.12, A); let x0 = A[0], y0 = A[1], z0 = A[2]; pt(m, 0.262, 0.905 * s - hy0 + 0.02, 0.09, A); wall(x0, y0, z0, A[0], A[1], A[2], 0.095); }
    if (r.body == 0) { pt(m, 0.150, 0.985 * s - hy0 + 0.02, 0.105, A); wall(A[0], A[1], A[2], A[0], A[1] + 0.001, A[2], 0.080); }
    for (let k = 0; k < 2; k++) {
        let e: f32 = k == 0 ? lead : -lead; // +1 the body's left
        pt(chest, e * SHX, 1.48 * s - hy0, 0, A);
        let ax = A[0], ay = A[1], az = A[2];
        let ix = k == 0 ? p.lx : p.rx, iy = k == 0 ? p.ly : p.ry, iz = k == 0 ? p.lz : p.rz;
        // hand targets are given with x along the way the body faces
        let wide = (k == 0 ? p.lo : p.ro), io = wide * e * s;
        let tx: f32 = ax + fx * ix * s + b.bx * iy * s + b.cx * iz * s + m.ax * io;
        let ty: f32 = ay + fy * ix * s + b.by * iy * s + b.cy * iz * s + m.ay * io;
        let tz: f32 = az + fz * ix * s + b.bz * iy * s + b.cz * iz * s + m.az * io;
        let po = e * (wide * 4 + (k == 0 ? p.le : p.re));
        if (p.ride > 0.001) {
            // the wrist sits behind the hood it holds
            let off = 1 - p.ride * (1 - clamp(p.free, 0, 1));
            pt(grip, e * lerp(0.232, 0.226, p.drop) * s, lerp(0.985, 0.885, p.drop) * s, lerp(0.392, 0.420, p.drop) * s, A);
            tx = lerp(A[0], tx, off); ty = lerp(A[1], ty, off); tz = lerp(A[2], tz, off);
            po = lerp(e * lerp(0.34, 0.60, p.drop), po, off);
        }
        let jx = m.ax * po - fx * 0.6 - b.bx * 0.7, jy = m.ay * po - fy * 0.6 - b.by * 0.7, jz = m.az * po - fz * 0.6 - b.bz * 0.7, loose = 1 - p.ride * (1 - clamp(p.free, 0, 1));
        joint(ax, ay, az, tx, ty, tz, 0.29 * s, 0.27 * s, jx, jy, jz);
        // a hand that holds nothing is kept off the body, and the arm bent again to suit
        if (loose > 0.01) for (let q = 0; q < 3; q++) {
            HAND[0] = tx; HAND[1] = ty; HAND[2] = tz; clear(J[0], J[1], J[2], s, loose); tx = HAND[0]; ty = HAND[1]; tz = HAND[2];
            joint(ax, ay, az, tx, ty, tz, 0.29 * s, 0.27 * s, jx, jy, jz);
        }
        let ex = J[0], ey = J[1], ez = J[2];
        let dx = ex - ax, dy = ey - ay, dz = ez - az;
        let l = Mathf.sqrt(dx * dx + dy * dy + dz * dz) + 0.0001;
        // sculpted with the arms hanging half way out
        let q: f32 = 0.7071;
        n.from(chest);
        swing(n, (chest.ax * e - chest.bx) * q, (chest.ay * e - chest.by) * q, (chest.az * e - chest.bz) * q, dx / l, dy / l, dz / l);
        n.x = ax; n.y = ay; n.z = az;
        let sx = e * SHX, sy = 1.48 * s;
        o.bone(e > 0 ? 9 : 10, n, sx, sy, 0);
        let gx = tx - ex, gy = ty - ey, gz = tz - ez;
        let u = Mathf.sqrt(gx * gx + gy * gy + gz * gz) + 0.0001;
        swing(n, dx / l, dy / l, dz / l, gx / u, gy / u, gz / u);
        n.x = ex; n.y = ey; n.z = ez;
        o.bone(e > 0 ? 11 : 12, n, sx + e * q * 0.29 * s, sy - q * 0.29 * s, 0);
    }
    // the head looks where the road goes, however the body bends
    pt(chest, 0, 1.63 * s - hy0, 0.04, A);
    m.from(b); m.x = A[0]; m.y = A[1]; m.z = A[2];
    m.rz(p.roll * 0.4).ry(p.look).rx(p.nod);
    o.bone(2, m, 0, 1.63 * s, 0.04);
}

// ---- a body that is falling: its bones laid along the points of rag.as ---------------------------------------------
const kept: StaticArray<f32> = new StaticArray<f32>(156);
const X: StaticArray<f32> = [0, 0, 0];
// n: y towards (yx, yy, yz), z as near to (zx, zy, zz) as that allows
function stand(yx: f32, yy: f32, yz: f32, zx: f32, zy: f32, zz: f32): void {
    let l = Mathf.sqrt(yx * yx + yy * yy + yz * yz) + 0.00001; yx /= l; yy /= l; yz /= l;
    let k = zx * yx + zy * yy + zz * yz; zx -= yx * k; zy -= yy * k; zz -= yz * k;
    l = Mathf.sqrt(zx * zx + zy * zy + zz * zz) + 0.00001; zx /= l; zy /= l; zz /= l;
    n.bx = yx; n.by = yy; n.bz = yz; n.cx = zx; n.cy = zy; n.cz = zz;
    n.ax = yy * zz - yz * zy; n.ay = yz * zx - yx * zz; n.az = yx * zy - yy * zx;
}
// p: the points in the world, three numbers each. The body must have been drawn already; w: how much of the fall shows over that
// look and nod: the head turned to the left, and down
export function drawFallen(g: Gfx, slot: i32, s: f32, p: StaticArray<f32>, w: f32, look: f32 = 0, nod: f32 = 0): void {
    let o = g.bodies[slot];
    for (let k = 0; k < 156; k++) kept[k] = o.f[k];
    let hx = (p[0] + p[3]) / 2, hy = (p[1] + p[4]) / 2, hz = (p[2] + p[5]) / 2, sx = (p[6] + p[9]) / 2, sy = (p[7] + p[10]) / 2, sz = (p[8] + p[11]) / 2;
    let ux = sx - hx, uy = sy - hy, uz = sz - hz, l = Mathf.sqrt(ux * ux + uy * uy + uz * uz) + 0.00001, hy0 = 0.985 * s + 0.03;
    ux /= l; uy /= l; uz /= l;
    // hips and chest: up along the back, facing what is square to the shoulders
    for (let k = 0; k < 2; k++) {
        let a = k == 0 ? HL * 3 : SL * 3, b = k == 0 ? HR * 3 : SR * 3, lx = p[a] - p[b], ly = p[a + 1] - p[b + 1], lz = p[a + 2] - p[b + 2];
        stand(ux, uy, uz, ly * uz - lz * uy, lz * ux - lx * uz, lx * uy - ly * ux);
        n.x = hx + ux * 0.03; n.y = hy + uy * 0.03; n.z = hz + uz * 0.03;
        if (k == 0) { m.from(n); o.bone(0, n, 0, hy0, 0); } else { chest.from(n); o.bone(1, n, 0, hy0, 0); }
    }
    // the head on its neck
    let q = HEAD * 3; pt(chest, 0, 1.48 * s - hy0 - 0.02, 0, X);
    stand(p[q] - X[0], p[q + 1] - X[1], p[q + 2] - X[2], chest.cx, chest.cy, chest.cz); n.ry(look).rx(0.28 + nod);
    n.x = p[q]; n.y = p[q + 1]; n.z = p[q + 2]; o.bone(2, n, 0, 1.63 * s, 0.04);
    for (let k = 0; k < 2; k++) {
        let e: f32 = k == 0 ? 1 : -1, h = (HL + k) * 3, j = (KL + k) * 3, a = (AL + k) * 3, t = (TL + k) * 3;
        // the knee shows which way the leg faces, once it is bent
        let bx = p[j] - (p[h] + p[a]) / 2, by = p[j + 1] - (p[h + 1] + p[a + 1]) / 2, bz = p[j + 2] - (p[h + 2] + p[a + 2]) / 2;
        let fx = m.cx * 0.05 + bx, fy = m.cy * 0.05 + by, fz = m.cz * 0.05 + bz;
        shank(p[h], p[h + 1], p[h + 2], p[j], p[j + 1], p[j + 2], fx, fy, fz); stretch(); o.bone(3 + k, n, e * HIPX, 0.985 * s, 0);
        shank(p[j], p[j + 1], p[j + 2], p[a], p[a + 1], p[a + 2], fx, fy, fz); stretch(); o.bone(5 + k, n, e * FOOTX, 0.545 * s, 0);
        let zx = p[t] - p[a], zy = p[t + 1] - p[a + 1], zz = p[t + 2] - p[a + 2], z = Mathf.sqrt(zx * zx + zy * zy + zz * zz) + 0.00001;
        zx /= z; zy /= z; zz /= z;
        let ax = p[j] - p[a], ay = p[j + 1] - p[a + 1], az = p[j + 2] - p[a + 2], d = ax * zx + ay * zy + az * zz;
        stand(ax - zx * d, ay - zy * d, az - zz * d, zx, zy, zz); n.rx(-0.30); // a toe is lower than an ankle
        n.x = p[a]; n.y = p[a + 1]; n.z = p[a + 2]; o.bone(7 + k, n, e * FOOTX, 0.115 * s, 0);
        // arms, sculpted hanging half way out
        let r: f32 = 0.7071, u = (SL + k) * 3, c = (EL + k) * 3, v = (WL + k) * 3;
        let dx = p[c] - p[u], dy = p[c + 1] - p[u + 1], dz = p[c + 2] - p[u + 2], f = Mathf.sqrt(dx * dx + dy * dy + dz * dz) + 0.00001;
        dx /= f; dy /= f; dz /= f;
        n.from(chest); swing(n, (chest.ax * e - chest.bx) * r, (chest.ay * e - chest.by) * r, (chest.az * e - chest.bz) * r, dx, dy, dz);
        n.x = p[u]; n.y = p[u + 1]; n.z = p[u + 2]; o.bone(9 + k, n, e * SHX, 1.48 * s, 0);
        let gx = p[v] - p[c], gy = p[v + 1] - p[c + 1], gz = p[v + 2] - p[c + 2]; f = Mathf.sqrt(gx * gx + gy * gy + gz * gz) + 0.00001;
        swing(n, dx, dy, dz, gx / f, gy / f, gz / f);
        n.x = p[c]; n.y = p[c + 1]; n.z = p[c + 2]; o.bone(11 + k, n, e * SHX + e * r * 0.29 * s, 1.48 * s - r * 0.29 * s, 0);
    }
    if (w < 1) for (let k = 0; k < 156; k++) o.f[k] = lerp(kept[k], o.f[k], w);
}
// the bike's own frame, from its five points
export function fallenBike(p: StaticArray<f32>, R: f32, b: Bone): void {
    let r = BR * 3, f = BF * 3, a = B1 * 3, c = B2 * 3, zx = p[f] - p[r], zy = p[f + 1] - p[r + 1], zz = p[f + 2] - p[r + 2], l = Mathf.sqrt(zx * zx + zy * zy + zz * zz) + 0.00001;
    zx /= l; zy /= l; zz /= l;
    let x = p[a] - p[c], y = p[a + 1] - p[c + 1], z = p[a + 2] - p[c + 2], k = x * zx + y * zy + z * zz; x -= zx * k; y -= zy * k; z -= zz * k;
    l = Mathf.sqrt(x * x + y * y + z * z) + 0.00001; b.ax = x / l; b.ay = y / l; b.az = z / l; b.cx = zx; b.cy = zy; b.cz = zz;
    b.bx = b.cy * b.az - b.cz * b.ay; b.by = b.cz * b.ax - b.cx * b.az; b.bz = b.cx * b.ay - b.cy * b.ax;
    b.x = p[r]; b.y = p[r + 1]; b.z = p[r + 2]; b.move(0, -R, 0.396);
}
