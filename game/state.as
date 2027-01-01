// The game's data: riders, what lies in their way, and the world they share. sim.as moves it.
import { Fx } from "./fx";
import { Rag } from "./rag";
import { Sfx } from "./sfx";
import { Voice } from "./voice";
import { bend, ground, hill, off, PLACE, slope, TUNNELS, veer, wrapS } from "./track";
import { smooth } from "./util";

export const TITLE: i32 = 0;
export const RIDER: i32 = 1;
export const BIKE: i32 = 2;
export const MODE: i32 = 3;
export const SPOT: i32 = 4;
export const READY: i32 = 5;
export const RIDE: i32 = 6;
export const OVER: i32 = 7;

export const STAR: i32 = 0;
export const CAN: i32 = 1;
export const RAMP: i32 = 2;
export const ROCK: i32 = 3;
export const BUOY: i32 = 4;   // a traffic cone
export const LOG: i32 = 5;    // hop it or go round
export const PAD: i32 = 7;    // throws whoever rides over it forward

// Tricks in the air. The first four are held, the last two go round once by themselves, or on and on while held.
export const T_TABLE: i32 = 1;   // the bike laid flat
export const T_SUPER: i32 = 2;   // feet off, stretched out behind
export const T_NOHAND: i32 = 3;  // arms out
export const T_CANCAN: i32 = 4;  // a leg thrown over to the other side
export const T_WHIP: i32 = 5;    // the bike swung right round under them
export const T_BARS: i32 = 6;    // the bars let go and spun
export const TRICKS: Array<string> = ["", "TABLETOP", "SUPERMAN", "NO HANDER", "CAN-CAN", "TAILWHIP", "BARSPIN"];
export const TRICKPTS: Array<i32> = [0, 120, 190, 150, 140, 220, 160];
export class RiderDef {
    name: string; line: string;
    st: Array<f32>;          // speed, carve, air, balance: 1..10
    c: Array<u32>;           // skin, hair, cap, tee, jeans, the red on the shoes, bag
    tall: f32;               // tools/hero.py is built for this height
    body: i32;               // 0 the girl's, 1 the boy's: skin, hair, cap, vest, shorts, stripes, sweater; 2 the one with headphones: skin, hair, headphones, tee, shorts, stripes, jacket; 3 MILO's, 4 SKYE's: skin, hair, hat, top, trousers, soles, jacket or vest
    constructor(name: string, line: string, st: Array<f32>, c: Array<u32>, body: i32 = 0) { this.body = body; this.name = name; this.line = line; this.st = st; this.c = c; this.tall = 0.88; }
}
export class BikeDef {
    name: string; line: string; st: Array<f32>; a: u32; b: u32; glow: u32; art: i32; wheel: f32; fat: f32;
    constructor(name: string, line: string, st: Array<f32>, a: u32, b: u32, glow: u32, art: i32, wheel: f32, fat: f32) {
        this.name = name; this.line = line; this.st = st; this.a = a; this.b = b; this.glow = glow;
        this.art = art; this.wheel = wheel; this.fat = fat;
    }
}
// All of them can be chosen; whoever is not is a rival
export const PICKS: i32 = 5;
export const RIDERS: Array<RiderDef> = [
    new RiderDef("RUBY", "Says little. Rides a lot.", [8, 8, 8, 6], [0xFB7F66, 0xDC2A2C, 0x8691EA, 0xF6F6E4, 0x868FE4, 0xB4454C, 0x7A4A38]),
    new RiderDef("KAI", "Warm vest, bare knees, no hurry.", [9, 6, 9, 6], [0xFF9264, 0xF0C27A, 0x8C3A5A, 0xF7D722, 0x9C5670, 0x8A3E5C, 0x7C2C42], 1),
    new RiderDef("NYX", "Volume up. World off.", [7, 9, 8, 6], [0xE07A44, 0x241B2C, 0xB9A6BE, 0xF7E9CC, 0x2A2430, 0xE8503C, 0x5E4650], 2),
    new RiderDef("MILO", "Everybody's friend. Until the flag drops.", [8, 7, 9, 6], [0xC67649, 0x1F8578, 0xF2581E, 0x4E9DEB, 0x3E9A68, 0xB6D286, 0x1D3B50], 3),
    new RiderDef("SKYE", "First up the hill, last one home.", [8, 9, 7, 6], [0xFBAC8A, 0x52BDAE, 0x2B2735, 0x25232D, 0xF3D31F, 0xF2F0EC, 0x8C9349], 4),
];
// art: 0 an old roadster, 1 painted all over with spray cans, 2 a track racer in stripes, 3 from some years ahead: no hubs, no spokes,
// 4 for going down mountains: springs at both ends, 5 a long low cruiser with its front wheel far out
export const BIKES: Array<BikeDef> = [
    new BikeDef("PACK MULE", "Grandfather's. He wants it back.", [5, 5, 3, 10], 0x2F9A86, 0xF6E6C4, 0xFFE2A0, 0, 0.352, 2.3),
    new BikeDef("MUDLARK", "Happiest off the tarmac.", [6, 8, 7, 7], 0xFF7A1A, 0x14C4B4, 0xFFB45C, 1, 0.350, 2.7),
    new BikeDef("SWIFT", "Weighs less than your breakfast.", [8, 7, 8, 4], 0xE92C3E, 0xF8F6F0, 0xFF8A7A, 2, 0.340, 1.6),
    new BikeDef("NIGHT TRAIN", "You hear it after it has gone.", [10, 6, 6, 4], 0x191C2A, 0x35E8E0, 0x6CFFF0, 3, 0.340, 1.6),
    new BikeDef("BILLY GOAT", "Has never once taken the path.", [5, 7, 6, 10], 0x6B3FE0, 0xA4DC2C, 0xD8FF7A, 4, 0.352, 3.6),
    new BikeDef("SUNDAY KING", "In no hurry. Gets there first anyway.", [9, 4, 5, 9], 0x2158D8, 0xFFF0D2, 0x9CC4FF, 5, 0.350, 3.2),
];
// where to ride, and when. HOURS: what w.spot is at each of them: the light goes from noon (-1) to night (2)
export const PLACES: Array<string> = ["PALM BAY", "VIA LIMONE", "CITY", "EAGLE PASS", "CROSSWAYS"];
// in which order the menu shows them: the first is the one the game opens with
export const ORDER: StaticArray<i32> = [1, 0, 2, 3, 4];
export const PLACELINE: Array<string> = ["The open coast. Salt, gulls and a long wide road.", "An old town in Italy. Lemons, fruit stalls, no room.", "Towers, screens and signs. It never goes dark.", "A road cut into the cliff. Do not look down.", "The street splits and meets again. Pick your way."];
export const SKIES: Array<string> = ["CLEAR", "RAIN", "SNOW"];
export const TIMES: Array<string> = ["MORNING", "DAY", "NIGHT"];
export const HOURS: Array<i32> = [0, -1, 2];

export class Rider {
    id: i32;
    def: i32 = 0;
    bike: i32 = 0;
    prog: f32 = 0;           // metres since the start line
    u: f32 = 3; v: f32 = 0;
    way: i32 = 0; goal: i32 = 0; // which way they are on where the street splits, and which a rival means to take
    slid: f32 = 0;           // how far that carried them sideways this frame
    psi: f32 = 0;            // heading: 0 along the course, positive to the right
    lean: f32 = 0;
    crouch: f32 = 0.4;
    air: bool = false;
    x: f32 = 0; y: f32 = 0; vx: f32 = 0; vy: f32 = 0; airT: f32 = 0;
    ux: f32 = 0; uy: f32 = 1; // the up while flying
    spin: f32 = 0; spinV: f32 = 0;
    launch: f32 = 0;         // how hard this jump began
    cad: f32 = 0; thud: f32 = 0;   // how fast the legs turn; what is left of a hard landing
    crank: f32 = 0; roll: f32 = 0; // the pedals' angle and the wheels'
    shake: f32 = 0;          // rough ground under the wheels
    grab: f32 = 0;           // how far into the held trick
    kind: i32 = 0;           // which it is
    did: Array<i32> = [];    // what this jump has had in it, in order
    whirl: f32 = 0;          // a tailwhip or barspin: turns made, from 0
    flip: f32 = 0; flipV: f32 = 0;  // over backwards, positive
    fall: f32 = 0;           // seconds of wipeout left
    safe: f32 = 0;           // cannot be knocked off
    wob: f32 = 0; wobD: f32 = 1;   // thrown off balance by it: from 1 down to 0, and which way they went
    shove: f32 = 0; cool: f32 = 0; // pushed sideways by somebody's elbow, m/s; until the next one counts
    boost: f32 = 0.3;
    boosting: bool = false;
    pad: f32 = 0;            // seconds left of the push from a speed pad
    stars: i32 = 0;
    tube: f32 = 0;           // seconds in somebody's slipstream
    place: i32 = 1;
    done: bool = false; doneT: f32 = 0;
    phase: f32 = 0;
    carve: f32 = 0; carves: i32 = 0; carveDir: f32 = 0; carveT: f32 = 0;
    // intent
    steer: f32 = 0; pump: bool = false; brake: bool = false; hold: bool = false; let: bool = false;
    nitro: bool = false; want: i32 = 0; flipIn: f32 = 0; // the trick asked for; over the back 1, over the front -1
    aiKind: i32 = 0; aiFlip: f32 = 0;
    aiU: f32 = -2; aiT: f32 = 0; aiSpin: f32 = 0; pace: f32 = 1;
    // the line they mean to ride: the lane picked, where on the way to it they should be, how fast that moves; and the hands
    aiG: f32 = 0; aiN: f32 = 0; aiL: f32 = 0; aiV: f32 = 0; aiS: f32 = 0;
    constructor(id: i32) { this.id = id; this.phase = <f32>id * 1.7; }
    get s(): f32 { return wrapS(this.prog); }
    rag: Rag = new Rag();    // the crash
    // online: the seat in the room, whose it is (0 ours, 1 somebody else's, 2 a bot's), the name, and the last word from there
    seat: i32 = 0; who: i32 = 0; name: string = ""; down: bool = false;
    nT: f32 = -99; nProg: f32 = 0; nU: f32 = 0; nV: f32 = 0; nPsi: f32 = 0; nLean: f32 = 0; nSteer: f32 = 0; nAir: bool = false; nY: f32 = 0; nVy: f32 = 0; nAirT: f32 = 0;
    nSpin: f32 = 0; nSpinV: f32 = 0; nFlip: f32 = 0; nFlipV: f32 = 0; nGrab: f32 = 0; nWhirl: f32 = 0; nFall: f32 = 0; nWay: i32 = 0;
    // speed, handling, air, grip with the bike's share
    stat(k: i32): f32 { return RIDERS[this.def].st[k] * 0.55 + BIKES[this.bike].st[k] * 0.45; }
}
export class Item {
    kind: i32; s: f32; u: f32; h: f32; gone: f32 = 0; seed: f32;
    way: i32 = 0;            // see mid() in track.as
    look: i32 = 0;           // which of the three it looks like: see props.as
    near: f32 = 0;           // seconds until it may be counted as passed again
    // knocked away: how far along, across and up it has got from its place, how fast it goes there, and its tumbling
    ds: f32 = 0; du: f32 = 0; dy: f32 = 0; vs: f32 = 0; vu: f32 = 0; vy: f32 = 0; rot: f32 = 0; vr: f32 = 0;
    constructor(kind: i32, s: f32, u: f32, h: f32) { this.kind = kind; this.s = s; this.u = u; this.h = h; this.seed = s * 0.7 % 6; }
}

export class World {
    ps: Array<Rider> = [];
    items: Array<Item> = [];
    // online (net.as): in a room; we look after its bots; seconds since GO on the clock they all share
    live: bool = false; host: bool = false; netT: f32 = -9;
    // whose riding is worked out here: ours, and the bots if we look after them
    owned(p: Rider): bool { return !this.live || p.who == 0 || p.who == 2 && this.host; }
    // where those who are not bots are, on the whole: the bots keep near them
    lead(): f32 {
        if (!this.live) return this.me.prog;
        let s: f32 = 0, c = 0;
        for (let k = 0; k < this.n; k++) if (this.ps[k].who != 2) { s += this.ps[k].prog; c++; }
        return s / <f32>Math.max(1, c);
    }
    get still(): bool { return this.paused && !this.live; } // a race with others does not wait
    rush: f32 = 0;            // how far into a sprint the camera is
    fx: Fx = new Fx();
    sfx: Sfx = new Sfx();
    voice: Voice = new Voice();
    was: i32 = 0; wasT: f32 = 0; // the player's place a moment ago, and how long it has been another
    mode: i32 = TITLE;
    mt: f32 = 0;
    time: f32 = 0;
    clock: f32 = 0;
    laps: i32 = 2;
    race: bool = true;
    rivals: i32 = 3;
    n: i32 = 4;               // riders on the road
    spot: i32 = 0;            // the hour, see HOURS
    place: i32 = ORDER[0];    // see PLACES
    sky: i32 = 0;             // the weather, see SKIES; and how much of it there is by now
    rain: f32 = 0; snow: f32 = 0; run: f32 = 0;
    pickR: i32 = 0; pickB: i32 = 1; pickM: i32 = 0;
    paused: bool = false;
    bare: i32 = 0;            // for taking pictures: 1 a face, 2 no writing
    view: i32 = 2;
    auto: bool = false;
    level: i32 = 1;
    slow: f32 = 1; slowT: f32 = 0; slowTo: f32 = 1;
    trauma: f32 = 0; white: f32 = 0; inkT: f32 = 0; lines: f32 = 0; zoom: f32 = 0;
    pop: string = ""; popSub: string = ""; popT: f32 = 9;
    flT: f32 = 0; flX: f32 = 0; flY: f32 = 0; flZ: f32 = 0;
    score: i32 = 0; tricks: i32 = 0; falls: i32 = 0; tubeBest: f32 = 0; bestSpin: i32 = 0;
    // this frame's origin: the player's place on the course is the world's zero
    tilt: f32 = 0;            // how far the world is turned to go with the player's way
    s0: f32 = 0; b0: f32 = 0; b1: f32 = 0; h0: f32 = 0;
    // results of at()
    px: f32 = 0; py: f32 = 0; pz: f32 = 0; nx: f32 = 0; ny: f32 = 1;

    get me(): Rider { return this.ps[0]; }
    get menu(): bool { return this.mode < READY; }
    say(a: string, b: string): void { this.pop = a; this.popSub = b; this.popT = 0; }
    // 1 where the player is under a mountain
    roof(): f32 { return PLACE == 3 && !this.menu ? 1 - smooth(28, 42, off(this.me.s, TUNNELS)) : 0; }
    shake(a: f32): void { this.trauma = Mathf.min(1, this.trauma + a); }
    slowmo(k: f32, t: f32): void { if (this.live) return; this.slowTo = k; this.slowT = t; }
    rel(d: f32): f32 { return bend(this.s0 + d) - this.b0 - this.b1 * d; }
    // how much higher the road is d metres on
    rise(d: f32): f32 { return hill(this.s0 + d) - this.h0; }
    // moves the origin to where the player now is and carries the effects along
    rebase(ds: f32, dt: f32 = 9): void {
        this.tilt += (veer(this.me.way, this.me.s) - this.tilt) * (1 - Mathf.exp(-7 * dt));
        let b0 = this.b0, b1 = this.b1, h0 = this.h0;
        this.s0 = this.me.s;
        this.b0 = bend(this.s0); this.b1 = slope(this.s0) + this.tilt; this.h0 = hill(this.s0);
        // the course repeats every lap, so only the change since last frame matters
        this.fx.shift(ds, b0 - bend(this.s0) , b1, this.b1, h0 - this.h0);
        this.fx.s0 = this.s0; this.fx.h0 = this.h0;
    }
    // the world position of (d metres ahead of the player, u across, h off the ground)
    at(d: f32, u: f32, h: f32): void {
        this.nx = 0; this.ny = 1;
        this.px = u + this.rel(d);
        this.py = h + this.rise(d) + ground(u, this.s0 + d);
        this.pz = -d;
    }
}
