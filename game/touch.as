// Fingers on the road. Hold anywhere to pedal, slide left or right from where the finger came down to steer, pull down to
// brake; lift and flick up to hop; tap twice to sprint; in the air a swipe is a trick, a different one each way.
import { clamp, sgn, TAU } from "./util";
import { OVER, RIDE, Rider, T_BARS, T_CANCAN, T_NOHAND, T_SUPER, T_TABLE, T_WHIP, World } from "./state";
import { G } from "./sim";
import { ground } from "./track";

const UP: i32 = 1, DOWN: i32 = 2, LEFT: i32 = 3, RIGHT: i32 = 4;
class Finger {
    id: f64; x: f32; y: f32;
    x0: f32; y0: f32;       // where it came down, or last had something to say
    low: f32;               // the highest it has been since, to pull down from
    age: f32 = 0;
    spent: bool = false; flick: bool = false;
    constructor(id: f64, x: f32, y: f32) { this.id = id; this.x = x; this.y = y; this.x0 = x; this.y0 = y; this.low = y; }
}
export class Touch {
    all: Array<Finger> = [];
    steer: f32 = 0; pump: bool = false; brake: bool = false; sprint: bool = false;
    want: i32 = 0; flip: f32 = 0;
    reach: f32 = 60;        // how far a slide goes for full lock, in the same points as the fingers
    // what they have been shown to know already: 1 riding, 2 steering, 4 hopping, 8 a trick, 16 sprinting
    knows: i32 = 0;
    private aired: bool = false; private next: i32 = 0; private hold: f32 = 0; private goal: f32 = 0;

    get on(): bool { return this.all.length > 0; }
    private since: f32 = 9; private tapX: f32 = 0; private tapY: f32 = 0; // the last short tap: how long ago, and where
    down(id: f64, x: f32, y: f32, w: World): void {
        this.up(id);
        let f = new Finger(id, x, y), by = Mathf.max(Mathf.abs(x - this.tapX), Mathf.abs(y - this.tapY));
        // the second of two taps; held on, it goes on pedalling
        if (this.since < 0.32 && by < this.reach * 1.7 && w.mode == RIDE && !w.me.air && w.me.fall <= 0 && w.me.boost > 0.05) this.sprint = true;
        this.since = 9; this.all.push(f);
    }
    up(id: f64): void {
        for (let k = this.all.length - 1; k >= 0; k--) {
            let f = this.all[k];
            if (f.id != id) continue;
            if (f.age < 0.25 && !f.spent && Mathf.max(Mathf.abs(f.x - f.x0), Mathf.abs(f.y - f.y0)) < this.reach * 0.4) { this.since = 0; this.tapX = f.x; this.tapY = f.y; }
            this.all.splice(k, 1);
        }
    }
    clear(): void { this.all = []; this.since = 9; this.sprint = false; this.next = 0; this.want = 0; this.flip = 0; this.steer = 0; this.pump = false; this.brake = false; }
    move(id: f64, x: f32, y: f32, w: World): void {
        for (let k = 0; k < this.all.length; k++) {
            let f = this.all[k];
            if (f.id != id) continue;
            f.x = x; f.y = y;
            let dx = x - f.x0, dy = y - f.y0, a = Mathf.abs(dx), b = Mathf.abs(dy), far = this.reach * 0.62;
            if (f.spent || w.mode != RIDE || w.me.fall > 0) return;
            if (w.me.air) {
                if (Mathf.max(a, b) < far) return;
                this.next = a > b ? (dx < 0 ? LEFT : RIGHT) : (dy < 0 ? UP : DOWN); f.spent = true;
            } else if (f.age < 0.35 && dy < -far && b > a * 1.3) { w.me.let = true; f.spent = true; f.flick = true; this.knows |= 4; }
            return;
        }
    }
    step(w: World, dt: f32): void {
        let p = w.me;
        if (w.paused || w.mode == OVER || w.menu) { this.clear(); return; }
        if (p.air != this.aired) {
            // off the ground, or back on it: wherever the fingers are now is where they start from
            this.aired = p.air;
            for (let k = 0; k < this.all.length; k++) { let f = this.all[k]; f.x0 = f.x; f.y0 = f.y; f.low = f.y; f.spent = p.air && f.flick; f.flick = false; }
            this.next = 0; this.want = 0; this.flip = 0;
        }
        this.since += dt; for (let k = 0; k < this.all.length; k++) this.all[k].age += dt;
        this.steer = 0; this.pump = this.on; this.brake = false;
        if (p.air) this.fly(p, dt);
        else if (this.on) {
            let f = this.all[0], most = this.reach * 1.25;
            // the middle follows a finger that has gone too far, so that the way back is never long
            f.x0 = clamp(f.x0, f.x - most, f.x + most); f.low = Mathf.min(f.low, f.y);
            let d = (f.x - f.x0) / this.reach, a = Mathf.abs(d);
            this.steer = a < 0.10 ? 0 as f32 : sgn(d) * Mathf.min(1, (a - 0.10) / 0.90);
            this.brake = f.y - f.low > this.reach * 1.5 && f.y - f.low > Mathf.abs(f.x - f.x0) * 1.2;
            if (w.mode == RIDE) { this.knows |= 1; if (a > 0.6) this.knows |= 2; }
        }
        if (this.sprint) { this.knows |= 16; if (p.boost < 0.02 || this.brake || p.fall > 0) this.sprint = false; }
    }
    // Every trick is let go of in time to land it; what there is no time for becomes a shorter one
    private fly(p: Rider, dt: f32): void {
        let up = Mathf.max(0, p.y - ground(p.x, p.s)), left = (p.vy + Mathf.sqrt(p.vy * p.vy + 2 * G * up)) / G;
        if (this.flip != 0) { if ((p.flip - this.goal) * this.flip >= 0 || left < 0.20) this.flip = 0; return; }
        if (this.want != 0) { this.hold -= dt; if (this.hold <= 0) this.want = 0; return; }
        if (this.next == 0 || p.kind != 0 || Mathf.abs(p.flipV) > 1.5) return;
        let n = this.next; this.next = 0;
        if (n <= DOWN) {
            let way: f32 = n == UP ? -1 : 1, small = n == UP ? T_SUPER : T_NOHAND, been = Mathf.round(p.flip / TAU);
            if (left > 1.0 && (been == 0 || p.did.includes(small))) { this.flip = way; this.goal = been * TAU + way * 5.35; }
            else this.grab(small, left);
        } else {
            let big = n == LEFT ? T_WHIP : T_BARS, small = n == LEFT ? T_CANCAN : T_TABLE, need: f32 = n == LEFT ? 0.90 : 0.80;
            if (left > need && !p.did.includes(big)) { this.want = big; this.hold = 0.20; } else this.grab(small, left);
        }
        if (this.want != 0 || this.flip != 0) this.knows |= 8;
    }
    private grab(t: i32, left: f32): void { if (left > 0.38) { this.want = t; this.hold = clamp(left - 0.34, 0.14, 0.50); } }
}
