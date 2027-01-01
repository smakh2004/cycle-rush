// The camera: low behind the wheel and leaning with it, plus the set shots behind the menus.
import { clamp, damp, lerp, smooth } from "./util";
import { Gfx } from "./gfx";
import { BIKE, OVER, READY, SPOT, TITLE, World } from "./state";
import { spotOf } from "./sim";
import { edges, ground, HI, LO, mid } from "./track";

export class Cam {
    x: f32 = 0; y: f32 = 3; z: f32 = 6;
    tx: f32 = 0; ty: f32 = 1; tz: f32 = -5;
    fov: f32 = 1; roll: f32 = 0;
    was: i32 = -1;
    // follows the player across the road a moment late
    u: f32 = 0; h: f32 = 0;

    update(w: World, g: Gfx, dt: f32): void {
        let p = w.me;
        let ex: f32, ey: f32, ez: f32, ax: f32, ay: f32, az: f32, fov: f32, roll: f32 = 0;
        let rate: f32 = 9;
        let asp: f32 = g.h > 0 ? <f32>g.w / <f32>g.h : 1.777;
        let shot = w.mode;
        if (w.mode == TITLE) {
            // walking backwards in front of them, low, the three of them to the right of the words
            spotOf(w, p, 0);
            let k = Mathf.sin(w.time * 0.13), wide = Mathf.min(asp, 1.9);
            ex = w.px + 1.4 + k * 0.35; ey = w.py + w.rise(6.0) + 0.92; ez = -6.0 + k * 0.3;
            ax = w.px + 0.60 * wide; ay = w.py + 1.10; az = 0;
            fov = 0.60; roll = 0.02; rate = 6;
            if (asp < 1) { ex = w.px + 0.85 + k * 0.2; ez = -8.9; ax = w.px + 0.66; ay = w.py + 0.70; }
        } else if (w.mode < READY) {
            // standing in the road, looking up it past whoever is chosen
            let t = w.time * 0.25;
            rate = 5;
            let wide = Mathf.min(asp, 1.9), side: f32;
            if (w.bare == 1) { let y: f32 = 1.575; ex = -2.9 + 5; ey = y; ez = 0; ax = -2.9; ay = y; az = 0; fov = 0.136; }
            else if (w.mode != BIKE && w.mode != SPOT) { side = 0.235 * 2.42 * wide; ex = -2.9 + 5.2 + Mathf.sin(t) * 0.05; ey = 1.02; ez = side; ax = -2.9; ay = 1.10; az = side; fov = 0.480; }
            else if (w.mode == BIKE) { side = 0.225 * 2.5 * wide; ex = -2.9 + 4.3 + Mathf.sin(t) * 0.05; ey = 1.62; ez = side; ax = -2.9; ay = 0.27; az = side; fov = 0.560; }
            // upright, what is chosen stands above the choices and not beside them
            if (asp < 1 && w.mode != SPOT && w.bare == 0) { ez = 0; az = 0; if (w.mode == BIKE) { ay = -0.55; ex += 1.0; } else { ay = 0.22; ex += 1.5; } }
            if (w.mode == SPOT) { ex = 2.0 + Mathf.sin(t) * 0.7; ey = 2.6; ez = 7; ax = 0; ay = 3.2; az = -12; fov = 0.98; }
        } else if (w.bare == 4) { ex = -13; ey = 2.6; ez = 4; ax = -60; ay = -3; az = -34; fov = 0.95; rate = 50; // out over the sea
        } else if (w.bare == 3) { ex = 3.4; ey = 1.25 + w.rise(-1); ez = 1; ax = 6.6; ay = -0.3; az = -2.6; fov = 0.95; rate = 50;
        } else {
            this.u += p.slid;
            this.u = damp(this.u, p.air ? p.x : p.u, p.air ? 12 : 8, dt);
            this.h = p.air ? damp(this.h, p.y, 14, dt) : damp(this.h, 0, 12, dt);
            let cx = this.u, cy = this.h * 0.75 + ground(this.u, w.s0);
            let far: f32 = w.view == 0 ? 3.9 : (w.view == 1 ? 6.2 : 2.7);
            let up: f32 = w.view == 0 ? 1.50 : (w.view == 1 ? 2.4 : 1.40);
            let z = w.zoom;
            // a sprint: thrown back as it kicks in, then down behind the wheel with the lens wide open, rattling
            let q = w.rush, kick = 4 * q * (1 - q), hum = w.time * 47;
            far += -z * 0.55 - q * 0.62 + kick * 0.95; up -= z * 0.42 + q * 0.66;
            let off: f32 = (w.view == 1 ? 1.25 : 1.0) * (asp < 1 ? 0.40 : 1) as f32 + z * 0.12 - p.lean * 0.35;
            // the hill behind may be higher than the road here
            ex = cx + off; ey = cy + up + w.rise(-far) * 0.8; ez = far;
            ax = cx + off + p.psi * 1.2 + (w.rel(9) + mid(p.way, w.s0 + 9) - mid(p.way, w.s0)) * 0.35; ay = cy + 1.16 + z * 0.10 + q * 0.30 + w.rise(7) * 0.75; az = -5;
            fov = 1.00 + z * 0.36 + q * 0.17;
            ex += q * 0.016 * Mathf.sin(hum); ey += q * 0.013 * Mathf.sin(hum * 1.37 + 1); ax += q * 0.02 * Mathf.sin(hum * 0.8 + 2);
            roll = -p.lean * 0.20 + z * (0.115 + 0.025 * Mathf.sin(w.time * 1.7));
            rate = 20;
            if (w.mode == READY) {
                let k = 1 - smooth(0, 2.4, w.mt);
                ex += k * 4; ey += k * 1.6; ez += k * 5;
            }
            if (w.mode == OVER) {
                // swing round to the front
                let k = smooth(0.4, 2.6, w.mt);
                ex = lerp(ex, cx + 2.5, k); ey = lerp(ey, cy + 1.25 + Mathf.max(0, w.rise(3.6)), k); ez = lerp(ez, -3.6, k);
                ax = lerp(ax, cx - 0.75, k); ay = lerp(ay, cy + 0.95, k); az = lerp(az, -0.6, k);
                if (asp < 1) { ax = lerp(ax, cx, k); ay -= 1.05 * k; ex -= 0.9 * k; ez -= 0.9 * k; } // over the list, not behind it
                roll *= 1 - k; fov = lerp(fov, 0.85, k);
                rate = 8;
            }
            if (p.fall > 0) { ey += 0.7; ez += 1.0; roll *= 0.3; }
            // and the houses stand close
            { edges(p.way, w.s0 - ez); let r = w.rel(-ez); if (w.mode != READY) ex = clamp(ex, LO - 0.20 + r, HI + 0.20 + r); }
            ey = Mathf.max(ey, ground(ex, w.s0 - ez) + w.rise(-ez) + 0.34);
            shot = READY;
        }
        // a tall window needs a wider lens to keep the road in it
        fov = Mathf.min(1.6, fov * Mathf.sqrt(clamp(1.45 / asp, 1, 2.2)));
        if (shot != this.was) {
            this.was = shot;
            this.u = p.u; this.h = 0;
            this.x = ex; this.y = ey; this.z = ez; this.tx = ax; this.ty = ay; this.tz = az; this.fov = fov; this.roll = roll;
        }
        this.x = damp(this.x, ex, rate, dt); this.y = damp(this.y, ey, rate, dt); this.z = damp(this.z, ez, rate, dt);
        this.tx = damp(this.tx, ax, rate, dt); this.ty = damp(this.ty, ay, rate, dt); this.tz = damp(this.tz, az, rate, dt);
        this.fov = damp(this.fov, fov, 6.5, dt); this.roll = damp(this.roll, roll, 6, dt);
        let s = w.trauma * w.trauma, t = w.time * 34;
        let sx = (Mathf.sin(t) + Mathf.sin(t * 1.7 + 1)) * 0.10 * s, sy = (Mathf.sin(t * 1.3 + 2) + Mathf.sin(t * 2.1)) * 0.09 * s;
        g.camera(this.x + sx, this.y + sy, this.z, this.tx + sx, this.ty + sy, this.tz, this.fov, this.roll + Mathf.sin(t * 0.9) * 0.02 * s);
    }
}
