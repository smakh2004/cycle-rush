// The others in the room. The page around the game (net.js) talks to Firebase; this file only reads and writes the
// properties of the view model "Net": what the page sets is `room`, `clock`, `host` and `p0`..`p4`; what the game sets
// is `say` (what has been asked for) and `sent` (where our own bike, and the bots if we look after them, are).
//
//   room   "race;place;hour;sky;my seat;auto|rider,bike,who,name|..." five seats; who: 1 a person, 2 a bot, 3 nobody
//   clock  seconds since GO, negative before it, the same for everybody
//   pN     the last word from seat N, pack() below
import { Context } from "rive/host";
import { PropertyBoolean, PropertyNumber, PropertyString } from "rive/data";
import { clamp, damp, iff, TAU } from "./util";
import { ground, mid } from "./track";
import { Rider, T_WHIP, World } from "./state";
import { fell, tumbling } from "./sim";

const G: f32 = 13;
const EVERY: f32 = 0.1; // seconds between two words

export class Net {
    room: PropertyString? = null; clock: PropertyNumber? = null; host: PropertyBoolean? = null;
    say: PropertyString? = null; sent: PropertyString? = null;
    seat: Array<PropertyString?> = [null, null, null, null, null];
    heard: Array<string> = ["", "", "", "", ""];
    had: string = ""; race: string = ""; // the whole of `room` as last read, and the race it was about
    begun: bool = false; // false from the call to a new race until the curtain is shut: what we ride till then is the old one
    said: i32 = 0; logs: i32 = 0; due: f32 = 0;

    load(c: Context): void {
        let v = c.rootViewModel();
        if (v == null) return;
        this.room = v.getString("room"); this.clock = v.getNumber("clock"); this.host = v.getBoolean("host");
        this.say = v.getString("say"); this.sent = v.getString("sent");
        for (let k = 0; k < 5; k++) this.seat[k] = v.getString("p" + k.toString());
    }
    ask(what: string): void { let s = this.say; this.said++; if (s != null) s.value = this.said.toString() + " " + what; }

    // true when the page has sent us to a new race; begin() then takes its seats
    step(w: World): bool {
        let c = this.clock, h = this.host, r = this.room;
        if (c != null) w.netT = <f32>c.value;
        w.host = h != null && h.value;
        if (r == null) return false;
        let v = r.value;
        if (v == this.had) return false;
        this.had = v;
        if (v == "") { this.race = ""; return false; }
        let race = v.split(";")[0];
        if (race != this.race) { this.race = race; this.begun = false; return true; }
        if (w.live) this.seats(w, false);
        return false;
    }
    where(): i32 { let a = this.had.split(";"); return a.length > 1 ? I32.parseInt(a[1]) : 0; }
    begin(w: World): void {
        let a = this.had.split("|")[0].split(";");
        if (a.length < 6) return;
        w.live = true; w.pickM = 0; this.begun = true;
        w.place = I32.parseInt(a[1]); w.spot = I32.parseInt(a[2]); w.sky = I32.parseInt(a[3]); w.auto = a[5] == "1";
        for (let k = 0; k < 5; k++) this.heard[k] = "";
        this.seats(w, true);
    }
    // ps[0] is always us, the others follow in the order of their seats
    private seats(w: World, fresh: bool): void {
        let a = this.had.split("|"), mine = I32.parseInt(a[0].split(";")[4]), n = 1;
        for (let k = 0; k < 5; k++) {
            if (a.length < k + 2) break;
            let b = a[k + 1].split(","), none = b.length < 4 || b[2] == "3" && k != mine;
            if (none) continue;
            let p = w.ps[k == mine ? 0 : n]; if (k != mine) n++;
            let who = k == mine ? 0 : I32.parseInt(b[2]);
            p.seat = k; p.name = b[3];
            if (fresh) { p.def = I32.parseInt(b[0]); p.bike = I32.parseInt(b[1]); p.nT = -99; }
            else if (who == 2 && p.who == 1) { let u = p.u - mid(p.way, p.s); p.aiU = u; p.aiG = u; p.aiL = u; p.aiV = 0; p.aiT = 0; p.aiN = 0; } // somebody has left: a bot rides on
            p.who = who;
        }
        w.n = n;
    }
    hear(w: World): void {
        for (let k = 1; k < w.n; k++) {
            let p = w.ps[k], s = this.seat[p.seat];
            if (s == null || w.owned(p)) continue;
            let v = s.value;
            if (v == this.heard[p.seat] || v == "") continue;
            this.heard[p.seat] = v; unpack(p, v);
        }
    }
    tell(w: World, dt: f32): void {
        this.due -= dt;
        let o = this.sent;
        if (o == null || !this.begun || this.due > 0) return;
        this.due = this.due < -EVERY ? EVERY : this.due + EVERY;
        let s = "";
        for (let k = 0; k < w.n; k++) { let p = w.ps[k]; if (w.owned(p)) s += (s == "" ? "" : ";") + p.seat.toString() + "=" + pack(w, p); }
        o.value = s;
        if (w.auto && this.logs++ % 5 == 0) { let t = "ROOM " + w.mode.toString() + " " + w.netT.toString() + (w.host ? " host" : ""); for (let k = 0; k < 5; k++) for (let j = 0; j < w.n; j++) { let p = w.ps[j]; if (p.seat == k) t += " | " + p.name + (w.owned(p) ? "* " : " ") + p.prog.toString() + " " + p.u.toString() + " #" + p.place.toString() + (p.fall > 0 ? " down" : "") + (p.air ? " air" : "") + (p.done ? " done " + p.doneT.toString() : ""); } console.log(t); }
    }
}

function n(v: f32, k: f32): string { return "," + (<i32>Mathf.round(v * k)).toString(); }
function pack(w: World, p: Rider): string {
    let f = (p.air ? 1 : 0) + (p.boosting ? 2 : 0) + (p.done ? 4 : 0) + (p.pump ? 8 : 0);
    return (<i32>Mathf.round(w.netT * 1000)).toString() + n(p.prog, 100) + n((p.air ? p.x : p.u) - mid(p.way, p.s), 100) + n(p.v, 100) + n(p.psi, 1000) + n(p.lean, 1000) + "," + f.toString()
        + n(p.steer, 100) + n(p.y, 100) + n(p.vy, 100) + n(p.airT, 100) + n(p.spin, 100) + n(p.spinV, 100) + n(p.flip, 100) + n(p.flipV, 100) + "," + p.kind.toString()
        + n(p.grab, 100) + n(p.whirl, 100) + n(p.fall, 100) + "," + p.way.toString() + n(p.doneT, 100) + "," + p.stars.toString();
}
function unpack(p: Rider, v: string): void {
    let a = v.split(",");
    if (a.length < 22) return;
    let g = (i: i32, k: f32): f32 => <f32>I32.parseInt(a[i]) / k;
    let t = g(0, 1000);
    if (t < p.nT) return; // overtaken on the way
    p.nT = t; p.nProg = g(1, 100); p.nU = g(2, 100); p.nV = clamp(g(3, 100), 0, 60); p.nPsi = g(4, 1000); p.nLean = g(5, 1000);
    let f = I32.parseInt(a[6]); p.nAir = (f & 1) != 0; p.boosting = (f & 2) != 0; p.pump = (f & 8) != 0;
    p.nSteer = g(7, 100); p.nY = g(8, 100); p.nVy = g(9, 100); p.nAirT = g(10, 100); p.nSpin = g(11, 100); p.nSpinV = g(12, 100); p.nFlip = g(13, 100); p.nFlipV = g(14, 100);
    p.kind = <i32>clamp(g(15, 1), 0, 6); p.nGrab = g(16, 100); p.nWhirl = g(17, 100); p.nFall = g(18, 100);
    p.nWay = <i32>clamp(g(19, 1), -1, 1); p.stars = I32.parseInt(a[21]);
    if ((f & 4) != 0) { p.done = true; p.doneT = g(20, 100); }
}

// A bike that is ridden somewhere else: from its last word on to where it must be by now, and gently there
export function follow(w: World, p: Rider, dt: f32): void {
    p.phase += dt;
    p.safe = Mathf.max(0, p.safe - dt); p.cool = Mathf.max(0, p.cool - dt); p.wob = Mathf.max(0, p.wob - dt * 0.85); p.shove = 0; p.pad = 0; p.shake = 0;
    if (p.nT < -90) { p.prog += p.v * dt; return; } // not a word yet
    if (p.nFall > 1 && !p.down) { p.down = true; fell(w, p); }
    if (p.nFall <= 0) p.down = false;
    if (p.fall > 0) { tumbling(w, p, dt); return; }
    let late = w.netT - p.nT, age = clamp(late, 0, 0.7), quiet = late > 0.9;
    let was = p.s, rel = p.u - mid(p.way, was), v = quiet ? 0 as f32 : p.nV;
    p.v = damp(p.v, v, 9, dt);
    p.psi = damp(p.psi, p.nPsi, 10, dt); p.lean = damp(p.lean, p.nLean, 10, dt); p.steer = damp(p.steer, p.nSteer, 10, dt);
    p.prog += p.v * Mathf.cos(p.psi) * dt;
    let miss = p.nProg + p.nV * Mathf.cos(p.nPsi) * age - p.prog;
    p.prog += Mathf.abs(miss) > 14 ? miss : miss * (1 - Mathf.exp(-5 * dt));
    if (p.way != p.nWay) { rel = p.u - mid(p.nWay, p.s); p.way = p.nWay; }
    rel = damp(rel, p.nU + p.nV * Mathf.sin(p.nPsi) * Mathf.min(age, 0.3), 9, dt);
    p.u = rel + mid(p.way, p.s); p.x = p.u;
    p.roll += p.v / 0.34 * dt;
    let y = p.nY + p.nVy * age - 0.5 * G * age * age, land = ground(p.u, p.s);
    if (p.nAir && (y > land || p.nVy - G * age > 0)) {
        if (!p.air) { p.air = true; p.y = Mathf.max(land, y); p.spin = p.nSpin; p.flip = p.nFlip; }
        p.y = damp(p.y, y, 18, dt); p.vy = p.nVy - G * age; p.airT = p.nAirT + age;
        p.spin = damp(p.spin, p.nSpin + p.nSpinV * age, 16, dt); p.flip = damp(p.flip, p.nFlip + p.nFlipV * age, 16, dt);
        p.grab = damp(p.grab, p.nGrab, 13, dt);
        let on = p.kind >= T_WHIP && p.nGrab > 0.4 && p.nWhirl > 0 && p.nWhirl < 1, t = Mathf.min(1, p.nWhirl + iff(on, age * 1.9, 0));
        p.whirl = t < p.whirl - 0.4 ? t : damp(p.whirl, t, 16, dt);
    } else {
        if (p.air) { p.air = false; p.thud = clamp(-p.vy * 0.022, 0, 0.17); p.spin = 0; p.flip = 0; p.vy = 0; }
        p.grab = damp(p.grab, 0, 13, dt); if (p.grab < 0.12) { p.kind = 0; p.whirl = 0; }
        p.y = land;
    }
    p.crouch = damp(p.crouch, p.air ? (p.vy > 0 ? 0.9 : 0.4) as f32 : iff(p.boosting, 0.9, 0.5), 8, dt); p.thud = damp(p.thud, 0, 6, dt);
    let coast = p.air || !p.pump || Mathf.abs(p.lean) > 0.36 && !p.boosting;
    p.cad = damp(p.cad, coast ? 0 : Mathf.min(p.v * 0.50, iff(p.boosting, 11.5, 9.6)), 5, dt); p.crank = (p.crank + p.cad * dt) % TAU;
}
