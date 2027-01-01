// The course: a loop of road L metres long, over hills and round bends, along the coast.
// toon.wgsl holds the same formulas; change them in both.
//
// A place on it is (s, u): s runs along the road, u across it, positive to the right of travel.
import { hump, iff, lerp, smooth, TAU } from "./util";

export const L: f32 = 1080;
const K: f32 = TAU / 1080;
// Where we are: 0 the bay, 1 the old town in Italy, one narrow street all the way round, 2 the city, an avenue between towers, 3 the pass, a road cut into a cliff,
// 4 the same old town where the street keeps splitting in two or three that meet again. toon.wgsl has it in u.rain.y (1.25 for 4)
export let PLACE: i32 = 0;
export function travel(p: i32): void { PLACE = p; }
// how wide the road is against the one by the sea, where it ends, and how far off it anyone gets: up to the shop fronts
export function town(): bool { return PLACE == 1 || PLACE == 4; }
export function wide(): f32 { return town() ? 0.72 : 1; }
export function road(): f32 { return town() ? 3.95 : 5.3; }
export function limit(s: f32): f32 { return town() ? 5.55 : PLACE == 2 ? 9.7 : PLACE == 3 ? 5.95 : lerp(8.2, 12.9, smooth(0.6, 1, pave(s))); }
// What stands beside the road and does not give way: s, u, how thick, how high, what it is (WHAT in sim.as). By 20 m pieces, the
// bay's first. forest.as fills it in as it builds
export const POSTS: Array<Array<f32>> = [];
for (let k = 0; k < 270; k++) POSTS.push([]);
export function stand(s: f32, u: f32, r: f32, h: f32, kind: f32): void {
    u += <f32>WAY * split(s);
    if (Mathf.abs(lane(u, s)) > 13.5) return;
    let a = POSTS[PLACE * 54 + <i32>(wrapS(s) / 20)]; a.push(wrapS(s)); a.push(u); a.push(r); a.push(h); a.push(kind);
}

// Where the street splits (PLACE 4). A way is -1, 0 or 1: its middle lies that many times split(s) from the middle of it all.
// For each fork: where it begins and ends, over how many metres the ways part and meet, how far apart, and is there one in the middle
export const FORKS: StaticArray<f32> = [120, 360, 70, 13, 0, 440, 720, 95, 21, 1, 800, 1010, 70, 13, 0];
// What a way is good for: FAST has pads and things in the way, STARS a long snake of them and bottles, JUMPS the ramps.
// For each fork, left, middle, right
export const WAYS: Array<string> = ["FAST", "STARS", "JUMPS"];
export const GOOD: StaticArray<i32> = [0, 0, 1, 1, 0, 2, 2, 0, 1];
export function split(s: f32): f32 {
    if (PLACE != 4) return 0;
    let q = wrapS(s), d: f32 = 0;
    for (let k = 0; k < 15; k += 5) d += FORKS[k + 3] * smooth(FORKS[k], FORKS[k] + FORKS[k + 2], q) * (1 - smooth(FORKS[k + 1] - FORKS[k + 2], FORKS[k + 1], q));
    return d;
}
export function three(s: f32): bool { let q = wrapS(s); return PLACE == 4 && q > 435 && q < 725; }
export function mid(way: i32, s: f32): f32 { return way == 0 ? 0 : <f32>way * split(s); }
// how steeply a way leaves the line of the course
export function veer(way: i32, s: f32): f32 { return way == 0 ? 0 : <f32>way * (split(s + 0.5) - split(s - 0.5)); }
// which way somebody at u is on
export function wayOf(u: f32, s: f32): i32 {
    let d = split(s);
    if (d < 0.01) return 0;
    if (three(s) && Mathf.abs(u) < Mathf.max(1.6, d / 2)) return 0;
    return u < 0 ? -1 : 1;
}
// u from the middle of the nearest way
export function lane(u: f32, s: f32): f32 {
    let d = split(s);
    if (d < 0.01) return u;
    let a = Mathf.abs(u) - d;
    if (three(s) && Mathf.abs(u) < Mathf.abs(a)) return u;
    return u < 0 ? -a : a;
}
// how far one can go to either side there: as long as the ways run together, to the far side of the others
export let LO: f32 = 0;
export let HI: f32 = 0;
export function edges(way: i32, s: f32): void {
    let m = limit(s), d = split(s);
    if (d < 0.01) { LO = -m; HI = m; return; }
    if (d * iff(three(s), 1, 2) < 2 * m) { LO = -d - m; HI = d + m; return; }
    LO = mid(way, s) - m; HI = LO + 2 * m;
}
// the way forest.as is building along
export let WAY: i32 = 0;
export function along(way: i32): void { WAY = way; }

// the pass winds more, and climbs
function pass(): f32 { return PLACE == 3 ? 1 : 0; }
export function bend(s: f32): f32 { return pass() * 2.2 * Mathf.sin(14 * K * s + 0.4) + 30 * Mathf.sin(2 * K * s) + 9 * Mathf.sin(3 * K * s + 1) + 4.5 * Mathf.sin(6 * K * s + 0.5) + 2.5 * Mathf.sin(11 * K * s + 1.3); }
export function slope(s: f32): f32 { return K * (pass() * 30.8 * Mathf.cos(14 * K * s + 0.4) + 60 * Mathf.cos(2 * K * s) + 27 * Mathf.cos(3 * K * s + 1) + 27 * Mathf.cos(6 * K * s + 0.5) + 27.5 * Mathf.cos(11 * K * s + 1.3)); }
// how hard it turns: positive to the right
export function curve(s: f32): f32 { return -K * K * (pass() * 431.2 * Mathf.sin(14 * K * s + 0.4) + 120 * Mathf.sin(2 * K * s) + 81 * Mathf.sin(3 * K * s + 1) + 162 * Mathf.sin(6 * K * s + 0.5) + 302.5 * Mathf.sin(11 * K * s + 1.3)); }
// metres above the sea, and the gradient
export function hill(s: f32): f32 { return 4.0 + 1.2 * Mathf.sin(2 * K * s + 2.2) + 0.6 * Mathf.sin(5 * K * s) + pass() * (8 * Mathf.sin(K * s + 0.5) + 3 * Mathf.sin(3 * K * s)); }
export function grade(s: f32): f32 { return K * (2.4 * Mathf.cos(2 * K * s + 2.2) + 3.0 * Mathf.cos(5 * K * s) + pass() * (8 * Mathf.cos(K * s + 0.5) + 9 * Mathf.cos(3 * K * s))); }
// 1 where the sea lies to the left; beside the meadow and under the rocks on the right
export function lake(s: f32): f32 { return PLACE > 0 ? 0 : smooth(-0.86, -0.66, Mathf.cos(K * (s - 216))); }
export function meadow(s: f32): f32 { return PLACE > 0 ? 0 : smooth(0.80, 0.93, Mathf.cos(K * (s - 860))); }
export function rocky(s: f32): f32 { return PLACE > 0 ? 0 : smooth(0.90, 0.96, Mathf.cos(K * (s - 560))); }

// 1 in the golden country between the woods
export function field(s: f32): f32 { return PLACE > 0 ? 0 : smooth(0.15, 0.55, Mathf.sin(3 * K * s + 2.6)); }

// 1 along the seafront, with its pavements, shops and sea wall; 0 in the two stretches of open country
export function pave(s: f32): f32 { return PLACE > 0 ? (PLACE == 3 ? 0 : 1) as f32 : (1 - rocky(s)) * (1 - smooth(0.90, 0.95, Mathf.cos(K * (s - 310)))); }

// the pass: on the left the cliff goes up in two steps, on the right, over the parapet, the wall the road stands on and then the gorge
// Twice on the way round it leaves the gorge for a wood, with banks and trees on both sides, and twice it goes through the mountain:
// metres from the middle of the nearest of either
export const WOODS: StaticArray<f32> = [150, 680], TUNNELS: StaticArray<f32> = [525, 905];
export function off(s: f32, a: StaticArray<f32>): f32 { let q = wrapS(s); return Mathf.min(Mathf.abs(q - a[0]), Mathf.abs(q - a[1])); }
export function wooded(s: f32): f32 { return PLACE == 3 ? 1 - smooth(48, 76, off(s, WOODS)) : 0; }
// the wood on the gorge's side is a round hill: the further from the road, the shorter
function grove(x: f32, s: f32): f32 { return 1 - smooth(48, 76, off(s, WOODS) + 0.62 * Mathf.max(x - 16, 0)); }
function ledge(x: f32, s: f32): f32 {
    let t = Mathf.abs(x) - 6.6 as f32;
    if (t <= 0) return 0;
    let wd = grove(x, s), h = open(x, s, t);
    if (x > 0) h = lerp(h, 25 * smooth(1.0, 6.5, t) - 88 * smooth(14, 96, t + 7 * Mathf.sin(41 * K * s)), 1 - smooth(35, 45, off(s, TUNNELS))) + yonder(s, t);
    return wd > 0 ? lerp(h, (x > 0 ? 3.6 * smooth(0.8, 13, t) + 15 * smooth(18, 70, t) : 4.4 * smooth(0.8, 11, t) + 30 * smooth(13, 60, t)) + 0.5 * Mathf.sin(x * 0.35 + 36 * K * s) * smooth(3, 10, t), wd) : h;
}
// the other side of the gorge
function yonder(s: f32, t: f32): f32 {
    let q = t + 9 * Mathf.sin(19 * K * s) + 5 * Mathf.sin(47 * K * s + 1);
    return (0.86 + 0.20 * Mathf.sin(7 * K * s + 2)) * (52 * smooth(138, 166, q) + 12 * smooth(166, 204, q) + 54 * smooth(204, 236, q));
}
function open(x: f32, s: f32, t: f32): f32 {
    if (x > 0) return -3 * smooth(0.9, 1.5, t) - 60 * (1 - Mathf.exp(-Mathf.pow(t / 46, 1.6))) + 3.5 * Mathf.sin(x * 0.11 + 14 * K * s) * Mathf.sin(9 * K * s - x * 0.07) * smooth(8, 30, t);
    let q = t - 1.9 - 0.7 * Mathf.sin(23 * K * s) - 0.35 * Mathf.sin(61 * K * s + 1);
    return (0.80 + 0.20 * Mathf.sin(5 * K * s + 1)) * (22 * smooth(0, 5.5, q) + 19 * smooth(7, 12.5, q)) + 36 * smooth(14, 90, t);
}
// the land's height over the road's
export function ground(x: f32, s: f32): f32 {
    if (PLACE == 3) return ledge(x, s);
    if (PLACE == 4) x = lane(x, s);
    let t = Mathf.abs(x) - (town() ? 4.1 : 6.6) as f32;
    if (t <= 0) return 0;
    let sea = x < 0 ? lake(s) : 0, pv = pave(s), t0 = lerp(1.5, 7.2, pv);
    let b: f32 = x < 0 ? 1.4 + 1.6 * Mathf.sin(3 * K * s + 0.6) : lerp(2.0 + 1.8 * Mathf.sin(4 * K * s + 2), -0.8, meadow(s));
    let land: f32 = b * smooth(t0, 24, t) + (x > 0 ? 34 * smooth(17, 96, t) : 22 * smooth(40, 130, t));
    // a bank of grass, a beach, and the bottom of the sea
    if (sea > 0) land = lerp(land, (1.1 - hill(s)) * smooth(t0, 14, t) - 2.6 * smooth(14, 38, t) - 5 * smooth(38, 90, t), sea);
    return (town() ? 0.07 : 0.15) as f32 * pv * smooth(0, 0.3, t) - 0.35 * hump(t / 2.6) * (1 - pv) + land
        + 0.5 * Mathf.sin(x * 0.35 + s * TAU / 30) * Mathf.sin(s * TAU / 45 - x * 0.2) * smooth(lerp(2, 8, pv), lerp(8, 16, pv), t) * (1 - 0.8 * sea);
}
export function wrapS(s: f32): f32 { let r = s % L; return r < 0 ? r + L : r; }
