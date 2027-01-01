// Small maths shared by every module. The world is f32: x along the pitch, y up, z towards the camera.
export const PI: f32 = 3.14159265;
export const TAU: f32 = 6.2831853;

export function clamp(v: f32, a: f32, b: f32): f32 { return v < a ? a : (v > b ? b : v); }
export function lerp(a: f32, b: f32, t: f32): f32 { return a + (b - a) * t; }
export function smooth(a: f32, b: f32, v: f32): f32 {
    let t = clamp((v - a) / (b - a), 0, 1);
    return t * t * (3 - 2 * t);
}
// frame-rate independent approach: `rate` is how eagerly a follows b
export function damp(a: f32, b: f32, rate: f32, dt: f32): f32 { return b + (a - b) * Mathf.exp(-rate * dt); }
export function hyp(x: f32, y: f32): f32 { return Mathf.sqrt(x * x + y * y); }
export function rnd(a: f32, b: f32): f32 { return a + (b - a) * <f32>Math.random(); }
export function sgn(v: f32): f32 { return v < 0 ? -1 : 1; }
export function wrapA(a: f32): f32 {
    let r = a;
    while (r > PI) r -= TAU;
    while (r < -PI) r += TAU;
    return r;
}
export function turnTo(a: f32, b: f32, rate: f32, dt: f32): f32 {
    return wrapA(a + wrapA(b - a) * (1 - Mathf.exp(-rate * dt)));
}
// distance from p to the segment a-b, in the ground plane
export function segDist(px: f32, pz: f32, ax: f32, az: f32, bx: f32, bz: f32): f32 {
    let dx = bx - ax;
    let dz = bz - az;
    let l = dx * dx + dz * dz;
    let t: f32 = l > 0.0001 ? clamp(((px - ax) * dx + (pz - az) * dz) / l, 0, 1) : 0;
    return hyp(px - ax - dx * t, pz - az - dz * t);
}
// a hump: 0 at both ends, 1 in the middle
export function hump(t: f32): f32 { return t <= 0 || t >= 1 ? 0 : Mathf.sin(t * PI); }
export function backOut(t: f32): f32 {
    let k = clamp(t, 0, 1) - 1;
    return k * k * (2.70158 * k + 1.70158) + 1;
}

// A rigid transform: three unit columns and a position. Scale is only applied when a part is drawn.
export class Bone {
    ax: f32 = 1; ay: f32 = 0; az: f32 = 0;
    bx: f32 = 0; by: f32 = 1; bz: f32 = 0;
    cx: f32 = 0; cy: f32 = 0; cz: f32 = 1;
    x: f32 = 0; y: f32 = 0; z: f32 = 0;

    reset(): Bone {
        this.ax = 1; this.ay = 0; this.az = 0;
        this.bx = 0; this.by = 1; this.bz = 0;
        this.cx = 0; this.cy = 0; this.cz = 1;
        this.x = 0; this.y = 0; this.z = 0;
        return this;
    }
    from(o: Bone): Bone {
        this.ax = o.ax; this.ay = o.ay; this.az = o.az;
        this.bx = o.bx; this.by = o.by; this.bz = o.bz;
        this.cx = o.cx; this.cy = o.cy; this.cz = o.cz;
        this.x = o.x; this.y = o.y; this.z = o.z;
        return this;
    }
    move(x: f32, y: f32, z: f32): Bone {
        this.x += this.ax * x + this.bx * y + this.cx * z;
        this.y += this.ay * x + this.by * y + this.cy * z;
        this.z += this.az * x + this.bz * y + this.cz * z;
        return this;
    }
    rx(r: f32): Bone {
        let c = Mathf.cos(r);
        let s = Mathf.sin(r);
        let bx = this.bx, by = this.by, bz = this.bz;
        this.bx = bx * c + this.cx * s; this.by = by * c + this.cy * s; this.bz = bz * c + this.cz * s;
        this.cx = this.cx * c - bx * s; this.cy = this.cy * c - by * s; this.cz = this.cz * c - bz * s;
        return this;
    }
    ry(r: f32): Bone {
        let c = Mathf.cos(r);
        let s = Mathf.sin(r);
        let ax = this.ax, ay = this.ay, az = this.az;
        this.ax = ax * c - this.cx * s; this.ay = ay * c - this.cy * s; this.az = az * c - this.cz * s;
        this.cx = this.cx * c + ax * s; this.cy = this.cy * c + ay * s; this.cz = this.cz * c + az * s;
        return this;
    }
    rz(r: f32): Bone {
        let c = Mathf.cos(r);
        let s = Mathf.sin(r);
        let ax = this.ax, ay = this.ay, az = this.az;
        this.ax = ax * c + this.bx * s; this.ay = ay * c + this.by * s; this.az = az * c + this.bz * s;
        this.bx = this.bx * c - ax * s; this.by = this.by * c - ay * s; this.bz = this.bz * c - az * s;
        return this;
    }
}
// a ternary of plain numbers in brackets is typed f64; this keeps it f32
export function iff(c: bool, a: f32, b: f32): f32 { return c ? a : b; }
