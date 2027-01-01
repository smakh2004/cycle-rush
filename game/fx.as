// Particles, the light trails of a sprint, and the recipes: dust, leaves, pickups, tricks.
import { Gfx } from "./gfx";
import { clamp, lerp, rnd, TAU } from "./util";
import { hill } from "./track";

// kinds, as fx.wgsl draws them
export const F_GLOW: i32 = 0;
export const F_RING: i32 = 1;
export const F_STAR: i32 = 2;
export const F_STREAK: i32 = 3;
export const F_DUST: i32 = 4;
export const F_FLAME: i32 = 5;
export const F_PAPER: i32 = 6;
export const F_BOLT: i32 = 7;
export const F_BURST: i32 = 8;
export const F_SLASH: i32 = 9;
export const F_SEAL: i32 = 10;
export const F_TWINKLE: i32 = 11;
export const F_PILLAR: i32 = 12;
export const F_MARK: i32 = 13;
// these are drawn by future() in fx.wgsl
export const F_HALO: i32 = 14;   // the bloom of a lamp
export const F_BEAM: i32 = 20;   // the light under it
export const F_CELL: i32 = 15;   // charge for the sprint
export const F_SHELL: i32 = 16;  // one of them coming apart
export const F_PULSE: i32 = 17;  // over the ground
export const F_WAKE: i32 = 18;   // the air round a sprinter
export const F_JET: i32 = 19;    // behind the back wheel

// and these, with an ink line round them, by pen(): they cover what is behind them
export const F_BAM: i32 = 21;    // two riders knocking together
export const F_PUFF: i32 = 22;
export const F_INK: i32 = 23;    // a little star

// orientations
export const O_FACE: i32 = 0;
export const O_FLAT: i32 = 1;
export const O_AXIS: i32 = 2;
export const O_DISC: i32 = 3;

class P {
    kind: i32 = 0; o: i32 = 0; mix: bool = false;
    x: f32 = 0; y: f32 = 0; z: f32 = 0;
    vx: f32 = 0; vy: f32 = 0; vz: f32 = 0;
    ax: f32 = 0; ay: f32 = 0; az: f32 = 0; len: f32 = 0;
    s0: f32 = 1; s1: f32 = 1;
    r: f32 = 1; g: f32 = 1; b: f32 = 1; a: f32 = 1;
    t: f32 = 0; life: f32 = 1;
    grav: f32 = 0; drag: f32 = 0; spin: f32 = 0; seed: f32 = 0;
    align: bool = false; // a streak that follows its own velocity
}

const CAP: i32 = 1300;
const RIB: i32 = 40;

export class Fx {
    ps: Array<P> = [];
    n: i32 = 0;
    raw: ArrayBuffer = new ArrayBuffer(64 * 1400);
    f: Float32Array;
    raw2: ArrayBuffer = new ArrayBuffer(64 * 1400);
    f2: Float32Array;
    rr: ArrayBuffer = new ArrayBuffer(36 * 1200);
    rf: Float32Array;
    // where the ball has been, newest first
    tx: StaticArray<f32> = new StaticArray<f32>(RIB * 3 * 2);
    tn: i32 = 0;
    s0: f32 = 0; h0: f32 = 0; // where the world's origin is on the course
    constructor() {
        this.f = Float32Array.wrap(this.raw);
        this.f2 = Float32Array.wrap(this.raw2);
        this.rf = Float32Array.wrap(this.rr);
        for (let k = 0; k < CAP; k++) this.ps.push(new P());
    }

    clear(): void { this.n = 0; this.tn = 0; }

    // something that is there for this one frame only, wherever it is drawn next
    private now: StaticArray<f32> = new StaticArray<f32>(16 * 150);
    private nn: i32 = 0;
    glyph(kind: i32, o: i32, x: f32, y: f32, z: f32, s: f32, col: u32, a: f32, seed: f32, len: f32 = 0): void {
        if (this.nn >= 150) return;
        let f = this.now, i = this.nn++ * 16;
        f[i] = x; f[i + 1] = y; f[i + 2] = z; f[i + 3] = s;
        f[i + 4] = 0; f[i + 5] = len < 0 ? 1 : 0; f[i + 6] = o == O_AXIS && len >= 0 ? 1 : 0; f[i + 7] = Mathf.abs(len); // a length below 0 stands upright
        f[i + 8] = <f32>((col >> 16) & 255) / 255; f[i + 9] = <f32>((col >> 8) & 255) / 255; f[i + 10] = <f32>(col & 255) / 255; f[i + 11] = a;
        f[i + 12] = <f32>kind; f[i + 13] = 0.3; f[i + 14] = seed; f[i + 15] = <f32>o;
    }

    add(kind: i32, o: i32, mix: bool, x: f32, y: f32, z: f32, s0: f32, s1: f32, life: f32, col: u32, a: f32 = 1): P {
        let p = this.n < CAP ? this.ps[this.n++] : this.ps[<i32>rnd(0, <f32>CAP - 1)];
        p.kind = kind; p.o = o; p.mix = mix;
        p.x = x; p.y = y; p.z = z;
        p.vx = 0; p.vy = 0; p.vz = 0;
        p.ax = o == O_FACE ? rnd(0, TAU) : 0; p.ay = 1; p.az = 0; p.len = 0;
        p.s0 = s0; p.s1 = s1; p.life = life; p.t = 0;
        p.r = <f32>((col >> 16) & 255) / 255;
        p.g = <f32>((col >> 8) & 255) / 255;
        p.b = <f32>(col & 255) / 255;
        p.a = a;
        p.grav = 0; p.drag = 0; p.spin = 0; p.seed = rnd(0, 1); p.align = false;
        return p;
    }

    update(dt: f32): void {
        let k = 0;
        while (k < this.n) {
            let p = this.ps[k];
            p.t += dt;
            if (p.t >= p.life) {
                this.n--;
                this.ps[k] = this.ps[this.n];
                this.ps[this.n] = p;
                continue;
            }
            p.vy -= p.grav * dt;
            let q = Mathf.exp(-p.drag * dt);
            p.vx *= q; p.vy *= q; p.vz *= q;
            p.x += p.vx * dt; p.y += p.vy * dt; p.z += p.vz * dt;
            if (p.vy < 0 && p.y < 1) {
                // the road rises and falls
                let fl = hill(this.s0 - p.z) - this.h0 + 0.02;
                if (p.y < fl) { p.y = fl; p.vy = 0; p.vx *= 0.6; p.vz *= 0.6; }
            }
            if (p.o == O_FACE) p.ax += p.spin * dt;
            k++;
        }
    }

    // the world's origin moved ds along the course while the bend went from b0 to b0 - db, slope b1 to c1, and its height by dh
    shift(ds: f32, db: f32, b1: f32, c1: f32, dh: f32): void {
        for (let k = 0; k < this.n; k++) {
            let p = this.ps[k];
            p.x += db - b1 * p.z + c1 * (p.z + ds);
            p.z += ds; p.y += dh;
        }
        let t = this.tx;
        for (let k = 0; k < RIB * 2; k++) {
            let z = t[k * 3 + 2];
            t[k * 3] += db - b1 * z + c1 * (z + ds);
            t[k * 3 + 1] += dh;
            t[k * 3 + 2] = z + ds;
        }
    }

    // two rails, one point each per frame
    trail(x: f32, y: f32, z: f32, x2: f32, y2: f32, z2: f32): void {
        let t = this.tx;
        for (let r = 0; r < 2; r++) {
            let o = r * RIB * 3;
            for (let k = RIB - 1; k > 0; k--) {
                t[o + k * 3] = t[o + k * 3 - 3]; t[o + k * 3 + 1] = t[o + k * 3 - 2]; t[o + k * 3 + 2] = t[o + k * 3 - 1];
            }
        }
        t[0] = x; t[1] = y; t[2] = z;
        let o = RIB * 3;
        t[o] = x2; t[o + 1] = y2; t[o + 2] = z2;
        if (this.tn < RIB) this.tn++;
    }

    // one ribbon along the trail, turned to the eye; twist > 0 winds it round the path
    private ribbon(at: i32, w: f32, col: u32, a: f32, count: i32, rail: i32, ex: f32, ey: f32, ez: f32): i32 {
        let t = this.tx;
        let n = count < this.tn ? count : this.tn;
        if (n < 3) return at;
        let r = <f32>((col >> 16) & 255) / 255, g = <f32>((col >> 8) & 255) / 255, b = <f32>(col & 255) / 255;
        let px: f32 = 0, py: f32 = 0, pz: f32 = 0, qx: f32 = 0, qy: f32 = 0, qz: f32 = 0;
        for (let k = 0; k < n; k++) {
            let i0 = (rail * RIB + (k > 0 ? k - 1 : 0)) * 3, i1 = (rail * RIB + (k < n - 1 ? k + 1 : k)) * 3;
            let dx = t[i0] - t[i1], dy = t[i0 + 1] - t[i1 + 1], dz = t[i0 + 2] - t[i1 + 2];
            let l = Mathf.sqrt(dx * dx + dy * dy + dz * dz) + 0.0001;
            dx /= l; dy /= l; dz /= l;
            let j = (rail * RIB + k) * 3;
            let x = t[j], y = t[j + 1], z = t[j + 2];
            let vx = ex - x, vy = ey - y, vz = ez - z;
            let sx = dy * vz - dz * vy, sy = dz * vx - dx * vz, sz = dx * vy - dy * vx;
            let m = Mathf.sqrt(sx * sx + sy * sy + sz * sz) + 0.0001;
            let u = <f32>k / <f32>(n - 1);
            sx = sx / m * w; sy = sy / m * w; sz = sz / m * w;
            if (k > 0) {
                let u0 = <f32>(k - 1) / <f32>(n - 1);
                if (at + 6 > 1200) return at;
                this.rv(at, px, py, pz, u0, -1, r, g, b, a);
                this.rv(at + 1, qx, qy, qz, u0, 1, r, g, b, a);
                this.rv(at + 2, x + sx, y + sy, z + sz, u, 1, r, g, b, a);
                this.rv(at + 3, px, py, pz, u0, -1, r, g, b, a);
                this.rv(at + 4, x + sx, y + sy, z + sz, u, 1, r, g, b, a);
                this.rv(at + 5, x - sx, y - sy, z - sz, u, -1, r, g, b, a);
                at += 6;
            }
            px = x - sx; py = y - sy; pz = z - sz;
            qx = x + sx; qy = y + sy; qz = z + sz;
        }
        return at;
    }
    private rv(i: i32, x: f32, y: f32, z: f32, u: f32, v: f32, r: f32, g: f32, b: f32, a: f32): void {
        let o = i * 9;
        let f = this.rf;
        f[o] = x; f[o + 1] = y; f[o + 2] = z; f[o + 3] = u; f[o + 4] = v;
        f[o + 5] = r; f[o + 6] = g; f[o + 7] = b; f[o + 8] = a;
    }

    // power 0..1 widens and lengthens the trails
    upload(g: Gfx, power: f32): void {
        let na = 0, nm = 0;
        for (let k = 0; k < this.n; k++) {
            let p = this.ps[k];
            let u = p.t / p.life;
            let e = 1 - (1 - u) * (1 - u);
            let s = lerp(p.s0, p.s1, e);
            let f = p.mix ? this.f2 : this.f;
            let o = (p.mix ? nm : na) * 16;
            let a = p.a;
            if (p.kind == F_GLOW || p.kind == F_STREAK || p.kind == F_TWINKLE || p.kind == F_STAR || p.kind == F_SEAL) {
                a *= clamp((1 - u) * 2.2, 0, 1);
            }
            f[o] = p.x; f[o + 1] = p.y; f[o + 2] = p.z; f[o + 3] = s;
            if (p.align) { f[o + 4] = p.vx; f[o + 5] = p.vy; f[o + 6] = p.vz; }
            else { f[o + 4] = p.ax; f[o + 5] = p.ay; f[o + 6] = p.az; }
            f[o + 7] = p.align ? p.len * (1 - u * 0.7) : p.len;
            f[o + 8] = p.r; f[o + 9] = p.g; f[o + 10] = p.b; f[o + 11] = a;
            f[o + 12] = <f32>p.kind; f[o + 13] = u; f[o + 14] = p.seed; f[o + 15] = <f32>p.o;
            if (p.mix) nm++; else na++;
        }
        for (let k = 0; k < this.nn * 16; k++) this.f[na * 16 + k] = this.now[k];
        na += this.nn; this.nn = 0;
        let ex = g.vf[16], ey = g.vf[17], ez = g.vf[18];
        let r = 0;
        if (power > 0.02) {
            let n = <i32>(14 + 26 * power);
            for (let e = 0; e < 2; e++) {
                r = this.ribbon(r, 0.085 + 0.045 * power, 0x4FDCFF, power, n, e, ex, ey, ez);
            }
        }
        g.nAdd = <u32>na;
        g.nMix = <u32>nm;
        g.nRib = <u32>r;
        if (na > 0) g.addB.update(0, this.raw, 0, <u32>(na * 64));
        if (nm > 0) g.mixB.update(0, this.raw2, 0, <u32>(nm * 64));
        if (r > 0) g.ribB.update(0, this.rr, 0, <u32>(r * 36));
    }

    // ---- recipes ---------------------------------------------------------------------------------
    // dust thrown from (x, y, z) roughly along (dx, dy, dz)
    spray(x: f32, y: f32, z: f32, dx: f32, dy: f32, dz: f32, n: i32, force: f32, size: f32, col: u32 = 0xD8C49C): void {
        for (let k = 0; k < n; k++) {
            let v = force * rnd(0.35, 1);
            let p = this.add(F_DUST, O_FACE, true, x + rnd(-0.12, 0.12), y + rnd(0, 0.1), z + rnd(-0.25, 0.25), size * rnd(0.3, 0.6), size * rnd(1.2, 2.4),
                rnd(0.4, 0.95), col, 0.50);
            p.vx = dx * v + rnd(-1, 1) * force * 0.22; p.vy = dy * v + rnd(0, 1) * force * 0.25; p.vz = dz * v + rnd(-1, 1) * force * 0.22;
            p.grav = 1.5; p.drag = 2.2; p.spin = rnd(-2, 2);
        }
    }
    // grit
    drops(x: f32, y: f32, z: f32, n: i32, force: f32): void {
        for (let k = 0; k < n; k++) {
            let a = rnd(0, TAU);
            let p = this.add(F_PAPER, O_FACE, true, x, y, z, rnd(0.03, 0.06), 0.03, rnd(0.4, 0.8), k % 2 == 0 ? 0x6B5A40 : 0x7FA84A);
            p.vx = Mathf.cos(a) * force * rnd(0.2, 1); p.vz = Mathf.sin(a) * force * rnd(0.2, 1); p.vy = force * rnd(0.3, 1.1); p.grav = 13; p.spin = rnd(-9, 9);
        }
    }
    thump(x: f32, y: f32, z: f32, big: f32): void {
        this.spray(x, y + 0.1, z, 0, 0.5, 0, <i32>(14 * big), 5 * big, 0.55 * big);
        this.drops(x, y + 0.1, z, <i32>(16 * big), 5 * big);
    }
    // a leaf let go by the trees
    leaf(x: f32, y: f32, z: f32, col: u32): void {
        let p = this.add(F_PAPER, O_FACE, true, x, y, z, rnd(0.05, 0.10), 0.07, rnd(2.5, 4.5), col);
        p.vx = rnd(-0.9, 0.5); p.vy = rnd(-1.1, -0.5); p.vz = rnd(-0.4, 0.4); p.spin = rnd(-2.5, 2.5);
    }
    firefly(x: f32, y: f32, z: f32): void {
        let p = this.add(F_GLOW, O_FACE, false, x, y, z, 0.05, 0.16, rnd(1.2, 2.6), 0xD8FF6A, 0.9);
        p.vx = rnd(-0.5, 0.5); p.vy = rnd(-0.1, 0.3); p.vz = rnd(-0.5, 0.5);
    }
    // these keep pace with whoever picked it up, moving at v
    // a star taken: a ring, and little stars tumbling away
    grab(x: f32, y: f32, z: f32, v: f32): void {
        let from = this.n;
        this.add(F_GLOW, O_FACE, false, x, y, z, 0.5, 1.0, 0.35, 0xFFD27A, 0.7);
        this.add(F_RING, O_FACE, false, x, y, z, 0.15, 0.85, 0.32, 0xFFE9A8, 0.9);
        for (let k = 0; k < 6; k++) {
            let a = <f32>k * TAU / 6 + rnd(-0.3, 0.3), p = this.add(F_STAR, O_FACE, false, x, y, z, rnd(0.13, 0.20), 0.05, rnd(0.45, 0.70), 0xFFC83A);
            p.vx = Mathf.cos(a) * 2.6; p.vy = Mathf.sin(a) * 2.6 + 1.0; p.drag = 2; p.grav = 5; p.ax = 0;
        }
        for (let k = from; k < this.n; k++) this.ps[k].vz -= v;
    }
    // a shoulder into a shoulder, as in a comic: a burst where they met, puffs from the wheels, stars. way: where the lighter things fly
    bam(x: f32, y: f32, z: f32, way: f32, big: f32, v: f32): void {
        let from = this.n;
        for (let k = 0; k < 6; k++) {
            let p = this.add(F_PUFF, O_FACE, true, x + rnd(-0.25, 0.25), y - 0.75 + rnd(0, 0.15), z + rnd(-0.1, 0.4), rnd(0.09, 0.15) * big, 0.04 * big, rnd(0.40, 0.60), 0xFFE9CC);
            p.vx = rnd(-2.2, 2.2); p.vy = rnd(1.0, 2.4); p.vz = rnd(-0.6, 0.5); p.grav = 7; p.drag = 1; p.spin = rnd(-8, 8);
        }
        let b = this.add(F_BAM, O_FACE, true, x, y, z + 0.35, 0.42 * big, 0.88 * big, 0.40, 0xFF5A32); b.ax = rnd(-0.3, 0.3);
        for (let k = 0; k < 8; k++) {
            let p = this.add(F_INK, O_FACE, true, x, y + 0.1, z + 0.3, rnd(0.11, 0.17) * big, 0.05 * big, rnd(0.50, 0.80), k % 2 == 0 ? 0xFFD23A : 0x4FE0E0);
            p.vx = rnd(-2.4, 2.4) + way * 0.8; p.vy = rnd(1.8, 3.6); p.vz = rnd(-0.5, 1); p.grav = 8; p.drag = 0.6; p.spin = rnd(-7, 7);
        }
        for (let k = from; k < this.n; k++) this.ps[k].vz -= v;
    }
    pick(x: f32, y: f32, z: f32, col: u32, v: f32): void {
        let from = this.n;
        this.add(F_SHELL, O_FACE, false, x, y, z, 1.25, 1.25, 0.62, col).ax = 0;
        this.add(F_GLOW, O_FACE, false, x, y, z, 0.5, 1.1, 0.40, col, 0.7);
        this.sparks(x, y, z, 12, 4.5, col, 0.30, 0.030);
        for (let k = from; k < this.n; k++) this.ps[k].vz -= v;
    }
    sparks(x: f32, y: f32, z: f32, n: i32, force: f32, col: u32, len: f32 = 0.35, w: f32 = 0.05): void {
        for (let k = 0; k < n; k++) {
            let a = rnd(0, TAU), b = rnd(-0.5, 1.3);
            let v = force * rnd(0.35, 1);
            let p = this.add(F_STREAK, O_AXIS, false, x, y, z, w, w * 0.3, rnd(0.35, 0.8), col);
            p.vx = Mathf.cos(a) * Mathf.cos(b) * v; p.vz = Mathf.sin(a) * Mathf.cos(b) * v; p.vy = Mathf.sin(b) * v;
            p.drag = 3.4; p.grav = 1.2; p.align = true; p.len = len * rnd(0.5, 1.2);
        }
    }
    // a landed trick
    trick(x: f32, y: f32, z: f32, col: u32, big: f32, v: f32): void {
        let from = this.n;
        this.add(F_PULSE, O_FLAT, false, x, y + 0.07, z, 3.4 * big, 3.4 * big, 0.85, 0x4FDCFF);
        this.add(F_SHELL, O_FACE, false, x, y + 0.7, z, 1.9 * big, 1.9 * big, 0.70, col, 0.8).ax = 0;
        this.sparks(x, y + 0.3, z, <i32>(22 * big), 7 * big, 0x8FEBFF, 0.45, 0.035);
        for (let k = from; k < this.n; k++) this.ps[k].vz -= v * 0.9;
    }
    paper(x: f32, y: f32, z: f32, n: i32, force: f32): void {
        let c: Array<u32> = [0x4FDCFF, 0xFFD27A, 0xFFFFFF, 0x9A7BFF, 0x7CFFE0];
        for (let k = 0; k < n; k++) {
            let a = rnd(0, TAU);
            let v = force * rnd(0.2, 1);
            let p = this.add(F_PAPER, O_FACE, false, x, y, z, rnd(0.035, 0.07), 0.03, rnd(1.6, 3.6), c[k % 5], 0.9);
            p.vx = Mathf.cos(a) * v; p.vz = Mathf.sin(a) * v * 0.7; p.vy = rnd(0.5, 1.1) * force * 1.1;
            p.grav = 5.5; p.drag = 1.7; p.spin = rnd(-6, 6);
        }
    }
}
