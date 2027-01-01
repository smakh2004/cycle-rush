// A crash, worked out and not acted: the rider is fifteen points held together by bones, the bike five, and they fall,
// strike the road, slide and roll as they will. When they have come to rest the rider gathers themselves: on to hands
// and knees (or sitting up, if they lie on their back), one foot under them, up, walk to the bike, pick it up, a leg over, and off.
// They are not limp while they fall: `brace()` keeps pulling them towards the shape of somebody who is saving themselves.
//
// Places are u across the road, y above it, d metres on from where it happened. left is -u.
import { clamp, hump, iff, lerp, rnd, smooth } from "./util";

export const FALL: f32 = 4.4;     // seconds from the crash to being back on the bike
const REST: f32 = 1.10;           // when they start to get up
const WALK: f32 = 2.05, THERE: f32 = 2.95; // setting out for the bike and reaching it; the clock waits on a longer way
export const OFF: f32 = 3.95, PULL: f32 = 10; // when they roll off, and how hard
export const MOUNT: f32 = 0.30;   // the last of it: swinging on to the saddle
export const HL: i32 = 0, HR: i32 = 1, SL: i32 = 2, SR: i32 = 3, HEAD: i32 = 4, EL: i32 = 5, ER: i32 = 6, WL: i32 = 7, WR: i32 = 8;
export const KL: i32 = 9, KR: i32 = 10, AL: i32 = 11, AR: i32 = 12, TL: i32 = 13, TR: i32 = 14;
export const BR: i32 = 15, BF: i32 = 16, BT: i32 = 17, B1: i32 = 18, B2: i32 = 19; // the wheels, the saddle, the ends of the bars
export const POINTS: i32 = 20;

// poses: left, up, forward of each of the fifteen
const RIDING: StaticArray<f32> = [0.085, 1.02, -0.20, -0.085, 1.02, -0.20, 0.118, 1.28, 0.14, -0.118, 1.28, 0.14, 0, 1.42, 0.24, 0.22, 1.05, 0.22, -0.22, 1.05, 0.22, 0.20, 0.90, 0.40, -0.20, 0.90, 0.40,
    0.11, 0.72, 0.10, -0.11, 0.84, 0.12, 0.13, 0.32, 0.00, -0.13, 0.52, -0.06, 0.13, 0.26, 0.16, -0.13, 0.46, 0.10];
const FOURS: StaticArray<f32> = [0.085, 0.50, -0.18, -0.085, 0.50, -0.18, 0.118, 0.54, 0.25, -0.118, 0.54, 0.25, 0, 0.58, 0.42, 0.20, 0.30, 0.20, -0.20, 0.30, 0.20, 0.17, 0.06, 0.28, -0.17, 0.06, 0.28,
    0.12, 0.08, -0.16, -0.12, 0.08, -0.16, 0.12, 0.10, -0.57, -0.12, 0.10, -0.57, 0.12, 0.05, -0.73, -0.12, 0.05, -0.73];
const SITTING: StaticArray<f32> = [0.085, 0.13, 0, -0.085, 0.13, 0, 0.118, 0.54, -0.14, -0.118, 0.54, -0.14, 0, 0.70, -0.12, 0.24, 0.32, -0.24, -0.24, 0.32, -0.24, 0.22, 0.07, -0.24, -0.22, 0.07, -0.24,
    0.13, 0.44, 0.30, -0.13, 0.40, 0.33, 0.13, 0.10, 0.50, -0.13, 0.10, 0.60, 0.13, 0.05, 0.66, -0.13, 0.05, 0.76];
const KNEEL: StaticArray<f32> = [0.085, 0.52, -0.08, -0.085, 0.50, -0.08, 0.118, 0.92, 0.08, -0.118, 0.90, 0.08, 0, 1.04, 0.16, 0.26, 0.72, 0.12, -0.25, 0.68, 0.02, 0.14, 0.58, 0.28, -0.24, 0.45, 0.10,
    0.13, 0.50, 0.30, -0.11, 0.08, -0.06, 0.12, 0.10, 0.22, -0.11, 0.11, -0.46, 0.12, 0.05, 0.38, -0.11, 0.04, -0.60];
const STANDING: StaticArray<f32> = [0.085, 0.92, 0, -0.085, 0.92, 0, 0.118, 1.34, 0.07, -0.118, 1.34, 0.07, 0, 1.47, 0.13, 0.20, 1.10, 0.06, -0.22, 1.12, 0.12, 0.14, 0.94, 0.22, -0.30, 0.96, 0.30,
    0.10, 0.51, 0.05, -0.10, 0.51, 0.05, 0.12, 0.10, -0.03, -0.11, 0.10, 0.03, 0.13, 0.05, 0.13, -0.12, 0.05, 0.19];
// bent down with both hands out to something lying on the right
const STOOP: StaticArray<f32> = [0.085, 0.66, -0.20, -0.085, 0.66, -0.20, 0.10, 0.92, 0.14, -0.12, 0.88, 0.16, -0.03, 0.98, 0.30, 0.04, 0.70, 0.24, -0.30, 0.66, 0.16, -0.12, 0.50, 0.30, -0.42, 0.46, 0.10,
    0.12, 0.42, 0.14, -0.12, 0.42, 0.14, 0.12, 0.10, -0.08, -0.12, 0.10, -0.08, 0.13, 0.05, 0.08, -0.13, 0.05, 0.08];
// falling: knees drawn up, arms out to meet the road, chin in; from between the hips
const BRACE: StaticArray<f32> = [0.085, 0, 0, -0.085, 0, 0, 0.118, 0.42, 0.12, -0.118, 0.42, 0.12, 0, 0.57, 0.20, 0.24, 0.24, 0.26, -0.24, 0.24, 0.26, 0.20, 0.22, 0.47, -0.20, 0.22, 0.47,
    0.13, -0.28, 0.32, -0.13, -0.26, 0.33, 0.13, -0.56, 0.02, -0.13, -0.52, 0.00, 0.13, -0.63, 0.16, -0.13, -0.59, 0.14];
const UPRIGHT: StaticArray<f32> = [0, 0.345, -0.396, 0, 0.345, 0.493, 0, 0.97, -0.23, 0.18, 0.85, 0.36, -0.18, 0.85, 0.36];
// bones: from, to, metres, and what kind: 0 just that long, 1 at least, 2 at most
const JOINTS: StaticArray<f32> = [
    0, 1, 0.170, 0, 2, 3, 0.236, 0, 0, 2, 0.437, 0, 1, 3, 0.437, 0, 0, 3, 0.481, 0, 1, 2, 0.481, 0, 2, 4, 0.182, 0, 3, 4, 0.182, 0, 0, 4, 0.50, 1, 1, 4, 0.50, 1,
    2, 5, 0.255, 0, 5, 7, 0.238, 0, 3, 6, 0.255, 0, 6, 8, 0.238, 0, 2, 7, 0.17, 1, 3, 8, 0.17, 1, 4, 7, 0.25, 1, 4, 8, 0.25, 1, 0, 7, 0.19, 1, 1, 8, 0.19, 1, 4, 5, 0.23, 1, 4, 6, 0.23, 1, 4, 9, 0.24, 1, 4, 10, 0.24, 1,
    0, 9, 0.430, 0, 9, 11, 0.420, 0, 1, 10, 0.430, 0, 10, 12, 0.420, 0, 0, 11, 0.30, 1, 1, 12, 0.30, 1, 2, 9, 0.24, 1, 3, 10, 0.24, 1, 9, 10, 0.13, 1, 11, 12, 0.13, 1,
    11, 13, 0.168, 0, 12, 14, 0.168, 0, 9, 13, 0.38, 1, 10, 14, 0.38, 1, 9, 13, 0.50, 2, 10, 14, 0.50, 2, 0, 12, 0.90, 2, 1, 11, 0.90, 2];
const ROUND: StaticArray<f32> = [0.12, 0.12, 0.11, 0.11, 0.135, 0.055, 0.055, 0.045, 0.045, 0.075, 0.075, 0.085, 0.085, 0.04, 0.04, 0, 0, 0.06, 0.03, 0.03];

export class Rag {
    on: bool = false; t: f32 = 0; p0: f32 = 0; hit: f32 = 0; hu: f32 = 0; hd: f32 = 0;
    x: StaticArray<f32> = new StaticArray<f32>(60);
    private v: StaticArray<f32> = new StaticArray<f32>(60);
    private was: StaticArray<f32> = new StaticArray<f32>(60);
    private lie: StaticArray<f32> = new StaticArray<f32>(60); // how they lay when it was over
    private frame: StaticArray<f32> = new StaticArray<f32>(25);
    private back: bool = false; private yaw: f32 = 0; private down: bool = false;
    private side: f32 = 1; private f0: f32 = 0; private f1: f32 = 0; private f2: f32 = 1;
    // where the body is, and where the bike will be stood up
    u: f32 = 0; d: f32 = 0; private bu: f32 = 0; private bd: f32 = 0;

    // v how fast they were going, up how hard they are thrown up, flip how far over they already were, high above the road
    posts: Array<f32> = [];   // what stands about here: u, metres ahead, how thick, how high
    wall: f32 = 6.2;          // the shop fronts
    start(prog: f32, u: f32, v: f32, up: f32, flip: f32, lean: f32, high: f32): void {
        this.on = true; this.t = 0; this.p0 = prog; this.down = false; this.hit = 0; this.u = u; this.d = 0;
        let co = Mathf.cos(flip), si = Mathf.sin(flip), side: f32 = lean > 0.10 ? 1 : (lean < -0.10 ? -1 : (u > 0 ? -1 : 1)); // over on the side they lean to, or the one with more road
        this.side = side;
        let go = clamp(v * 0.46, 2.4, 5.6), over: f32 = 0, roll = side * rnd(1.6, 2.2), over2 = rnd(0.0, 0.4), roll2 = side * rnd(2.4, 3.0), apart = -side * rnd(0.35, 0.55);
        for (let k = 0; k < POINTS; k++) {
            let man = k < 15, j = man ? k : k - 15, b = man ? RIDING : UPRIGHT, l = b[j * 3], y = b[j * 3 + 1] - 0.85, f = b[j * 3 + 2];
            let y1 = y * co + f * si, f1 = f * co - y * si, w = man ? over : over2, r = man ? roll : roll2, o = k * 3;
            this.x[o] = u - l; this.x[o + 1] = y1 + 0.85 + high; this.x[o + 2] = f1;
            this.v[o] = r * y1 + (man ? -apart * 1.5 : apart) as f32; this.v[o + 1] = up * (man ? 1 : 0.4) as f32 - w * f1 + r * l; this.v[o + 2] = go * (man ? 1 : 0.92) as f32 + w * y1;
        }
        let n = 0;
        for (let a = 0; a < 5; a++) for (let c = a + 1; c < 5; c++) { let x = UPRIGHT[a * 3] - UPRIGHT[c * 3], y = UPRIGHT[a * 3 + 1] - UPRIGHT[c * 3 + 1], z = UPRIGHT[a * 3 + 2] - UPRIGHT[c * 3 + 2]; this.frame[n++] = Mathf.sqrt(x * x + y * y + z * z); }
    }
    // holds a and b at length l; kind as in JOINTS, k how firmly
    private hold(a: i32, b: i32, l: f32, kind: i32, k: f32): void {
        let x = this.x, i = a * 3, j = b * 3, dx = x[j] - x[i], dy = x[j + 1] - x[i + 1], dz = x[j + 2] - x[i + 2], n = Mathf.sqrt(dx * dx + dy * dy + dz * dz) + 0.00001;
        if (kind == 1 && n > l || kind == 2 && n < l) return;
        let q = (n - l) / n * 0.5 * k; dx *= q; dy *= q; dz *= q;
        x[i] += dx; x[i + 1] += dy; x[i + 2] += dz; x[j] -= dx; x[j + 1] -= dy; x[j + 2] -= dz;
    }
    private mid(a: i32, b: i32, c: i32): f32 { return (this.x[a * 3 + c] + this.x[b * 3 + c]) * 0.5; }
    // which way the chest faces
    private facing(): void {
        let x = this.x, ux = this.mid(SL, SR, 0) - this.mid(HL, HR, 0), uy = this.mid(SL, SR, 1) - this.mid(HL, HR, 1), uz = this.mid(SL, SR, 2) - this.mid(HL, HR, 2);
        let lx = x[HL * 3] + x[SL * 3] - x[HR * 3] - x[SR * 3], ly = x[HL * 3 + 1] + x[SL * 3 + 1] - x[HR * 3 + 1] - x[SR * 3 + 1], lz = x[HL * 3 + 2] + x[SL * 3 + 2] - x[HR * 3 + 2] - x[SR * 3 + 2];
        let a = uy * lz - uz * ly, b = uz * lx - ux * lz, c = ux * ly - uy * lx, n = Mathf.sqrt(a * a + b * b + c * c) + 0.00001;
        this.f0 = a / n; this.f1 = b / n; this.f2 = c / n;
    }
    // knees and elbows bend one way only: j lies on the side s of the line from a to b
    private bends(a: i32, j: i32, b: i32, s: f32): void {
        let x = this.x, c = ((x[j * 3] - this.mid(a, b, 0)) * this.f0 + (x[j * 3 + 1] - this.mid(a, b, 1)) * this.f1 + (x[j * 3 + 2] - this.mid(a, b, 2)) * this.f2) * s;
        if (c > 0.02) return;
        let q = (0.02 - c) * s * 0.5, f0 = this.f0 * q, f1 = this.f1 * q, f2 = this.f2 * q;
        x[j * 3] += f0; x[j * 3 + 1] += f1; x[j * 3 + 2] += f2;
        x[a * 3] -= f0 * 0.5; x[a * 3 + 1] -= f1 * 0.5; x[a * 3 + 2] -= f2 * 0.5; x[b * 3] -= f0 * 0.5; x[b * 3 + 1] -= f1 * 0.5; x[b * 3 + 2] -= f2 * 0.5;
    }
    private bones(n: i32, bike: bool): void {
        for (let i = 0; i < n; i++) {
            for (let k = 0; k < JOINTS.length; k += 4) this.hold(<i32>JOINTS[k], <i32>JOINTS[k + 1], JOINTS[k + 2], <i32>JOINTS[k + 3], 1);
            if (!bike) continue;
            let m = 0;
            for (let a = 0; a < 5; a++) for (let c = a + 1; c < 5; c++) this.hold(15 + a, 15 + c, this.frame[m++], 0, 1);
        }
    }
    // muscles: the whole body drawn towards BRACE, laid along the trunk as it is; and while they are going down, turned the way
    // a rider turns who means to land on hip and forearm: over to the side, chest to the front, never on the head.
    // was moves too, so that none of this adds speed
    private brace(m: f32): void {
        let x = this.x, was = this.was;
        let ux = this.mid(SL, SR, 0) - this.mid(HL, HR, 0), uy = this.mid(SL, SR, 1) - this.mid(HL, HR, 1), uz = this.mid(SL, SR, 2) - this.mid(HL, HR, 2);
        let l = Mathf.sqrt(ux * ux + uy * uy + uz * uz) + 0.00001, f0 = this.f0, f1 = this.f1, f2 = this.f2, c: f32 = 0.9615, s: f32 = 0.2747;
        ux /= l; uy /= l; uz /= l;
        // BRACE leans forward by as much as its shoulders do: v up, g forward
        let vx = ux * c - f0 * s, vy = uy * c - f1 * s, vz = uz * c - f2 * s, gx = f0 * c + ux * s, gy = f1 * c + uy * s, gz = f2 * c + uz * s;
        let w = 0.55 * (1 - smooth(0.62, 0.95, this.t)) as f32, a0 = 1.38 * smooth(-0.08, 0.48, this.t) as f32;
        vx = lerp(vx, this.side * Mathf.sin(a0), w); vy = lerp(vy, Mathf.cos(a0), w); vz = lerp(vz, 0.18, w);
        gx = lerp(gx, 0, w); gy = lerp(gy, -0.12, w); gz = lerp(gz, 1, w);
        l = Mathf.sqrt(vx * vx + vy * vy + vz * vz) + 0.00001; vx /= l; vy /= l; vz /= l;
        l = gx * vx + gy * vy + gz * vz; gx -= vx * l; gy -= vy * l; gz -= vz * l;
        l = Mathf.sqrt(gx * gx + gy * gy + gz * gz) + 0.00001; gx /= l; gy /= l; gz /= l;
        let lx = vy * gz - vz * gy, ly = vz * gx - vx * gz, lz = vx * gy - vy * gx, cx: f32 = 0, cy: f32 = 0, cz: f32 = 0, by: f32 = 0, bz: f32 = 0;
        for (let k = 0; k < 15; k++) { let o = k * 3; cx += x[o]; cy += x[o + 1]; cz += x[o + 2]; by += BRACE[o + 1]; bz += BRACE[o + 2]; }
        cx /= 15; cy /= 15; cz /= 15; by /= 15; bz /= 15;
        // once down they let go
        m *= lerp(1, 0.25, smooth(0.75, 1.05, this.t));
        for (let k = 0; k < 15; k++) {
            let o = k * 3, a = BRACE[o], b = BRACE[o + 1] - by, d = BRACE[o + 2] - bz;
            let dx = (cx - lx * a + vx * b + gx * d - x[o]) * m, dy = (cy - ly * a + vy * b + gy * d - x[o + 1]) * m, dz = (cz - lz * a + vz * b + gz * d - x[o + 2]) * m;
            x[o] += dx; x[o + 1] += dy; x[o + 2] += dz; was[o] += dx; was[o + 1] += dy; was[o + 2] += dz;
        }
    }
    private fall(h: f32): void {
        let x = this.x, v = this.v, was = this.was;
        for (let k = 0; k < 60; k++) { if (k % 3 == 1) v[k] -= 9.81 * h; was[k] = x[k]; x[k] += v[k] * h; }
        this.facing(); this.brace(clamp(h * 11, 0, 0.3));
        // a wheel stands as high as it is round, and lies as flat as it is thick
        let ly = (x[B1 * 3 + 1] - x[B2 * 3 + 1]) / 0.36, wheel = 0.045 + 0.30 * Mathf.sqrt(Mathf.max(0, 1 - ly * ly));
        let part: f32 = 0.27 * smooth(0.18, 0.55, this.t);
        for (let i = 0; i < 7; i++) {
            this.bones(1, true);
            // the bike lies beside them, not in them
            if (part > 0) for (let a = BR; a <= BT; a++) for (let c = 0; c < 6; c++) this.hold(a, c < 4 ? c : KL + c - 4, part, 1, 0.12);
            this.bends(HL, KL, AL, 1); this.bends(HR, KR, AR, 1); this.bends(SL, EL, WL, -1); this.bends(SR, ER, WR, -1);
            for (let k = 0; k < POINTS; k++) {
                let o = k * 3, r = k == BR || k == BF ? wheel : ROUND[k], deep = r - x[o + 1];
                x[o] = clamp(x[o], -this.wall, this.wall);
                // round what stands in the way, not through it
                for (let j = 0; j < this.posts.length; j += 4) {
                    if (x[o + 1] > this.posts[j + 3]) continue;
                    let a = x[o] - this.posts[j], c = x[o + 2] - this.posts[j + 1], l = Mathf.sqrt(a * a + c * c) + 0.0001, in_ = this.posts[j + 2] + 0.06 - l;
                    if (in_ <= 0) continue;
                    a /= l; c /= l; x[o] += a * in_; x[o + 2] += c * in_;
                    let q = (x[o] - was[o]) * a + (x[o + 2] - was[o + 2]) * c; was[o] += a * q; was[o + 2] += c * q;
                }
                if (deep <= 0) continue;
                // where it was deeper than it may be to begin with (a wheel that has just been turned on edge), that is put right,
                // not paid back as speed: this is what used to throw bikes over the roofs
                x[o + 1] = r; was[o + 1] = Mathf.max(was[o + 1], Mathf.min(r, was[o + 1] + deep));
                // rubbing: as much as the road pushes back, and no more
                let a = x[o] - was[o], c = x[o + 2] - was[o + 2], n = Mathf.sqrt(a * a + c * c) + 0.000001, q = Mathf.min(1, deep * iff(k < 15, 0.80, 0.75) / n);
                x[o] -= a * q; x[o + 2] -= c * q;
            }
        }
        for (let k = 0; k < POINTS; k++) {
            let o = k * 3, fell = v[o + 1];
            for (let c = 0; c < 3; c++) v[o + c] = (x[o + c] - was[o + c]) / h * 0.9985;
            if (fell < -1.2 && v[o + 1] > fell * 0.3) {
                v[o + 1] = Mathf.max(v[o + 1], -fell * iff(k < 15, 0.05, 0.16));
                if (-fell > this.hit) { this.hit = -fell; this.hu = x[o]; this.hd = x[o + 2]; }
            }
        }
        // nothing leaves the road faster than somebody could fall off it, and the bike stays within reach
        let b0: f32 = 0, b2: f32 = 0, c0: f32 = 0, c2: f32 = 0;
        for (let k = 15; k < POINTS; k++) { b0 += v[k * 3] / 5; b2 += v[k * 3 + 2] / 5; c0 += x[k * 3] / 5; c2 += x[k * 3 + 2] / 5; }
        let e0 = c0 - this.mid(HL, HR, 0), e2 = c2 - this.mid(HL, HR, 2), away = Mathf.sqrt(e0 * e0 + e2 * e2) + 0.0001, run = (b0 * e0 + b2 * e2) / away, hold = smooth(0.8, 1.4, away) * Mathf.max(0, run - 0.2) * 0.12;
        for (let k = 0; k < POINTS; k++) {
            let o = k * 3; v[o + 1] = clamp(v[o + 1], -9, iff(k < 15, 1.9, lerp(1.9, 0.0, smooth(0.35, 0.7, this.t)))); if (k >= 15) v[o + 1] -= (7 + 45 * smooth(0.45, 0.8, x[o + 1])) * h * smooth(0.4, 0.8, this.t); // nor does it stand there on its nose
            if (k >= 15) { v[o] -= e0 / away * hold; v[o + 2] -= e2 / away * hold; }
        }
        // held together, the body swings its limbs about but little
        let m0: f32 = 0, m1: f32 = 0, m2: f32 = 0;
        for (let k = 0; k < 15; k++) { m0 += v[k * 3]; m1 += v[k * 3 + 1]; m2 += v[k * 3 + 2]; }
        m0 /= 15; m1 /= 15; m2 /= 15;
        for (let k = 0; k < 15; k++) { let o = k * 3; v[o] = lerp(v[o], m0, 0.05); v[o + 1] = lerp(v[o + 1], m1, 0.03); v[o + 2] = lerp(v[o + 2], m2, 0.05); }
    }
    step(dt: f32): void {
        // the walk takes as long as it is far, at a good pace
        let rate: f32 = 1;
        if (this.t > WALK && this.t < THERE) rate = (THERE - WALK) / clamp(this.far / 1.50, 0.5, 2.8);
        this.t += dt * rate; this.hit = 0;
        if (this.t < REST) {
            let n = <i32>Mathf.ceil(dt / 0.0085), h = dt / <f32>Mathf.max(1, <f32>n);
            for (let k = 0; k < n; k++) this.fall(h);
        } else {
            if (!this.down) this.settle();
            this.rise();
        }
        this.u = this.mid(HL, HR, 0); this.d = this.mid(HL, HR, 2);
        if (this.down) { let q = smooth(2.95, 4.05, this.t); this.u = lerp(this.u, this.bu, q); this.d = lerp(this.d, this.bd + this.push(), q); }
    }
    lim: f32 = 4.4; // how far out it can be stood up
    private l0: f32 = 0; private l1: f32 = 0; private l2: f32 = 0; private yaw0: f32 = 0; private pit0: f32 = 0; private rol0: f32 = 0; // how the bike lies: its middle and its three turns
    private far: f32 = 0; // from where they get up to the bike
    private settle(): void {
        this.down = true; this.facing();
        for (let k = 0; k < 60; k++) this.lie[k] = this.x[k];
        this.back = this.f1 > 0.1;
        let a = this.mid(SL, SR, 0) - this.mid(HL, HR, 0), c = this.mid(SL, SR, 2) - this.mid(HL, HR, 2);
        this.yaw = this.back ? Mathf.atan2(-a, -c) : Mathf.atan2(a, c);
        this.bu = clamp(this.mid(BR, BF, 0), -this.lim, this.lim); this.bd = this.mid(BR, BF, 2) - 0.05;
        this.hu = this.mid(HL, HR, 0); this.hd = this.mid(HL, HR, 2);
        let du = this.bu - 0.44 - this.hu, dd = this.bd - 0.02 - this.hd; this.far = Mathf.sqrt(du * du + dd * dd);
        let x = this.x, f0 = x[BF * 3] - x[BR * 3], f1 = x[BF * 3 + 1] - x[BR * 3 + 1], f2 = x[BF * 3 + 2] - x[BR * 3 + 2], q0 = x[B1 * 3] - x[B2 * 3], q1 = x[B1 * 3 + 1] - x[B2 * 3 + 1], q2 = x[B1 * 3 + 2] - x[B2 * 3 + 2];
        this.l0 = this.mid(BR, BF, 0); this.l1 = this.mid(BR, BF, 1); this.l2 = this.mid(BR, BF, 2);
        let flat = Mathf.sqrt(f0 * f0 + f2 * f2) + 0.00001; this.yaw0 = Mathf.atan2(f0, f2); this.pit0 = Mathf.atan2(f1, flat);
        // the bars against the way they would point if it stood: left, and up
        let lx = -f2 / flat, lz = f0 / flat, n = flat * flat + f1 * f1, ux = -f0 * f1 / flat, uy = flat, uz = -f2 * f1 / flat; n = Mathf.sqrt(n);
        this.rol0 = Mathf.atan2((q0 * ux + q1 * uy + q2 * uz) / n, q0 * lx + q2 * lz);
    }
    // rolling off once they are up
    private push(): f32 { let q = Mathf.max(0, this.t - OFF); return 0.5 * PULL * q * q; }
    private gait: StaticArray<f32> = new StaticArray<f32>(45);
    // somebody out for a walk, not after a fall: the fifteen points as left, up, forward of where they are, into o
    // l and r: how much further out the arms hang, clear of a bag or a great jacket
    walk(s: f32, len: f32, l0: f32, r0: f32, o: StaticArray<f32>): void {
        this.stroll(s, len, 1);
        for (let k = 0; k < 45; k++) this.x[k] = this.gait[k];
        this.x[EL * 3] += l0 * 0.6; this.x[WL * 3] += l0; this.x[(EL + 1) * 3] -= r0 * 0.6; this.x[(WL + 1) * 3] -= r0;
        this.bones(6, false);
        let x = this.x, h = HEAD * 3, l = SL * 3, r = SR * 3;
        x[h] = (x[l] + x[r]) / 2; x[h + 1] = (x[l + 1] + x[r + 1]) / 2 + 0.135; x[h + 2] = (x[l + 2] + x[r + 2]) / 2 + 0.03;
        for (let k = 0; k < 15; k++) if (x[k * 3 + 1] < ROUND[k] * 0.9) x[k * 3 + 1] = ROUND[k] * 0.9;
        for (let k = 0; k < 45; k++) o[k] = x[k];
    }
    // Walking. s counts steps, len is how long one is, k how much of a walk it is (0 standing). Each leg goes through a whole
    // stride: set down on the heel, flat while the body passes over it, rolled up on to the ball, swung through. What is on the
    // ground stays where it was put. Hips turn with the leading leg, shoulders and arms the other way.
    private stroll(s: f32, len: f32, k: f32): void {
        const PI2: f32 = 6.2831853, ON: f32 = 0.58, AHEAD: f32 = 0.52; // the share of a stride a foot is down, and how far in front it lands
        let g = this.gait, ph = (s * 0.5 + 0.29) % 1, c0 = Mathf.cos(PI2 * ph) * k, big = clamp(len / 0.8, 0.4, 1.15);
        for (let i = 0; i < 45; i++) g[i] = STANDING[i];
        // over the leg that carries; highest in the middle of a step, lowest with both feet down
        let sway = 0.030 * Mathf.cos(PI2 * (ph - 0.29)) * k, y0 = (-0.047 * big - 0.017 * big * Mathf.cos(2 * PI2 * (ph - 0.04))) * k, lean: f32 = 0.055 * k;
        for (let i = 0; i <= HEAD; i++) { g[i * 3] += sway * iff(i < 2, 1, 0.75); g[i * 3 + 1] += y0; g[i * 3 + 2] += (STANDING[i * 3 + 1] - 0.92) * lean; }
        let drop = 0.011 * Mathf.cos(PI2 * (ph - 0.29)) * k, tw = 0.024 * c0 * big, sh0 = 0.036 * c0 * big;
        g[HL * 3 + 1] += drop; g[HR * 3 + 1] -= drop; g[HL * 3 + 2] += tw; g[HR * 3 + 2] -= tw;
        g[SL * 3 + 1] -= drop * 0.7; g[SR * 3 + 1] += drop * 0.7; g[SL * 3 + 2] -= sh0; g[SR * 3 + 2] += sh0;
        for (let e = 0; e < 2; e++) {
            let side: f32 = e == 0 ? 1 : -1, h = (HL + e) * 3, q = (ph + iff(e == 0, 0, 0.5)) % 1, hx = g[h], hy = g[h + 1], hz = g[h + 2], rest: f32 = e == 0 ? -0.02 : 0.02;
            // how far the heel is up: under 0 it is the toes that are
            let up: f32 = 0, fz: f32 = 0, fy: f32 = 0.10;
            if (q < ON) {
                let r = 0.86 * big * smooth(0.36, ON + 0.06, q); up = r - 0.30 * (1 - smooth(0, 0.11, q));
                // round the ball of the foot, which does not move
                fz = AHEAD * len - 2 * len * q + 0.155 - 0.155 * Mathf.cos(r) + 0.05 * Mathf.sin(r); fy = 0.05 + 0.155 * Mathf.sin(r) + 0.05 * Mathf.cos(r);
            } else {
                let t = (q - ON) / (1 - ON), r = 0.86 * big * smooth(0.36, ON + 0.06, ON), z0 = AHEAD * len - 2 * len * ON + 0.155 - 0.155 * Mathf.cos(r) + 0.05 * Mathf.sin(r), y1 = 0.05 + 0.155 * Mathf.sin(r) + 0.05 * Mathf.cos(r);
                // it leaves and lands at the pace of the ground
                let t2 = t * t, t3 = t2 * t, z1 = AHEAD * len, m = -2 * len * (1 - ON);
                fz = (2 * t3 - 3 * t2 + 1) * z0 + (t3 - 2 * t2 + t) * m + (3 * t2 - 2 * t3) * z1 + (t3 - t2) * m;
                fy = lerp(y1, 0.10, smooth(0, 0.75, t)) + 0.050 * big * Mathf.sin(t * 3.14159265); up = lerp(r, -0.30, smooth(0, 0.85, t));
            }
            fz = lerp(rest, fz, k); fy = lerp(0.10, fy, k); up *= k;
            let dy = fy - hy, dz = fz - hz, m = Mathf.sqrt(dy * dy + dz * dz), l = Mathf.min(0.844, m); dy *= l / m; dz *= l / m;
            let thigh: f32 = 0.1849, shin: f32 = 0.1764, b: f32 = (thigh - shin + l * l) / (2 * l), t: f32 = Mathf.sqrt(Mathf.max(0, thigh - b * b));
            this.put(KL + e, hx * 0.55 + side * 0.040, hy + dy / l * b + this.kneeY(dy / l, dz / l, t), hz + dz / l * b + this.kneeZ(dy / l, dz / l, t));
            this.put(AL + e, side * lerp(0.095, 0.070, k), hy + dy, hz + dz);
            let cu = Mathf.cos(up), su = Mathf.sin(up); // the toe from the ankle: 0.155 on, 0.05 down, tipped
            this.put(TL + e, side * lerp(0.110, 0.088, k), hy + dy - 0.05 * cu - 0.155 * su, hz + dz + 0.155 * cu - 0.05 * su);
            // the arm hangs from the shoulder and swings against its leg, the forearm a moment behind, folding as it comes forward
            let w = -Mathf.cos(PI2 * (q - 0.02)) * k * big, late = -Mathf.cos(PI2 * (q - 0.09)) * k * big, sh = (SL + e) * 3;
            let a = -0.05 + 0.40 * w, f = a + 0.20 + 0.10 * k + 0.24 * late, wide = 0.115 + 0.018 * Mathf.abs(w), in_ = 0.05 + 0.10 * Mathf.max(0, late);
            let ex = g[sh] + side * 0.247 * Mathf.sin(wide * 1.6), ey = g[sh + 1] - 0.247 * Mathf.cos(a) * 0.985, ez = g[sh + 2] + 0.247 * Mathf.sin(a);
            this.put(EL + e, ex, ey, ez); this.put(WL + e, ex - side * 0.232 * in_, ey - 0.232 * Mathf.cos(f), ez + 0.232 * Mathf.sin(f));
        }
    }
    private kneeY(dy: f32, dz: f32, t: f32): f32 { return dz * t * iff(dy < 0, 1, -1); }
    private kneeZ(dy: f32, dz: f32, t: f32): f32 { return -dy * t * iff(dy < 0, 1, -1); }
    private put(k: i32, l: f32, y: f32, f: f32): void { let g = this.gait; g[k * 3] = l; g[k * 3 + 1] = y; g[k * 3 + 2] = f; }
    // getting up: from one pose to the next, each reached softly, the bones keeping their lengths on the way
    private rise(): void {
        let t = this.t, x = this.x, first = this.back ? SITTING : FOURS;
        let a = smooth(REST, 1.52, t), b = smooth(1.46, 1.84, t), c = smooth(1.76, 2.20, t), over = smooth(3.52, 4.10, t), go = this.push(), far = this.far;
        // a soft start and stop, even in between
        let q0 = clamp((t - WALK) / (THERE - WALK), 0, 1), walk = q0 < 0.25 ? q0 * q0 * 2.6666667 : (q0 > 0.75 ? 1 - (1 - q0) * (1 - q0) * 2.6666667 : (q0 - 0.125) * 1.3333333) as f32;
        // to the left side of the bike, looking where they walk, then along the road
        let tu = this.bu - 0.44, td = this.bd - 0.02, there = Mathf.atan2(tu - this.hu, td - this.hd) as f32;
        let turn = this.yaw + near_(there * smooth(0.35, 0.8, far) - this.yaw) * smooth(1.70, 2.20, t), yaw = turn + near_(-turn) * smooth(2.68, 3.02, t), si = Mathf.sin(yaw), co = Mathf.cos(yaw);
        let ou = lerp(lerp(this.hu, tu, walk), this.bu, over), od = lerp(this.hd, td, walk) + go;
        // whole steps, as long as legs like them
        let steps = Mathf.max(1, Mathf.ceil(far / 0.92)), pace = smooth(0, 0.16, q0) * (1 - smooth(0.84, 1, q0)) * smooth(0.1, 0.4, far);
        this.stroll(steps * Mathf.min(walk, 0.9999), Mathf.min(far / steps, 0.92), pace);
        let stoop = smooth(2.86, 3.14, t) * (1 - smooth(3.18, 3.56, t)), up = smooth(3.10, 3.58, t), hold = smooth(2.96, 3.14, t);
        // the bike is picked up by the bars and set on its wheels: turned as one piece, never pulled out of shape
        let ya = this.yaw0 * (1 - up), pa = this.pit0 * (1 - up), ra = this.rol0 * (1 - up), cy = Mathf.cos(ya), sy = Mathf.sin(ya), cp = Mathf.cos(pa), sp = Mathf.sin(pa), cr = Mathf.cos(ra), sr = Mathf.sin(ra);
        let fu = sy * cp, fy = sp, fd = cy * cp, hu = -sy * sp, hy = cp, hd0 = -cy * sp, lu = -cy, ld = sy;
        let bl0 = lu * cr + hu * sr, bl1 = hy * sr, bl2 = ld * cr + hd0 * sr, bu0 = hu * cr - lu * sr, bu1 = hy * cr, bu2 = hd0 * cr - ld * sr;
        let mu = lerp(this.l0, this.bu, up), my = lerp(this.l1, UPRIGHT[1], up) + 0.04 * hump(up), md = lerp(this.l2, this.bd + 0.0485, up) + go;
        for (let k = 0; k < 5; k++) {
            let o = (15 + k) * 3, l = UPRIGHT[k * 3], h = UPRIGHT[k * 3 + 1] - UPRIGHT[1], f = UPRIGHT[k * 3 + 2] - 0.0485;
            x[o] = mu + bl0 * l + bu0 * h + fu * f; x[o + 1] = Mathf.max(0.02, my + bl1 * l + bu1 * h + fy * f); x[o + 2] = md + bl2 * l + bu2 * h + fd * f;
        }
        for (let k = 0; k < 15; k++) {
            let o = k * 3, l = lerp(lerp(first[o], KNEEL[o], b), this.gait[o], c), y = lerp(lerp(first[o + 1], KNEEL[o + 1], b), this.gait[o + 1], c), f = lerp(lerp(first[o + 2], KNEEL[o + 2], b), this.gait[o + 2], c);
            l = lerp(l, STOOP[o], stoop); y = lerp(y, STOOP[o + 1], stoop); f = lerp(f, STOOP[o + 2], stoop);
            // into the saddle; the right leg goes up behind and over the back wheel
            let q = over; if (k == AL || k == TL) q = smooth(3.90, 4.22, t); // the left foot stands until the saddle has them
            let right = k == KR || k == AR || k == TR, w = right ? hump(over) : 0 as f32;
            l = lerp(l, RIDING[o], q); y = lerp(y, RIDING[o + 1], q) + w * iff(k == KR, 0.34, 0.80) + hump(over) * iff(right, 0, 0.05); f = lerp(f, RIDING[o + 2], q) - w * iff(k == KR, 0.18, 0.52);
            let u = ou + f * si - l * co, d = od + f * co + l * si;
            x[o] = lerp(this.lie[o], u, a); x[o + 1] = lerp(this.lie[o + 1], y, a) + 0.04 * hump(a); x[o + 2] = lerp(this.lie[o + 2], d, a);
        }
        // left hand to the bars, right hand to the saddle and then to the bars as they get on
        if (hold > 0) for (let e = 0; e < 2; e++) {
            let o = (WL + e) * 3, m = smooth(3.62, 3.95, t);
            for (let c2 = 0; c2 < 3; c2++) { let to = e == 0 ? x[B1 * 3 + c2] : lerp(x[BT * 3 + c2], x[B2 * 3 + c2], m); x[o + c2] = lerp(x[o + c2], to + iff(c2 == 1, 0.045, 0), hold); }
        }
        this.bones(6, false);
        // the head goes with the shoulders, and looks a little down at what the hands do
        let hd = c * (1 - over);
        if (hd > 0) { let o = HEAD * 3, l = SL * 3, r = SR * 3, fw = 0.05 * stoop - 0.035; x[o] = lerp(x[o], (x[l] + x[r]) / 2 + fw * si, hd); x[o + 1] = lerp(x[o + 1], (x[l + 1] + x[r + 1]) / 2 + 0.135, hd); x[o + 2] = lerp(x[o + 2], (x[l + 2] + x[r + 2]) / 2 + fw * co, hd); }
        for (let k = 0; k < 15; k++) if (x[k * 3 + 1] < ROUND[k] * 0.9) x[k * 3 + 1] = ROUND[k] * 0.9;
    }
}
function near_(a: f32): f32 { while (a > 3.14159265) a -= 6.2831853; while (a < -3.14159265) a += 6.2831853; return a; }
