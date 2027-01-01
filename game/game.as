// Cycle Rush: a bicycle race on a road along the coast. This file wires it to the screen, the keys, the
// pointer and the pads.
//
//   state.as  riders, bikes, the world       sim.as    riding, tricks, rivals, the race
//   track.as  the shape of the course        rider.as  bodies, bikes and poses
//   forest.as the coast and the hours        cam.as    the camera
//   gfx.as    the GPU renderer               fx.as     dust, leaves and trails
//   hud.as    readouts and menus             sfx.as    sounds
import { EL, ER, FALL, MOUNT, POINTS, Rag, SL, SR, WL, WR } from "./rag";
import { Layout, Context } from "rive/host";
import { Renderer } from "rive/renderer";
import { Mat2D } from "rive/mat2d";
import { BlendMode } from "rive/paint";
import { ImageSampler } from "rive/image";
import { GamepadEvent, KeyboardEvent, PointerEvent } from "rive/events";
import { sgn, Bone, clamp, damp, iff, lerp, smooth, PI, TAU } from "./util";
import { Gfx, Look, M_BARK, M_HOLO, M_PAINT, M_ROCK, M_WOOD, M_STRIPE, M_LAMP, M_LEAF } from "./gfx";
import { BLOB, BOX, CONE, CYL, NUGGET, SPHERE } from "./mesh";
import { lampOn, buildForest, light, shut } from "./forest";
import { F_CELL, F_GLOW, F_JET, F_BEAM, F_HALO, F_WAKE, O_AXIS, O_FACE, O_FLAT } from "./fx";
import { M_GOLD } from "./gfx";
import { drawBike, drawFallen, drawRider, fallenBike, Pose, RAISE } from "./rider";
import { Cam } from "./cam";
import { A_BACK, A_CAM, A_LEFT, A_LEVEL, A_MENU, A_NEXT, A_PICK, A_RIGHT, A_RIVALS, A_SKY, A_SOUND, Hud } from "./hud";
import { BIKE, BIKES, BUOY, CAN, HOURS, PICKS, RIDERS, Item, LOG, MODE, ORDER, OVER, RAMP, READY, RIDE, RIDER, ROCK, SPOT, Rider, T_BARS, T_CANCAN, T_NOHAND, T_SUPER, T_TABLE, T_WHIP, TITLE, World } from "./state";
import { prop } from "./props";
import { dressed } from "./weather";
import { Touch } from "./touch";
import { Net } from "./net";
import { Quality } from "./quality";
import { clock } from "rive/os";
import { demo, setup, spotOf, start, step, visit } from "./sim";
import { wrapS, grade, L, mid, pave, PLACE, POSTS, split, town, veer, wayOf, wide } from "./track";

const HOME: f32 = -0.64; // the turntable comes to rest with them face to face with whoever is choosing
const ASIDE: f32 = 1.80; // and their bike side-on behind them
const STAGE: f32 = -2.9; // how far across the road the turntable is

const LEVELS: StaticArray<f64> = [1, 0.85, 0.7, 0.58, 0.48]; // of the pixels' own size, step by step down

export class Game extends Layout {
    w: World = new World();
    cam: Cam = new Cam();
    hud: Hud = new Hud();
    look: Look = new Look();
    g: Gfx? = null;
    ctx: Context? = null;
    width: f64 = 0;
    height: f64 = 0;
    scale: f64 = 1;
    dt: f32 = 0;
    tod: f32 = 0;
    pose: Array<Pose> = [];
    aim: Pose = new Pose();
    model: Pose = new Pose();
    shown: i32 = -1; shownT: f32 = 0;
    yaw: f32 = 0; yawV: f32 = 0; drag: bool = false; free: bool = false; dragX: f32 = 0;
    next: i32 = 0;    // the page the curtain is hiding: 0 the title, 5 the race
    deck: Bone = new Bone();
    wheel: Bone = new Bone();
    leaf: Bone = new Bone();
    net: Net = new Net();
    met: i32 = -1; tried: i32 = -1; // the rider and the bike last spoken for
    legs: Rag = new Rag(); // for walking
    keys: StaticArray<bool> = new StaticArray<bool>(8); // left right up down (wasd), then the arrows
    space: bool = false; shift: bool = false;
    padX: f32 = 0; padPump: bool = false; padBrake: bool = false; padJump: bool = false; padBoost: bool = false; padTrick: i32 = 0; padFlip: f32 = 0;
    trickKey: i32 = 0; flipKey: i32 = 0; // held: the key's code. A flip only counts when its key goes down in the air
    pads: StaticArray<bool> = new StaticArray<bool>(16);
    jumped: bool = false; feat: i32 = 0; face: f32 = 0.42; surge: f32 = 0;
    said: bool = false;
    touch: Touch = new Touch(); hovers: i32 = 0; lastX: f32 = -99; lastY: f32 = -99; // moves seen since the last press ended, and where that was
    // a slow machine gets fewer pixels (quality.as); a turning phone sends several sizes, and the last one counts
    quality: Quality = new Quality(5); script: f64 = 0; settle: f64 = 0;
    test: string = "";

    override init(context: Context): bool {
        this.ctx = context;
        this.hud.load(context);
        this.net.load(context);
        this.w.sfx.load(context); this.w.voice.load(context);
        for (let k = 0; k < 5; k++) this.pose.push(new Pose());
        setup(this.w);
        // for captures and checks: --arg spot=-1|0|1|2 (day, morning, sunset, night), place=0|1|2, menu=1..4, auto=0|1|2, at=<metres>, rider=, bike=, test=air|boost|wipe|post|bump
        let a = context.arg("spot");
        if (a != null) this.w.spot = I32.parseInt(a);
        a = context.arg("place");
        if (a != null) this.w.place = I32.parseInt(a);
        visit(this.w, this.w.place);
        a = context.arg("sky"); // 0 clear, 1 rain, 2 snow
        if (a != null) { this.w.sky = I32.parseInt(a); this.w.rain = this.w.sky == 1 ? 1 : 0; this.w.snow = this.w.sky == 2 ? 1 : 0; }
        a = context.arg("rider");
        if (a != null) { this.w.pickR = I32.parseInt(a); demo(this.w); }
        a = context.arg("bike");
        if (a != null) { this.w.pickB = I32.parseInt(a); demo(this.w); }
        a = context.arg("bare");
        if (a != null) this.w.bare = I32.parseInt(a);
        a = context.arg("yaw"); // with bare: which way the chosen rider faces
        if (a != null) this.face = <f32>F32.parseFloat(a);
        a = context.arg("menu");
        if (a != null) this.go(I32.parseInt(a));
        a = context.arg("auto");
        if (a != null) { this.w.auto = true; this.w.level = I32.parseInt(a); start(this.w); }
        a = context.arg("test");
        if (a != null) { this.test = a; start(this.w); }
        a = context.arg("trick"); // with test=air: 1..6 as in state.as, 7 over the back, 8 over the front
        if (a != null) this.feat = I32.parseInt(a);
        a = context.arg("at");
        if (a != null) for (let k = 0; k < 5; k++) { let p = this.w.ps[k]; p.prog += <f32>F32.parseFloat(a); p.way = wayOf(p.u, p.s); p.u += mid(p.way, p.s); }
        this.tod = <f32>this.w.spot;
        return true;
    }

    private begin(): bool {
        if (this.g != null) return true;
        let c = this.ctx;
        if (c == null) return false;
        let toon = c.shader("toon"), fx = c.shader("fx"), post = c.shader("post"), clouds = c.shader("clouds"), air = c.shader("air");
        let canvas = c.gpuCanvas();
        if (toon == null || fx == null || post == null || clouds == null || air == null || canvas == null) return false;
        let g = new Gfx(c, canvas, toon, fx, post, clouds, air);
        if (g.place(PLACE)) buildForest(g);
        this.g = g;
        this.size();
        return true;
    }
    private size(): void {
        let g = this.g;
        if (g == null || this.width < 1 || this.height < 1) return;
        // full resolution up to about 1080p, half of that on a phone, less again where it runs slowly
        let w = this.width * this.scale, h = this.height * this.scale, most: f64 = Math.min(this.width, this.height) < 560 ? 1100000 : 2200000;
        let s = Math.min(1, Math.sqrt(most / (w * h))) * LEVELS[this.quality.level];
        g.resize(<u32>Math.max(16, Math.round(w * s)), <u32>Math.max(16, Math.round(h * s)));
    }
    override resize(width: f64, height: f64, scale: f64): void {
        let first = this.width < 1;
        this.width = width;
        this.height = height;
        this.scale = scale > 0 ? scale : 1;
        this.hud.fit(<f32>width, <f32>height); this.touch.reach = 0.15 * <f32>Math.min(width, height);
        if (first) this.size(); else this.settle = 0.15;
    }

    override advance(seconds: f64): bool {
        if (!this.begin()) return true;
        let from = clock(), sized = this.quality.tick(seconds, this.script);
        if (this.settle > 0) { this.settle -= seconds; if (this.settle <= 0) { sized = true; this.quality.restart(); } }
        if (sized) this.size();
        let w = this.w;
        this.dt = clamp(<f32>seconds, 0, 0.05);
        // the page has found a room and it is time: off behind the curtain
        if (this.net.step(w)) { w.paused = false; this.swap(5); this.hud.going = this.net.where(); }
        if (w.live) this.net.hear(w);
        this.steer();
        // riders, bikes and modes are always looked at on the first road, in the morning
        let shop = w.mode > TITLE && w.mode < SPOT, to = shop ? ORDER[0] : w.place;
        if (to != PLACE) { visit(w, to); let g = this.g; if (g != null && g.place(PLACE)) buildForest(g); w.rebase(0); w.white = 0.5; }
        step(w, this.dt);
        this.report();
        if (w.live && w.mode >= READY) this.net.tell(w, this.dt);
        this.tod = damp(this.tod, shop ? 0 as f32 : <f32>w.spot, 2.5, this.dt);
        w.rain = damp(w.rain, w.sky == 1 && !shop ? 1 : 0, 2.2, this.dt); w.snow = damp(w.snow, w.sky == 2 && !shop ? 1 : 0, 2.2, this.dt);
        w.sfx.rain = w.rain * (1 - 0.75 * w.roof()); w.sfx.snow = w.snow * (1 - 0.75 * w.roof());
        w.sfx.want = w.place * 3 + (w.spot < 0 ? 1 : (w.spot == 2 ? 2 : 0)) as i32;
        // whoever is looked at says hello, once the choice has settled; a new bike gets a word too
        if (w.mode == RIDER && this.met != w.pickR) { this.met = w.pickR; w.voice.hush(); w.voice.later(w.pickR, "pick", 0.35); }
        if (w.mode == BIKE && this.tried != w.pickB) { if (this.tried >= 0) w.voice.later(w.pickR, "bike", 0.4); this.tried = w.pickB; }
        if (!w.still) w.voice.step(this.dt, w.sfx.mute);
        w.sfx.duck = w.voice.talk > 0 ? 0.55 : 1;
        w.sfx.beds(w.menu ? 0 : clamp(w.me.v / 26, 0, 1), !w.menu && w.me.tube > 0, w.me.boosting && !w.menu,
            // softer when the race is paused, and for a moment after a crash
            (w.still ? 0.40 : (w.me.fall > 0 && !w.menu ? 0.62 : (w.menu ? 0.85 : 1))) as f32, this.dt);
        for (let k = 0; k < w.n; k++) this.hold(w.ps[k], this.pose[k]);
        if (w.mode == RIDER || w.mode == BIKE || w.mode == MODE) this.portrait();
        if (this.hud.wipe >= 0) {
            let was = this.hud.wipe;
            this.hud.wipe += this.dt / iff(this.next == 5, 1.9, 0.78);
            if (was < 0.5 && this.hud.wipe >= 0.5) { if (this.next == 0) { demo(w); w.rebase(0); this.hud.fresh(); } else if (this.next == 5) { this.net.begin(w); start(w); } else this.go(this.next); }
            if (this.hud.wipe >= 1) this.hud.wipe = -1;
        }
        let g = this.g;
        if (g != null) {
            g.time = w.time;
            this.cam.update(w, g, w.still ? 0 : this.dt);
        }
        this.script = clock() - from;
        return true;
    }

    private steer(): void {
        let w = this.w, p = w.me, k = this.keys, f0 = this.touch;
        f0.step(w, this.dt);
        if (w.auto || w.menu || w.mode == OVER) return;
        let x: f32 = (k[1] || k[5] ? 1 : 0) - (k[0] || k[4] ? 1 : 0) as f32;
        if (Mathf.abs(this.padX) > 0.15) x = this.padX;
        if (f0.on && x == 0) x = f0.steer;
        p.steer = damp(p.steer, x, 14, this.dt);
        p.pump = k[2] || k[6] || this.padPump || f0.pump;
        p.brake = k[3] || k[7] || this.padBrake || f0.brake;
        p.nitro = this.shift || this.padBoost || f0.sprint;
        let t = this.trickKey, f = this.flipKey;
        p.want = t == 74 ? T_TABLE : (t == 75 ? T_SUPER : (t == 76 ? T_WHIP : (t == 85 ? T_BARS : (t == 73 ? T_NOHAND : (t == 79 ? T_CANCAN : (f0.want != 0 ? f0.want : this.padTrick))))));
        if (!p.air) { this.flipKey = 0; this.padFlip = 0; }
        p.flipIn = f == 83 || f == 264 ? 1 : (f == 87 || f == 265 ? -1 : (f0.flip != 0 ? f0.flip : this.padFlip));
        let hold = this.space || this.padJump;
        if (p.hold && !hold && !p.air && w.mode == RIDE) p.let = true;
        p.hold = hold;
        if (this.test == "wipe" && w.mode == RIDE) { p.pump = true; p.steer = clamp((0.8 - p.u) * 0.5 - p.psi * 1.2, -1, 1); }
        if (this.test == "wipe" && w.mode == RIDE && w.mt > 3.4) { this.test = ""; w.me.safe = 0; w.items.push(new Item(ROCK, w.me.s + 0.6, w.me.u, 0)); }
        if (this.test == "cone" && w.mode == RIDE) {
            // the first one after a few seconds is put in the way
            p.pump = true; p.steer = clamp((1.2 - p.u) * 0.5 - p.psi * 1.2, -1, 1);
            for (let j = 0; j < w.items.length; j++) { let i = w.items[j], d = wrapS(i.s - p.s); if (i.kind != BUOY) { if (i.kind >= RAMP && d < 25) i.u = -3; } else if (i.gone <= 0 && d < 6 && w.mt > 3) i.u = p.u + 0.2; }
        }
        if (this.test == "post" && w.mode == RIDE) {
            // along the pavement into the first thing that stands there
            p.pump = true;
            if (w.mt > 0.3 && w.mt < 5) { p.safe = 0; let a = POSTS[PLACE * 54 + (<i32>(p.s / 20) + 1) % 54]; if (a.length > 0 && p.fall <= 0 && w.falls == 0) p.u = damp(p.u, a[1], 6, this.dt); }
        }
        if (this.test == "bump" && w.mode == RIDE) {
            // two of them pulled together, again and again
            let o = w.ps[1]; p.pump = true; o.prog = damp(o.prog, p.prog + 0.3, 3, this.dt); p.steer = clamp((o.u - p.u) * 0.8 - p.psi, -1, 1);
        }
        if (this.test == "boost" && w.mode == RIDE) { p.pump = true; p.boost = 1; p.nitro = w.mt > 0.8; p.steer = clamp((1.2 - p.u) * 0.5 - p.psi * 1.2, -1, 1); }
        if (this.test == "air" && w.mode == RIDE && w.mt > 0.6) {
            // over the first ramp with a full spin
            p.pump = true;
            if (!p.air) { p.steer = clamp((1.9 - p.u) * 0.5 - p.psi, -1, 1); if (w.items[6].kind == RAMP) { w.items[6].s = 34; w.items[6].u = -1.9; } p.steer = clamp((-1.9 - p.u) * 0.5 - p.psi * 1.2, -1, 1); }
            else { this.jumped = true; if (this.feat >= 7) p.flipIn = Mathf.abs(p.flip) < 5.3 ? (this.feat == 7 ? 1 : -1) as f32 : 0; else if (this.feat == 0) p.steer = Mathf.abs(p.spin) < 5.2 ? 1 : 0;
                p.want = p.airT > 0.12 && p.airT < 0.75 && this.feat < 7 ? (this.feat == 0 ? 1 : this.feat) : 0; if (this.feat > 0) p.steer = 0; }
        }
    }
    private report(): void {
        let c = this.ctx, w = this.w;
        if (c == null || !w.auto || this.said || w.mode != OVER) return;
        this.said = true;
        let s = "result: place " + w.me.place.toString() + " in " + w.clock.toString() + "s, score " + w.score.toString() + ", stars " + w.me.stars.toString()
            + ", tricks " + w.tricks.toString() + ", falls " + w.falls.toString() + ", draft " + w.tubeBest.toString() + "s, spin " + w.bestSpin.toString() + "; gaps";
        for (let k = 1; k < w.n; k++) s += " " + (w.ps[k].prog - w.me.prog).toString();
        c.log(s);
    }

    // ---- poses -----------------------------------------------------------------------------------
    private hold(p: Rider, o: Pose): void {
        let q = this.aim, w = this.w, t = p.phase;
        let c = p.crouch, l = p.lean, turn = p.crank;
        let fast = smooth(16, 30, p.v), who = p.def, sn = Mathf.sin(turn), eff = clamp(p.cad / 9, 0, 1);
        // back in the saddle as the bike comes up
        q.ride = p.fall <= 0.60 ? 1 : 0;
        q.crank = p.crank; q.free = 0; q.legs = 0; q.kick = 0; q.knee = 0; q.up = 0; q.fist = 0;
        q.face = 0; q.feet = 0.14; q.footX = 0; q.fwd = 0; q.stride = 0; q.sign = 0; q.le = 0; q.re = 0;
        q.drop = 0; q.stand = 0; q.open = 0; q.dab = 0; q.can = 0;
        let sitting = w.mode == READY && p.v < 1, climb = grade(p.s);
        // A road rider: hips still on the saddle, back flat, elbows soft, eyes up the road. Legs do the work;
        // the pelvis barely rocks and the shoulders answer it.
        q.tilt = 0.030 * sn * eff; q.twist = -0.025 * sn * eff - p.steer * 0.08; q.roll = -0.016 * sn * eff + l * 0.10;
        q.hx = 0.007 * sn * eff - l * 0.04; q.hy = 1.100 + 0.004 * Mathf.sin(turn * 2) * eff - p.thud * 0.7; q.hz = -0.205 - p.thud * 0.3;
        q.bend = 0.86 + 0.10 * fast + p.thud * 1.3 + 0.010 * Mathf.sin(t * 2.4); q.nod = 0.04 + p.thud * 1.2; q.wind = clamp(p.v / 22, 0, 1);
        // fast and straight: down in the drops, out of the wind
        let low = smooth(19, 23, p.v) * (1 - smooth(0.10, 0.25, Mathf.abs(l)));
        q.drop = low; q.bend += 0.20 * low; q.nod -= 0.05 * low;
        q.look = clamp(-p.steer * 0.30 - l * 0.34, -0.6, 0.6);
        // a glance over the shoulder for whoever is coming
        if (p.v > 8 && Mathf.abs(l) < 0.12) q.look += 0.75 * smooth(0.93, 0.98, Mathf.sin(t * 0.55 + <f32>who * 1.9)) * (who % 2 == 0 ? 1 : -1);
        q.lx = 0.10; q.ly = -0.30; q.lz = 0; q.lo = 0.20; q.rx = 0.10; q.ry = -0.30; q.rz = 0; q.ro = 0.20;
        // the inside knee drops towards the bend
        q.open = clamp(l * 2.2, -0.75, 0.75) * smooth(0.18, 0.34, Mathf.abs(l));
        // out of the saddle to sprint, and now and then to climb
        let up = p.boosting ? 1 as f32 : smooth(0.022, 0.034, climb) * eff * smooth(-0.1, 0.4, Mathf.sin(t * 0.5 + <f32>who)) * (1 - smooth(0.15, 0.30, Mathf.abs(l)));
        if (up > 0.01 && !p.air) {
            let d: f32 = p.boosting ? 1 : 0;
            q.stand = up; q.drop = lerp(q.drop, d, up); q.open *= 1 - up;
            q.hy = lerp(q.hy, 1.112 + 0.008 * Mathf.sin(turn * 2), up); q.hz = lerp(q.hz, -0.075, up); q.bend = lerp(q.bend, 0.90 + 0.20 * d, up);
            q.hx = lerp(q.hx, 0.030 * sn, up); q.tilt = lerp(q.tilt, 0.060 * sn, up); q.roll = lerp(q.roll, -0.045 * sn, up);
        }
        // knocked: thrown over to one side, feet off the pedals and knees out for balance, a look at whoever that was
        q.say = 0;
        if (p.wob > 0.01 && !p.air && p.fall <= 0) {
            let a = smooth(0, 0.75, p.wob), sw = Mathf.sin(13 * (1 - p.wob) + 0.5) * p.wobD * a;
            q.legs = 0.62 * smooth(0.40, 0.75, p.wob); q.knee = 0.75 * a; q.stand *= 1 - a; q.open = 0; q.drop *= 1 - a;
            q.bend -= 0.26 * a; q.hy += 0.025 * a; q.hx += 0.05 * sw; q.roll -= 0.34 * sw; q.twist += 0.22 * sw; q.tilt += 0.12 * sw;
            q.look = lerp(q.look, 0.70 * p.wobD, smooth(0.15, 0.6, p.wob)); q.nod -= 0.10 * a; q.say = 0.9 * smooth(0.35, 0.8, p.wob);
        }
        // wound up for a hop: low and back, elbows bent
        if (p.hold && !p.air) { q.hy = 1.075; q.hz = -0.30; q.bend = 1.18; q.drop = 0; }
        if (p.brake && !p.air) { q.hz -= 0.05; q.bend += 0.05; q.drop = 0; }
        if (BIKES[p.bike].art == 0 || BIKES[p.bike].art >= 3) q.drop *= 0.25; // no drops to reach for
        if (sitting) {
            // over the top tube, one foot down, the other ready on its pedal
            q.dab = 1; q.hy = 0.985; q.hx = 0.075; q.hz = -0.03; q.bend = 0.66; q.tilt = 0; q.roll = 0; q.twist = 0;
            q.look = 0.22 * Mathf.sin(t * 0.7 + <f32>who * 2); p.crank = 4.2; q.crank = 4.2;
        }
        if (p.air) {
            // level pedals, off the saddle, arms and legs soft to meet the road
            let reach = clamp(p.airT * 2, 0, 1);
            q.hy = lerp(1.115, 1.085, reach); q.hz = -0.24; q.bend = 1.00; q.stand = 0; q.drop = 0; q.open = 0; q.tilt = 0;
            // tucked up small to go over
            let tuck = smooth(1, 5, Mathf.abs(p.flipV)) * (1 - p.grab);
            q.bend += 0.22 * tuck; q.hz += 0.05 * tuck; q.nod += (p.flipV > 0 ? -0.35 : 0.25) * tuck;
            if (p.kind != 0 && (p.want == p.kind || p.kind >= T_WHIP && p.whirl > 0)) this.trick(p, q);
        }
        if (w.mode == OVER && w.mt > 0.6 && p.id == 0) {
            // freewheeling home, hands on the bars, getting their breath back
            let br = Mathf.sin(w.time * 3.4);
            q.stand = 0; q.drop = 0; q.bend = 0.80 + 0.030 * br; q.hy = 1.10; q.hz = -0.19; q.look = -0.45; q.nod = 0.05 + 0.03 * br; q.mood = 1;
        } else q.mood = p.air ? 1 : 2;
        // hands: round the bars, shifting their hold; two fingers go to the brakes; on the start line they drum
        q.fingers(0.70, 0.55, 0, 0.035, t * 1.6);
        if (p.brake && !p.air) for (let i = 0; i < 2; i++) { q.cl[i] = 0.34 + 0.05 * Mathf.sin(t * 9); q.cr[i] = 0.34 + 0.05 * Mathf.sin(t * 9 + 1); }
        if (sitting) for (let i = 0; i < 4; i++) { q.cr[i] = 0.66 - 0.34 * Mathf.max(0, Mathf.sin(w.time * 7.5 - <f32>i * 0.8)) * smooth(-0.2, 0.3, Mathf.sin(w.time * 1.1)); q.cl[i] = 0.62 + 0.05 * Mathf.sin(w.time * 1.7 - <f32>i * 0.6); }
        if (p.air) {
            q.fingers(0.78, 0.65, 0, 0.02, t * 2);
            if (q.free > 0.3) q.fingers(iff(p.kind == T_NOHAND, 0.06, 0.24), 0.05, iff(p.kind == T_NOHAND, 1, 0.5), 0.09, w.time * 7);
        }
        // thrown open in the fall, flat on the road to push up, then closing round the bars
        if (p.fall > 0.70) { let a = smooth(1.0, 1.5, FALL - p.fall); q.fingers(lerp(0.16, 0.06, a), 0.1, lerp(0.8, 0.45, a), lerp(0.16, 0.02, a), w.time * 11); }
        q.blink = (w.time * 0.31 + <f32>p.id * 0.37) % 1 < 0.03 ? 1 : 0;
        
        o.follow(q, 1, this.dt * w.slow);
    }
    // What the body does; the bike's part of it is in rider()
    private trick(p: Rider, q: Pose): void {
        let t = p.kind, sd: f32 = p.def % 2 == 0 ? 1 : -1;
        q.hy = 1.10; q.hz = -0.20; q.bend = 1.06;
        if (t == T_TABLE) { q.hx = -0.05 * sd; q.knee = 0.35; q.roll = -0.12 * sd; }
        else if (t == T_SUPER) { q.legs = 1; q.kick = 1; q.hy = 1.22; q.hz = -0.42; q.bend = 1.42; q.nod = -0.15; }
        else if (t == T_NOHAND) {
            // sitting up, chest open, arms wide
            q.free = 1; q.hy = 1.09; q.hz = -0.19; q.bend = 0.30; q.nod = -0.18; q.fist = 0; q.knee = 0.20;
            q.lx = 0.02; q.ly = 0.14; q.lo = 0.46; q.rx = 0.02; q.ry = 0.14; q.ro = 0.46; q.le = 0.2; q.re = 0.2;
        } else if (t == T_CANCAN) { q.can = 1; q.hx = 0.05; q.hy = 1.20; q.hz = -0.24; q.bend = 1.10; q.roll = 0.16; q.tilt = -0.18; q.look = 0.25; }
        else if (t == T_WHIP) {
            // feet up out of the way, all the weight on the hands
            let off = smooth(0, 0.12, p.whirl) * (1 - smooth(0.84, 0.98, p.whirl));
            q.legs = off; q.kick = 0.22 * off; q.knee = 0.7 * off; q.hy = lerp(1.12, 1.36, off); q.hz = lerp(-0.20, -0.16, off); q.bend = lerp(1.0, 1.22, off); q.hx = -0.06 * sd * off;
        } else {
            // the bars go round between his hands
            let off = smooth(0, 0.10, p.whirl) * (1 - smooth(0.84, 0.97, p.whirl));
            q.free = off; q.bend = 0.80; q.knee = -0.25; q.hz = -0.24; q.nod = 0.25; q.fist = 0.2;
            q.lx = 0.24; q.ly = -0.20; q.lo = 0.20 + 0.10 * Mathf.sin(p.whirl * TAU); q.rx = 0.24; q.ry = -0.20; q.ro = 0.20 - 0.10 * Mathf.sin(p.whirl * TAU);
        }
    }
    private pts: StaticArray<f32> = new StaticArray<f32>(60);
    private rider(g: Gfx, p: Rider, o: Pose): void {
        let w = this.w;
        let d = p.prog - w.me.prog;
        if (d < -8 || d > 170) return;
        // nobody rides between you and the lens
        if (p.id != 0 && (d < 1.8 || w.mode == OVER) && w.mode != READY) {
            spotOf(w, p, 0.9);
            let c = this.cam, x = w.px - c.x, y = w.py - c.y, z = w.pz - c.z;
            if (x * x + y * y + z * z < iff(w.mode == OVER, 30, 7)) return;
        }
        let b = this.deck, bd = BIKES[p.bike], tall = RIDERS[p.def].tall;
        let fall = p.fall > 0 ? FALL - p.fall : -1 as f32;
        spotOf(w, p, p.shake * 0.035 * Mathf.sin(w.time * 47 + p.phase * 9));
        let blur = smooth(4, 14, p.v);
        // forward is the heading laid along the hill, up square to it
        let psi = p.psi + (PLACE == 4 ? Mathf.atan(veer(p.way, p.s) - w.tilt) : 0), c = Mathf.cos(psi), s = Mathf.sin(psi), gr = grade(p.s);
        b.reset();
        b.cx = s; b.cy = gr * c; b.cz = -c;
        let l = Mathf.sqrt(1 + b.cy * b.cy);
        b.cx /= l; b.cy /= l; b.cz /= l;
        b.bx = -b.cx * b.cy; b.by = 1 - b.cy * b.cy; b.bz = -b.cz * b.cy;
        l = Mathf.sqrt(b.bx * b.bx + b.by * b.by + b.bz * b.bz);
        b.bx /= l; b.by /= l; b.bz /= l;
        b.ax = b.by * b.cz - b.bz * b.cy; b.ay = b.bz * b.cx - b.bx * b.cz; b.az = b.bx * b.cy - b.by * b.cx;
        b.x = w.px; b.y = w.py; b.z = w.pz;
        if (fall >= 0) {
            // the points of the fall, put into the world; for the last of it the ride shows through again
            let r = p.rag;
            for (let k = 0; k < POINTS; k++) { w.at(r.p0 + r.x[k * 3 + 2] - w.me.prog, r.x[k * 3] + mid(p.way, wrapS(r.p0 + r.x[k * 3 + 2])), r.x[k * 3 + 1]); this.pts[k * 3] = w.px; this.pts[k * 3 + 1] = w.py; this.pts[k * 3 + 2] = w.pz; }
            fallenBike(this.pts, bd.wheel, this.wheel);
            drawBike(g, this.wheel, bd, tall, p.roll, p.crank, 0.5 * smooth(0, 0.4, fall) * (1 - smooth(3.10, 3.55, fall)), 0, 0);
            drawRider(g, p.id, b, p.def, o, d > 14, b, 0);
            drawFallen(g, p.id, tall, this.pts, 1 - smooth(FALL - MOUNT, FALL, fall));
            return;
        }
        if (p.air) b.move(0, 0.85, 0).rx(-p.flip).move(0, -0.25, 0).ry(-p.spin).rx(clamp(-p.vy * 0.045, -0.40, 0.30)).rz(Mathf.sin(p.spin * 0.5) * 0.35).move(0, -0.6, 0);
        // a sprinter throws the bike from side to side under them
        let rock = p.air ? 0 as f32 : Mathf.sin(p.crank) * iff(p.boosting, 0.15, 0.10) * o.stand - 0.09 * o.dab;
        let sway = p.air ? 0 as f32 : 0.30 * p.wob * Mathf.sin(13 * (1 - p.wob) + 0.5) * p.wobD;
        b.rz(p.lean * 0.82 + sway);
        this.wheel.from(b).rz(rock);
        let side: f32 = p.def % 2 == 0 ? 1 : -1, held: f32 = 0;
        if (p.air && p.grab > 0.01) {
            let k = p.grab;
            if (p.kind == T_TABLE) this.wheel.move(0, 0.80, 0.25).rz(side * k * 1.12).ry(side * k * 0.34).move(0, -0.80, -0.25);
            else if (p.kind == T_SUPER) this.wheel.move(0, 0.80, 0.25).rx(-0.30 * k).move(0, -0.80, -0.25);
            else if (p.kind == T_CANCAN) this.wheel.move(0, 0.80, 0.25).rz(-0.34 * k).ry(-0.16 * k).move(0, -0.80, -0.25);
            else if (p.kind == T_WHIP) {
                // the frame goes round its own steering tube; bars and front wheel stay in the hands
                held = side * TAU * smooth(0, 1, p.whirl);
                this.wheel.move(0, 0.70 * tall, 0.425 * tall).rx(-0.18 * k).ry(held).move(0, -0.70 * tall, -0.425 * tall);
                held = -held;
            } else if (p.kind == T_BARS) held = side * TAU * smooth(0, 1, p.whirl);
        }
        let bars = clamp(-p.steer * 0.16 - rock * 0.5, -0.3, 0.3) + iff(p.air, 0, 0.015 * Mathf.sin(p.crank) + 0.42 * p.wob * Mathf.sin(17 * (1 - p.wob))) + held;
        drawBike(g, this.wheel, bd, tall, p.roll, p.crank, bars, blur, iff(p.boosting, 0.35, 0));
        b.rz(rock * 0.25);
        drawRider(g, p.id, b, p.def, o, d > 14, this.wheel, bars);
    }

    // The one who is chosen, face to face: they arrive standing easy, strike a pose of their own, and hold it. All that moves
    // then is breath, a slow look round and a little weight. Now and again they ease off and take it up again.
    private portrait(): void {
        let w = this.w, t = w.time, k = w.pickR, a = this.aim, q = this.model, dt = this.dt;
        if (this.shown != k) { this.shown = k; this.shownT = 0; q.now = true; if (w.bare == 0) { this.yaw = -2.7; this.yawV = 0; this.free = false; } }
        this.shownT += dt;
        // the turntable: swings round to the front, then goes where it is pushed
        if (!this.drag) {
            if (this.free) { this.yaw += this.yawV * dt; this.yawV *= Mathf.exp(-5 * dt); }
            else { this.yawV += ((HOME - this.yaw) * 26 - this.yawV * 8.6) * dt; this.yaw += this.yawV * dt; }
        }
        let c = this.shownT % 14;
        let f = w.bare == 1 ? 0 as f32 : smooth(this.shownT < 14 ? 0.55 : 0.9, this.shownT < 14 ? 1.25 : 1.8, c) * (1 - smooth(12.6, 13.4, c));
        let br = Mathf.sin(t * 1.75), look = 0.5 * Mathf.sin(t * 0.41) + 0.5 * Mathf.sin(t * 0.67 + 2);
        // easy: weight on one leg, arms down
        a.ride = 0; a.free = 0; a.legs = 0; a.kick = 0; a.up = 0; a.crank = 0; a.face = 0; a.fwd = 0; a.wind = 0.10; a.footX = 0;
        a.hx = 0.018; a.hy = 0.978 + 0.003 * br; a.hz = 0; a.tilt = -0.045; a.roll = 0.030; a.twist = 0; a.bend = 0.02 + 0.008 * br;
        a.feet = 0.135; a.stride = 0.05; a.knee = 0.12; a.look = 0.07 * look; a.nod = 0.015 * Mathf.sin(t * 0.53);
        a.lx = 0.05; a.ly = -0.525 + 0.004 * br; a.lz = 0; a.lo = 0.085; a.rx = 0.05; a.ry = -0.525 + 0.004 * br; a.rz = 0; a.ro = 0.085; a.le = 0; a.re = 0;
        a.fist = 0.30; a.sign = 0; a.mood = 2; a.blink = t % 3.7 < 0.11 ? 1 : 0;
        let up = 0.006 * br;
        // legs apart, one hip out, fists hanging heavy, chin down, looking out from under the peak
        a.feet = lerp(0.165, 0.215, f); a.stride = lerp(0.03, 0.120, f); a.knee = 0.30; a.hx = lerp(0.012, 0.055, f); a.tilt = lerp(-0.03, -0.110, f); a.roll = lerp(0.02, 0.075, f); a.bend = 0.055 + 0.008 * br;
        a.fist = 1; a.lx = -0.045; a.ly = -0.500 + up; a.lo = lerp(0.15, 0.185, f); a.le = 0.5; a.rx = lerp(-0.045, -0.020, f); a.ry = -0.490 + up; a.ro = lerp(0.15, 0.185, f); a.re = 0.7;
        a.look = lerp(0.10 * look, 0.05 * look, f) - 0.16; a.nod = lerp(0.04, 0.14, f) + 0.012 * Mathf.sin(t * 0.9); a.mood = 2;
        // fingers half folded and never quite still; now and then both hands open wide and close again, finger by finger
        let flex = smooth(0, 0.35, c - 5.2) * (1 - smooth(0.9, 1.5, c - 5.2)) + smooth(0, 0.35, c - 10.0) * (1 - smooth(0.9, 1.5, c - 10.0));
        a.fingers(lerp(0.50, 0.04, flex), lerp(0.42, 0.0, flex), flex, lerp(0.075, 0.04, flex), t * 1.5);
        if (RIDERS[k].body == 2) {
            // she hears nothing but her music: hands hang clear of the great jacket, the head keeps the beat, a heel now and then
            let beat = Mathf.abs(Mathf.sin(t * 3.3));
            a.feet = lerp(0.17, 0.20, f); a.stride = lerp(0.02, 0.09, f); a.hx = lerp(0.010, 0.040, f); a.tilt = lerp(-0.02, -0.075, f); a.roll = lerp(0.01, 0.050, f); a.bend = 0.03 + 0.012 * beat; a.knee = 0.22 + 0.05 * beat;
            a.lx = -0.03; a.ly = -0.480 + up; a.lo = 0.27; a.le = 0.6; a.rx = lerp(-0.02, 0.02, f); a.ry = -0.485 + up; a.ro = 0.24; a.re = 0.6;
            a.look = lerp(0.10 * look, 0.05 * look, f) - 0.16; a.nod = 0.03 + 0.055 * beat; a.fingers(0.42, 0.35, 0, 0.06, t * 1.5);
        }
        if (RIDERS[k].body == 1) {
            // he puts his chin up, a fist on his hip and two fingers in the air
            a.feet = lerp(0.150, 0.165, f); a.stride = lerp(0.03, 0.15, f); a.hx = lerp(0.012, -0.035, f); a.tilt = lerp(0.02, 0.070, f); a.roll = lerp(0, -0.045, f); a.bend = lerp(0.05, -0.05, f) + 0.008 * br;
            a.lx = lerp(-0.045, 0.165, f); a.ly = lerp(-0.49, 0.030, f) + up; a.lo = lerp(0.15, 0.245, f); a.le = lerp(0.35, 0.9, f);
            a.rx = lerp(-0.040, -0.075, f); a.ry = lerp(-0.515, -0.375, f) + up; a.ro = lerp(0.15, 0.085, f); a.re = lerp(0.5, 3.2, f);
            a.look = lerp(0.10 * look, 0.06 * look, f) - 0.16; a.nod = lerp(0.03, -0.17, f) + 0.014 * Mathf.sin(t * 0.9);
            a.fingers(0.55, 0.45, 0, 0.05, t * 1.5);
            for (let i = 0; i < 5; i++) { a.cl[i] = lerp(a.cl[i], iff(i < 2, 0.02 + 0.05 * Mathf.max(0, Mathf.sin(t * 2.2 - <f32>i)), iff(i == 4, 0.85, 0.95)), f); a.cr[i] = lerp(a.cr[i], 0.88, f); }
            a.cl[5] = 0.55 * f;
        }
        if (RIDERS[k].body == 3) {
            // easy company: weight on one leg, arms loose and a little out, and every so often a hand goes up to say hello
            let hi = f * smooth(1.6, 2.3, c) * (1 - smooth(5.0, 5.7, c)), wag = 0.060 * Mathf.sin(t * 7.5) * hi;
            a.feet = lerp(0.155, 0.185, f); a.stride = lerp(0.02, 0.10, f); a.hx = lerp(0.010, 0.040, f); a.tilt = lerp(-0.02, -0.070, f); a.roll = lerp(0.01, 0.055, f); a.bend = 0.02 + 0.010 * br; a.mood = 1;
            a.lx = lerp(-0.030, 0.140, hi); a.ly = lerp(-0.495, 0.120, hi) + up; a.lo = lerp(0.19, 0.330 + wag, hi); a.le = lerp(0.5, 1.2, hi); a.rx = -0.03; a.ry = -0.490 + up; a.ro = 0.20; a.re = 0.6;
            a.nod = lerp(0.03, -0.06, f) + 0.014 * Mathf.sin(t * 0.9); a.fingers(0.45, 0.38, 0, 0.06, t * 1.5);
            for (let i = 0; i < 5; i++) a.cl[i] = lerp(a.cl[i], 0.04, hi); a.cl[5] = 0.5 * hi;
        }
        if (RIDERS[k].body == 4) {
            // she stands wide, a fist on her hip, the other arm hanging with the watch on it
            a.feet = lerp(0.170, 0.225, f); a.stride = lerp(0.03, 0.11, f); a.hx = lerp(0.010, 0.045, f); a.tilt = lerp(-0.02, -0.085, f); a.roll = lerp(0.01, 0.060, f); a.bend = 0.03 + 0.008 * br;
            a.lx = lerp(-0.040, -0.070, f); a.ly = lerp(-0.505, -0.375, f) + up; a.lo = lerp(0.16, 0.095, f); a.le = lerp(0.5, 3.2, f); a.rx = -0.030; a.ry = -0.495 + up; a.ro = lerp(0.16, 0.19, f); a.re = 0.6;
            a.nod = lerp(0.03, 0.08, f) + 0.012 * Mathf.sin(t * 0.9); a.fingers(0.60, 0.50, 0, 0.05, t * 1.5); for (let i = 0; i < 5; i++) a.cl[i] = lerp(a.cl[i], 0.88, f);
        }
        q.follow(a, 0.80, dt);
    }

    // The title: the three of them side by side down the middle of the road, each wheeling a bike their own way: KAI by the bars
    // on his right, RUBY by the bars on her left, NYX by the saddle on her left. Nobody does anything at the same moment as anybody else:
    // each has a length of step, a time to talk and a time to cheer, and turns to whoever is speaking sooner or later.
    private walkers(g: Gfx): void {
        let w = this.w, t = w.time, me = w.me, a = this.aim, b = this.deck, gr = grade(me.s), p = this.pts;
        const WHO: StaticArray<i32> = [1, 0, 2], RIDES: StaticArray<i32> = [2, 1, 3], ACROSS: StaticArray<f32> = [1.10, 0.20, -1.02], AHEAD: StaticArray<f32> = [-0.10, 0.32, 0.06], STEP: StaticArray<f32> = [0.79, 0.66, 0.725], FOOT: StaticArray<f32> = [0, 0.62, 1.31];
        const FREE: StaticArray<f32> = [1, -1, -1], JOY: StaticArray<f32> = [12.6, 4.7, 18.6], LONG: StaticArray<f32> = [2.3, 2.9, 2.0], HEARS: StaticArray<f32> = [0.35, 0, 0.8]; // the hand without a bike: 1 left, -1 right; when each cheers, and for how long
        const FROM: StaticArray<f32> = [0.4, 14.6, 8.0], TO: StaticArray<f32> = [4.4, 18.3, 12.0]; // when each has the word
        let c = t % 21.5;
        for (let k = 0; k < 3; k++) {
            let r = RIDERS[WHO[k]], fk = <f32>k, s = me.prog / STEP[k] + FOOT[k], d = AHEAD[k], u = me.u + ACROSS[k];
            let free = FREE[k], open: f32 = r.body == 0 ? 0.11 : (r.body == 2 ? 0.08 : 0.04);
            this.legs.walk(s, STEP[k], free > 0 ? open : 0.04, free > 0 ? 0.04 : open, p);
            let talk = smooth(FROM[k], FROM[k] + 0.6, c) * (1 - smooth(TO[k] - 0.5, TO[k], c)), joy = smooth(JOY[k], JOY[k] + 0.55, c) * (1 - smooth(JOY[k] + LONG[k] - 0.6, JOY[k] + LONG[k], c));
            // they look at whoever is speaking: up the line is to the left; who speaks looks from one to the other
            let look: f32 = 0.16 * Mathf.sin(t * (0.61 - 0.13 * fk) + fk * 2.1);
            for (let j = 0; j < 3; j++) if (j != k) look += 0.62 * sgn(<f32>(j - k)) * (smooth(FROM[j] + HEARS[k], FROM[j] + 0.8 + HEARS[k], c) * (1 - smooth(TO[j] - 0.3 + HEARS[k], TO[j] + 0.4 + HEARS[k], c)) + 0.8 * smooth(JOY[j] + 0.2 + HEARS[k], JOY[j] + 0.8 + HEARS[k], c) * (1 - smooth(JOY[j] + LONG[j] - 0.4, JOY[j] + LONG[j] + 0.3, c))) * (1 - joy);
            look += talk * (k == 1 ? 0.5 * Mathf.sin(t * 1.5) : (k == 0 ? 0.42 : -0.42) + 0.20 * Mathf.sin(t * 1.3)) as f32;
            // chins up; a nod to what is said, and right back to shout
            let beat = Mathf.sin(t * (k == 1 ? 7.4 : (k == 0 ? 11.5 : 9.2)) as f32 + fk * 1.9), nod = lerp(-0.52 + 0.05 * Mathf.sin(t * (2.1 + 0.7 * fk) + fk * 2) * (1 - talk) + 0.05 * talk * Mathf.sin(t * 5.2), -0.62 + 0.05 * beat, joy);
            // the free arm: how far up from hanging, and how much folded, from the walk to a story to a raised fist
            let own = (free > 0 ? 0 : 1) as i32, sh = (SL + own) * 3, el = (EL + own) * 3, wl = (WL + own) * 3, dy = p[el + 1] - p[sh + 1], df = p[el + 2] - p[sh + 2], ay = p[wl + 1] - p[el + 1], af = p[wl + 2] - p[el + 2];
            let up0 = Mathf.atan2(df, -dy) as f32, fo0 = (Mathf.atan2(af, -ay) as f32) - up0, side0 = free * (p[el] - p[sh]) / 0.255, side1 = free * (p[wl] - p[el]) / 0.238;
            let up = lerp(lerp(up0, 0.42 + 0.16 * Mathf.sin(t * 3.1 + fk), talk), (k == 1 ? 2.75 + 0.05 * beat : (k == 0 ? 2.55 + 0.20 * beat : 2.35 + 0.10 * beat)) as f32, joy), fold = lerp(lerp(fo0, 1.45 + 0.34 * Mathf.sin(t * 4.3 + fk) + 0.15 * Mathf.sin(t * 7.1), talk), (k == 1 ? 0.18 : (k == 0 ? 0.36 - 0.22 * beat : 0.55 - 0.15 * beat)) as f32, joy);
            let out = lerp(lerp(side0, 0.34, talk), k == 1 ? 0.30 + 0.12 * beat : 0.42, joy), out1 = lerp(lerp(side1, 0.10 + 0.22 * Mathf.sin(t * 2.7 + 1), talk), k == 1 ? 0.42 * beat : 0.10, joy), q = Mathf.sqrt(1 - out * out) * 0.255, q1 = Mathf.sqrt(1 - out1 * out1) * 0.238;
            p[el] = p[sh] + free * out * 0.255; p[el + 1] = p[sh + 1] - q * Mathf.cos(up); p[el + 2] = p[sh + 2] + q * Mathf.sin(up);
            p[wl] = p[el] + free * out1 * 0.238; p[wl + 1] = p[el + 1] - q1 * Mathf.cos(up + fold); p[wl + 2] = p[el + 2] + q1 * Mathf.sin(up + fold);
            // the other hand on the near end of the bars, elbow down and a little back; or flat on the saddle, the bike running on ahead
            let seat = k == 2, tall = r.tall, bx: f32 = -free * (seat ? 0.42 : 0.54) as f32, bz: f32 = seat ? 0.36 : -0.13, hx = seat ? bx + free * 0.03 : bx + free * 0.226 * tall;
            let hy = seat ? (1.052 + RAISE) * tall : 0.978 * tall, hz = bz + (seat ? -0.285 : 0.385) as f32 * tall, sr = (SR - own) * 3, er = (ER - own) * 3, wr = (WR - own) * 3;
            let x = hx - p[sr], y = hy - p[sr + 1], z = hz - p[sr + 2], l = Mathf.sqrt(x * x + y * y + z * z), lim: f32 = Mathf.min(l, 0.488); x /= l; y /= l; z /= l;
            const UA: f32 = 0.0650, FA: f32 = 0.0566; let along: f32 = (UA - FA + lim * lim) / (2 * lim), off: f32 = Mathf.sqrt(Mathf.max(0, UA - along * along)), px: f32 = -0.35 * free, py: f32 = -0.4, pz: f32 = -1, dt = px * x + py * y + pz * z;
            px -= x * dt; py -= y * dt; pz -= z * dt; let pl = Mathf.sqrt(px * px + py * py + pz * pz);
            p[er] = p[sr] + x * along + px / pl * off; p[er + 1] = p[sr + 1] + y * along + py / pl * off; p[er + 2] = p[sr + 2] + z * along + pz / pl * off;
            p[wr] = p[sr] + x * lim; p[wr + 1] = p[sr + 1] + y * lim; p[wr + 2] = p[sr + 2] + z * lim;
            for (let j = 0; j < 15; j++) { let y0 = p[j * 3 + 1]; w.at(d + p[j * 3 + 2], u - p[j * 3], 0); p[j * 3] = w.px; p[j * 3 + 1] = w.py + y0; p[j * 3 + 2] = w.pz; }
            a.ride = 0; a.face = 0; a.mood = 1; a.blink = 0; a.wind = 0.14; a.look = look; a.nod = nod; a.bend = 0.05; a.roll = 0; a.twist = 0; a.tilt = 0;
            // syllables, and a long shout
            a.say = Mathf.max(talk * smooth(-0.35, 0.7, Mathf.sin(t * 13) * 0.6 + Mathf.sin(t * 8.3 + fk) * 0.6), joy * (0.86 + 0.14 * beat));
            a.fingers(lerp(0.40, 0.16, talk), 0.30, 0.25 * talk, 0.08, t * 2.4 + fk * 2);
            let on = free > 0 ? a.cr : a.cl, off_ = free > 0 ? a.cl : a.cr;
            for (let j = 0; j < 5; j++) { on[j] = seat ? (j == 4 ? 0.25 : 0.34) as f32 : (j == 4 ? 0.55 : 0.70) as f32; off_[j] = lerp(off_[j], k == 1 ? 0.04 as f32 : (k == 2 && j < 2 ? 0.02 as f32 : 0.95 as f32), joy); }
            on[5] = seat ? 0.3 : 0; off_[5] = lerp(off_[5], k == 1 ? 1 : 0.2, joy);
            // the bike beside them, its pedals still
            w.at(d + bz, u - bx, 0); b.reset(); b.x = w.px; b.y = w.py; b.z = w.pz;
            let gl = Mathf.sqrt(1 + gr * gr); b.ax = -1; b.ay = 0; b.az = 0; b.bx = 0; b.by = 1 / gl; b.bz = gr / gl; b.cx = 0; b.cy = gr / gl; b.cz = -1 / gl;
            drawBike(g, b, BIKES[RIDES[k]], tall, me.prog / 0.34, 1.9 + fk * 0.5, (seat ? 0.10 : 0.025) as f32 * Mathf.sin(t * (1.3 + 0.2 * fk) + fk), 0, 0);
            g.blob(k + 3, w.px, w.py, w.pz, 0.60);
            w.at(d, u, 0); b.x = w.px; b.y = w.py; b.z = w.pz;
            drawRider(g, k, b, WHO[k], a, false, b, 0);
            drawFallen(g, k, tall, p, 1, look, nod);
            g.blob(k, w.px, w.py, w.pz, 0.62);
        }
        a.say = 0;
    }

    // the menus: whoever is chosen, on a turntable with their bike; or the bike by itself
    private posing(g: Gfx): void {
        let w = this.w, b = this.deck;
        if (w.mode == SPOT) return;
        b.reset(); b.x = STAGE;
        if (w.mode == BIKE) {
            b.ry(PI + 0.42 * Mathf.sin(w.time * 0.35) + this.yaw + 0.2);
            drawBike(g, b, BIKES[w.pickB], 1, w.time * 0.9, w.time * 0.45 + 0.9, 0.12, 0, 0);
            g.blob(0, STAGE, 0.03, 0, 0.75);
            return;
        }
        b.ry(PI / 2 + 0.16 + this.yaw + this.face);
        drawRider(g, 0, b, w.pickR, this.model, false, b, 0);
        g.blob(0, STAGE, 0.03, 0, 0.5);
        if (w.bare == 1) return;
        this.wheel.from(b).ry(ASIDE).move(0.66, 0, 0.16).ry(-0.05).rz(0.05); // beside them, on the far side
        drawBike(g, this.wheel, BIKES[w.pickB], RIDERS[w.pickR].tall, 0.4, 0.9, 0.22, 0, 0);
    }

    private things(g: Gfx): void {
        let w = this.w, b = this.deck, t = w.time;
        for (let k = 0; k < w.items.length; k++) {
            let i = w.items[k];
            let d = i.s - w.s0;
            if (d < -60) d += L; else if (d > L - 60) d -= L;
            let at = i.gone > 0 ? d + i.ds : d; // what was knocked away has gone on ahead
            if (at < (i.kind <= CAN ? -0.6 : -6) || d > 150 || (i.gone > 0 && i.kind != BUOY)) continue;
            if (w.menu || w.mode == OVER) continue;
            w.at(d + (i.kind <= CAN ? i.ds : 0) as f32, i.u + (i.kind <= CAN ? i.du : 0) as f32, i.h + (i.kind <= CAN ? i.dy : 0) as f32 + (i.kind <= CAN ? 0.10 * Mathf.sin(t * 3 + i.seed) : 0) as f32);
            b.reset(); b.x = w.px; b.y = w.py; b.z = w.pz;
            if (i.gone > 0) {
                // knocked away: tumbling about its middle
                w.at(d + i.ds, i.u + i.du, i.dy); b.x = w.px; b.y = w.py; b.z = w.pz;
                b.move(0, 0.35, 0).ry(i.seed).rx(i.rot).move(0, -0.35, 0);
            }
            if (dressed(g, w, i, b)) continue;
            if (i.look > 0 || i.kind > LOG) { prop(g, w, i, b); continue; }
            if (i.kind <= CAN) {
                // orbs of plasma, cells of charge: fx.wgsl draws them, with a pool of their light on the road
                let cell = i.kind == CAN, near = smooth(150, 110, d), c: u32 = cell ? 0x45D8FF : 0xFFC04A;
                if (cell) w.fx.glyph(F_CELL, O_FACE, w.px, w.py, w.pz, 0.86, c, near, i.seed * 0.1);
                else {
                    b.ry(t * 2.4 - i.s * 0.16).rz(0.10 * Mathf.sin(t * 2 + i.seed)); let z = 0.92 * near;
                    g.add(NUGGET, b, z, z, z * 0.62, 0xFFC02A, 0, M_GOLD, 1, i.seed);
                    w.fx.glyph(F_GLOW, O_FACE, w.px, w.py, w.pz - 0.25, 0.80, c, (0.26 + 0.30 * this.look.night) * near, 0);
                }
                w.fx.glyph(F_GLOW, O_FLAT, w.px, w.py - i.h - 0.10 * Mathf.sin(t * 3 + i.seed) + 0.05, w.pz, cell ? 1.15 : 0.85, c, 0.55 * near, 0);
            } else if (i.kind == RAMP && PLACE != 2) {
                // knocked together from planks. By the sea they are painted, with little flags; in the old town it stands on wine barrels
                let gr = grade(i.s), old = town(), raw = PLACE == 3;
                b.y += 0.36; b.rx(0.30 + gr);
                for (let j = 0; j < 6; j++) { this.leaf.from(b).move(0, 0.02, 1.13 - 0.452 * <f32>j); g.add(BOX, this.leaf, 2.6, 0.10, 0.43, old || raw ? (j % 2 == 0 ? 0xC79258 : 0xB57F48) : (j % 2 == 0 ? 0x35BDB6 : 0xFFF0D4), 0, M_WOOD); }
                for (let e = -1; e <= 1; e += 2) { this.leaf.from(b).move(<f32>e * 1.33, 0, 0); g.add(BOX, this.leaf, 0.09, 0.20, 2.74, old || raw ? 0x7A4E30 : 0xFF7A5C, 0, M_WOOD); }
                if (old) { let cloth: Array<u32> = [0xF6C63A, 0xFFF6E6, 0xF6C63A]; for (let j = 0; j < 3; j++) { this.leaf.from(b).move((<f32>j - 1) * 0.46, 0.085, 0); g.add(BOX, this.leaf, 0.46, 0.03, 2.72, cloth[j]); } }
                else for (let j = 0; j < 2; j++) for (let e = -1; e <= 1; e += 2) { this.leaf.from(b).move(<f32>e * 0.34, 0.085, 0.45 - 0.95 * <f32>j).ry(<f32>e * -0.75); g.add(BOX, this.leaf, 0.24, 0.03, 1.06, raw ? 0xFFC61E : 0xFF6A4C, 0, M_PAINT); }
                for (let e = -1; e <= 1; e += 2) {
                    b.reset(); b.x = w.px + <f32>e * (old ? 0.72 : 1.30); b.y = w.py; b.z = w.pz - (old ? 0.86 : 1.20);
                    if (old) {
                        b.y += 0.28; g.add(CYL, b, 0.78, 0.56, 0.78, 0x9A6238, 0x5A3826, M_WOOD); for (let q = -1; q <= 1; q += 2) { this.leaf.from(b).move(0, 0.19 * <f32>q, 0); g.add(CYL, this.leaf, 0.81, 0.06, 0.81, 0x3A3F4A); }
                    } else { b.y += 0.42; g.add(CYL, b, 0.13, 0.90, 0.13, 0xB98A5A, 0, M_WOOD); }
                    b.x = w.px + <f32>e * 1.42; b.y = w.py + 0.95; b.z = w.pz - 1.24; g.add(CYL, b, 0.06, 1.9, 0.06, old ? 0x5A3826 : 0xFFF6E6);
                    this.leaf.from(b).move(<f32>e * 0.27, 0.74 + 0.02 * Mathf.sin(t * 5 + <f32>e), 0).ry(0.25 * Mathf.sin(t * 4 + i.seed)).rz(<f32>e * -1.5708); g.add(CONE, this.leaf, 0.40, 0.52, 0.04, old ? (e < 0 ? 0x3B78C2 : 0xEF7B2C) : (e < 0 ? 0xFFC93C : 0xFF5C7A));
                    if (!old && !raw) { b.y = w.py + 0.98; b.z += 0.10; b.rx(1.5708); g.add(CYL, b, 0.62, 0.12, 0.62, 0xFF5A48, 0xFFF6E6, M_STRIPE, 1, 99); b.move(0, 0.02, 0); g.add(CYL, b, 0.32, 0.12, 0.32, 0x2F8F9C); } // a life ring
                }
            } else if (i.kind == RAMP) {
                // a plate of dark glass with arrows running up it, between two tubes of light
                let gr = grade(i.s);
                b.y += 0.36; b.rx(0.30 + gr); b.move(0, 0.02, 0); g.add(BOX, b, 2.6, 0.10, 2.70, 0x5CF2FF, 0x7A5BFF, M_HOLO, 1, 0);
                for (let e = -1; e <= 1; e += 2) { this.leaf.from(b).move(<f32>e * 1.33, 0.03, 0); g.add(BOX, this.leaf, 0.07, 0.13, 2.74, 0x5CE8FF, 0, M_HOLO, 1, 1); }
                for (let e = -1; e <= 1; e += 2) {
                    b.reset(); b.x = w.px + <f32>e * 1.33; b.y = w.py + 0.36; b.z = w.pz - 1.18;
                    g.add(BOX, b, 0.12, 0.84, 0.12, 0x1B2030, 0, M_PAINT);
                    b.move(0, 0.85, 0); g.add(BOX, b, 0.06, 0.95, 0.06, 0x8A6BFF, 0, M_HOLO, 1, 1);
                    w.fx.glyph(F_GLOW, O_FACE, b.x, b.y + 0.40, b.z, 0.55, 0x8A6BFF, 0.7, 0);
                }
            } else if (i.kind == ROCK && town()) {
                // the greengrocer's crates, two and one on top, and what has rolled out of them
                let fruit: Array<u32> = [0xF28F2B, 0xD8392F, 0xF2C62E];
                b.ry(i.seed * 0.2);
                for (let j = 0; j < 3; j++) {
                    this.leaf.from(b).move(j == 2 ? 0.05 : (<f32>j - 0.5) * 0.92, j == 2 ? 0.72 : 0.24, 0).ry(j == 2 ? 0.3 : 0); g.add(BOX, this.leaf, 0.86, 0.46, 0.66, 0xC08A50, 0x8A5A34, M_WOOD);
                    this.leaf.move(0, 0.24, 0); for (let q = 0; q < 6; q++) { this.wheel.from(this.leaf).move((<f32>(q % 3) - 1) * 0.25, 0.02, (<f32><i32>(q / 3) - 0.5) * 0.28); g.add(SPHERE, this.wheel, 0.25, 0.24, 0.25, fruit[j]); }
                }
                for (let q = 0; q < 3; q++) { this.wheel.from(b).move(-0.9 + 0.75 * <f32>q, 0.10, 0.62 - 0.12 * <f32>(q % 2)); g.add(SPHERE, this.wheel, 0.21, 0.20, 0.21, fruit[q]); }
            } else if (i.kind == ROCK && PLACE == 2) {
                // road works: barriers filled with water, white on orange, and a lamp that blinks
                b.ry(i.seed * 0.1);
                for (let j = 0; j < 3; j++) {
                    this.leaf.from(b).move(j == 2 ? 0 : (<f32>j - 0.5) * 1.02, j == 2 ? 0.80 : 0.30, 0); g.add(BOX, this.leaf, 0.98, j == 2 ? 0.40 : 0.60, j == 2 ? 0.42 : 0.62, j == 1 ? 0xF6F2EA : 0xFF6A2A, 0, M_PAINT);
                    this.leaf.move(0, 0, 0.02); g.add(BOX, this.leaf, 0.80, 0.14, j == 2 ? 0.42 : 0.62, j == 1 ? 0xFF6A2A : 0xF6F2EA, 0, M_PAINT);
                }
                b.move(0, 1.10, 0); let lit = Mathf.sin(t * 7 + i.seed) > 0; g.add(SPHERE, b, 0.20, 0.22, 0.20, lit ? 0xFFB020 : 0x8A5A20, 0xFFB020, M_LAMP, 1, lit ? 1 : 0); if (lit) w.fx.glyph(F_GLOW, O_FACE, b.x, b.y, b.z, 0.7, 0xFFB020, 0.5, 0);
            } else if (i.kind == LOG && (PLACE == 2 || town())) {
                let lw = 3.7 * wide();
                if (town()) for (let j = 0; j < 3; j++) {
                    // barrels, rolled out of the cellar and left
                    b.reset(); b.x = w.px + (<f32>j - 1) * lw / 3; b.y = w.py + 0.27; b.z = w.pz + 0.10 * Mathf.sin(i.seed + <f32>j * 2); b.ry(0.12 * Mathf.sin(i.seed * 3 + <f32>j)).rz(PI / 2);
                    g.add(CYL, b, 0.50, 0.84, 0.50, 0xA56B3E, 0x5A3826, M_WOOD); g.add(CYL, b, 0.56, 0.46, 0.56, 0xA56B3E, 0x5A3826, M_WOOD);
                    for (let e = -1; e <= 1; e += 2) { this.leaf.from(b).move(0, <f32>e * 0.25, 0); g.add(CYL, this.leaf, 0.58, 0.06, 0.58, 0x3A3F4A); }
                } else {
                    b.y += 0.36; g.add(BOX, b, lw, 0.24, 0.09, 0xFFC61E, 0x20222C, M_STRIPE, 1, 7);
                    for (let e = -1; e <= 1; e += 2) { this.leaf.from(b).move(<f32>e * lw * 0.40, -0.12, 0); g.add(BOX, this.leaf, 0.10, 0.46, 0.50, 0x3A3F4A); this.leaf.move(0, 0.32, 0); g.add(SPHERE, this.leaf, 0.15, 0.16, 0.15, 0xFF4A3A, 0xFF4A3A, M_LAMP, 1, 1); }
                }
            } else if (i.kind == ROCK) {
                b.y += 0.12; b.ry(i.seed);
                g.add(BLOB, b, 1.7, 1.35, 1.5, 0xA9A597, 0x6A7058, M_ROCK);
                b.move(0.75, -0.12, 0.4);
                g.add(BLOB, b, 0.8, 0.7, 0.8, 0x9C988A, 0x6A7058, M_ROCK);
            } else if (i.kind == LOG) {
                b.y += 0.20; b.ry(0.06).rz(PI / 2);
                let lw = wide(); g.add(CYL, b, 0.46, 3.7 * lw, 0.46, 0x8A5D3E, 0x4F3427, M_BARK, 0.92);
                b.move(0, 1.86 * lw, 0); g.add(CYL, b, 0.40, 0.03, 0.40, 0xE2B983);
                b.move(0, -3.72 * lw, 0); g.add(CYL, b, 0.42, 0.03, 0.42, 0xE2B983);
                b.move(0.22, 2.5 * lw, 0.05).rz(-0.9); g.add(CYL, b, 0.12, 0.5, 0.12, 0x8A5D3E, 0x4F3427, M_BARK, 0.7);
            } else if (PLACE == 0) {
                // a buoy off the beach, with a pennant
                b.move(0, 0.20, 0); g.add(SPHERE, b, 0.56, 0.46, 0.56, 0xFF5A48, 0, M_PAINT); g.add(CYL, b, 0.575, 0.12, 0.575, 0xFFF6E6, 0, M_PAINT);
                b.move(0, 0.30, 0); g.add(CONE, b, 0.34, 0.40, 0.34, 0xFFF6E6, 0, M_PAINT); b.move(0, 0.32, 0); g.add(CYL, b, 0.035, 0.50, 0.035, 0x2F6F78);
                b.move(0.15, 0.17, 0).rz(-1.5708); g.add(CONE, b, 0.20, 0.28, 0.03, 0xFFC93C);
            } else if (town()) {
                // a lemon tree in a pot
                b.move(0, 0.20, 0); g.add(CYL, b, 0.40, 0.40, 0.40, 0xC4603C, 0, 0, 1.25); b.move(0, 0.20, 0); g.add(CYL, b, 0.54, 0.09, 0.54, 0xD9774E);
                b.move(0, 0.36, 0); g.add(BLOB, b, 0.66, 0.62, 0.66, 0x5E9440, 0x2F5E34, M_LEAF);
                for (let j = 0; j < 6; j++) { let q = <f32>j * 1.05 + i.seed; this.leaf.from(b).move(0.31 * Mathf.cos(q), (j % 2 == 0 ? 0.08 : -0.10) as f32, 0.31 * Mathf.sin(q)); g.add(SPHERE, this.leaf, 0.13, 0.16, 0.13, 0xFFD23A); }
            } else {
                g.add(BOX, b, 0.50, 0.05, 0.50, 0x24282B);
                b.move(0, 0.38, 0); g.add(CONE, b, 0.42, 0.80, 0.42, 0xFF6A2A);
                b.move(0, 0.02, 0); g.add(CYL, b, 0.255, 0.15, 0.255, 0xFFFFFF, 0, 0, 0.66);
            }
        }
        // the finish and lap line: a timber gate over the road
        let d = -w.s0;
        if (d < -40) d += L;
        if (!w.menu && w.race && d < 200) {
            w.at(d, 0, 0);
            let x = w.px, y = w.py, z = w.pz, gate: f32 = town() ? 5.55 : 6.3;
            for (let e = -1; e <= 1; e += 2) {
                // two leaning blades of dark metal, each with a line of light down its inner edge
                b.reset(); b.x = x + <f32>e * gate; b.y = y + 2.75; b.z = z; b.rz(<f32>e * -0.10);
                g.add(BOX, b, 0.42, 6.0, 0.95, 0x1E2436, 0, M_PAINT, 0.72);
                b.move(<f32>e * -0.20, 0, 0); g.add(BOX, b, 0.07, 5.7, 0.10, 0x5CE8FF, 0, M_HOLO, 1, 1);
                b.move(<f32>e * 0.40, 0, 0); g.add(BOX, b, 0.05, 5.2, 0.08, 0x8A6BFF, 0, M_HOLO, 1, 1);
                w.fx.glyph(F_GLOW, O_FACE, x + <f32>e * (gate - 0.2), y + 3.0, z, 2.2, 0x5CD8FF, 0.35, 0);
            }
            b.reset(); b.x = x; b.y = y + 5.05; b.z = z; g.add(BOX, b, gate * 1.84, 1.15, 0.07, 0x5CE8FF, 0x8A6BFF, M_HOLO, 1, 2);
            for (let e = -1; e <= 1; e += 2) { b.reset(); b.x = x; b.y = y + 5.05 + <f32>e * 0.66; b.z = z; g.add(BOX, b, gate * 1.857, 0.07, 0.12, e > 0 ? 0x5CE8FF : 0x8A6BFF, 0, M_HOLO, 1, 1); }
        }
    }

    // after dark: a bloom round every street lamp and the light hanging under it, and the lamps on the bikes
    private lights(on: f32): void {
        let w = this.w, old = town(), gap: f32 = old ? 20 : 40, first = Mathf.floor(w.s0 / gap) * gap + gap / 2, z: f32 = old ? 0.72 : 1;
        for (let k = w.mode < SPOT || w.mode == OVER ? -2 : 0; k < (old ? 6 : 5); k++) {
            let s = first + gap * <f32>k, d = s - w.s0, paved = pave(s) > 0.5, h: f32 = old ? 3.66 : (paved ? 6.50 : 5.24);
            let apart = split(s), ways = apart < 0.01 ? 1 : 3;
            for (let e = 0; e < (paved ? 2 : 1) * ways; e++) {
                let g = ways == 1 ? 0 : e / 2 - 1 as i32; if (ways > 1 && !lampOn(g, e % 2 == 0, s)) continue;
                w.at(d, old ? mid(g, s) + (e % 2 == 0 ? 5.35 : -5.35) as f32 : (e == 0 ? 6.4 : -6.6) as f32, h);
                w.fx.glyph(F_HALO, O_FACE, w.px, w.py, w.pz + iff(d > 0, 0.35, -0.35), 2.7 * z, 0xFFB45A, on * 0.95, <f32>k * 0.37 + <f32>e);
                w.fx.glyph(F_BEAM, O_AXIS, w.px, w.py - h * 0.5, w.pz, 2.6 * z, 0xFFB864, on * 0.20 * z, 0, -h * 0.5);
            }
        }
        if (w.menu) return;
        for (let k = 0; k < w.n; k++) {
            let p = w.ps[k], d = p.prog - w.me.prog;
            if (p.fall > 0 || p.air || d < -2 || d > 90) continue;
            spotOf(w, p, 0.80); w.fx.glyph(F_HALO, O_FACE, w.px, w.py, w.pz + 0.36, 0.42, 0xFF3A2C, on * 0.85, <f32>k);
            w.fx.glyph(F_HALO, O_FACE, w.px, w.py + 0.05, w.pz - 0.62, 0.85, 0xFFE2A8, on * 0.55, <f32>k + 0.5);
        }
    }
    override draw(renderer: Renderer): void {
        let g = this.g;
        if (g == null || g.w == 0) return;
        let w = this.w;
        light(this.look, this.tod, town() || PLACE == 2);
        if (PLACE == 3) {
            // the light comes over the gorge and falls on the cliff; the far side stands in its own shade, blue with distance
            let l = this.look, q = 1 - clamp(this.tod - 1, 0, 1);
            if (l.sun[0] < 0) l.sun[0] *= -1; if (l.disc[0] < 0) l.disc[0] *= -0.75;
            l.fog[0] = lerp(l.fog[0], 0.44, 0.75 * q); l.fog[1] = lerp(l.fog[1], 0.68, 0.75 * q); l.fog[2] = lerp(l.fog[2], 0.80, 0.75 * q); l.fog[3] *= 0.78;
        }
        // for a portrait the light comes from behind the camera
        if (w.mode == TITLE) { this.look.sun[0] = 0.55; this.look.sun[1] = 0.68; this.look.sun[2] = -0.48; }
        if (w.mode == RIDER || w.mode == BIKE || w.mode == MODE) {
            this.look.sun[0] = 0.36; this.look.sun[1] = 0.72; this.look.sun[2] = 0.59;
            // a cool haze over the far side of the bay, so that the riders stand out warm
            this.look.fog[0] = 0.40; this.look.fog[1] = 0.62; this.look.fog[2] = 0.74; this.look.fog[3] *= 3.2;
        }
        shut(this.look, w.rain, w.snow);
        g.begin();
        // dry by day; the night streets are running with it
        g.wet = lerp(0.55 * clamp(this.tod, 0, 1), 1, clamp(this.tod - 1, 0, 1)); g.wet = lerp(Mathf.max(g.wet, w.rain), 0.22, w.snow); g.slope = w.rise(14) / 14;
        g.rain = w.rain; g.snow = w.snow; g.ride = w.still || w.me.fall > 0 || w.mode == READY ? 0 : (w.mode == TITLE ? 1.2 : w.me.v); w.run = (w.run + (w.paused ? 0 : g.ride * this.dt)) % 5720; g.run = w.run;
        for (let k = 0; k < 12; k++) g.blob(k, 0, -50, 0, 0.01);
        let still = w.mode > TITLE && w.mode < READY;
        // some views look back down the road
        if (w.mode < SPOT || w.mode == OVER) g.back = 75;
        g.origin(w.s0, w.b0, w.b1, w.h0);
        if (still) this.posing(g);
        else if (w.mode == TITLE) this.walkers(g);
        else for (let k = 0; k < w.n; k++) {
            let p = w.ps[k];
            this.rider(g, p, this.pose[k]);
            if (p.prog - w.me.prog < 40 && p.prog - w.me.prog > -1.5) {
                if (p.air) w.at(p.prog - w.me.prog, p.x, 0); else spotOf(w, p, 0);
                g.blob(k, w.px, w.py, w.pz, 0.75);
            }
        }
        this.things(g);
        let me = w.me;
        // a headlight after dark
        let on = w.menu && w.mode != TITLE ? 0 as f32 : this.look.night;
        w.at(5.5, me.u, 1.7);
        g.flash(w.px, w.py, w.pz, 15, 2.3 * on, 2.0 * on, 1.45 * on);
        // a sprint: a jet behind each wheel that is sprinting, and round the player threads of air and a blue light on the road
        this.surge = damp(this.surge, !still && w.mode != READY && me.boosting && me.fall <= 0 ? 1 : 0, me.boosting ? <f32>7 : <f32>3.5, w.paused ? <f32>0 : this.dt);
        if (!still && w.mode != READY) for (let k = 0; k < w.n; k++) {
            let p = w.ps[k], d = p.prog - w.me.prog, q = k == 0 ? this.surge : (p.boosting ? iff(p.fall <= 0, 1, 0) : <f32>0);
            if (q < 0.02 || d < -3 || d > 70) continue;
            spotOf(w, p, 0.33);
            let x = w.px, y = w.py, z = w.pz, l: f32 = 0.85 + 0.40 * q + 0.04 * Mathf.sin(w.time * 31 + <f32>k);
            w.fx.glyph(F_JET, O_AXIS, x, y + 0.03, z + 0.46 + l, 0.27 * q, 0xFFFFFF, 1.0 * q, <f32>k * 0.21, l);
            w.fx.glyph(F_GLOW, O_FACE, x, y + 0.03, z + 0.52, 0.42 * q, 0x5CD8FF, 0.75 * q, 0);
            w.fx.glyph(F_HALO, O_FACE, x, y + 0.03, z + 0.60, (0.95 + 0.07 * Mathf.sin(w.time * 43)) * q, 0x3FA8FF, q, <f32>k); // the nozzle, seen from behind
            if (k > 0) continue;
            w.fx.glyph(F_WAKE, O_FACE, x, y + 0.62, z - 0.4, 1.9 + 0.25 * q, 0xFFFFFF, 0.42 * q, 0);
            w.fx.glyph(F_GLOW, O_FLAT, x, y - 0.27, z + 1.1, 1.5, 0x4FC8FF, 0.45 * q, 0);
            if (q > on * 0.8) g.flash(x, y + 0.5, z + 0.9, 6, 0.12 * q, 0.50 * q, 0.80 * q);
        }
        if (this.look.night > 0.05) this.lights(this.look.night);
        w.fx.upload(g, this.surge);
        let q = g.post;
        q[0] = 0.43; q[1] = 0.46;
        q[2] = clamp(w.lines, 0, 1);
        q[3] = w.white * 0.7;
        q[4] = w.still || w.menu ? 0 : w.rush;
        q[5] = 0.26;
        q[6] = w.still || w.mode == OVER ? 0 : w.zoom;
        q[7] = w.still ? 0.5 : 1.10;
        g.render(this.look, w.mode == OVER ? 0.8 : 0.25);

        renderer.save();
        renderer.transform(Mat2D.withScale(<f32>(this.width / <f64>g.w), <f32>(this.height / <f64>g.h)));
        renderer.drawImage(g.canvas.image, ImageSampler(), BlendMode.srcOver, 1);
        renderer.restore();
        this.hud.knows = this.touch.knows;
        this.hud.draw(renderer, w, g, <f32>this.width, <f32>this.height, this.dt);
    }

    // ---- choices ---------------------------------------------------------------------------------
    private go(mode: i32): void {
        let w = this.w;
        w.mode = mode; w.mt = 0;
        w.fx.clear();
        this.hud.fresh();
        w.me.prog = mode == SPOT ? 92 : 268; // the road above the beach; the gold at the end of it
        if (mode == RIDER) { this.shown = -1; this.met = -1; }
        if (mode == BIKE) this.tried = -1;
        if (mode == TITLE) w.voice.hush();
        this.free = false; this.yawV = 0; if (mode != RIDER) this.yaw = mode == BIKE ? -1.6 : HOME;
        w.rebase(0);
    }
    private nudge(d: i32): void {
        let w = this.w;
        w.sfx.play("tick", 0.5);
        if (w.mode == RIDER) w.pickR = (w.pickR + d + PICKS) % PICKS;
        else if (w.mode == BIKE) { w.pickB = (w.pickB + d + BIKES.length) % BIKES.length; this.yaw = -1.2; this.yawV = 0; this.free = false; }
        else if (w.mode == MODE) w.pickM = 1 - w.pickM;
        else if (w.mode == SPOT) w.spot = HOURS[(HOURS.indexOf(w.spot) + d + 3) % 3];
    }
    private elsewhere(d: i32): void { let w = this.w; let at = 0; for (let k = 0; k < 5; k++) if (ORDER[k] == w.place) at = k; w.place = ORDER[(at + d + 5) % 5]; w.sfx.play("tick", 0.5); }
    private swap(page: i32): void { this.next = page; this.hud.wipe = 0; this.hud.far = page == 5; }
    private act(a: i32): void {
        let w = this.w;
        if (a == 0 || this.hud.wipe >= 0) return;
        if (a == A_CAM) { w.view = (w.view + 1) % 3; w.sfx.play("tick", 0.5); return; }
        if (a == A_SOUND) { w.sfx.toggle(); return; }
        if (a == A_MENU) { if (w.mode == RIDE || w.mode == READY) w.paused = true; w.sfx.play("tick", 0.5); return; }
        if (a == A_LEFT) { this.nudge(-1); return; }
        if (a == A_RIGHT) { this.nudge(1); return; }
        if (a >= A_SKY) { w.sky = a - A_SKY; w.sfx.play("tick", 0.5); return; }
        if (a >= A_LEVEL) { w.level = a - A_LEVEL; w.sfx.play("tick", 0.5); return; }
        if (a >= A_RIVALS) { w.rivals = a - A_RIVALS; w.sfx.play("tick", 0.5); return; }
        if (a >= A_PICK) {
            let i = a - A_PICK;
            w.sfx.play("tick", 0.5);
            if (w.mode == RIDER) { w.pickR = i; } else if (w.mode == BIKE) { if (w.pickB != i) { this.yaw = -1.2; this.yawV = 0; this.free = false; } w.pickB = i; } else if (w.mode == MODE) w.pickM = i; else if (w.mode == SPOT) { if (i < 3) w.spot = HOURS[i]; else w.place = i - 4; }
            return;
        }
        if (a == A_NEXT) {
            w.sfx.play("select", 0.7);
            if (w.paused) w.paused = false;
            else if (w.mode == OVER) { if (w.mt > 1) this.net.ask("again " + w.pickR.toString() + " " + w.pickB.toString()); }
            else if (w.mode == BIKE) this.net.ask("find " + w.pickR.toString() + " " + w.pickB.toString());
            else if (w.mode < READY) this.swap(w.mode + 1);
            return;
        }
        // back
        w.sfx.play("tick", 0.6);
        if (w.paused || w.mode == OVER) this.net.ask("leave");
        if (w.paused || w.mode == OVER || w.mode == RIDER) this.swap(0);
        else if (w.mode > RIDER && w.mode < READY) this.swap(w.mode - 1);
        else if (w.mode >= READY) w.paused = true;
    }

    // ---- input -----------------------------------------------------------------------------------
    override keyboardEvent(e: KeyboardEvent): bool {
        let k = <i32>e.key;
        let w = this.w;
        let down = e.phase == "down";
        let hold = e.phase != "up";
        let used = true;
        if (k == 65) this.keys[0] = hold;
        else if (k == 68) this.keys[1] = hold;
        else if (k == 87) this.keys[2] = hold;
        else if (k == 83) this.keys[3] = hold;
        else if (k == 263) this.keys[4] = hold;
        else if (k == 262) this.keys[5] = hold;
        else if (k == 265) this.keys[6] = hold;
        else if (k == 264) this.keys[7] = hold;
        else if (k == 32) this.space = hold;
        else if (k == 340 || k == 344) this.shift = hold;
        else if (k == 74 || k == 75 || k == 76 || k == 85 || k == 73 || k == 79) { if (hold) this.trickKey = k; else if (this.trickKey == k) this.trickKey = 0; }
        else used = false;
        if (k == 87 || k == 83 || k == 265 || k == 264) { if (down && w.me.air) this.flipKey = k; else if (!hold && this.flipKey == k) this.flipKey = 0; }
        if (!down) return used;
        if (k == 77) w.sfx.toggle();
        else if (k == 256) this.act(A_BACK);
        else if (k == 257 || k == 335) { if (w.menu || w.paused || w.mode == OVER) this.act(A_NEXT); }
        else if (k == 80 && !w.menu && w.mode != OVER) { w.paused = !w.paused; w.sfx.play("tick", 0.6); }
        else if (k == 67 && !w.menu) this.act(A_CAM);
        else if (w.menu) {
            if (k == 32) this.act(A_NEXT);
            else if (w.mode == TITLE) return used;
            else if (k == 263 || k == 65) this.nudge(-1);
            else if (k == 262 || k == 68) this.nudge(1);
            else if (w.mode == SPOT && (k == 265 || k == 87 || k == 264 || k == 83)) this.elsewhere(k == 265 || k == 87 ? -1 : 1);
            else if (w.mode == SPOT && (k == 81 || k == 69)) this.act(A_SKY + (w.sky + (k == 69 ? 1 : 2)) % 3);
            else if (w.mode == MODE && (k == 265 || k == 87)) { w.rivals = w.rivals % 4 + 1; if (w.rivals < 2) w.rivals = 2; w.sfx.play("tick", 0.5); }
            else if (w.mode == MODE && (k == 264 || k == 83)) { w.level = (w.level + 1) % 3; w.sfx.play("tick", 0.5); }
        } else return used;
        return true;
    }

    // pads: stick steers, right trigger or stick up pedals, south hops, west lets go of the bars, either shoulder or east sprints
    override gamepadEvent(e: GamepadEvent): bool {
        let w = this.w;
        this.padX = e.leftX;
        if (e.dpadLeft) this.padX = -1;
        if (e.dpadRight) this.padX = 1;
        this.padPump = e.rightTriggerPressed || e.leftY < -0.4 || e.dpadUp;
        this.padBrake = e.leftTriggerPressed || e.leftY > 0.6 || e.dpadDown;
        this.padJump = e.south;
        // in the air the buttons are tricks: X and Y held, B, RB and LB; the stick pulled back or pushed on is a flip
        let air = w.me.air, y = e.leftY, back = this.edge(6, y > 0.6 || e.dpadDown), on = this.edge(7, y < -0.6 || e.dpadUp);
        this.padTrick = !air ? 0 : (e.west ? (y < -0.4 ? T_SUPER : T_TABLE) : (e.north ? T_NOHAND : (e.east ? T_WHIP : (e.rightShoulder ? T_BARS : (e.leftShoulder ? T_CANCAN : 0)))));
        if (air && back) this.padFlip = 1; else if (air && on) this.padFlip = -1;
        if (Mathf.abs(y) < 0.4 && !e.dpadDown && !e.dpadUp) this.padFlip = 0;
        this.padBoost = !air && (e.rightShoulder || e.leftShoulder || e.east);
        let south = this.edge(0, e.south), east = this.edge(1, e.east), go = this.edge(2, e.start), north = this.edge(3, e.north);
        let l = this.edge(4, this.padX < -0.5), r = this.edge(5, this.padX > 0.5);
        if (w.menu || w.mode == OVER || w.paused) {
            if (south || go) this.act(A_NEXT);
            else if (east) this.act(A_BACK);
            else if (w.menu && w.mode != TITLE && l) this.nudge(-1);
            else if (w.menu && w.mode != TITLE && r) this.nudge(1);
            else if (w.mode == SPOT && north) this.act(A_SKY + (w.sky + 1) % 3);
            else if (w.mode == SPOT && (back || on)) this.elsewhere(on ? -1 : 1);
        } else {
            if (go) w.paused = true;
            if (north && !w.me.air) this.act(A_CAM);
        }
        return true;
    }
    private edge(k: i32, now: bool): bool {
        let was = this.pads[k];
        this.pads[k] = now;
        return now && !was;
    }
    override pointerMove(e: PointerEvent): void {
        let x = e.position.x, y = e.position.y;
        this.hud.px = x; this.hud.py = y;
        if (!this.pressed) this.hovers++;
        this.touch.move(e.id, x, y, this.w);
        if (!this.drag) return;
        // take hold of whoever is on the turntable
        let d = (x - this.dragX) * 0.0070;
        this.dragX = x;
        this.yaw += d; this.yawV = clamp(lerp(this.yawV, d * 60, 0.25), -3, 3);
    }
    pressed: bool = false;
    private lifted(e: PointerEvent): void {
        this.drag = false; this.pressed = false; this.touch.up(e.id); this.lastX = e.position.x; this.lastY = e.position.y;
        this.hovers = 0;
        if (this.hud.touch) { this.hud.px = -1; this.hud.py = -1; } // a finger that has gone points at nothing
    }
    override pointerUp(e: PointerEvent): void { this.lifted(e); }
    override pointerExit(e: PointerEvent): void { this.lifted(e); }
    override pointerDown(e: PointerEvent): void {
        let x = e.position.x, y = e.position.y, w = this.w;
        // a mouse is seen coming all the way; a finger is just there. Pressed again on the same spot, it is whatever it was
        if (!this.pressed && Mathf.abs(x - this.lastX) + Mathf.abs(y - this.lastY) > 4) this.hud.touch = this.hovers < 3;
        this.pressed = true; this.lastX = x; this.lastY = y;
        this.hud.px = x; this.hud.py = y;
        let a = this.hud.action(x, y);
        if (a == 0 && w.mode > TITLE && w.mode < SPOT) { this.drag = true; this.free = true; this.yawV = 0; this.dragX = x; }
        if (a == 0 && !w.menu && !w.paused && w.mode != OVER && (this.hud.touch || this.hud.hand > 0)) this.touch.down(e.id, x, y, w);
        this.act(a);
        e.hit();
    }
}
