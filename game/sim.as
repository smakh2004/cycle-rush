// The riding: how a bike runs on the road, jumps, crashes, pickups, rivals and the race.
import { FALL, OFF, PULL } from "./rag";
import { follow } from "./net";
import { clamp, damp, hump, iff, lerp, PI, rnd, sgn, smooth, TAU } from "./util";
import { curve, edges, FORKS, GOOD, WAYS, grade, ground, HI, L, lane as across, limit, LO, mid, pave, PLACE, POSTS, road, split, three, town, travel, veer, wayOf, wide, wrapS } from "./track";
import { COLD, WET } from "./weather";
import { BIKES, BUOY, CAN, Item, LOG, OVER, PAD, RAMP, READY, RIDE, ROCK, STAR, T_BARS, T_WHIP, TRICKPTS, TRICKS, Rider, TITLE, World } from "./state";

export const G: f32 = 13;

// to the bay, the old town, the city or the pass. The road in the old town is narrower, and all that lies on it closer together
export function visit(w: World, to: i32): void {
    travel(to); course(w); let k = wide(), near: f32 = town() ? 0.86 : 1;
    for (let j = 0; j < w.items.length; j++) { let i = w.items[j]; i.u = i.u * (i.kind == ROCK ? near : k) + mid(i.way, i.s); } // crates stand close to the pavement
    w.me.u = clamp(w.me.u, -2.5, 2.5);
}
// what stands beside the road, as stand() has it
const WHAT: Array<string> = ["Mind the tree", "Mind the lamp post", "Mind the tables", "Mind the bench", "Mind the flowers", "Mind the wall", "Mind the sign", "Mind the bin", "Mind the fruit", "Rocks do not move over", "Mind the posts", "Mind the machines", "Mind the traffic light"];
// and what lies on it, place by place
const OVERS: Array<string> = ["Rocks do not move over", "Mind the castle", "Mind the cool box", "Mind the fruit", "Mind the flowers", "Mind the barrels", "Mind the road works", "Mind the parcels", "Mind the sign", "Rocks do not move over", "Rocks do not move over", "Mind the stump"];
const HOPS: Array<string> = ["Hop the logs, or go round", "Hop the boards, or go round", "Hop the floats, or go round", "Hop the barrels, or go round", "Hop the trough, or go round", "Hop the ladder, or go round", "Hop the barrier, or go round", "Hop the light, or go round", "Hop the pipes, or go round", "Hop the logs, or go round", "Hop the boom, or go round", "Hop the wall, or go round"];
// on foot, on wheels or in the air: whoever meets one of them comes off
function strike(w: World, p: Rider, dt: f32): void {
    if (w.menu || p.id != 0 || p.fall > 0) return;
    let u = p.air ? p.x : p.u, high = p.air ? p.y - ground(p.x, p.s) : 0 as f32, c = <i32>(p.s / 20);
    if (Mathf.abs(across(u, p.s)) < 4.0) return;
    for (let j = 0; j < 3; j++) {
        let a = POSTS[PLACE * 54 + (c + j + 53) % 54];
        for (let k = 0; k < a.length; k += 5) {
            let d = wrapS(a[k] - p.s + 540) - 540, e = u - a[k + 1], r = a[k + 2];
            if (Mathf.abs(d) > r + 0.50 || Mathf.abs(e) > r + 0.22 || high > a[k + 3]) continue;
            // just back on the bike: round it
            if (p.safe > 0) { if (!p.air) p.u -= sgn(across(p.u, p.s)) * dt * 5; continue; }
            wipe(w, p, WHAT[<i32>a[k + 4]]); return;
        }
    }
}
export function setup(w: World): void {
    for (let k = 0; k < 5; k++) w.ps.push(new Rider(k));
    course(w);
    demo(w);
}

// what lies along one lap: stars that sketch a good line, bottles, ramps and things to miss
function lay(w: World, kind: i32, s: f32, u: f32, h: f32, look: i32 = 0): void { let i = new Item(kind, s, u, h); i.look = look % 3; i.way = TO; w.items.push(i); }
function forks(w: World): void {
    let arc = (w: World, s: f32, u: f32): void => { lay(w, RAMP, s, u, 0); for (let k = 0; k < 5; k++) lay(w, STAR, s + 5 + <f32>k * 3.6, u, 1.5 + 1.7 * hump((<f32>k + 0.8) / 5.4)); };
    // where there is one street
    for (let k = 0; k < 6; k++) lay(w, STAR, 34 + <f32>k * 3.2, 2.9 * Mathf.sin(<f32>k * 1.05), 0.9);
    lay(w, BUOY, 64, -2.6, 0, 1); lay(w, BUOY, 64, 2.6, 0, 1); lay(w, BUOY, 71, 0.4, 0, 1); lay(w, CAN, 67, 0, 0.95);
    for (let k = 0; k < 5; k++) lay(w, STAR, 380 + <f32>k * 3.6, 2.2 * Mathf.cos(<f32>k * 0.9), 0.9); lay(w, ROCK, 404, -2.7, 0, 2); lay(w, BUOY, 410, 2.2, 0);
    arc(w, 740, 0); lay(w, CAN, 774, 1.5, 0.95);
    lay(w, LOG, 1034, 2.2, 0, 1); for (let k = 0; k < 4; k++) lay(w, STAR, 1030 + <f32>k * 2.7, 2.2, 0.9 + 0.8 * hump((<f32>k + 0.5) / 4));
    for (let f = 0; f < 3; f++) for (let g = -1; g <= 1; g++) {
        let a = FORKS[f * 5], r = FORKS[f * 5 + 2], e = FORKS[f * 5 + 1];
        if (g == 0 && FORKS[f * 5 + 4] < 1) continue;
        TO = g;
        // three stars show the way in
        for (let k = 0; k < 4; k++) lay(w, STAR, a + r * 0.40 + <f32>k * 3.4, 0, 0.9);
        let s0 = a + r * 0.78, s1 = e - r * 0.55, good = GOOD[f * 3 + g + 1], n = 0;
        if (good == 0) for (let s = s0; s < s1 - 22; s += 40) {
            let q: f32 = (n + f) % 2 == 0 ? 1 : -1;
            lay(w, PAD, s, 1.7 * q, 0); for (let k = 0; k < 3; k++) lay(w, STAR, s + 8 + <f32>k * 3.6, 1.7 * q, 0.9);
            if (n % 2 == 0) lay(w, ROCK, s + 27, -2.7 * q, 0, n + f); else lay(w, LOG, s + 28, 2.2 * q, 0, n + f);
            n++;
        } else if (good == 1) for (let s = s0; s < s1 - 20; s += 38) {
            for (let k = 0; k < 8; k++) lay(w, STAR, s + <f32>k * 3.2, 2.8 * Mathf.sin(<f32>k * 0.85 + <f32>n * 1.5), 0.9);
            if (n % 2 == 0) lay(w, CAN, s + 31, 0, 0.95); else { lay(w, BUOY, s + 30, 1.6, 0, n); lay(w, BUOY, s + 33, -1.6, 0, n); }
            n++;
        } else for (let s = s0; s < s1 - 26; s += 44) {
            arc(w, s, n % 2 == 0 ? 1.5 : -1.5); if (n % 2 == 0) lay(w, CAN, s + 32, -1.5, 0.95); else lay(w, ROCK, s + 34, 2.7, 0, n + f);
            n++;
        }
        TO = 0;
    }
}
let TO: i32 = 0; // the way that is being laid
// Every 27 m something new. Ramps keep to every seventh place but one: tunnels and arches are built where nobody flies
function course(w: World): void {
    w.items = [];
    if (PLACE == 4) { forks(w); return; }
    let q = 0;
    for (let s: f32 = 34; s < L - 20; s += 27) {
        let e: f32 = q % 2 == 0 ? 1 : -1, kind = q % 7, r = q / 7 as i32;
        if (kind == 0) {
            // stars in a snake; or two files of them
            if (r % 3 == 2) { for (let k = 0; k < 4; k++) for (let f = -1; f <= 1; f += 2) lay(w, STAR, s + <f32>k * 3.2, 2.5 * <f32>f, 0.9); }
            else for (let k = 0; k < 6; k++) lay(w, STAR, s + <f32>k * 3.2, 2.9 * Mathf.sin(<f32>k * 1.05) * e, 0.9);
        } else if (kind == 1) {
            lay(w, RAMP, s, 1.9 * e, 0);
            for (let k = 0; k < 5; k++) lay(w, STAR, s + 5 + <f32>k * 3.6, 1.9 * e, 1.5 + 1.7 * hump((<f32>k + 0.8) / 5.4));
        } else if (kind == 2) {
            // a gate and one behind it; or a speed pad where the ramp before sets them down, and then nothing but stars for fifty metres
            if (r % 2 == 1) { lay(w, PAD, s + 6, -1.7 * e, 0); for (let k = 0; k < 4; k++) lay(w, STAR, s + 13 + <f32>k * 3.6, -1.7 * e, 0.9); }
            else { lay(w, BUOY, s, -2.6, 0, r / 2 as i32); lay(w, BUOY, s, 2.6, 0, r / 2 as i32); lay(w, BUOY, s + 7, 0.4 * e, 0, r / 2 as i32); lay(w, CAN, s + 3, 0, 0.95); }
        } else if (kind == 3) {
            // one across; after a pad the road is left clear
            if (r % 2 == 1) for (let k = 0; k < 5; k++) lay(w, STAR, s + 3 + <f32>k * 4.4, 1.7 * e * Mathf.cos(<f32>k * 0.78), 0.9);
            else { lay(w, LOG, s + 4, 2.2 * e, 0, r); for (let k = 0; k < 4; k++) lay(w, STAR, s + <f32>k * 2.7, 2.2 * e, 0.9 + 0.8 * hump((<f32>k + 0.5) / 4)); }
        } else if (kind == 4) {
            if (r % 2 == 1) for (let k = 0; k < 6; k++) lay(w, STAR, s + 2 + <f32>k * 3.2, 2.4 * e * Mathf.cos(<f32>k * 0.9), 0.9);
            else { lay(w, ROCK, s + 5, -2.7 * e, 0, r / 2 + 1 as i32); for (let k = 0; k < 5; k++) lay(w, STAR, s + <f32>k * 3.2, 3.6 * e - 0.3 * <f32>k * e, 0.9); }
        } else if (kind == 5) {
            lay(w, CAN, s, 3.4 * e, 0.95);
            lay(w, BUOY, s + 5, 1.6 * e, 0, r + 1); lay(w, BUOY, s - 5, 1.6 * e, 0, r + 1);
        } else {
            lay(w, RAMP, s, 0, 0);
            for (let k = 0; k < 5; k++) lay(w, STAR, s + 5 + <f32>k * 3.6, 0, 1.5 + 1.7 * hump((<f32>k + 0.8) / 5.4));
            lay(w, ROCK, s + 12, 3.8 * e, 0, r);
        }
        q++;
    }
}

// fills the sprint. It starts empty, and for the first 25 seconds of a ride everything gives less: a third to begin with
function charge(w: World, p: Rider, much: f32): void { p.boost = Mathf.min(1, p.boost + much * lerp(0.33, 1, smooth(5, 25, w.clock))); }
function reset(p: Rider, prog: f32, u: f32): void {
    p.prog = prog; p.u = u; p.way = 0; p.goal = 0; p.slid = 0; p.v = 0; p.psi = 0; p.lean = 0; p.air = false; p.spin = 0; p.spinV = 0; p.launch = 0;
    p.fall = 0; p.safe = 0; p.shove = 0; p.wob = 0; p.cool = 0; p.pad = 0; p.boost = 0; p.boosting = false; p.stars = 0; p.tube = 0; p.done = false; p.doneT = 0;
    p.steer = 0; p.pump = false; p.brake = false; p.hold = false; p.let = false; p.nitro = false; p.want = 0; p.flipIn = 0;
    p.carves = 0; p.aiU = u; p.aiT = 0; p.aiG = u; p.aiL = u; p.aiV = 0; p.aiS = 0; p.aiN = 0; p.grab = 0; p.kind = 0; p.whirl = 0; p.flip = 0; p.flipV = 0; p.crouch = 0.4; p.pace = 1;
}
const STROLL: f32 = 1.30; // metres a second: behind the title nobody is in a hurry
export function demo(w: World): void {
    w.live = false; w.auto = false;
    w.mode = TITLE; w.mt = 0; w.race = false; w.n = 1; w.paused = false; w.fx.clear();
    reset(w.me, 60, 0.5);
    w.me.v = STROLL;
    w.me.def = w.pickR; w.me.bike = w.pickB;
    w.popT = 9; w.lines = 0;
}
export function start(w: World): void {
    w.mode = READY; w.mt = 0; w.clock = 0; w.paused = false;
    w.race = w.pickM == 0;
    w.n = w.live ? w.n : (w.race ? 1 + w.rivals : 1);
    w.score = 0; w.tricks = 0; w.falls = 0; w.tubeBest = 0; w.bestSpin = 0;
    w.popT = 9; w.fx.clear();
    for (let k = 0; k < w.items.length; k++) w.items[k].gone = 0;
    for (let k = 0; k < 5; k++) {
        let p = w.ps[k];
        reset(p, iff(k == 0, -6, -3.4 - <f32><i32>((k - 1) / 2) * 2.6), iff(k == 0, 0, iff(k % 2 == 1, 1, -1) * (1.7 + 0.8 * <f32><i32>((k - 1) / 2))));
        if (w.live) { // three in front and two behind, by their seats
            let j = p.seat; p.prog = j < 3 ? -3.4 : -6.0; p.u = j < 3 ? <f32>(j - 1) * 2.3 : <f32>(j * 2 - 7) * 1.3; p.aiU = p.u; p.aiG = p.u; p.aiL = p.u; p.down = false; p.nT = -99;
        } else if (k == 0) { p.def = w.pickR; p.bike = w.pickB; }
        else { p.def = k == w.pickR ? 0 : k; p.bike = (k + w.pickB) % BIKES.length; }
    }
    if (w.auto) w.me.pace = 1;
}

// ---- riding --------------------------------------------------------------------------------------
function lift(w: World, p: Rider, vy: f32): void {
    p.air = true; p.airT = 0;
    p.x = p.u; p.y = ground(p.u, p.s);
    p.ux = 0; p.uy = 1;
    p.vx = p.v * Mathf.sin(p.psi) * 0.5; p.vy = vy; p.launch = vy;
    p.spin = 0; p.spinV = 0; p.grab = 0; p.kind = 0; p.whirl = 0; p.flip = 0; p.flipV = 0; p.did = [];
    if (p.id != 0) { p.aiKind = <i32>rnd(1, 6.99); p.aiFlip = rnd(0, 1) < 0.45 ? (rnd(0, 1) < 0.75 ? 1 : -1) as f32 : 0; }
    if (p.id == 0 && !w.menu) w.sfx.play("jump", 0.7);
}
function wipe(w: World, p: Rider, why: string): void {
    if (p.fall > 0 || p.safe > 0) return;
    // thrown over the bars by a rock, off sideways by a bad landing
    let high = p.air ? clamp(p.y - ground(p.u, p.s), 0, 1.2) : 0 as f32, hard = why.startsWith("Rocks") || why.startsWith("Hop") || why.startsWith("Mind");
    let r = p.rag, c = <i32>(p.s / 20); r.posts = []; r.wall = limit(p.s) + 0.25; r.lim = limit(p.s) - 0.9;
    for (let j = 0; j < 3; j++) { let a = POSTS[PLACE * 54 + (c + j + 53) % 54]; for (let k = 0; k < a.length; k += 5) { let d = wrapS(a[k] - p.s + 540) - 540; if (Mathf.abs(d) < 9) { r.posts.push(a[k + 1] - mid(p.way, a[k])); r.posts.push(d); r.posts.push(a[k + 2]); r.posts.push(a[k + 3]); } } }
    p.rag.start(p.prog, (p.air ? p.x : p.u) - mid(p.way, p.s), p.v, hard ? 1.3 : 0.5, clamp(p.flip - Mathf.round(p.flip / TAU) * TAU, -1.6, 1.6), p.lean, high);
    p.fall = FALL; p.air = false; p.boosting = false; p.tube = 0; w.slowmo(0.55, 0.45);
    p.spin = 0; p.grab = 0; p.kind = 0; p.whirl = 0; p.flip = 0;
    if (p.id == 0) {
        w.falls++;
        w.say("CRASH", why);
        w.shake(0.45);
        w.sfx.play("wipe", 0.9);
        if (!w.menu) w.voice.say(p.def, "crash");
    }
    w.at(p.prog - w.me.prog, p.u, 0);
    w.fx.thump(w.px, w.py, w.pz, 0.6);
}
// somebody in the room has crashed: here too
export function fell(w: World, p: Rider): void { p.safe = 0; p.fall = 0; wipe(w, p, "Mind"); }
export function tumbling(w: World, p: Rider, dt: f32): void { wheel(w, p, dt); }
function land(w: World, p: Rider): void {
    p.air = false;
    p.thud = clamp(-p.vy * 0.022, 0, 0.17);
    p.u = p.x;
    let half = Mathf.round(p.spin / TAU), over = Mathf.round(p.flip / TAU);
    let slack: f32 = 0.72 + p.stat(3) * 0.045;
    let off = Mathf.abs(p.spin - half * TAU) > slack, tipped = Mathf.abs(p.flip - over * TAU) > slack;
    let out = p.kind != 0 && p.airT > 0.3 && (p.kind >= T_WHIP ? p.whirl > 0.16 && p.whirl < 0.86 : p.grab > 0.62 && p.vy < -7);
    if (p.id == 0 && (off || tipped || out)) {
        wipe(w, p, tipped ? "Bring the flip all the way round" : (off ? "Finish the spin before you touch down" : (p.kind >= T_WHIP ? "Let it come round before you land" : "Let go of the trick before you land")));
        return;
    }
    p.flip = 0; p.flipV = 0; p.grab = 0; p.kind = 0; p.whirl = 0;
    let turns = <i32>Mathf.abs(half);
    p.spin = 0;
    w.at(p.prog - w.me.prog, p.u, 0);
    if (p.airT > 0.5) w.fx.thump(w.px, w.py, w.pz, 0.5);
    if (p.id != 0) return;
    w.shake(clamp(p.airT * 0.28, 0, 0.4));
    w.sfx.play("land", 0.7);
    let flips = <i32>Mathf.abs(over), n = p.did.length;
    if (turns == 0 && flips == 0 && n == 0 && p.airT < 0.95) return;
    // Every different thing in one jump is worth more than the same thing twice
    let pts: f32 = p.airT * 60, name = "", kinds = 0;
    if (flips > 0) { name = (flips > 1 ? "DOUBLE " : "") + (over > 0 ? "BACKFLIP" : "FRONTFLIP"); pts += 320 * <f32>flips; kinds++; }
    let deg = turns * 360;
    if (turns > 0) { name += (name == "" ? "" : " ") + deg.toString(); pts += 250 * <f32>turns; kinds++; }
    for (let k = 1; k < TRICKS.length; k++) {
        let c = 0;
        for (let i = 0; i < n; i++) if (p.did[i] == k) c++;
        if (c == 0) continue;
        kinds++; pts += <f32>TRICKPTS[k] * (0.5 + 0.5 * <f32>c);
        name += (name == "" ? "" : " + ") + (c > 1 ? "DOUBLE " : "") + TRICKS[k];
    }
    if (kinds == 0) name = "BIG AIR";
    if (kinds > 1) pts *= 1 + 0.5 * <f32>(kinds - 1);
    if (deg > w.bestSpin) w.bestSpin = deg;
    let won = <i32>(pts / 10) * 10;
    w.score += won; w.tricks += kinds > 0 ? kinds : 1;
    charge(w, p, 0.10 + 0.12 * <f32>kinds);
    w.say(name, "+" + won.toString() + (kinds > 1 ? "   combo x" + (1 + 0.5 * <f32>(kinds - 1)).toString() : "   sprint up"));
    w.fx.trick(w.px, w.py, w.pz, BIKES[p.bike].glow, 0.8 + 0.15 * <f32>kinds, p.v);
    w.sfx.play("trick", 0.8);
    if (kinds > 0) w.voice.say(p.def, "trick", kinds > 1 ? 1 : 0.65);
    p.v += 2;
}

// Where the street splits it carries everybody along, each on their own way: held straight, a bike stays in the middle of it
function ride(w: World, p: Rider, dt: f32): void {
    let was = p.s, m = mid(p.way, was);
    wheel(w, p, dt);
    p.slid = 0;
    if (PLACE != 4) return;
    let s = p.s;
    if (p.fall <= 0) { p.slid = mid(p.way, s) - m; p.u += p.slid; p.x += p.slid; }
    edges(p.way, s); p.u = clamp(p.u, LO, HI); p.x = clamp(p.x, LO, HI);
    // while they part one may still change over, half a metre past the line; once they draw together everybody stays on their own until it is one street
    let d = split(s), u = p.air ? p.x : p.u, to = wayOf(u, s);
    if (d < 0.01) p.way = 0;
    else if (p.way == 0 && !three(s)) p.way = to;
    else if (veer(1, s) >= 0 && to != p.way && wayOf(u - 0.5, s) == to && wayOf(u + 0.5, s) == to) p.way = to;
    if (p.id == 0 && !w.menu && w.mode == RIDE) for (let f = 0; f < 3; f++) {
        let at_ = FORKS[f * 5] - 42;
        if (was < at_ && s >= at_) { let g = f * 3; w.say(FORKS[f * 5 + 4] > 0 ? "THREE WAYS" : "TWO WAYS", "left " + WAYS[GOOD[g]] + (FORKS[f * 5 + 4] > 0 ? "   middle " + WAYS[GOOD[g + 1]] : "") + "   right " + WAYS[GOOD[g + 2]]); w.sfx.play("select", 0.6); }
    }
}
function wheel(w: World, p: Rider, dt: f32): void {
    p.phase += dt;
    p.safe = Mathf.max(0, p.safe - dt); p.cool = Mathf.max(0, p.cool - dt);
    p.roll += p.v / 0.34 * dt;
    if (p.fall > 0) {
        // the body goes where the fall takes it, and we go with the body
        let r = p.rag; r.step(dt); p.fall = Mathf.max(0, FALL - r.t);
        p.v = r.t > OFF ? PULL * (r.t - OFF) : damp(p.v, 0, 3, dt); p.prog = Mathf.max(p.prog - 0.5, r.p0 + r.d); p.u = r.u + mid(p.way, p.s);
        p.lean = 0; p.psi = 0; p.shake = 0;
        if (r.hit > 2.4 && !w.menu) {
            w.at(r.p0 + r.hd - w.me.prog, r.hu + mid(p.way, wrapS(r.p0 + r.hd)), 0.05); w.fx.thump(w.px, w.py, w.pz, clamp(r.hit * 0.055, 0.12, 0.34));
            if (p.id == 0) w.shake(clamp(r.hit * 0.05, 0, 0.3)); if (p.id == 0) if (r.hit > 3.4) w.sfx.play("land", clamp(r.hit * 0.12, 0.2, 0.8));
        }
        if (p.fall <= 0) { if (p.id == 0 && !w.menu) w.voice.say(p.def, "up", 0.8); p.fall = 0; r.on = false; p.safe = 2.2; p.v = 5.5; p.crouch = 1; p.aiL = r.u; p.aiG = r.u; p.aiV = 0; p.aiS = 0; }
        return;
    }
    let me = p.id == 0;
    // the legs, the hill, the ground and whoever is breaking the wind
    // off the road: grass and sand, or a pavement, which is smoother but no place to hurry
    let rough = smooth(road() - 0.1, road() + 0.7, Mathf.abs(across(p.u, p.s))) * (p.air ? 0 : 1) as f32, stone = pave(p.s);
    edges(p.way, p.s); let lo = LO, hi = HI, long: f32 = 1;
    if (p.way != 0) { let q = veer(p.way, p.s); long = 1 / Mathf.sqrt(1 + q * q); } // the way round is longer
    let gr = grade(p.s);
    let draft = false;
    if (!p.air) for (let k = 0; k < w.n; k++) {
        let o = w.ps[k];
        if (o == p) continue;
        let d = o.prog - p.prog;
        if (d > 1.4 && d < 10 && o.way == p.way && Mathf.abs(o.u - mid(o.way, o.s) - p.u + mid(p.way, p.s)) < 1.15 && o.fall <= 0) { draft = true; break; }
    }
    let top: f32 = (15.5 + p.stat(0) * 0.42) * p.pace - gr * 42 * (1 - 0.03 * p.stat(3));
    if (draft) top *= 1.10;
    if (!p.pump) top *= 0.80;
    top *= 1 - 0.05 * w.snow;
    if (p.brake) top *= 0.35;
    top *= 1 - rough * (0.44 - 0.022 * p.stat(3));
    let slept = !p.boosting;
    p.boosting = p.nitro && p.boost > 0.01 && !p.brake;
    if (slept && p.boosting && p.id == 0 && !w.menu && p.boost > 0.25) w.voice.say(p.def, "boost", 0.7);
    if (p.pad > 0) { p.pad -= dt; top += 9; }
    if (p.boosting) { top += 9.5; p.boost = Mathf.max(0, p.boost - dt * 0.26); }
    p.v = damp(p.v, top, p.v < top ? (p.boosting ? 2.4 : (p.pad > 0 ? 2.4 : 0.85)) as f32 : iff(p.brake, 1.6 - 0.45 * w.rain - 0.65 * w.snow, 0.55), dt);
    // legs turn over with the speed, and stop in the air, on the brakes and when nobody asks
    // and in a hard bend, where a pedal would catch the road
    let coast = p.air || p.brake || !p.pump || p.hold || Mathf.abs(p.lean) > 0.36 && !p.boosting;
    p.cad = damp(p.cad, coast ? 0 : Mathf.min(p.v * 0.50, iff(p.boosting, 11.5, 9.6)), 5, dt);
    p.crank += p.cad * dt;
    if (coast) {
        // freewheeling: pedals level, or the outside one down in a bend
        let to: f32 = Mathf.abs(p.lean) > 0.25 && !p.air ? iff(p.lean > 0, PI, 0) : PI / 2, d = to - p.crank;
        d -= Mathf.round(d / TAU) * TAU;
        p.crank += d * (1 - Mathf.exp(-7 * dt));
    }
    p.thud = damp(p.thud, 0, 6, dt);

    if (p.air) {
        p.airT += dt;
        p.vy -= G * dt;
        p.x += p.vx * dt; p.y += p.vy * dt;
        p.prog += p.v * Mathf.cos(p.psi) * long * dt;
        // spin on the keys, and settle onto the nearest whole turn when they are let go
        let want = p.steer * (6.4 + p.stat(2) * 0.36);
        p.spinV = damp(p.spinV, want, Mathf.abs(p.steer) > 0.1 ? 9 : 5, dt);
        p.spin += p.spinV * dt;
        if (Mathf.abs(p.steer) < 0.1) p.spin = damp(p.spin, Mathf.round(p.spin / TAU) * TAU, 5, dt);
        // over backwards or forwards, the same way
        p.flipV = damp(p.flipV, p.flipIn * (6.9 + p.stat(2) * 0.30), p.flipIn != 0 ? 9 : 5, dt);
        p.flip += p.flipV * dt;
        if (p.flipIn == 0) p.flip = damp(p.flip, Mathf.round(p.flip / TAU) * TAU, 5, dt);
        // one trick has to be put away before the next comes out
        let round = p.kind >= T_WHIP;
        if (p.want != 0 && p.kind == 0) { p.kind = p.want; p.whirl = 0; }
        let on = p.kind != 0 && (p.want == p.kind || round && p.whirl > 0 && p.whirl < 1);
        if (round && (on || p.grab > 0.5 && p.whirl < 1)) {
            if (p.whirl >= 1) p.whirl -= 1; // asked for again
            let was = Mathf.floor(p.whirl);
            p.whirl += dt * (p.kind == T_BARS ? 2.1 : 1.75) * smooth(0, 0.5, p.grab);
            if (Mathf.floor(p.whirl) > was) { p.did.push(p.kind); if (p.want == p.kind) p.whirl -= 1; else { p.whirl = 1; p.want = 0; on = false; } } // once round is enough: 1 stays until it is put away
        }
        let g0 = p.grab;
        p.grab = damp(p.grab, on ? 1 : 0, 13, dt);
        if (!round && g0 <= 0.72 && p.grab > 0.72) p.did.push(p.kind);
        if (!on && p.grab < 0.12) { p.kind = 0; p.whirl = 0; }
        p.psi = damp(p.psi, 0, 2, dt);
        p.lean = damp(p.lean, 0, 5, dt);
        p.crouch = damp(p.crouch, p.vy > 0 ? 0.9 : 0.4, 8, dt);
        p.x = clamp(p.x, lo, hi); p.u = p.x;
        if (p.y <= ground(p.x, p.s) && p.vy < 2 && p.airT > 0.08) land(w, p);
        return;
    }

    // steering: the keys set a heading; a bend taken fast carries you wide
    let cv = curve(p.s), press = cv * p.v * p.v;
    // wet stone holds less, and snow less again: slower to turn, wider in the bends, longer to stop
    let slip = (0.55 * w.rain + w.snow) * (p.id == 0 ? 1 - w.roof() : 1);
    let keen = (4.0 + p.stat(1) * 0.42) * (1 - 0.26 * slip);
    let wantA = p.steer * (0.27 + p.stat(1) * 0.012) * iff(p.v < 8, 1.5, 1);
    // for a moment after a knock the bars are not their own
    wantA *= (1 - 1.4 * Mathf.min(p.cool, 0.5)) * (1 - 0.40 * p.wob);
    p.psi = damp(p.psi, wantA, keen, dt);
    p.lean = damp(p.lean, p.steer * 0.50 + clamp(press * 0.050, -0.35, 0.35), 7, dt);
    p.u += (p.v * Mathf.sin(p.psi) - press * (0.20 - 0.010 * p.stat(1)) * (1 + 0.28 * slip)) * dt;
    p.prog += p.v * Mathf.cos(p.psi) * long * dt;
    // an elbow in the ribs: a swerve and a wobble, and on they ride
    p.u += p.shove * dt; p.lean += p.shove * 0.55 * dt; p.shove = damp(p.shove, 0, 4.2, dt);
    // and for a second they weave until they have caught it
    if (p.wob > 0) { p.psi += p.wobD * p.wob * 0.85 * Mathf.cos(13 * (1 - p.wob)) * dt; p.wob = Mathf.max(0, p.wob - dt * 0.85); }
    if (p.u < lo || p.u > hi) { p.u = clamp(p.u, lo, hi); p.psi *= 0.5; if (me) p.v = damp(p.v, 7, 1.6, dt); }
    p.shake = damp(p.shake, rough * smooth(3, 12, p.v) * (1 - 0.62 * stone), 9, dt);
    if (me && rough > 0.5 && !w.menu) w.shake(dt * lerp(1.9, 0.9, stone));

    // linked turns
    if (me && Mathf.abs(p.steer) > 0.6 && Mathf.abs(p.psi) > 0.16) {
        let d = sgn(p.steer);
        if (d != p.carveDir) {
            p.carves = p.carveT < 1.3 ? p.carves + 1 : 1;
            p.carveDir = d; p.carveT = 0;
            w.sfx.play("carve", 0.35);
            if (p.carves >= 4 && !w.menu) {
                charge(w, p, 0.07);
                w.score += 40;
                w.say("SLALOM x" + p.carves.toString(), "+40   sprint up");
            }
        }
    }
    p.carveT += dt;

    // out of the wind
    if (draft && p.v > 9) {
        p.tube += dt;
        charge(w, p, dt * 0.17);
        if (me && !w.menu) w.score += <i32>(dt * 90 + rnd(0, 1));
    } else if (p.tube > 0) {
        if (me && p.tube > 1.0 && !w.menu) {
            let t = <i32>(p.tube * 10);
            if (p.tube > w.tubeBest) w.tubeBest = p.tube;
            let pts = t * 12;
            w.score += pts;
            w.say("SLINGSHOT", "+" + pts.toString() + "   " + (t / 10).toString() + "." + (t % 10).toString() + " s in the slipstream");
            w.sfx.play("barrel", 0.8);
            p.v += 3;
        }
        p.tube = 0;
    }

    // crouch, then hop
    p.crouch = damp(p.crouch, p.hold ? 1 : clamp(0.30 + 0.45 * smooth(14, 27, p.v), 0, 0.85), 11, dt);
    if (p.let) { p.let = false; if (!w.menu) lift(w, p, 4.5 + p.stat(2) * 0.16); }
}

// past something hard with nothing to spare
function close(w: World, p: Rider, i: Item, d: f32, rad: f32): void {
    if (p.id != 0 || d > -0.4 || i.near > 0 || p.air) return;
    let by = Mathf.abs(p.u - i.u) - rad; i.near = 3;
    if (by < 0 || by > 0.62 || p.v < 12 || p.safe > 0) return;
    w.score += 40; charge(w, p, 0.10); w.say("CLOSE ONE", "+40   sprint up"); w.voice.say(p.def, "near", 0.5); w.sfx.play("carve", 0.6);
    w.at(d, i.u + (p.u > i.u ? rad : -rad) as f32, 0.7); w.fx.sparks(w.px, w.py, w.pz, 9, 4.5, 0xFFC83A, 0.30, 0.03);
}
function touch(w: World, p: Rider): void {
    if (w.menu) return; // behind the title the road is clear
    let s = p.s;
    for (let k = 0; k < w.items.length; k++) {
        let i = w.items[k];
        let d = i.s - s;
        if (d > 360) d -= L; else if (d < -360) d += L;
        if (d > 2.5 || d < -2.5) continue;
        if (p.fall > 0) continue;
        if (i.kind <= CAN) {
            if (p.id != 0 || i.gone > 0) continue;
            // both in the world, a body's height off the ground
            w.at(d, i.u, i.h);
            let ix = w.px, iy = w.py;
            spotOf(w, p, 0.8);
            let dx = w.px - ix, dy = w.py - iy;
            if (dx * dx + dy * dy > 1.6 || Mathf.abs(d) > 1.3) continue;
            i.gone = 8; i.ds = 0; i.du = 0; i.dy = 0;
            if (i.kind == STAR) {
                p.stars++; w.score += 10; charge(w, p, 0.012);
                w.fx.grab(ix, iy, -d, p.v);
                w.sfx.play(p.stars % 2 == 0 ? "star" : "star2", 0.5);
            } else {
                charge(w, p, 0.34);
                w.fx.pick(ix, iy, -d, 0x45D8FF, p.v);
                w.sfx.play("can", 0.8);
            }
        } else if (i.kind == PAD) {
            if (p.air || p.pad > 0.7 || Mathf.abs(p.u - i.u) > 1.25 || Mathf.abs(d) > 1.7) continue;
            p.pad = 1.3; p.v = Mathf.min(p.v + 4, 36); charge(w, p, 0.06);
            if (p.id == 0) { w.score += 20; w.say("SPEED PAD", "+20"); w.shake(0.25); w.sfx.play("can", 0.6); w.sfx.play("jump", 0.5); spotOf(w, p, 0.4); w.fx.sparks(w.px, w.py, w.pz, 14, 6, 0xFF9A3C, 0.45, 0.035); }
        } else if (i.kind == RAMP) {
            if (!p.air && Mathf.abs(p.u - i.u) < 1.5 && Mathf.abs(d) < 1.2) {
                lift(w, p, 8.1 + p.stat(2) * 0.24 + iff(p.hold, 1.4, 0));
            }
        } else {
            let high = p.air ? p.y : 0;
            let rad: f32 = i.kind == ROCK ? (town() ? 0.92 : 1.05) as f32 : (i.kind == LOG ? 2.05 * wide() : 0.50);
            let u = p.air ? p.x : p.u;
            if (i.kind == ROCK) close(w, p, i, d, rad);
            if (high < iff(i.kind == ROCK, 1.0, iff(i.kind == LOG, 0.42, 0.7)) && Mathf.abs(u - i.u) < rad && Mathf.abs(d) < 0.8) {
                if (i.kind == BUOY) {
                    // a cone only costs you a little pride
                    if (i.gone > 0) continue;
                    i.gone = 9;
                    // struck, it goes up and over and is left behind: it keeps less than half of the rider's speed, and swings out to the side it was hit on
                    let side: f32 = i.u - u >= 0 ? 1 : -1;
                    i.ds = 0; i.du = 0; i.dy = 0; i.rot = 0;
                    i.vs = p.v * 0.42; i.vu = side * (2.4 + p.v * 0.12); i.vy = 4.2 + p.v * 0.16; i.vr = 9 + p.v * 0.35;
                    p.v *= 0.80;
                    w.at(d, i.u, 0.4);
                    w.fx.drops(w.px, w.py, w.pz, 8, 4);
                    if (p.id == 0 && !w.menu) { w.shake(0.3); w.sfx.play("land", 0.8); }
                } else if (p.id == 0) wipe(w, p, w.sky > 0 ? (w.sky == 2 ? COLD : WET)[i.look + (i.kind == LOG ? 3 : 0)] : (i.kind == ROCK ? OVERS : HOPS)[(town() ? 1 : PLACE) * 3 + i.look]);
                else if (p.safe <= 0) { p.v *= 0.75; p.safe = 1; }
            }
        }
    }
}
// a cone, a buoy or a lemon tree on its way through the air, until it lies still
function tumble(w: World, i: Item, dt: f32): void {
    i.vy -= 15 * dt;
    i.ds += i.vs * dt; i.du += i.vu * dt; i.dy += i.vy * dt; i.rot += i.vr * dt;
    let edge = limit(wrapS(i.s + i.ds)) - 0.4;
    let out = across(i.u + i.du, i.s + i.ds); if (Mathf.abs(out) > edge && out * i.vu > 0) i.vu *= -0.45;
    // its middle is 0.35 above its foot; on its side it lies 0.20 off the ground
    if (i.dy < -0.15) {
        i.dy = -0.15;
        if (i.vy < -1.6) {
            if (!w.menu && i.vy < -3 && wrapS(i.s + i.ds - w.me.s + 14) < 28) w.sfx.play("land", clamp(-i.vy * 0.05, 0.1, 0.4));
            i.vy *= -0.42; i.vs *= 0.62; i.vu *= 0.62; i.vr *= 0.55;
        } else {
            i.vy = 0; let k = Mathf.exp(-4 * dt); i.vs *= k; i.vu *= k;
            // rolls on to its side and stays there
            i.vr = ((Mathf.floor(i.rot / PI) + 0.5) * PI - i.rot) * 9;
        }
    }
}
// a rider's place in the world, h above the wheels, into w.px..
export function spotOf(w: World, p: Rider, h: f32): void {
    let d = p.prog - w.me.prog;
    if (p.air) {
        w.nx = 0; w.ny = 1;
        w.px = p.x + w.rel(d); w.py = p.y + w.rise(d) + h; w.pz = -d;
    } else w.at(d, p.u, h);
}

function iff_(c: bool, a: i32, b: i32): i32 { return c ? a : b; }
// ---- rivals --------------------------------------------------------------------------------------
const LANES: i32 = 19;
const COST: StaticArray<f32> = new StaticArray<f32>(LANES);
function lane(j: i32): f32 { return (<f32>j * 0.5 - 4.5) * wide(); }
// is it on the way they ride, or on the street before and after it
function ahead(p: Rider, i: Item): bool { return i.way == p.way || p.way == 0 && i.way == p.goal || i.way == 0 && split(i.s) < 0.01; }
function think(w: World, p: Rider, dt: f32): void {
    let s = p.s, pu = p.u - mid(p.way, s);
    p.pump = true; p.brake = false; p.hold = false;
    p.aiT -= dt; p.aiN -= dt;
    if (p.aiT <= 0) {
        // where they would like to be for the next while: never far from where they are, and to the inside of what is coming
        p.aiT = rnd(2.6, 5.0);
        p.aiU = clamp(pu * 0.6 + rnd(-1.9, 1.9) + clamp(curve(wrapS(s + 30)) * 90, -1.4, 1.4), -3.4 * wide(), 3.4 * wide());
        // sit on a wheel now and then, or go looking for a ramp
        let r = rnd(0, 1);
        if (r < 0.35) for (let k = 0; k < w.n; k++) { let o = w.ps[k]; let d = o.prog - p.prog; if (o != p && d > 3 && d < 16 && o.way == p.way) { p.aiU = o.u - mid(o.way, o.s); break; } }
        if (r > 0.45) for (let k = 0; k < w.items.length; k++) { let i = w.items[k]; let d = wrapS(i.s - s); if ((i.kind == RAMP || i.kind == PAD) && d > 14 && d < 70 && ahead(p, i) && Mathf.abs(i.u - mid(i.way, i.s) - pu) < d * 0.11) { p.aiU = i.u - mid(i.way, i.s); p.aiT = d / Mathf.max(8, p.v); break; } }
        p.aiSpin = rnd(0, 1) < 0.5 ? 1 : -1;
        p.nitro = p.boost > 0.5 && rnd(0, 1) < 0.5;
    }
    if (PLACE == 4) for (let f = 0; f < 3; f++) {
        // a fork is coming: make up your mind, and ride on that side of the street
        let d = FORKS[f * 5] - s, both = FORKS[f * 5 + 4] < 1;
        if (d > 78 && d < 90) p.goal = 0;
        if (d > -12 && d < 75) { if (p.goal == 0) p.goal = rnd(0, 1) < 0.5 ? -1 : 1; if (!both && d > 70 && rnd(0, 1) < 0.06) p.goal = 2; if (d > 0) p.aiU = p.goal == 2 ? 0 : <f32>p.goal * 2.4; }
    }
    // the lane: ten times a second every one is weighed, for what stands or rides in it, how far off it is, and against
    // changing one's mind
    if (p.aiN <= 0) {
        p.aiN = 0.1;
        let look = Mathf.max(26, p.v * 2.6), best: f32 = 1e9, pick = p.aiG;
        COST.fill(0);
        for (let k = 0; k < w.items.length; k++) {
            let i = w.items[k];
            if (i.kind < ROCK || i.kind > LOG || i.gone > 0) continue;
            let d = wrapS(i.s - s);
            if (d > look || !ahead(p, i)) continue;
            let iu = i.u - mid(i.way, i.s);
            let wide: f32 = i.kind == ROCK ? (town() ? 1.45 : 1.75) as f32 : (i.kind == LOG ? 2.6 * wide() : 1.15), bad: f32 = (i.kind == LOG ? 4 : 9) * (1.3 - d / look);
            for (let j = 0; j < LANES; j++) { let e = Mathf.abs(lane(j) - iu); if (e < wide) COST[j] += bad * (1.3 - 0.6 * e / wide); }
        }
        for (let k = 0; k < w.n; k++) {
            let o = w.ps[k], d = o.prog - p.prog;
            if (o == p || o.air || o.way != p.way || d < -1.5 || d > 9 || d > 2 && o.v > p.v + 0.3) continue;
            for (let j = 0; j < LANES; j++) { let e = Mathf.abs(lane(j) - o.u + mid(o.way, o.s)); if (e < 1.25) COST[j] += 1.6 * (1.25 - e); }
        }
        for (let j = 0; j < LANES; j++) {
            let l = lane(j), c = COST[j] + 0.42 * Mathf.abs(l - p.aiU) + 0.55 * Mathf.abs(l - p.aiG) + 0.30 * Mathf.abs(l - pu);
            if (c < best) { best = c; pick = l; }
        }
        p.aiG = pick;
    }
    // a log too wide to go round from here is hopped
    if (!p.air) for (let k = 0; k < w.items.length; k++) {
        let i = w.items[k];
        if (i.kind == LOG && i.gone <= 0 && i.way == p.way && Mathf.abs(p.u - i.u) < 2.15 * wide() && wrapS(i.s - s) < p.v * 0.28) p.let = true;
    }
    if (p.air) {
        p.aiL = pu; p.aiG = pu; p.aiV = 0; p.aiS = 0;
        // one full turn if the jump is long enough
        let done = Mathf.abs(p.spin) > 5.4 || p.launch < 7 || p.aiFlip != 0;
        p.steer = !done && p.airT > 0.05 ? p.aiSpin : 0;
        p.flipIn = p.launch > 7 && p.airT > 0.05 && Mathf.abs(p.flip) < 5.4 ? p.aiFlip : 0;
        p.want = p.launch > 7 && p.airT > 0.25 && p.vy > -2.5 && p.did.length < 2 ? p.aiKind : 0;
    } else {
        // the way over to it is a soft S, quicker when something is close; the hands then hold the wheel on that S and
        // against the pull of the bend, and never jerk
        let f: f32 = 1.55, a = f * f * (p.aiG - p.aiL) - 2 * f * p.aiV;
        p.aiV = clamp(p.aiV + clamp(a, -7, 7) * dt, -3.6, 3.6); p.aiL += p.aiV * dt;
        // pushed off it: start again from here
        if (Mathf.abs(p.aiL - pu) > 1.2) p.aiL = pu + clamp(p.aiL - pu, -1.2, 1.2);
        let v = Mathf.max(p.v, 5), pull = curve(s) * v * v * (0.20 - 0.010 * p.stat(1));
        let to = (p.aiV + 1.7 * (p.aiL - pu) + pull) / v;
        p.aiS = damp(p.aiS, clamp(to / ((0.27 + p.stat(1) * 0.012) * iff(p.v < 8, 1.5, 1)), -1, 1), 9, dt);
        p.steer = p.aiS;
        p.want = 0; p.flipIn = 0;
    }
    if (p.id != 0) {
        // rivals keep the race close: a little quicker when behind, a little lazy in front
        // each has a stretch of road of its own ahead of or behind you, and it wanders
        let gap = w.lead() + 17 * (<f32>iff_(w.live, p.seat, p.id) - 1.6) + 9 * Mathf.sin(w.time * 0.17 + <f32>p.id * 2) - p.prog;
        let lv: f32 = 0.90 + 0.045 * <f32>w.level;
        p.pace = lv + 0.012 * <f32>p.id + clamp(gap * 0.0034, -0.10, 0.20);
        if (!p.nitro) charge(w, p, dt * 0.03);
    }
}

// ---- one frame -----------------------------------------------------------------------------------
export function step(w: World, real: f32): void {
    w.time += real;
    if (w.still) return;
    w.mt += real; w.popT += real;
    w.slowT = Mathf.max(0, w.slowT - real);
    w.slow = damp(w.slow, w.slowT > 0 ? w.slowTo : 1, w.slowT > 0 ? 16 : 6, real);
    let dt = real * w.slow;
    let me = w.me;
    let before = me.prog;
    let score = w.score, tricks = w.tricks, spin = w.bestSpin, tube = w.tubeBest;
    if (w.mode == READY) {
        // waiting behind the line
        for (let k = 0; k < w.n; k++) { let p = w.ps[k]; p.phase += dt; p.v = 0; p.crouch = damp(p.crouch, 0.75, 4, dt); }
        if (w.live) w.mt = clamp(3 + w.netT, 0, 9);
        if (w.mt > 3.0) {
            w.mode = RIDE; w.mt = 0;
            for (let k = 0; k < w.n; k++) w.ps[k].v = 7;
            w.say("GO!", w.race ? w.laps.toString() + " laps" : "No clock. No finish. Just road.");
            w.sfx.play("horn", 0.8);
            w.voice.later(me.def, "go", 0.45); w.was = 0; w.wasT = 0;
        }
    } else if (w.mode == RIDE || w.mode == OVER || w.mode == TITLE) {
        if (w.mode == RIDE || w.mode == OVER) w.clock = w.live ? Mathf.max(0, w.netT) : w.clock + dt;
        if (w.mode == TITLE) { me.phase += dt; me.prog += me.v * dt; } // three of them on foot: walkers() in game.as
        else if (w.auto || w.mode == OVER) think(w, me, dt);
        for (let k = 0; k < (w.mode == TITLE ? 0 : w.n); k++) {
            let p = w.ps[k];
            if (!w.owned(p)) { follow(w, p, dt); continue; }
            if (k > 0) think(w, p, dt);
            ride(w, p, dt);
            if (k > 0 || w.mode != OVER) { touch(w, p); strike(w, p, dt); } // the lap of honour does not count
        }
        for (let k = 0; k < w.items.length; k++) { let i = w.items[k]; i.gone = Mathf.max(0, i.gone - dt); i.near = Mathf.max(0, i.near - dt);
            if (i.kind == BUOY && i.gone > 0) tumble(w, i, dt);
        }

        // nobody rides through anybody
        for (let k = 1; k < w.n; k++) for (let j = 0; j < k; j++) {
            let a = w.ps[k], c = w.ps[j];
            let d = a.prog - c.prog, e = a.u - c.u;
            if (Mathf.abs(d) < 1.9 && Mathf.abs(e) < 1.05 && !a.air && !c.air && a.fall <= 0 && c.fall <= 0) {
                let q = (1.05 - Mathf.abs(e)) * 8 * dt * (e < 0 ? -1 : 1) as f32;
                let most = road() - 0.4, side = limit(c.s);
                let am = mid(a.way, a.s), cm = mid(c.way, c.s); a.u = clamp(a.u + q, am - most, am + most); c.u = clamp(c.u - q * iff(j == 0, 0.25, 1), cm - side, cm + side);
                // Shoulder to shoulder on the road they knock each other apart, the harder the faster they came together.
                // It costs a little speed and never the saddle; in the air and on the pavement there is none of it
                if (a.cool <= 0 && c.cool <= 0 && Mathf.abs(a.u - am) < road() && Mathf.abs(c.u - cm) < road() && !w.menu) {
                    let way: f32 = e < 0 ? -1 : 1, met = Mathf.max(0, -way * (a.v * Mathf.sin(a.psi) - c.v * Mathf.sin(c.psi))), hit = clamp(3.0 + met * 0.6, 3.0, 5.2);
                    a.shove = way * hit; c.shove = -way * hit * iff(j == 0, 0.85, 1);
                    a.cool = 0.5; c.cool = 0.5; a.aiL += way * 0.8; a.aiG = a.aiL; a.aiN = 0.3; c.aiL -= way * 0.8; c.aiG = c.aiL; c.aiN = 0.3; a.safe = Mathf.max(a.safe, 1.2); c.safe = Mathf.max(c.safe, 1.2);
                    if (Mathf.abs(d) > 0.9) { let b = d < 0 ? a : c, f = d < 0 ? c : a; b.v = Mathf.max(b.v * 0.93, 4); f.v += 0.5; }
                    // rubbing along each other is not a new blow every time
                    let fresh = a.wob < 0.45 || c.wob < 0.45;
                    if (fresh) {
                        a.wob = 1; a.wobD = way; c.wob = j == 0 ? 0.9 : 1; c.wobD = -way; a.v *= 0.95; c.v *= 0.96;
                        w.at((a.prog + c.prog) / 2 - me.prog, (a.u + c.u) / 2, 1.0); w.fx.bam(w.px, w.py, w.pz, -way, j == 0 ? hit * 0.24 : 0.8, c.v);
                    }
                    if (j == 0) { w.shake((fresh ? 0.20 : 0.06) + hit * 0.05); if (fresh) { w.slowmo(0.30, 0.10); w.sfx.play("land", 0.45 + hit * 0.09); w.sfx.play("carve", 0.5); quarrel(w, a, c, way * c.v * Mathf.sin(c.psi) > 0.5); } }
                }
                // whoever is behind eases off the other's tail
                if (d < 0) a.v -= dt * 3; else if (j > 0) c.v -= dt * 3;
            }
        }
        if (w.mode == OVER) { w.score = score; w.tricks = tricks; w.bestSpin = spin; w.tubeBest = tube; }
        if (w.mode == RIDE || w.mode == OVER) rank(w, dt); // the rest still have to come home
    }
    w.rebase(me.prog - before, real);
    dust(w, dt);
    w.fx.update(dt);
    w.trauma = Mathf.max(0, w.trauma - real * 1.5);
    w.white = Mathf.max(0, w.white - real * 2.4);
    w.inkT = Mathf.max(0, w.inkT - real);
    w.flT = Mathf.max(0, w.flT - real * 2.5);
    let fast: f32 = (me.boosting || me.pad > 0.2) && !w.menu ? 1 : 0;
    w.lines = damp(w.lines, fast, fast > w.lines ? 6 : 3, real);
    if (fast > 0 && w.rush < 0.04) { w.shake(0.42); w.white = Mathf.max(w.white, 0.10); }
    w.rush = damp(w.rush, fast > 0 ? 1 : 0, fast > 0 ? 5.5 : 2.6, real);
    w.zoom = damp(w.zoom, w.menu || w.mode == READY ? 0 : clamp((me.v - 15) / 22, 0, 0.55) + fast * 0.32, 4, real);
}

// two have bumped into each other: whoever was run into complains, and when that is said the other one answers
function quarrel(w: World, rival: Rider, me: Rider, mine: bool): void {
    if (w.mode != RIDE || w.voice.busy) return; // after the finish there is only the winner's word
    let hurt = mine ? rival : me, other = mine ? me : rival;
    if (w.voice.say(hurt.def, "bump", 1, hurt.id == 0 ? 1 : 0.9)) w.voice.later(other.def, "hit", w.voice.talk + 0.25, other.id == 0 ? 1 : 0.9);
}
// somebody has gone by. It has to last a second, or two side by side would never stop
function passing(w: World, dt: f32): void {
    let me = w.me;
    if (w.was == 0 || w.clock < 6 || me.fall > 0) { w.was = me.place; w.wasT = 0; return; }
    if (me.place == w.was) { w.wasT = 0; return; }
    w.wasT += dt; if (w.wasT < 0.9) return;
    if (me.place < w.was) w.voice.say(me.def, "pass", 0.7);
    else {
        let by = me; for (let k = 1; k < w.n; k++) { let p = w.ps[k]; if (p.place == me.place - 1) by = p; }
        if (by.id != 0 && by.prog - me.prog < 14 && <f32>Math.random() < 0.5) w.voice.say(by.def, "pass", 1, 0.85); else w.voice.say(me.def, "lost", 0.7);
    }
    w.was = me.place; w.wasT = 0;
}
function rank(w: World, dt: f32): void {
    let me = w.me;
    if (!w.race) return;
    let goal = L * <f32>w.laps;
    for (let k = 0; k < w.n; k++) {
        let p = w.ps[k];
        if (!p.done && p.prog >= goal && w.owned(p)) { p.done = true; p.doneT = w.clock - (p.prog - goal) / Mathf.max(1, p.v); }
        p.place = 1;
        for (let j = 0; j < w.n; j++) {
            if (j == k) continue;
            let o = w.ps[j];
            if (o.done && (!p.done || o.doneT < p.doneT) || !p.done && !o.done && o.prog > p.prog) p.place++;
        }
    }
    if (w.mode == OVER) return;
    if (w.mode == RIDE) passing(w, dt);
    let lap = <i32>(me.prog / L), was = <i32>((me.prog - me.v * 0.02) / L);
    if (me.prog > 10 && lap > was && lap < w.laps && w.popT > 1) {
        w.say(lap == w.laps - 1 ? "LAST LAP" : "LAP " + (lap + 1).toString(), "");
        w.sfx.play("horn", 0.6);
        if (lap == w.laps - 1) w.voice.later(me.def, "last", 0.5);
    }
    if (me.done) {
        w.mode = OVER; w.mt = 0;
        w.slowmo(0.3, 1.1);
        w.sfx.play(me.place == 1 ? "win" : "horn", 0.9);
        w.voice.later(me.def, me.place == 1 ? "win" : "lose", 0.7);
        spotOf(w, me, 1.2);
        w.fx.paper(w.px, w.py + 0.5, w.pz - 3, 110, 8);
        w.fx.trick(w.px, w.py, w.pz, 0xFFD23F, 1.6, me.v);
        w.white = 0.25; w.shake(0.4);
    }
}

function often(p: f32): bool { return <f32>Math.random() < p; }
// dust and grit off the wheels, leaves in the air, fireflies at night
function dust(w: World, dt: f32): void {
    let fx = w.fx;
    for (let k = 0; k < w.n; k++) {
        let p = w.ps[k];
        let d = p.prog - w.me.prog;
        if (w.mode > TITLE && w.mode < READY || d < -9 || d > 60 || p.v < 3 || p.fall > 0 || p.air) continue;
        if (w.rain + w.snow > 0.3 && (k > 0 || w.roof() < 0.5)) {
            // water off the wheels, or snow
            let much = smooth(4, 20, p.v), wh = w.snow > w.rain; w.at(d, p.u, 0.06);
            if (often(dt * (wh ? 26 : 34) * much)) fx.spray(w.px, w.py, w.pz + 0.45, 0, 0.42, 0.75, 1, 2.0 + 1.6 * much, wh ? 0.24 : 0.30, wh ? 0xF4F8FF : 0xB9C6D2);
        }
        let slide = smooth(0.6, 1, Mathf.abs(p.steer)) * smooth(15, 24, p.v);
        if (p.shake < 0.15 && slide < 0.3 && !p.brake) continue;
        w.at(d, p.u, 0.05);
        let x = w.px, y = w.py, z = w.pz + 0.45;
        if (often(dt * (p.shake * 46 + slide * 9 + iff(p.brake, 14, 0)))) fx.spray(x, y, z, p.steer * -0.5, 0.35, 0.9, 1, 2.2, 0.26 + 0.3 * p.shake, p.shake > 0.2 ? 0xCDB88C : 0xC9C6BE);
        if (p.shake > 0.3 && often(dt * 40)) fx.drops(x, y, z, 1, 3);
    }
    if (w.mode == READY && w.mt < 0.1) return;
    let warm = w.spot == 1;
    if (w.sky == 0 && often(dt * iff(warm, 26, iff(w.spot < 1, 7, 3)))) {
        let c: Array<u32> = warm ? [0xE8872B, 0xF2B632, 0xC9482A, 0xD9A441] : [0x9CC94A, 0x7FB23F, 0xC8D96A, 0x8CC23E];
        let d = rnd(2, 34), u = rnd(-11, 11);
        w.at(d, u, rnd(2.5, 7));
        fx.leaf(w.px, w.py, w.pz, c[<i32>rnd(0, 3.99)]);
    }
    if (w.sky == 0 && w.spot == 2 && w.place == 0 && often(dt * 20)) {
        let e: f32 = often(0.5) ? 1 : -1;
        w.at(rnd(4, 38), e * rnd(6.8, 15), rnd(0.3, 2.2));
        fx.firefly(w.px, w.py, w.pz);
    }
    // a light trail behind a sprint
    let me = w.me;
    if (me.fall <= 0 && w.mode != READY) {
        spotOf(w, me, 0.34);
        let x = w.px, y = w.py, z = w.pz + 0.5;
        fx.trail(x - 0.24, y + 0.30, z, x + 0.24, y + 0.30, z);
    } else fx.tn = 0;
}
