// The coast: everything beside the road, planted once in 20 m pieces along the loop, and the hours that light it.
// Places are (x across, y over the land, s along the course); toon.wgsl slides them past the player.
import { Bone, iff, lerp, clamp, rnd, smooth, PI, TAU } from "./util";
import { CHUNKS, Gfx, Look, M_BARK, M_CAR, M_CROWN, M_FROND, M_LAMP, M_NEON, M_LEAF, M_PLAIN, M_ROCK, M_PAINT, M_STONE, M_STRIPE, M_TOWER, M_TILE, M_WALL, M_WOOD, M_GRAF } from "./gfx";
import { SPHERE, LIMB, BOX, CAR, CONE, CYL, BLOB, CROWN, FROND, GABLE, STARM, TUFT, SEED, LAWN } from "./mesh";
import { along, curve, field, FORKS, GOOD, WAYS, ground, hill, lake, mid, meadow, pave, off, PLACE, rocky, split, stand, three, TUNNELS, WAY, wooded } from "./track";

const b = new Bone();
// the land under something x from the middle of the way being built
function gnd(x: f32, s: f32): f32 { return ground(x + mid(WAY, s), s); }

function put(g: Gfx, mesh: i32, x: f32, y: f32, s: f32, sx: f32, sy: f32, sz: f32, c: u32, c2: u32 = 0,
    mat: f32 = 0, taper: f32 = 1, ry: f32 = 0, rx: f32 = 0, rz: f32 = 0, p1: f32 = 0, p2: f32 = 0): void {
    b.reset();
    b.x = x + 1000 * <f32>WAY; b.y = y + gnd(x, s); b.z = -s; // wayside() in toon.wgsl knows what that means
    if (ry != 0) b.ry(ry);
    if (rx != 0) b.rx(rx);
    if (rz != 0) b.rz(rz);
    g.still[mesh].add(b, sx, sy, sz, c, c2, mat, taper, p1, p2);
}

const GRASS: Array<u32> = [0x5C9A40, 0x4C8C42, 0x78A846, 0x639046];
const STRAW: Array<u32> = [0xC4AC68, 0xAF9656, 0xD0BC80, 0x9C9A54];
const LEAVES: Array<u32> = [0x7CA93A, 0x93AD3C, 0x689C38, 0x84A848];

function oak(g: Gfx, x: f32, s: f32, h: f32): void {
    stand(s, x, h * 0.05, 5, 0);
    let a = rnd(0, TAU);
    put(g, CYL, x, h * 0.24, s, h * 0.085, h * 0.56, h * 0.085, 0x7A5840, 0x46322A, M_BARK, 0.7, a);
    for (let k = 0; k < 5; k++) {
        let q = a + <f32>k * 1.257, r = h * 0.20;
        put(g, CROWN, x + Mathf.cos(q) * r, h * rnd(0.56, 0.70), s + Mathf.sin(q) * r, h * 0.46, h * 0.36, h * 0.46, LEAVES[(k + <i32>s) % 4], 0x3E7A38, M_CROWN, 1, q, 0, 0, q, 0.03);
    }
    put(g, CROWN, x, h * 0.84, s, h * 0.50, h * 0.36, h * 0.50, LEAVES[<i32>s % 4], 0x3E7A38, M_CROWN, 1, a, 0, 0, a, 0.04);
}
// a dark tree standing alone in the grass, its leaves in clumps
function lone(g: Gfx, x: f32, s: f32, h: f32): void {
    stand(s, x, 0.35, 5, 0);
    let a = rnd(0, TAU), l = rnd(-0.10, 0.10);
    put(g, CYL, x, h * 0.26, s, h * 0.075, h * 0.62, h * 0.075, 0x7A4A30, 0x46302A, M_BARK, 0.6, a, 0, l);
    for (let k = 0; k < 6; k++) {
        let q = a + <f32>k * 2.4, r = h * iff(k == 5, 0, 0.17 + 0.05 * <f32>(k % 2));
        put(g, CROWN, x + Mathf.cos(q) * r - l * h * 0.6, h * (0.56 + 0.075 * <f32>k), s + Mathf.sin(q) * r, h * rnd(0.26, 0.36), h * rnd(0.20, 0.27), h * rnd(0.26, 0.36), 0x5F7A35, 0x24402E, M_CROWN, 1, q, 0, 0, q, 0.03);
    }
}
// a wall of orange rock
function cliff(g: Gfx, x: f32, s: f32, w: f32, h: f32): void {
    put(g, CROWN, x, h * 0.34, s, w, h, w * 1.1, 0xE3A163, 0xA8693F, M_ROCK, 1, rnd(0, 6), rnd(-0.12, 0.12), rnd(-0.12, 0.12), 0, 1);
}
// one length of wire from pole to pole; it follows the road because only its ends are placed
function wire(g: Gfx, x: f32, s0: f32, y0: f32, s1: f32, y1: f32): void {
    let n = 5;
    for (let k = 0; k < n; k++) {
        let a = <f32>k / <f32>n, c = <f32>(k + 1) / <f32>n;
        let ya = lerp(y0, y1, a) - 3.2 * a * (1 - a), yc = lerp(y0, y1, c) - 3.2 * c * (1 - c), d = (s1 - s0) / <f32>n;
        b.reset(); b.x = x; b.y = (ya + yc) / 2; b.z = -(s0 + (s1 - s0) * (a + c) / 2);
        b.rx(-PI / 2 + Mathf.atan2(yc - ya, d));
        g.still[CYL].add(b, 0.035, d * 1.01, 0.035, 0x2A2A30, 0, 0, 1, 0, 0);
    }
}
// p2 tells the shader which kind of grass it is: 0 clump, 1 lawn, 2 stalks
function blades(g: Gfx, mesh: i32, x: f32, s: f32, w: f32, h: f32, sway: f32, kind: f32): void {
    let gold = field(s), open = x > 0 ? meadow(s) : lake(s);
    let v = Mathf.sin(x * 0.31 + s * 0.23) + Mathf.sin(s * 0.11 - x * 0.17 + 2) + rnd(-0.8, 0.8);
    let dry = v * 0.5 + gold * 2.0 + open * 0.4 + iff(kind == 2, 0.7, 0) > 1.15;
    let pick = <i32>rnd(0, 3.99);
    let c = dry ? STRAW[pick] : GRASS[pick];
    put(g, mesh, x, h * 0.47, s, w, h, w, c, dry ? 0x5B5A2C : 0x23512C, M_LEAF, 1, rnd(0, 6), 0, 0, sway, kind);
}
function bush(g: Gfx, x: f32, s: f32, z: f32): void {
    put(g, CROWN, x, z * 0.30, s, z * 1.2, z, z * 1.1, 0x74AE42, 0x2F6B38, M_CROWN, 1, rnd(0, 6), 0, 0, rnd(0, 6), 0.02);
}
function rock(g: Gfx, x: f32, s: f32, z: f32): void {
    if (z > 0.6) stand(s, x, z * 0.5, z * 0.5, 9);
    put(g, BLOB, x, z * 0.18, s, z * 1.25, z * 0.9, z, 0xA9A597, 0x6A7058, M_ROCK, 1, rnd(0, 6));
}
// A palm: a trunk that leans and straightens, a head of long fronds.
function palm(g: Gfx, x: f32, s: f32, h: f32): void {
    stand(s, x, 0.25, 5, 0);
    let a = rnd(0, TAU), lx = Mathf.cos(a) * h * 0.16, ls = Mathf.sin(a) * h * 0.16, y0 = gnd(x, s);
    for (let k = 0; k < 5; k++) {
        let t = <f32>k / 5, u = <f32>(k + 1) / 5;
        let ax = x + lx * t * t, ay = y0 - 0.2 + h * t, az = -(s + ls * t * t), cx = x + lx * u * u, cy = y0 - 0.2 + h * u, cz = -(s + ls * u * u);
        let dx = cx - ax, dy = cy - ay, dz = cz - az;
        b.reset(); b.x = (ax + cx) / 2; b.y = (ay + cy) / 2; b.z = (az + cz) / 2;
        b.rz(-Mathf.atan2(dx, dy)); b.rx(Mathf.atan2(dz, dy));
        g.still[CYL].add(b, 0.46 - 0.045 * <f32>k, h * 0.215, 0.46 - 0.045 * <f32>k, 0xC09A70, 0x7A5A44, M_BARK, 0.86, 0, 0);
    }
    let tx = x + lx, ts = s + ls, top = h - 0.2 + y0 - gnd(tx, ts);
    for (let k = 0; k < 17; k++) put(g, FROND, tx, top, ts, 1.75, 2.7, rnd(2.9, 3.7), k % 3 == 0 ? 0x8FBF3C : 0x6FA83A, 0x2C6B40, M_FROND, 1, a + <f32>k * 1.085, k < 11 ? rnd(-0.30, 0.12) : rnd(-0.75, -0.40), 0, a + <f32>k);
    for (let k = 0; k < 3; k++) put(g, SPHERE, tx + 0.16 * Mathf.cos(<f32>k * 2.1), top - 0.16, ts + 0.16 * Mathf.sin(<f32>k * 2.1), 0.22, 0.24, 0.22, 0x8A5A34);
}
const PAINT: Array<u32> = [0xF2E6D0, 0xE9B9A0, 0x9CC4C4, 0xF0CF86, 0xD98A72, 0xB7C9A2, 0xDDE4E2, 0xC7A9BE];
const ROOFS: Array<u32> = [0xB5563E, 0x5B6B7C, 0x8E4B3E, 0x4F6E70];
const DOORS: Array<u32> = [0x2F6E78, 0xC4553B, 0xE0A93B, 0x3E4F78];
// A house by the sea, its front (towards the road, f: which way that is) w wide, d deep, one floor or two.
// near: with everything on it; the ones on the hill make do with walls, roof and windows.
function house(g: Gfx, x: f32, s: f32, f: f32, w: f32, d: f32, two: bool, n: i32, near: bool): void {
    // level with the ground at its own door
    let base = gnd(x + f * d / 2, s) - gnd(x, s) + 0.15;
    let h: f32 = two ? 5.6 : 3.1, wall = PAINT[n % 8], roof = ROOFS[(n / 2) % 4], trim: u32 = 0xFFF8EA, front = x + f * d / 2;
    let gx = gnd(x, s);
    put(g, BOX, x, base + h / 2 - 1.2, s, d, h + 2.4, w, wall, 0, M_WALL);
    put(g, BOX, x, base - 0.9, s, d + 0.12, 2.0, w + 0.12, 0xA39C90, 0x7C776E, M_ROCK);
    if (n % 5 == 3) {
        // a flat roof with a rail, and a terrace over the door
        put(g, BOX, x, base + h + 0.12, s, d + 0.8, 0.26, w + 0.8, trim);
        if (near) { put(g, BOX, x + f * (d / 2 + 0.7), base + 2.75, s, 1.6, 0.16, w * 0.9, trim); for (let k = 0; k < 9; k++) put(g, CYL, x + f * (d / 2 + 1.4), base + 3.15, s - w * 0.42 + w * 0.105 * <f32>k, 0.05, 0.75, 0.05, trim); put(g, BOX, x + f * (d / 2 + 1.4), base + 3.55, s, 0.08, 0.08, w * 0.88, 0x9C6B42, 0, M_WOOD); }
    } else {
        // its gable to the road, or its eaves
        let side = n % 2 == 0, rise: f32 = 1.7 + 0.12 * w, span = side ? d : w, run = side ? w : d;
        let slope = Mathf.atan2(rise, span / 2), len = Mathf.sqrt(rise * rise + span * span / 4) + 0.55;
        put(g, GABLE, x, base + h + rise / 2 - 0.02, s, span, rise, run, wall, 0, M_WALL, 1, side ? 0 : PI / 2);
        for (let e = -1; e <= 1; e += 2) {
            let q = <f32>e, off = span / 4 + 0.14, y = base + h + rise / 2 + 0.05;
            if (side) put(g, BOX, x + q * off, y, s, len, 0.16, run + 0.9, roof, 0, M_TILE, 1, 0, 0, q * -slope);
            else put(g, BOX, x, y, s + q * off, run + 0.9, 0.16, len, roof, 0, M_TILE, 1, 0, q * -slope);
        }
        if (n % 3 != 1) put(g, BOX, x - f * d * 0.18, base + h + rise + 0.1, s + w * 0.22, 0.6, 1.5, 0.6, 0xB06A50, 0x8A4C3C, M_WOOD);
    }
    // windows, floor by floor
    for (let j = 0; j < (two ? 2 : 1); j++) for (let k = -1; k <= 1; k++) {
        if (j == 0 && k == 0) continue;
        let zs = s + <f32>k * w * 0.30, y = base + 1.65 + 2.6 * <f32>j;
        put(g, BOX, front + f * 0.02, y, zs, 0.14, 1.50, 1.24, trim);
        put(g, BOX, front + f * 0.06, y, zs, 0.14, 1.24, 0.98, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.45);
        if (!near) continue;
        put(g, BOX, front + f * 0.13, y, zs, 0.04, 1.24, 0.06, trim); put(g, BOX, front + f * 0.13, y + 0.1, zs, 0.04, 0.06, 0.98, trim);
        for (let e = -1; e <= 1; e += 2) put(g, BOX, front + f * 0.05, y, zs + <f32>e * 0.84, 0.10, 1.44, 0.36, DOORS[n % 4], 0, M_WOOD);
        put(g, BOX, front + f * 0.14, y - 0.80, zs, 0.30, 0.12, 1.36, trim);
        if ((n + k) % 2 == 0) for (let q = 0; q < 4; q++) put(g, BLOB, front + f * 0.24, y - 0.62, zs - 0.45 + 0.3 * <f32>q, 0.26, 0.24, 0.26, q % 2 == 0 ? 0xE8587A : 0xF6C04A);
    }
    put(g, BOX, front + f * 0.03, base + 1.08, s, 0.14, 2.24, 1.20, trim);
    put(g, BOX, front + f * 0.07, base + 1.05, s, 0.14, 2.08, 0.98, DOORS[(n + 1) % 4], 0, M_WOOD);
    if (!near) return;
    // a porch on posts, two steps down, and an awning over it
    let px = front + f * 1.05;
    put(g, BOX, px, base - 0.02, s, 2.1, 0.20, w * 0.96, 0xC59A6A, 0, M_WOOD);
    put(g, BOX, px + f * 1.35, base - 0.28, s, 0.8, 0.22, 1.7, 0xC59A6A, 0, M_WOOD);
    if (n % 5 != 3) {
        put(g, BOX, px + f * 0.05, base + 2.62, s, 2.5, 0.12, w * 1.0, roof, 0, M_TILE, 1, 0, 0, f * -0.16);
        for (let k = 0; k < 4; k++) put(g, BOX, px + f * 0.92, base + 1.25, s - w * 0.44 + w * 0.2933 * <f32>k, 0.13, 2.5, 0.13, trim);
        for (let e = -1; e <= 1; e += 2) {
            put(g, BOX, px + f * 0.92, base + 0.92, s + <f32>e * w * 0.293, 0.07, 0.08, w * 0.30, trim);
            for (let k = 0; k < 5; k++) put(g, BOX, px + f * 0.92, base + 0.50, s + <f32>e * w * (0.18 + 0.056 * <f32>k), 0.05, 0.80, 0.05, trim);
        }
    }
    // a surfboard against the wall
    if (n % 3 == 0) put(g, SPHERE, front + f * 0.30, base + 1.1, s + w * 0.44, 0.10, 2.2, 0.50, DOORS[(n + 2) % 4], 0, M_PAINT, 1, 0, 0, f * 0.10);
}
// a picket fence from s0 to s1
function pickets(g: Gfx, x: f32, s0: f32, s1: f32): void {
    let n = <i32>((s1 - s0) / 0.34), m = (s0 + s1) / 2;
    for (let k = 0; k <= n; k++) put(g, BOX, x, 0.42, s0 + <f32>k * 0.34, 0.05, 0.92 + 0.06 * <f32>(k % 2), 0.13, 0xFFF8EA);
    for (let k = 0; k < 4; k++) for (let h = 0; h < 2; h++) put(g, BOX, x + 0.04, 0.28 + 0.36 * <f32>h, lerp(s0, s1, (<f32>k + 0.5) / 4), 0.05, 0.08, (s1 - s0) / 4 + 0.05, 0xF1E7D6);
}
// ---- the beach; x is negative there
function parasol(g: Gfx, x: f32, s: f32, c: u32): void {
    let a = rnd(0, 6), l = rnd(-0.16, 0.16);
    put(g, CYL, x, 1.1, s, 0.06, 2.5, 0.06, 0xFFF8EA, 0, 0, 1, 0, 0, l);
    put(g, CONE, x - l * 1.2, 2.30, s, 2.9, 0.75, 2.9, c, 0xFFF8EA, M_STRIPE, 1, a, 0, l, 99);
    for (let e = -1; e <= 1; e += 2) {
        // a chair either side of it, and a towel
        let q = s + <f32>e * 1.25;
        put(g, BOX, x + 0.2, 0.36, q, 1.25, 0.08, 0.60, c, 0, M_PLAIN, 1, 0.1, 0, 0.10);
        put(g, BOX, x + 0.95, 0.66, q, 0.75, 0.08, 0.60, c, 0, M_PLAIN, 1, 0.1, 0, 0.95);
        for (let k = 0; k < 2; k++) put(g, BOX, x - 0.25 + 0.8 * <f32>k, 0.18, q, 0.06, 0.40, 0.56, 0xC59A6A, 0, M_WOOD);
    }
}
function hut(g: Gfx, x: f32, s: f32, k: i32): void {
    put(g, BOX, x, 1.35, s, 2.0, 2.5, 1.9, PAINT[(k * 3 + 1) % 8], 0, M_WALL);
    put(g, GABLE, x, 3.05, s, 1.9, 0.95, 2.0, PAINT[(k * 3 + 1) % 8], 0, M_WALL, 1, PI / 2);
    for (let e = -1; e <= 1; e += 2) put(g, BOX, x, 3.10, s + <f32>e * 0.55, 2.4, 0.10, 1.50, ROOFS[k % 4], 0, M_TILE, 1, 0, <f32>e * -0.785);
    put(g, BOX, x + 1.02, 1.15, s, 0.06, 1.9, 0.95, 0xFFF8EA, 0, M_WOOD);
    put(g, BOX, x + 1.06, 1.15, s, 0.06, 1.7, 0.75, DOORS[k % 4], 0, M_WOOD);
}
function boat(g: Gfx, x: f32, s: f32, up: f32, c: u32, sail: bool): void {
    // hull: a long egg with the deck laid in it. Afloat, it is placed by the sea and not the sea bed
    let y = up, z = sail ? 7.0 as f32 : 3.8;
    put(g, LIMB, x, y + 0.25, s, z * 0.30, z, z * 0.20, c, 0, M_PAINT, 1, 0.3, PI / 2);
    put(g, BOX, x, y + 0.25 + z * 0.085, s, z * 0.27, 0.10, z * 0.78, 0xE2C094, 0, M_WOOD, 1, 0.3);
    if (!sail) return;
    put(g, CYL, x, y + 5.0, s, 0.13, 8.6, 0.13, 0xE9DDC8);
    put(g, GABLE, x + 0.4, y + 5.3, s - 1.5, 3.0, 6.6, 0.06, 0xFFF6E6, 0, 0, 1, 0.3 + PI / 2, 0, 0.12);
    put(g, GABLE, x - 0.4, y + 4.6, s + 1.4, 2.2, 5.0, 0.06, c, 0, 0, 1, 0.3 + PI / 2, 0, -0.12);
}
function pier(g: Gfx, s: f32): void {
    let deck = 1.9 - hill(s); // over the sea, not over the road
    for (let k = 0; k < 16; k++) {
        let x: f32 = -20 - <f32>k * 3.2, y = deck - gnd(x, s);
        put(g, BOX, x, y, s, 3.25, 0.18, 3.4, 0xB98A5E, 0, M_WOOD);
        for (let e = -1; e <= 1; e += 2) {
            put(g, CYL, x, y - 2.2, s + <f32>e * 1.5, 0.26, 5.2, 0.26, 0x7A5840, 0x46322A, M_BARK);
            put(g, BOX, x, y + 0.95, s + <f32>e * 1.55, 3.25, 0.09, 0.10, 0xFFF8EA);
            put(g, BOX, x, y + 0.5, s + <f32>e * 1.55, 0.10, 0.95, 0.10, 0xFFF8EA);
        }
    }
    let x: f32 = -70, y = deck - gnd(x, s);
    put(g, BOX, x, y, s, 9, 0.2, 9, 0xB98A5E, 0, M_WOOD);
    put(g, BOX, x, y + 1.7, s, 5, 3.2, 5, 0xF2E6D0, 0, M_WOOD);
    put(g, CONE, x, y + 4.4, s, 8, 2.6, 8, 0xC4553B, 0xFFF8EA, M_STRIPE, 1, 0, 0, 0, 99);
}
function tower(g: Gfx, x: f32, s: f32): void {
    // the lifeguard's
    for (let e = -1; e <= 1; e += 2) for (let q = -1; q <= 1; q += 2) put(g, BOX, x + <f32>e * 0.85, 1.1, s + <f32>q * 0.85, 0.14, 2.6, 0.14, 0xFFF8EA, 0, 0, 1, 0, 0, <f32>e * 0.10);
    put(g, BOX, x, 2.35, s, 2.5, 0.14, 2.5, 0xC59A6A, 0, M_WOOD);
    put(g, BOX, x + 0.2, 3.3, s, 1.6, 1.8, 1.8, 0xC23A32, 0, M_WOOD);
    put(g, BOX, x - 0.62, 3.5, s, 0.06, 0.8, 1.3, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.4);
    put(g, BOX, x, 4.32, s, 2.6, 0.14, 2.6, 0xFFF8EA, 0, 0, 1, 0, 0, 0.08);
}
function lighthouse(g: Gfx, x: f32, s: f32): void {
    let y = -hill(s) - gnd(x, s);
    for (let k = 0; k < 5; k++) put(g, BLOB, x + rnd(-6, 6), y + 0.4, s + rnd(-6, 6), rnd(8, 13), rnd(4, 6), rnd(8, 13), 0xB89B7C, 0x7C6A5A, M_ROCK, 1, rnd(0, 6));
    for (let k = 0; k < 5; k++) put(g, CYL, x, y + 4.5 + 3.0 * <f32>k, s, 4.4 - 0.42 * <f32>k, 3.05, 4.4 - 0.42 * <f32>k, k % 2 == 0 ? 0xFFF8EA : 0xC4553B, 0, 0, 0.92);
    put(g, CYL, x, y + 18.2, s, 3.6, 0.3, 3.6, 0x3E4F58); put(g, CYL, x, y + 19.3, s, 1.9, 2.0, 1.9, 0xFFE9A8, 0xFFE9A8, M_LAMP, 1, 0, 0, 0, 1);
    put(g, CONE, x, y + 21.0, s, 2.9, 1.5, 2.9, 0xC4553B);
}
function sign(g: Gfx, x: f32, s: f32, turn: f32): void {
    stand(s, x, 0.12, 2.6, 6);
    // a yellow diamond with an arrow for the bend
    put(g, CYL, x, 1.1, s, 0.08, 2.4, 0.08, 0xC9CDD0);
    put(g, BOX, x, 2.45, s, 1.05, 1.05, 0.06, 0xFFC52E, 0, 0, 1, 0, 0, PI / 4);
    put(g, BOX, x - 0.06 * turn, 2.42, s - 0.05, 0.10, 0.55, 0.05, 0x20241F, 0, 0, 1, 0, 0, -0.5 * turn);
    put(g, CONE, x + 0.16 * turn, 2.72, s - 0.05, 0.34, 0.32, 0.05, 0x20241F, 0, 0, 1, 0, 0, -0.8 * turn);
}
// ---- the seafront
// Letters in strokes on a grid three wide and five high: from x, y to x, y
function strokes(c: string): string {
    if (c == "A") return "0003031414232320" + "0222";
    if (c == "B") return "0004041414232312" + "021212212110" + "0010";
    if (c == "C") return "000404240020";
    if (c == "D") return "000404141423232121101000";
    if (c == "E") return "0004042402120020";
    if (c == "F") return "000404240212";
    if (c == "G") return "00040424002020221222";
    if (c == "I") return "1014";
    if (c == "J") return "242020000001";
    if (c == "K") return "000402240220";
    if (c == "L") return "00040020";
    if (c == "M") return "0004041212242420";
    if (c == "N") return "000404202420";
    if (c == "O") return "0004042424200020";
    if (c == "P") return "0004042424220222";
    if (c == "R") return "00040424242202221220";
    if (c == "S") return "04240402022222202000";
    if (c == "T") return "04241410";
    if (c == "Y") return "041224121210";
    if (c == "U") return "040000202024";
    // katakana, under letters that stand for them: ra - (and | when it hangs) me n su shi ka fu e to u ki yo ho te ru
    if (c == "r") return "0424032323212110";
    if (c == "-") return "0222";
    if (c == "|") return "1410";
    if (c == "m") return "24000321";
    if (c == "n") return "041300202022";
    if (c == "s") return "042424001220";
    if (c == "j") return "04130211002020220000";
    if (c == "k") return "0323232014121200";
    if (c == "f") return "042424222210";
    if (c == "e") return "032313100020";
    if (c == "t") return "14101321";
    if (c == "u") return "141303230302232121101010";
    if (c == "q") return "032301211410";
    if (c == "y") return "0323232000200222";
    if (c == "o") return "0323141002002220";
    if (c == "w") return "042402221210";
    if (c == "l") return "141111002420";
    return "042424000020"; // Z
}
// facing the road (f: which way that is) the letters run along it; facing the riders (f 0) they hang one under another
// what is in the tubes: the colours the signs burn in after dark
const GAS: Array<u32> = [0xFF2E8C, 0x22E0FF, 0xFFB020, 0x7CFF4A, 0xFF4A2A, 0xA05CFF];
function word(g: Gfx, t: string, x: f32, y: f32, s: f32, z: f32, f: f32, c: u32, gas: u32): void {
    let n = t.length, u = z / 4, th = z * 0.17;
    for (let k = 0; k < n; k++) {
        let p = strokes(t.charAt(k)), off = (<f32>k - <f32>(n - 1) / 2);
        for (let j = 0; j + 3 < p.length; j += 4) {
            let ax = <f32>(p.charCodeAt(j) - 49) * u * 1.15, ay = <f32>(p.charCodeAt(j + 1) - 50) * u, bx = <f32>(p.charCodeAt(j + 2) - 49) * u * 1.15, by = <f32>(p.charCodeAt(j + 3) - 50) * u;
            let mx = (ax + bx) / 2, my = (ay + by) / 2, dx = bx - ax, dy = by - ay, l = Mathf.sqrt(dx * dx + dy * dy) + th;
            if (f == 0) put(g, BOX, x + mx, y - off * z * 1.32 + my, s, th, l, 0.07, c, gas, M_NEON, 1, 0, 0, Mathf.atan2(-dx, dy), <f32>k);
            else put(g, BOX, x, y + my, s + f * (off * z * 0.92 + mx), 0.07, l, th, c, gas, M_NEON, 1, 0, Mathf.atan2(-f * dx, dy), 0, <f32>k);
        }
    }
}
const SHOPS: Array<string> = ["GELATO", "SURF", "JUICE", "CAFE", "TACOS", "PIZZA", "BIKES", "DINER", "BOOKS", "TEA"];
const FRONTS: Array<u32> = [0x5FB0AC, 0xF2C45A, 0xE58A6A, 0x86C2A4, 0xF0DDB8, 0xD9708A, 0x6E9CC8, 0xEBA85C];
const SIGNS: Array<u32> = [0xF6B7C2, 0xB8432F, 0x2E7D6B, 0xF7EBD2, 0x2F4F86, 0xD9562E];
const INKS: Array<u32> = [0xC92E5E, 0xFFF3DC, 0xFFF3DC, 0xB8432F, 0xFFD98A, 0xFFF3DC];
const GOODS: Array<u32> = [0xE8505B, 0xF9C846, 0x4FB286, 0x3E7CB1, 0xF4F1DE, 0xF28F3B, 0x9B5DE5];
function planter(g: Gfx, x: f32, s: f32, z: f32): void {
    for (let k = -1; k <= 1; k++) stand(s + <f32>k * z * 0.33, x, 0.50, 0.9, 4);
    put(g, BOX, x, 0.38, s, 0.95, 0.76, z, 0xD9B48C, 0, M_STONE); put(g, BOX, x, 0.78, s, 1.05, 0.10, z + 0.10, 0xE9CBA4);
    for (let k = 0; k < 3; k++) put(g, CROWN, x, 1.10, s + (<f32>k - 1) * z * 0.30, 0.95, 0.85, z * 0.45, k % 2 == 0 ? 0xB8405E : 0x7DA63C, 0x3F6B35, M_CROWN, 1, rnd(0, 6), 0, 0, rnd(0, 6), 0.02);
}
function bin(g: Gfx, x: f32, s: f32): void { stand(s, x, 0.32, 1.1, 7); put(g, CYL, x, 0.55, s, 0.62, 1.05, 0.62, 0x2F5FA8, 0, M_PAINT); put(g, CYL, x, 1.10, s, 0.68, 0.10, 0.68, 0x244A84, 0, M_PAINT); }
function bench(g: Gfx, x: f32, s: f32, f: f32): void {
    for (let k = -1; k <= 1; k++) stand(s + <f32>k * 0.7, x, 0.30, 0.7, 3);
    for (let k = 0; k < 3; k++) { put(g, BOX, x - 0.18 + 0.18 * <f32>k, 0.50, s, 0.15, 0.06, 1.9, 0xB5713E, 0, M_WOOD); if (k < 2) put(g, BOX, x - f * 0.30, 0.72 + 0.20 * <f32>k, s, 0.06, 0.15, 1.9, 0xB5713E, 0, M_WOOD); }
    for (let e = -1; e <= 1; e += 2) put(g, BOX, x, 0.25, s + <f32>e * 0.75, 0.50, 0.50, 0.08, 0x3A3F4A);
}
function table(g: Gfx, x: f32, s: f32, c: u32, shade: bool): void {
    stand(s, x, 0.75, 0.9, 2);
    put(g, CYL, x, 0.40, s, 0.08, 0.78, 0.08, 0x3A3F4A); put(g, CYL, x, 0.80, s, 0.95, 0.06, 0.95, c, 0, M_PAINT);
    for (let k = 0; k < 3; k++) { let q = <f32>k * 2.09 + s; put(g, CYL, x + 0.85 * Mathf.cos(q), 0.48, s + 0.85 * Mathf.sin(q), 0.40, 0.07, 0.40, 0xC2402F, 0, M_PAINT); for (let j = 0; j < 2; j++) put(g, BOX, x + 0.85 * Mathf.cos(q), 0.23, s + 0.85 * Mathf.sin(q), 0.05, 0.50, 0.40, 0xA83428, 0, 0, 1, <f32>j * 1.57, 0.35); }
    if (shade) { put(g, CYL, x, 1.5, s, 0.06, 2.4, 0.06, 0xFFF8EA); put(g, CONE, x, 2.72, s, 2.7, 0.75, 2.7, c, 0xFFF6E4, M_STRIPE, 1, 0, 0, 0, 99); }
}
function boards(g: Gfx, x: f32, s: f32): void {
    for (let k = -1; k <= 1; k++) stand(s, x + 0.72 * <f32>k, 0.35, 3, 5);
    // surfboards stood on end, each with a band and a cross
    for (let k = 0; k < 3; k++) {
        let bx = x + 0.72 * (<f32>k - 1), c = GOODS[(k * 2 + <i32>s) % 7], l: f32 = 0.05 * (<f32>k - 1);
        put(g, SPHERE, bx, 1.55, s, 0.62, 3.2 - 0.15 * <f32>k, 0.13, c, 0, M_PAINT, 1, 0, 0, l);
        put(g, BOX, bx, 1.55, s, 0.09, 2.2, 0.142, 0xFFF6E6, 0, M_PAINT, 1, 0, 0, l); put(g, BOX, bx, 1.75, s, 0.585, 0.40, 0.142, 0xFFF6E6, 0, M_PAINT, 1, 0, 0, l);
    }
}
// One shop: glass full of goods under a striped awning, its name up on the parapet. x: the line of its front, f: which way it faces
function shop(g: Gfx, x: f32, s: f32, f: f32, w: f32, n: i32): void {
    let two = n % 3 == 1, h: f32 = two ? 7.0 : 4.3, wall = FRONTS[n % 8], trim: u32 = 0xFFF3DC, c = GOODS[(n * 3) % 7], q = n % 6;
    let d: f32 = 8;
    put(g, BOX, x - f * d / 2, h / 2 - 0.5, s, d, h + 1, w, wall, 0, M_WALL);
    put(g, BOX, x - f * d / 2, h + 0.04, s, d + 0.35, 0.26, w + 0.10, trim); put(g, BOX, x - f * 0.05, 0.36, s, 0.30, 0.74, w, 0xB49A86, 0, M_STONE);
    // the name
    put(g, BOX, x + f * 0.02, h + 0.88, s, 0.22, 1.50, w * 0.70, SIGNS[q], 0, M_PLAIN); put(g, BOX, x - f * 0.03, h + 0.88, s, 0.22, 1.66, w * 0.70 + 0.16, trim);
    word(g, SHOPS[n % 10], x + f * 0.16, h + 0.88, s, 0.92, f, INKS[q], GAS[n % 6]);
    // a tube of another colour all round it
    for (let e = -1; e <= 1; e += 2) { let o = w * 0.35 - 0.02, a = GAS[(n + 2) % 6]; put(g, BOX, x + f * 0.17, h + 0.88 + <f32>e * 0.70, s, 0.05, 0.05, o * 2, 0xFFF3DC, a, M_NEON, 1, 0, 0, 0, 20); put(g, BOX, x + f * 0.17, h + 0.88, s + <f32>e * o, 0.05, 1.40, 0.05, 0xFFF3DC, a, M_NEON, 1, 0, 0, 0, 20); }
    if (n % 2 == 0) put(g, BOX, x - f * 4.5, h + 0.8, s + w * 0.2, 2.2, 1.4, 1.8, 0x8E98A6, 0x5C6470, M_WALL);
    // the window, and the shelves behind it
    let ws = s - f * w * 0.13, ww = w * 0.62;
    put(g, BOX, x + f * 0.04, 1.80, ws, 0.16, 2.35, ww + 0.24, trim); put(g, BOX, x + f * 0.08, 1.80, ws, 0.16, 2.10, ww, 0x54798A, 0xFFC870, M_LAMP, 1, 0, 0, 0, 0.35);
    for (let j = 0; j < 3; j++) {
        put(g, BOX, x + f * 0.18, 0.95 + 0.66 * <f32>j, ws, 0.10, 0.05, ww, 0x9C6B42);
        for (let k = 0; k < 9; k++) { let t = rnd(0.24, 0.46); put(g, (k + j) % 4 == 0 ? CYL : BOX, x + f * 0.18, 0.98 + 0.66 * <f32>j + t / 2, ws + ww * ((<f32>k + 0.5) / 9 - 0.5), 0.10, t, ww / 9 * rnd(0.5, 0.85), GOODS[(k * 5 + j * 3 + n) % 7]); }
    }
    let ds = s + f * w * 0.36;
    put(g, BOX, x + f * 0.04, 1.35, ds, 0.16, 2.50, 1.30, trim); put(g, BOX, x + f * 0.09, 1.32, ds, 0.16, 2.30, 1.04, DOORS[n % 4], 0, M_WOOD); put(g, BOX, x + f * 0.14, 1.75, ds, 0.12, 1.0, 0.70, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.4);
    // the awning; its stripes run down it
    put(g, BOX, x + f * 1.05, 3.28, s, w * 0.96, 0.09, 2.25, c, 0xFFF6E4, M_STRIPE, 1, PI / 2, f * -0.30, 0, 7);
    put(g, BOX, x + f * 2.10, 2.84, s, w * 0.96, 0.34, 0.06, c, 0xFFF6E4, M_STRIPE, 1, PI / 2, 0, 0, 7);
    if (two) for (let k = -1; k <= 1; k++) {
        let z = s + <f32>k * w * 0.29;
        put(g, BOX, x + f * 0.03, 5.35, z, 0.14, 1.70, 1.36, trim); put(g, BOX, x + f * 0.07, 5.35, z, 0.14, 1.44, 1.10, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.45); put(g, BOX, x + f * 0.14, 5.35, z, 0.05, 1.44, 0.07, trim);
        for (let e = -1; e <= 1; e += 2) put(g, BOX, x + f * 0.06, 5.35, z + <f32>e * 0.88, 0.10, 1.60, 0.38, DOORS[(n + 1) % 4], 0, M_WOOD);
        put(g, BOX, x + f * 0.22, 4.38, z, 0.42, 0.26, 1.30, 0xB5713E, 0, M_WOOD); put(g, CROWN, x + f * 0.24, 4.62, z, 0.55, 0.42, 1.30, 0xD8527A, 0x4C7A3A, M_CROWN, 1, 0, 0, 0, z, 0.02);
    }
    // and what they put out on the pavement
    if (n % 2 == 1) { table(g, x + f * 2.6, s - 2.2, c, true); table(g, x + f * 2.3, s + 1.0, GOODS[(n + 2) % 7], n % 4 == 1); }
    else {
        stand(s + 2.6, x + f * 2.4, 0.38, 1.2, 6); for (let k = 0; k < 5; k++) { stand(s - 2.8 + 0.85 * <f32>k, x + f * 1.0, 0.42, 0.9, 8); put(g, BOX, x + f * 1.0, 0.45, s - 2.8 + 0.85 * <f32>k, 0.75, 0.55, 0.75, 0xC58B52, 0, M_WOOD); put(g, BLOB, x + f * 1.0, 0.80, s - 2.8 + 0.85 * <f32>k, 0.70, 0.34, 0.70, GOODS[(k + n) % 7]); }
        put(g, BOX, x + f * 2.4, 0.62, s + 2.6, 0.75, 1.15, 0.08, 0x2B2F3A, 0, 0, 1, 0, 0.18); put(g, BOX, x + f * 2.4, 0.66, s + 2.53, 0.55, 0.12, 0.08, 0xFFF3DC, 0, 0, 1, 0, 0.18);
    }
}
// tall and pale, an arm over the road and a green shade; f: towards the road
function post(g: Gfx, x: f32, s: f32, f: f32): void {
    stand(s, x, 0.20, 6, 1);
    put(g, CYL, x, 0.30, s, 0.40, 0.70, 0.40, 0xEBDCC6); put(g, CYL, x, 3.4, s, 0.20, 7.0, 0.20, 0xF1E4D0, 0, 0, 0.75);
    put(g, BOX, x + f * 0.45, 6.95, s, 1.10, 0.10, 0.10, 0xF1E4D0, 0, 0, 1, 0, 0, f * 0.18); put(g, CONE, x + f * 1.0, 6.80, s, 0.95, 0.42, 0.95, 0x2F8074, 0, M_PAINT);
    put(g, SPHERE, x + f * 1.0, 6.56, s, 0.40, 0.26, 0.40, 0xFFF6DE, 0xFFD890, M_LAMP, 1, 0, 0, 0, 1);
}
const BANNERS: Array<string> = ["TEA", "DINER", "PIZZA", "SURF", "MOTEL", "CAFE"];
// put(), but y measured from the road and not from the ground below
function hang(g: Gfx, mesh: i32, x: f32, y: f32, s: f32, sx: f32, sy: f32, sz: f32, c: u32, c2: u32 = 0, mat: f32 = 0, taper: f32 = 1, ry: f32 = 0, rx: f32 = 0, rz: f32 = 0, p1: f32 = 0, p2: f32 = 0): void {
    put(g, mesh, x, y - gnd(x, s), s, sx, sy, sz, c, c2, mat, taper, ry, rx, rz, p1, p2);
}
const COATS: Array<u32> = [0xE8674A, 0xF6EBD8, 0xF2B33D, 0x3FA6A0, 0xF6EBD8, 0xE98FA6, 0x6C8FD4, 0xF6EBD8, 0xD9553F, 0x8CC0A0, 0xF3D48A];
const SHUT: Array<u32> = [0x2F6FB0, 0x2E8F86, 0xB8432F, 0x3F4F8C];
// flowering trees: jacaranda, flame tree, almond
const PETAL: Array<u32> = [0xA77BE6, 0xF0553F, 0xF7A6C8];
const PETAL2: Array<u32> = [0x5D3E9E, 0x96263A, 0xB5557F];
function blossom(g: Gfx, x: f32, s: f32, h: f32, n: i32): void {
    stand(s, x, 0.25, 5, 0);
    let a = rnd(0, 6), t = n % 3;
    put(g, CYL, x, h * 0.24, s, 0.42, h * 0.52, 0.42, 0x8A6A58, 0x4C3630, M_BARK, 0.72, 0, 0.05, 0.05);
    for (let k = 0; k < 3; k++) { let q = a + <f32>k * 2.1; put(g, CYL, x + 0.55 * Mathf.cos(q), h * 0.56, s + 0.55 * Mathf.sin(q), 0.22, h * 0.30, 0.22, 0x8A6A58, 0x4C3630, M_BARK, 0.7, 0, -0.55 * Mathf.sin(q), -0.55 * Mathf.cos(q)); }
    for (let k = 0; k < 7; k++) {
        let q = a + <f32>k * 1.05, r: f32 = k == 6 ? 0 : 1.45, z = rnd(2.1, 2.9);
        put(g, CROWN, x + r * Mathf.cos(q), h * (k == 6 ? 0.96 : 0.76) + rnd(-0.25, 0.25), s + r * Mathf.sin(q), z, z * 0.72, z, PETAL[t], PETAL2[t], M_CROWN, 1, q, 0, 0, rnd(0, 6), 0.03);
    }
}
// The houses on the front are not drawn but spelt: a shape grammar. A letter stands for a part of a house and is replaced,
// again and again, by one of the lines below it, until only things that can be built are left.
//   H a house: storeys from the street up         G a ground floor, F a floor: bays from left to right
//   built:  a arch  s shop window  w window with shutters  v tall window  b window with its own balcony  o bay window
//           r round window  l open arch   and across the whole front:  B balcony  C cornice  R tiled roof  T terrace  P attic
const RULES: Array<Array<string>> = [
    ["H", "GFFCR", "GFFCR", "GFFFCT", "GFACR", "GFFCT", "GFFAC", "GFFCP", "GFFFCR"],
    ["G", "a", "as", "sa", "waw", "sas", "ll"],
    ["F", "ww", "Bvv", "wow", "bb", "vvv", "wbw", "Bwlw", "oo", "ww"],
    ["A", "lll", "rr", "wrw", "llll"]];
function rule(c: i32, seed: i32): string {
    for (let k = 0; k < RULES.length; k++) if (RULES[k][0].charCodeAt(0) == c) return RULES[k][1 + ((seed * 7919 + 104729) >>> 3) % (RULES[k].length - 1)];
    return "";
}
// one bay: z its middle, y its foot, w and h its room
function bay(g: Gfx, c: i32, x: f32, y: f32, z: f32, f: f32, w: f32, h: f32, sh: u32, n: i32): void {
    let trim: u32 = 0xFFF6E6;
    if (c == 97 || c == 108) { // a l
        let q = Mathf.min(w * 0.40, 0.95), t = h * iff(c == 97, 0.62, 0.52), m = c == 97 ? M_WOOD : M_LAMP, col: u32 = c == 97 ? sh : 0x5C7C8C;
        put(g, BOX, x + f * 0.05, y + t / 2, z, 0.16, t, q * 2 + 0.34, trim); put(g, CYL, x + f * 0.05, y + t, z, q * 2 + 0.34, 0.16, q * 2 + 0.34, trim, 0, 0, 1, 0, 0, PI / 2);
        put(g, BOX, x + f * 0.10, y + t / 2, z, 0.16, t, q * 2, col, 0xFFC870, m, 1, 0, 0, 0, 0.45); put(g, CYL, x + f * 0.08, y + t, z, q * 2, 0.16, q * 2, 0x5C7C8C, 0xFFC870, M_LAMP, 1, 0, 0, PI / 2, 0, 0.45);
    } else if (c == 115) { // s
        put(g, BOX, x + f * 0.05, y + 1.30, z, 0.16, 1.95, w * 0.86, trim); put(g, BOX, x + f * 0.09, y + 1.36, z, 0.16, 1.64, w * 0.76, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.3);
        for (let k = 0; k < 4; k++) put(g, BOX, x + f * 0.55, y + 2.52, z + w * (0.225 * <f32>k - 0.3375), 1.15, 0.07, w * 0.225, k % 2 == 0 ? sh : trim, 0, 0, 1, 0, 0, f * -0.42);
    } else if (c == 114) { // r
        put(g, CYL, x + f * 0.04, y + h * 0.5, z, 1.16, 0.14, 1.16, trim, 0, 0, 1, 0, 0, PI / 2); put(g, CYL, x + f * 0.08, y + h * 0.5, z, 0.88, 0.14, 0.88, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, PI / 2, 0, 0.4);
    } else {
        let tall = c == 118 || c == 98, wh: f32 = tall ? 1.95 : 1.52, ww: f32 = Mathf.min(w * 0.46, c == 111 ? 1.3 : 0.80), wy = y + iff(tall, 0.20, 0.55) + wh / 2, out = f * iff(c == 111, 0.62, 0);
        if (c == 111) { put(g, BOX, x + f * 0.32, wy - 0.05, z, 0.62, wh + 0.75, ww + 0.36, trim); put(g, BOX, x + f * 0.36, wy + wh / 2 + 0.42, z, 0.86, 0.16, ww + 0.56, 0xC9603F); put(g, CONE, x + f * 0.30, wy - wh / 2 - 0.62, z, 0.7, 0.45, ww * 0.9, trim, 0, 0, 1, 0, PI); }
        put(g, BOX, x + out + f * 0.03, wy, z, 0.12, wh + 0.20, ww + 0.20, trim); put(g, BOX, x + out + f * 0.07, wy, z, 0.12, wh, ww, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.4);
        put(g, BOX, x + out + f * 0.09, wy + wh * 0.12, z, 0.12, 0.06, ww, trim);
        if (c != 111 && w > 1.45) for (let q = -1; q <= 1; q += 2) put(g, BOX, x + f * 0.09, wy, z + <f32>q * (ww * 0.5 + 0.26), 0.08, wh + 0.06, 0.34, sh, 0, M_WOOD);
        if (c == 119) put(g, BOX, x + f * 0.12, wy - wh / 2 - 0.12, z, 0.24, 0.10, ww + 0.34, trim);
        if (c == 119 && n % 3 == 0) for (let q = 0; q < 3; q++) put(g, BLOB, x + f * 0.22, wy - wh / 2 + 0.06, z + (<f32>q - 1) * 0.28, 0.26, 0.26, 0.28, q % 2 == 0 ? 0xE8587A : 0x6FA83A);
        if (c == 98) rail(g, x, y + 0.10, z, f, w * 0.86, 0.75, n);
    }
}
function rail(g: Gfx, x: f32, y: f32, z: f32, f: f32, w: f32, d: f32, n: i32): void {
    put(g, BOX, x + f * d / 2, y, z, d, 0.12, w, 0xFFF6E6); put(g, BOX, x + f * d * 0.95, y + 0.88, z, 0.06, 0.07, w, 0x2E3440);
    let m = <i32>(w / 0.42); for (let k = 0; k <= m; k++) put(g, BOX, x + f * d * 0.95, y + 0.46, z + w * (<f32>k / <f32>m - 0.5), 0.04, 0.80, 0.04, 0x2E3440);
    if (n % 2 == 0) put(g, CROWN, x + f * d, y + 0.75, z + w * 0.25, 0.50, 0.55, w * 0.36, PETAL[n % 3], 0x4C7A3A, M_CROWN, 1, 0, 0, 0, z, 0.02);
}
// a narrow house on the front, spelt out
function tallhouse(g: Gfx, x: f32, s: f32, f: f32, w: f32, n: i32): void {
    let word = rule(72, n), wall = COATS[n % 11], sh = SHUT[(n / 2) % 4], trim: u32 = 0xFFF6E6, y: f32 = 0, top: f32 = 0;
    for (let k = 0; k < word.length; k++) { let c = word.charCodeAt(k); top += iff(c == 71, 3.4, iff(c == 70, 2.65, iff(c == 65, 1.9, 0))); }
    put(g, BOX, x - f * 4, top / 2 - 0.5, s, 8, top + 1, w, wall, 0, M_WALL);
    put(g, BOX, x - f * 0.02, 0.55, s, 0.24, 1.2, w, 0x3C7FB0, 0xF4F0E4, M_STONE);
    for (let k = 0; k < word.length; k++) {
        let c = word.charCodeAt(k), h: f32 = c == 71 ? 3.4 : (c == 70 ? 2.65 : 1.9);
        if (c == 71 || c == 70 || c == 65) {
            let line = rule(c, n * 5 + k * 13), from = 0;
            if (line.charCodeAt(0) == 66) { rail(g, x, y + 0.10, s, f, w * 0.92, 0.95, n + k); from = 1; }
            let m = line.length - from, q = w * 0.94 / <f32>m;
            for (let j = 0; j < m; j++) bay(g, line.charCodeAt(from + j), x, y, s + q * (<f32>j + 0.5) - w * 0.47, f, q, h, sh, n + k + j);
            y += h;
            if (c == 71) { put(g, BOX, x + f * 0.02, y - 0.12, s, 0.22, 0.16, w, trim); put(g, BOX, x + f * 0.16, y - 0.12, s, 0.06, 0.06, w * 0.92, 0xFFF3DC, GAS[n % 6], M_NEON, 1, 0, 0, 0, 20 + <f32>(n % 5)); }
        } else if (c == 67) { // cornice, on small brackets
            put(g, BOX, x - f * 3.9, y + 0.10, s, 8.5, 0.24, w + 0.12, trim);
            for (let j = 0; j < 6; j++) put(g, BOX, x + f * 0.14, y - 0.12, s + w * ((<f32>j + 0.5) / 6 - 0.5), 0.26, 0.22, 0.14, trim);
        } else if (c == 82) { // tiles, a row of half pipes along the eaves
            put(g, BOX, x - f * 1.7, y + 0.62, s, 4.6, 0.20, w + 0.1, 0xC9603F, 0, M_TILE, 1, 0, 0, f * -0.24);
            for (let j = 0; j < 7; j++) put(g, CYL, x + f * 0.40, y + 0.16, s + w * ((<f32>j + 0.5) / 7 - 0.5), 0.36, 0.55, 0.36, j % 2 == 0 ? 0xD8704A : 0xBE5638, 0, 0, 1, 0, 0, PI / 2);
        } else if (c == 84) { // a terrace: a parapet, a pergola and what grows on it
            put(g, BOX, x - f * 0.10, y + 0.55, s, 0.22, 0.75, w, wall, 0, M_WALL); put(g, BOX, x - f * 0.10, y + 0.96, s, 0.34, 0.12, w + 0.08, trim);
            for (let j = 0; j < 2; j++) put(g, BOX, x - f * 0.9, y + 1.0, s + w * (<f32>j - 0.5) * 0.8, 0.12, 1.8, 0.12, 0x9C6B42, 0, M_WOOD);
            for (let j = 0; j < 5; j++) put(g, BOX, x - f * 1.6, y + 1.92, s + w * 0.2 * (<f32>j - 2), 1.8, 0.09, 0.12, 0x9C6B42, 0, M_WOOD);
            put(g, CROWN, x - f * 0.8, y + 2.00, s, 2.1, 1.0, w * 0.95, PETAL[n % 3], 0x4C7A3A, M_CROWN, 1, 0, 0, 0, s, 0.02);
        } else if (c == 80) { // an attic set back under a roof of its own
            put(g, BOX, x - f * 3.4, y + 1.1, s, 4.6, 2.0, w * 0.62, COATS[(n + 4) % 11], 0, M_WALL); put(g, GABLE, x - f * 3.4, y + 2.75, s, w * 0.72, 1.3, 5.0, 0xC9603F, 0, M_TILE, 1, PI / 2);
            bay(g, 114, x - f * 1.12, y + 0.2, s, f, w * 0.5, 1.9, sh, n);
        }
    }
    if (n % 3 == 0) put(g, CROWN, x + f * 0.12, 2.4, s + w * 0.47, 0.8, 4.6, 1.1, 0xE0489A, 0x3F7A3C, M_CROWN, 1, 0, 0, 0, s, 0.02);
}
// painted cubes heaped up the hill, with terraces, outside stairs, now and then a dome
function cube(g: Gfx, x: f32, s: f32, f: f32, w: f32, n: i32): void {
    let h: f32 = 3.4 + 1.5 * <f32>(n % 3), d: f32 = 7, wall = COATS[(n * 7) % 11], sh = SHUT[n % 4], trim: u32 = 0xFFF6E6, y = gnd(x + f * d / 2, s) - gnd(x, s);
    put(g, BOX, x, y + h / 2 - 2, s, d, h + 4, w, wall, 0, M_WALL); put(g, BOX, x, y + h + 0.18, s, d + 0.18, 0.42, w + 0.18, trim); put(g, BOX, x, y + h + 0.24, s, d - 0.4, 0.42, w - 0.4, 0xD9A277);
    for (let k = 0; k < 2; k++) {
        let z = s + (<f32>k - 0.5) * w * 0.52;
        put(g, BOX, x + f * (d / 2 + 0.02), y + h * 0.62, z, 0.14, 1.45, 1.15, trim); put(g, BOX, x + f * (d / 2 + 0.06), y + h * 0.62, z, 0.14, 1.2, 0.86, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.55);
        put(g, BOX, x + f * (d / 2 + 0.10), y + h * 0.62, z + 0.70, 0.08, 1.35, 0.42, sh, 0, M_WOOD);
    }
    if (n % 2 == 0) { put(g, BOX, x - f * 1.2, y + h + 1.4, s + w * 0.16, 4.2, 2.8, w * 0.56, COATS[(n * 7 + 4) % 11], 0, M_WALL); put(g, BOX, x - f * 1.2, y + h + 2.9, s + w * 0.16, 4.4, 0.28, w * 0.56 + 0.2, trim); put(g, BOX, x + f * 0.94, y + h + 1.3, s + w * 0.16, 0.12, 1.7, 0.95, sh, 0, M_WOOD); }
    else if (n % 7 == 3) { put(g, CYL, x, y + h + 0.7, s, 4.4, 1.0, 4.4, trim); put(g, SPHERE, x, y + h + 1.1, s, 4.3, 4.6, 4.3, 0x2F7FC4, 0, M_PAINT); put(g, CYL, x, y + h + 3.8, s, 0.12, 1.4, 0.12, trim); }
    if (n % 3 == 1) put(g, CROWN, x + f * (d / 2), y + 1.2, s - w * 0.44, 1.2, 3.2, 1.6, 0xE0489A, 0x3F7A3C, M_CROWN, 1, 0, 0, 0, s, 0.02);
}
// a big wheel standing in the sea at the end of the pier
function bigwheel(g: Gfx, x: f32, s: f32): void {
    let sea = -hill(s), y = sea + 16.5, R: f32 = 12.5, n = 14;
    hang(g, CYL, x, sea + 0.6, s, 20, 3.4, 20, 0xE3C39C, 0, M_STONE); hang(g, CYL, x, sea + 2.4, s, 21, 0.3, 21, 0xFFF6E6);
    for (let e = -1; e <= 1; e += 2) for (let q = -1; q <= 1; q += 2) hang(g, CYL, x + <f32>q * 3.6, sea + 9.2, s + <f32>e * 2.0, 0.5, 15.6, 0.5, 0xFFF6E6, 0, M_PAINT, 0.8, 0, 0, <f32>q * 0.47);
    hang(g, CYL, x, y, s, 1.7, 5.0, 1.7, 0xE8553F, 0, M_PAINT, 1, 0, PI / 2);
    for (let k = 0; k < n; k++) {
        let a = <f32>k * TAU / <f32>n, m = a + PI / <f32>n, l = 2 * R * Mathf.sin(PI / <f32>n) * 1.04;
        for (let e = -1; e <= 1; e += 2) {
            hang(g, BOX, x + R * Mathf.cos(m), y + R * Mathf.sin(m), s + <f32>e * 1.1, 0.34, l, 0.30, e > 0 ? 0xF2C443 : 0xE8553F, 0, M_PAINT, 1, 0, 0, m);
            hang(g, BOX, x + R / 2 * Mathf.cos(a), y + R / 2 * Mathf.sin(a), s + <f32>e * 1.1, 0.13, R, 0.13, 0xFFF6E6, 0, 0, 1, 0, 0, a - PI / 2);
        }
        let cx = x + R * Mathf.cos(a), cy = y + R * Mathf.sin(a), c = GOODS[k % 7];
        hang(g, SPHERE, cx, cy, s, 0.36, 0.36, 0.36, 0xFFF4D6, 0xFFD890, M_LAMP, 1, 0, 0, 0, 1);
        hang(g, CYL, cx, cy - 1.5, s, 1.9, 1.0, 1.9, c, 0, M_PAINT, 0.9); hang(g, CONE, cx, cy - 0.35, s, 2.2, 0.8, 2.2, c, 0xFFF6E4, M_STRIPE, 1, 0, 0, 0, 99); hang(g, CYL, cx, cy - 0.85, s, 0.10, 1.0, 0.10, 0xFFF6E6);
    }
}
// the road goes through the rock here
function arch(g: Gfx, s0: f32): void {
    for (let j = 0; j < 4; j++) for (let k = 0; k < 12; k++) {
        let a = PI * (<f32>k + 0.5) / 12, s = s0 + 4.5 * <f32>j + rnd(-0.8, 0.8), q = rnd(0.9, 1.15);
        let low = Mathf.abs(Mathf.cos(a));
        hang(g, CROWN, 0.8 + 14.2 * Mathf.cos(a) * q, -1.5 + 13.0 * Mathf.sin(a), s, 7.2 + 1.5 * low, 6.4 + 2.5 * low, 7.6, k % 3 == 0 ? 0xD98F58 : 0xE3A163, 0xA8693F, M_ROCK, 1, rnd(0, 6), rnd(-0.15, 0.15), rnd(-0.15, 0.15), 0, 1);
    }
}
function balloon(g: Gfx, x: f32, y: f32, s: f32, c: u32): void {
    hang(g, SPHERE, x, y, s, 10.5, 11.5, 10.5, c, 0xFFF6E4, M_STRIPE, 1, 0, 0, 0, 99); hang(g, CONE, x, y - 5.9, s, 7.2, 5.4, 7.2, c, 0xFFF6E4, M_STRIPE, 1, 0, PI, 0, 99);
    hang(g, BOX, x, y - 10.4, s, 1.7, 1.3, 1.7, 0xA8693F, 0, M_WOOD);
    for (let e = -1; e <= 1; e += 2) for (let q = -1; q <= 1; q += 2) hang(g, BOX, x + <f32>e * 0.7, y - 9.0, s + <f32>q * 0.7, 0.06, 2.0, 0.06, 0x3A3F4A);
}
// little flags from side to side of the street
function bunting(g: Gfx, s: f32): void {
    for (let k = 0; k < 19; k++) {
        let t = (<f32>k + 0.5) / 19, x = lerp(-7.5, 7.4, t), y = 6.7 - 3.0 * t * (1 - t);
        hang(g, CONE, x, y - 0.30, s, 0.56, 0.62, 0.05, GOODS[(k * 3 + <i32>s) % 7], 0, 0, 1, 0, 0, PI);
        hang(g, BOX, x, y, s, 0.80, 0.035, 0.035, 0xFFF6E6, 0, 0, 1, 0, 0, 3.0 * (2 * t - 1) / 14.9);
    }
}
const MURAL: Array<u32> = [0x1C1736, 0xFFF0DC, 0x14967A, 0xFF7A1A];
// everything that belongs to twenty metres of the front
function front(g: Gfx, c: i32, s0: f32): void {
    for (let e = -1; e <= 1; e += 2) {
        let f = <f32>e;
        // kerbs of pale stone
        for (let k = 0; k < 5; k++) { b.reset(); b.x = f * 6.58; b.y = 0.02; b.z = -(s0 + 4 * <f32>k + 2); g.still[BOX].add(b, 0.42, 0.40, 4.02, 0xEADBC4, 0, M_STONE, 1, 0, 0); }
        let water = e < 0 && lake(s0) > 0.9 && lake(s0 + 20) > 0.9;
        if (water) {
            // the sea wall, its pillars, and things to sit on and look over it from
            for (let k = 0; k < 5; k++) { b.reset(); b.x = -13.75; b.y = 0.10; b.z = -(s0 + 4 * <f32>k + 2); g.still[BOX].add(b, 0.55, 1.9, 4.02, 0xF1E6D6, 0, M_STONE, 1, 0, 0); b.reset(); b.x = -13.75; b.y = 1.10; b.z = -(s0 + 4 * <f32>k + 2); g.still[BOX].add(b, 0.80, 0.16, 4.02, 0xF1DDBE, 0, M_STONE, 1, 0, 0); }
            put(g, BOX, -13.70, 0.72, s0 + 10, 0.95, 1.45, 0.95, 0xE3C39C, 0, M_STONE); put(g, BOX, -13.70, 1.48, s0 + 10, 1.12, 0.14, 1.12, 0xF1DDBE); put(g, SPHERE, -13.70, 1.80, s0 + 10, 0.55, 0.55, 0.55, 0xF1DDBE);
            // a wall that is there to be painted, turned a little towards whoever comes riding
            if (c % 5 == 0 || c % 5 == 3) {
                let q = <i32>(c / 2) + c, n = q % 4;
                for (let j = -3; j <= 3; j++) stand(s0 + 10 + 0.91 * <f32>j, -11.9 + 0.41 * <f32>j, 0.25, 2.5, 5);
                put(g, BOX, -11.9, 1.30, s0 + 10, 0.16, 2.55, 6.4, MURAL[n], GOODS[q % 7], M_GRAF, 1, -0.42, 0, 0, 10 + <f32>n, 2.51);
                put(g, BOX, -11.9, 2.63, s0 + 10, 0.30, 0.12, 6.6, 0xF1DDBE, 0, M_STONE, 1, -0.42); put(g, BOX, -11.9, 0.08, s0 + 10, 0.34, 0.24, 6.6, 0xE3C39C, 0, M_STONE, 1, -0.42);
            }
            // somebody has painted the wall
            if (c % 2 == 0 && c % 5 != 2) { b.reset(); b.x = -13.465; b.y = 0.58; b.z = -(s0 + (c % 4 == 0 ? 14.6 : 5.4)); g.still[BOX].add(b, 0.03, 0.86, 3.9, MURAL[<i32>(c / 2) % 4], GOODS[c % 7], M_GRAF, 1, 10 + <f32>(<i32>(c / 2) % 4), 4.53); }
            if (c % 3 == 0) { bench(g, -12.3, s0 + 5, 1); bin(g, -12.3, s0 + 7.2); }
            if (c % 3 == 1) planter(g, -12.4, s0 + 14, 2.2);
            if (c % 5 == 2) boards(g, -11.4, s0 + 16);
            if (c % 5 == 4) for (let k = 0; k < 4; k++) { let z = s0 + 3 + 4.6 * <f32>k; put(g, CYL, -13.72, 2.9, z, 0.07, 3.8, 0.07, 0xFFF8EA); put(g, CONE, -13.25, 4.45, z, 0.62, 0.95, 0.05, GOODS[(k * 3 + c) % 7], 0, 0, 1, 0, 0, -PI / 2); }
            if (c % 2 == 1) post(g, -7.6, s0, 1);
            if (c % 4 == 1) bunting(g, s0);
            if (c % 4 == 2) palm(g, -9.4, s0 + 9, rnd(8, 10));
        } else {
            let homes = (c + (e < 0 ? 4 : 0)) % 9 > 5, n = c * 2 + (e < 0 ? 5 : 0);
            if (homes) {
                house(g, f * 21.5, s0 + 10, -f, rnd(8.5, 10.0), 7.0, n % 3 != 0, n, true); pickets(g, f * 14.0, s0 + 1.0, s0 + 8.4); pickets(g, f * 14.0, s0 + 11.6, s0 + 19.0);
                bush(g, f * 15.6, s0 + 3, 1.2); bush(g, f * 15.6, s0 + 17, 1.4); if (c % 2 == 0) planter(g, f * 12.6, s0 + 15, 2.4); else bench(g, f * 12.6, s0 + 6, -f);
            } else for (let k = 0; k < 2; k++) {
                if ((c * 2 + k + (e < 0 ? 1 : 0)) % 3 == 1) shop(g, f * 13.7, s0 + 5 + 10 * <f32>k, -f, 9.5, n + k);
                else for (let j = 0; j < 2; j++) tallhouse(g, f * 13.9, s0 + 2.55 + 10 * <f32>k + 4.9 * <f32>j, -f, 4.85, n * 2 + k * 3 + j * 5 + c);
            }
            // palms down the edge of the pavement
            if ((c + (e > 0 ? 0 : 1)) % 2 == 0) palm(g, f * 9.1, s0 + 3 + rnd(-0.6, 0.6), rnd(7.8, 10.5)); else blossom(g, f * 9.5, s0 + 3 + rnd(-0.6, 0.6), rnd(5.6, 6.8), c / 2); if (c % 4 == 0) palm(g, f * 9.3, s0 + 13 + rnd(-0.8, 0.8), rnd(6.8, 9));
            if (c % 3 == 0) bin(g, f * 9.6, s0 + 8);
        }
    }
    // posts, lights strung between them, a banner on each
    if (c % 2 == 0) {
        let s1 = s0 + 20, y0 = gnd(7.4, s1), y1 = gnd(7.4, s0 + 60);
        post(g, 7.4, s1, -1);
        if (pave(s0 + 40) > 0.95 && pave(s0 + 60) > 0.95) {
            wire(g, 7.6, s1, y0 + 6.2, s1 + 40, y1 + 6.2);
            for (let k = 1; k < 16; k++) { let a = <f32>k / 16; b.reset(); b.x = 7.6; b.y = lerp(y0, y1, a) + 6.2 - 3.2 * a * (1 - a) - 0.14; b.z = -(s1 + 40 * a); g.still[SPHERE].add(b, 0.20, 0.26, 0.20, 0xFFF4D6, 0xFFD890, M_LAMP, 1, 0.9, 0); }
        }
        let t = BANNERS[(c / 2) % 6], z: f32 = 0.52, l = <f32>t.length * z * 1.32 + 0.35, q = (c / 2) % 6;
        put(g, BOX, 8.05, 4.4, s1, 0.95, l, 0.12, SIGNS[(q + 1) % 6]); put(g, BOX, 8.05, 4.4, s1 + 0.02, 1.07, l + 0.12, 0.10, 0xFFF3DC);
        word(g, t, 8.05, 4.4, s1 - 0.09, z, 0, INKS[(q + 1) % 6], GAS[(q + c) % 6]);
        for (let e = -1; e <= 1; e += 2) put(g, BOX, 8.05 + <f32>e * 0.44, 4.4, s1 - 0.08, 0.04, l - 0.08, 0.04, 0xFFF3DC, GAS[(q + c + 3) % 6], M_NEON, 1, 0, 0, 0, 20);
    }
}
// ---- the old town: one narrow street between tall houses, from a painting of a market morning ---------------------------
const LIME: Array<u32> = [0xF6E3B8, 0xEDC17C, 0xF8ECD2, 0xE0A06A, 0xF2D79C, 0xEBBE9E, 0xDC9160, 0xF4E6CA, 0xE8CF9E];
const PERSIANE: Array<u32> = [0x3F6FA8, 0x7E2A3C, 0x3E7A5C, 0x7E2A3C, 0x5B86B8];
const AWN: Array<u32> = [0xD8332C, 0xD8332C, 0xE0492C, 0xC72A34];
const FLAGS: Array<u32> = [0xD8332C, 0xF6C63A, 0xEF7B2C, 0xD8332C, 0xF6C63A, 0x3B78C2, 0xEF7B2C];
const FRUIT: Array<u32> = [0xF28F2B, 0xD8392F, 0xF2C62E, 0x7FA83A, 0x8E3A6A, 0xE8587A];
const BOTTEGA: Array<string> = ["GELATO", "PIZZA", "CAFE", "TE", "FIORI", "PANE"];
const FACE: f32 = 6.2; // from the middle of the street to the house fronts
function lantern(g: Gfx, x: f32, s: f32, f: f32): void {
    put(g, BOX, x + f * 0.45, 4.02, s, 0.92, 0.05, 0.05, 0x2B2E3A); put(g, BOX, x + f * 0.30, 3.86, s, 0.52, 0.04, 0.04, 0x2B2E3A, 0, 0, 1, 0, 0, f * 0.6);
    put(g, CONE, x + f * 0.85, 3.93, s, 0.42, 0.18, 0.42, 0x2B2E3A); put(g, BOX, x + f * 0.85, 3.66, s, 0.24, 0.36, 0.24, 0xFFF6DE, 0xFFD890, M_LAMP, 1, 0, 0, 0, 1);
    for (let k = 0; k < 4; k++) put(g, BOX, x + f * 0.85 + (k % 2 == 0 ? -0.13 : 0.13) as f32, 3.66, s + (k < 2 ? -0.13 : 0.13) as f32, 0.03, 0.40, 0.03, 0x2B2E3A); put(g, BOX, x + f * 0.85, 3.46, s, 0.28, 0.05, 0.28, 0x2B2E3A);
}
function pot(g: Gfx, x: f32, s: f32, n: i32): void {
    stand(s, x, 0.24, 0.8, 4);
    put(g, CYL, x, 0.26, s, 0.46, 0.52, 0.46, n % 3 == 0 ? 0x4E78B0 : 0xC4603C, 0, 0, 1.25); put(g, CYL, x, 0.52, s, 0.62, 0.09, 0.62, n % 3 == 0 ? 0x5F8AC2 : 0xD47248);
    put(g, CROWN, x, 0.86, s, 0.74, 0.72, 0.74, n % 2 == 0 ? 0xD8405A : 0x7DA63C, 0x3F6B35, M_CROWN, 1, 0, 0, 0, s, 0.02);
}
// a stall under its awning: a yellow cloth to the ground, and boxes of what is ripe
function stall(g: Gfx, x: f32, s: f32, f: f32, n: i32): void {
    for (let k = -1; k <= 1; k += 2) stand(s + <f32>k * 0.72, x + f * 0.55, 0.50, 1.0, 8);
    put(g, BOX, x + f * 0.52, 0.42, s, 0.80, 0.84, 2.5, n % 3 == 1 ? 0xF6EBD0 : 0xF4BE3C); put(g, BOX, x + f * 0.52, 0.86, s, 0.92, 0.06, 2.62, 0xFFD968);
    for (let k = 0; k < 4; k++) {
        let z = s - 0.93 + 0.62 * <f32>k, c = FRUIT[(n + k * 5) % 6];
        put(g, BOX, x + f * 0.52, 0.98, z, 0.66, 0.18, 0.54, 0xB98550, 0, M_WOOD, 1, 0, 0, f * -0.22);
        if ((n + k) % 4 == 3) put(g, CROWN, x + f * 0.52, 1.24, z, 0.60, 0.56, 0.52, c, 0x4C7A3A, M_CROWN, 1, 0, 0, 0, z, 0.02);
        else for (let j = 0; j < 4; j++) put(g, SPHERE, x + f * (0.38 + 0.26 * <f32>(j % 2)), 1.09 - 0.05 * <f32>(j % 2), z + (j < 2 ? -0.13 : 0.13) as f32, 0.25, 0.23, 0.25, c);
    }
}
// one house: x the line of its front, f the way that faces
function casa(g: Gfx, x: f32, s: f32, f: f32, w: f32, n: i32, light_: bool, dep: f32 = 8): void {
    let up = n % 5 == 0 ? 3 : (n % 3 == 0 ? 1 : 2), top: f32 = 3.5 + 2.75 * <f32>up, wall = LIME[(n * 5) % 9], sh = PERSIANE[n % 5], trim: u32 = 0xFFF3DC, rough = n % 4 == 2, kind = (n * 3 + n / 4) % 4, y0 = dep < 8 ? 0 as f32 : -gnd(x - f * 4, s) + gnd(x, s), roof = Mathf.min(5.2, dep + 1.05);
    put(g, BOX, x - f * dep / 2, y0 + top / 2 - 0.5, s, dep, top + 1, w, rough ? 0xE3CBA0 : wall, rough ? 0xB89A72 : 0, rough ? M_STONE : M_WALL);
    put(g, BOX, x + f * 0.01, 0.40, s, 0.20, 1.0, w, 0xC9B08C, 0x9A8468, M_STONE);
    // the corners in dressed stone
    if (n % 3 != 1) for (let e = -1; e <= 1; e += 2) for (let k = 0; k < <i32>(top / 0.95); k++) put(g, BOX, x + f * 0.03, 0.55 + 0.95 * <f32>k, s + <f32>e * (w / 2 - (k % 2 == 0 ? 0.24 : 0.16) as f32), 0.12, 0.42, k % 2 == 0 ? 0.48 : 0.32, k % 3 == 0 ? 0x8FA0B0 : 0xE9D8B6, 0, M_STONE);
    // upstairs
    for (let j = 0; j < up; j++) {
        let y = 3.5 + 2.75 * <f32>j, m = w > 5 ? 3 : 2, q = w * 0.94 / <f32>m;
        put(g, BOX, x + f * 0.04, y - 0.05, s, 0.16, 0.12, w, trim);
        for (let k = 0; k < m; k++) { let t = (n + j * 2 + k * 3) % 7; bay(g, t == 2 || t == 5 ? 98 : 119, x, y, s + q * (<f32>k + 0.5) - w * 0.47, f, q, 2.75, sh, (n + k + j) * (t % 2 == 0 ? 3 : 1)); }
    }
    // tiles well out over the street, on dark rafters
    put(g, BOX, x + f * (1.05 - roof / 2), y0 + top + 0.62 - 0.13 * (5.2 - roof), s, roof, 0.20, w + 0.16, 0xC9603F, 0, M_TILE, 1, 0, 0, f * -0.26);
    for (let j = 0; j < 7; j++) { let z = s + w * ((<f32>j + 0.5) / 7 - 0.5); put(g, BOX, x + f * 0.42, top - 0.06, z, 0.95, 0.12, 0.10, 0x6B4430, 0, M_WOOD, 1, 0, 0, f * -0.26); put(g, CYL, x + f * 0.90, top + 0.10, z, 0.24, 0.40, 0.24, 0xDB7A4C, 0, 0, 1, 0, 0, PI / 2 - f * 0.26); }
    if (n % 3 == 0 && dep > 4) { put(g, BOX, x - f * 2.2, y0 + top + 1.7, s + w * 0.2, 0.7, 1.7, 0.7, 0xD98A5C, 0, M_WALL); put(g, BOX, x - f * 2.2, y0 + top + 2.6, s + w * 0.2, 0.9, 0.14, 0.9, 0xC9603F); }
    // the street door, and what is sold beside it
    let ds = s + w * 0.30 * (n % 2 == 0 ? 1 : -1) as f32, ws = s - w * 0.17 * (n % 2 == 0 ? 1 : -1) as f32, ww = w * 0.56;
    bay(g, 97, x, 0.10, ds, f, w * 0.40, 3.3, kind == 2 ? 0x3F6FA8 : 0x7E2A3C, n);
    if (n % 3 == 0) for (let k = 0; k < 7; k++) { let a = PI * <f32>k / 6, q = Mathf.min(w * 0.16, 0.95) + 0.30; put(g, BOX, x + f * 0.10, 0.10 + 2.05 + q * Mathf.sin(a), ds + q * Mathf.cos(a), 0.22, 0.34, 0.36, k % 2 == 0 ? 0x8FA0B0 : 0xDCCBAA, 0, M_STONE, 1, 0, f * (a - PI / 2)); }
    if (kind < 3) {
        put(g, BOX, x + f * 0.05, 1.55, ws, 0.16, 2.2, ww, 0x6B4430, 0, M_WOOD); put(g, BOX, x + f * 0.09, 1.70, ws, 0.16, 1.7, ww - 0.24, 0x54798A, 0xFFC870, M_LAMP, 1, 0, 0, 0, 0.4);
        for (let k = 1; k < 4; k++) put(g, BOX, x + f * 0.15, 1.70, ws + (ww - 0.24) * (<f32>k / 4 - 0.5), 0.08, 1.7, 0.07, 0x6B4430);
        let c = AWN[n % 4], c2: u32 = n % 3 == 0 ? 0xF7C93E : (n % 3 == 1 ? 0xFFF3DC : c);
        put(g, BOX, x + f * 0.66, 3.02, ws, ww + 0.5, 0.07, 1.42, c, c2, M_STRIPE, 1, PI / 2, f * -0.38, 0, 7); put(g, BOX, x + f * 1.30, 2.62, ws, ww + 0.5, 0.26, 0.05, c, c2, M_STRIPE, 1, PI / 2, 0, 0, 7);
        for (let e = -1; e <= 1; e += 2) put(g, BOX, x + f * 0.62, 2.62, ws + <f32>e * (ww / 2 + 0.2), 1.35, 0.04, 0.04, 0x2B2E3A, 0, 0, 1, 0, 0, f * 0.05);
        if (kind == 0) stall(g, x, ws, f, n); else if (kind == 1) { pot(g, x + f * 0.42, ws - ww * 0.40, n); pot(g, x + f * 0.42, ws + ww * 0.40, n + 1); }
        else { stand(ws, x + f * 0.55, 0.42, 0.9, 2); put(g, CYL, x + f * 0.55, 0.42, ws, 0.07, 0.8, 0.07, 0x2B2E3A); put(g, CYL, x + f * 0.55, 0.82, ws, 0.72, 0.05, 0.72, 0xF6EBD0); put(g, CYL, x + f * 0.55, 0.95, ws, 0.12, 0.22, 0.12, 0x3E7A5C); for (let e = -1; e <= 1; e += 2) { put(g, BOX, x + f * 0.45, 0.45, ws + <f32>e * 0.72, 0.42, 0.06, 0.42, 0xB5713E, 0, M_WOOD); put(g, BOX, x + f * 0.45, 0.72, ws + <f32>e * 0.92, 0.40, 0.55, 0.05, 0xB5713E, 0, M_WOOD); put(g, BOX, x + f * 0.45, 0.22, ws + <f32>e * 0.72, 0.34, 0.42, 0.34, 0x5A3A28, 0, M_WOOD); } }
        if (n % 4 == 1) { let t = BOTTEGA[n % 6]; put(g, BOX, x + f * 0.06, 3.42, ws, 0.10, 0.52, <f32>t.length * 0.42 + 0.3, 0xF8ECD2, 0, M_PLAIN); word(g, t, x + f * 0.13, 3.42, ws, 0.40, f, 0x7E2A3C, GAS[n % 6]); }
    } else {
        // a window low down, a pot at the door, and ivy that has been let grow
        bay(g, 119, x, 0.55, ws, f, ww, 2.75, sh, 3); pot(g, x + f * 0.42, ds + iff(n % 2 == 0, -1, 1) * 1.15, n);
        for (let k = 0; k < 7; k++) { let y = 1.0 + 0.85 * <f32>k + rnd(-0.2, 0.2); if (y < top - 0.5) put(g, CROWN, x + f * 0.10, y, s + iff(n % 2 == 0, -1, 1) * (w * 0.46 - 0.12 * <f32>(k % 3)), 0.42, 1.15, 0.95 - 0.06 * <f32>k, k % 2 == 0 ? 0x6FA23A : 0x85B045, 0x37662F, M_CROWN, 1, 0, 0, 0, s + <f32>k, 0.02); }
    }
    if (light_) lantern(g, x, s, f);
}
// strings of little flags, from eave to eave
function flags(g: Gfx, s: f32, y0: f32, y1: f32, n: i32): void {
    let sag: f32 = 1.5;
    for (let k = 0; k < 16; k++) {
        let t = (<f32>k + 0.5) / 16, x = lerp(-FACE, FACE, t), y = lerp(y0, y1, t) - 4 * sag * t * (1 - t);
        hang(g, CONE, x, y - 0.26, s, 0.52, 0.52, 0.04, FLAGS[(k * 3 + n) % 7], 0, 0, 1, 0, 0, PI);
        hang(g, BOX, x, y, s, 0.80, 0.03, 0.03, 0xF6EBD0, 0, 0, 1, 0, 0, Mathf.atan2(y1 - y0 - 4 * sag * (1 - 2 * t), 2 * FACE));
    }
}
function cypress(g: Gfx, x: f32, s: f32, h: f32): void { stand(s, x, 0.3, 5, 0); put(g, CYL, x, 0.5, s, 0.26, 1.2, 0.26, 0x6B4A36); for (let k = 0; k < 4; k++) put(g, CROWN, x, 1.2 + h * (0.16 + 0.24 * <f32>k), s, 1.5 - 0.32 * <f32>k, h * 0.42, 1.5 - 0.32 * <f32>k, 0x4F7A38, 0x274A2C, M_CROWN, 1, <f32>k, 0, 0, s + <f32>k, 0.02); }
// a house built over the street on an arch
function vault(g: Gfx, s: f32): void {
    for (let k = 0; k < 15; k++) { let a = PI * <f32>k / 14; hang(g, BOX, 5.95 * Mathf.cos(a), 0.9 + 5.0 * Mathf.sin(a), s, 0.72, 1.36, 3.5, k % 2 == 0 ? 0xE9D8B6 : 0xC9B08C, 0, M_STONE, 1, 0, 0, a); }
    for (let k = 0; k < 14; k++) { let x = -5.85 + 0.9 * <f32>k, q = x / 5.95, y = 0.9 + 5.3 * Mathf.sqrt(Mathf.max(0, 1 - q * q)); hang(g, BOX, x, (y + 8.9) / 2, s, 0.92, 8.9 - y, 3.1, 0xEDC17C, 0, M_WALL); }
    for (let e = -1; e <= 1; e += 2) for (let k = -1; k <= 1; k++) { let z = s + <f32>e * 1.58; hang(g, BOX, <f32>k * 2.6, 7.65, z, 1.10, 1.50, 0.10, 0xFFF3DC); hang(g, BOX, <f32>k * 2.6, 7.65, z + <f32>e * 0.04, 0.86, 1.26, 0.10, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.5); for (let q = -1; q <= 1; q += 2) hang(g, BOX, <f32>k * 2.6 + <f32>q * 0.74, 7.65, z + <f32>e * 0.05, 0.36, 1.4, 0.08, 0x3F6FA8, 0, M_WOOD); }
    for (let e = -1; e <= 1; e += 2) hang(g, BOX, 0, 9.35, s + <f32>e * 0.95, 13.0, 0.20, 2.5, 0xC9603F, 0, M_TILE, 1, 0, <f32>e * -0.38);
}
function campanile(g: Gfx, x: f32, s: f32): void {
    let y = -gnd(x, s);
    put(g, BOX, x, y + 9, s, 5, 20, 5, 0xE9CF9E, 0xB89A72, M_STONE); for (let k = 0; k < 3; k++) put(g, BOX, x, y + 6 + 6.4 * <f32>k, s, 5.4, 0.35, 5.4, 0xFFF3DC);
    for (let e = -1; e <= 1; e += 2) for (let q = -1; q <= 1; q += 2) put(g, BOX, x + <f32>e * 2.0, y + 21, s + <f32>q * 2.0, 1.0, 4.4, 1.0, 0xE9CF9E, 0xB89A72, M_STONE);
    put(g, SPHERE, x, y + 20.8, s, 1.8, 2.0, 1.8, 0xB8863A, 0, M_PAINT); put(g, BOX, x, y + 23.3, s, 5.5, 0.5, 5.5, 0xFFF3DC); put(g, CONE, x, y + 25.8, s, 6.4, 4.6, 6.4, 0xC9603F, 0, 0, 1, PI / 4); put(g, CYL, x, y + 14.4, s, 2.2, 5.1, 2.2, 0xFFF3DC, 0, 0, 1, 0, 0, PI / 2); put(g, CYL, x, y + 14.4, s, 1.9, 5.2, 1.9, 0xF4E6CA, 0xFFE2A0, M_LAMP, 1, 0, 0, PI / 2, 0, 0.6);
}
// a little square on one side: a fountain, tables under parasols, trees
function piazza(g: Gfx, s0: f32, f: f32, c: i32): void {
    for (let k = 0; k < 4; k++) casa(g, f * 15.0, s0 + 2.6 + 5 * <f32>k, -f, 4.95, c * 3 + k * 2 + 1, false);
    if (c % 2 == 0) campanile(g, f * 21, s0 + 12);
    // the bare flanks of the houses either side of it: ivy, and small windows with their shutters
    for (let e = -1; e <= 1; e += 2) {
        let z = s0 + 10 + <f32>e * 9.93;
        for (let j = 0; j < 2; j++) for (let k = 0; k < 2; k++) { let x = f * (8.4 + 3.0 * <f32>k), y: f32 = 4.4 + 2.6 * <f32>j; put(g, BOX, x, y, z, 1.0, 1.35, 0.12, 0xFFF3DC); put(g, BOX, x, y, z - <f32>e * 0.04, 0.76, 1.12, 0.12, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.4); for (let q = -1; q <= 1; q += 2) put(g, BOX, x + <f32>q * 0.66, y, z - <f32>e * 0.05, 0.32, 1.25, 0.08, 0x7E2A3C, 0, M_WOOD); }
        for (let k = 0; k < 10; k++) put(g, CROWN, f * (6.7 + 0.72 * <f32>k), 0.9 + 1.1 * Mathf.abs(Mathf.sin(<f32>k * 1.3 + <f32>c)), z, 1.25, 1.9 + 0.8 * Mathf.sin(<f32>k * 2.1), 0.42, k % 2 == 0 ? 0x6FA23A : 0x85B045, 0x37662F, M_CROWN, 1, 0, 0, 0, <f32>k, 0.02);
    }
    let x = f * 10.2; stand(s0 + 10, x, 1.6, 1, 5);
    put(g, CYL, x, 0.34, s0 + 10, 3.4, 0.68, 3.4, 0xE9D8B6, 0, M_STONE); put(g, CYL, x, 0.62, s0 + 10, 2.9, 0.16, 2.9, 0x5FB4C8, 0, M_PAINT); put(g, CYL, x, 1.2, s0 + 10, 0.42, 1.8, 0.42, 0xE9D8B6, 0, M_STONE); put(g, CYL, x, 2.05, s0 + 10, 1.5, 0.22, 1.5, 0xE9D8B6, 0, M_STONE, 1.3); put(g, SPHERE, x, 2.35, s0 + 10, 0.5, 0.6, 0.5, 0x8FD0E0, 0, M_PAINT);
    for (let e = -1; e <= 1; e += 2) { table(g, f * 8.0, s0 + 10 + <f32>e * 4.6, e > 0 ? 0xD8332C : 0xF6C63A, true); blossom(g, f * 11.6, s0 + 10 + <f32>e * 6.6, 5.2, 1); cypress(g, f * 13.2, s0 + 10 + <f32>e * 3.4, 6.5); planter(g, f * 6.5, s0 + 10 + <f32>e * 8.4, 2.2); }
    // its lamp stands on a post
    stand(s0 + 10, f * 6.2, 0.16, 4, 1); put(g, CYL, f * 6.2, 2.1, s0 + 10, 0.13, 4.2, 0.13, 0x2B2E3A); put(g, CYL, f * 6.2, 0.2, s0 + 10, 0.34, 0.4, 0.34, 0x2B2E3A); lantern(g, f * FACE, s0 + 10, -f);
}
function buildTown(g: Gfx): void {
    for (let c = 0; c < CHUNKS; c++) {
        g.mark(c);
        let s0 = <f32>c * 20, arch_ = c % 9 == 6;
        for (let e = -1; e <= 1; e += 2) {
            let f = <f32>e;
            if (c % 9 == (e > 0 ? 3 : 8)) { piazza(g, s0, f, c); continue; }
            let z = s0; for (let k = 0; k < 4; k++) { let w: f32 = k == 1 ? 5.4 : (k == 2 ? 5.0 : 4.8); casa(g, f * FACE, z + w / 2, -f, w, c * 4 + k + (e > 0 ? 0 : 7), false); z += w; }
            lantern(g, f * FACE, s0 + 10, -f);
        }
        if (arch_) vault(g, s0 + 14);
        for (let e = -1; e <= 1; e += 2) if (c % 9 == (e > 0 ? 3 : 8)) for (let k = 0; k < 3; k++) { let s = s0 + (k == 0 ? 1.5 : (k == 1 ? 8.2 : 18.0)) as f32; stand(s, <f32>e * FACE, 0.10, 5, 1); put(g, CYL, <f32>e * FACE, 3.3, s, 0.10, 6.7, 0.10, 0xF6EBD0); put(g, SPHERE, <f32>e * FACE, 6.7, s, 0.24, 0.24, 0.24, 0xD8332C); }
        flags(g, s0 + 1.5, 6.4, 5.7, c); if (!arch_) flags(g, s0 + 8.2, 5.6, 6.5, c + 3); flags(g, s0 + 18.0, 6.2, 6.2, c + 5);
    }
    g.mark(CHUNKS);
}
// ---- the same town, where the street splits: FORKS in track.as ------------------------------------------------------------
// the room between two ways at s, from one house front to the next
function gap(s: f32): f32 { return split(s) * (three(s) ? 1 : 2) as f32 - 2 * FACE; }
// is there a house, with its lamp, on that side of that way
export function lampOn(way: i32, right: bool, s: f32): bool {
    if (way == 0 && !three(s)) return false;
    return right && way == 1 || !right && way == -1 || gap(s) > 4;
}
// a word over the street, for whoever comes riding up to it
function banner(g: Gfx, t: string, y: f32, s: f32, z: f32, c: u32, gas: u32): void {
    let n = t.length, u = z / 4, th = z * 0.19;
    for (let k = 0; k < n; k++) {
        let p = strokes(t.charAt(k)), x0 = (<f32>k - <f32>(n - 1) / 2) * z * 1.02;
        for (let j = 0; j + 3 < p.length; j += 4) {
            let ax = <f32>(p.charCodeAt(j) - 49) * u * 1.15, ay = <f32>(p.charCodeAt(j + 1) - 50) * u, bx = <f32>(p.charCodeAt(j + 2) - 49) * u * 1.15, by = <f32>(p.charCodeAt(j + 3) - 50) * u;
            let dx = bx - ax, dy = by - ay;
            hang(g, BOX, x0 + (ax + bx) / 2, y + (ay + by) / 2, s, th, Mathf.sqrt(dx * dx + dy * dy) + th, 0.08, c, gas, M_NEON, 1, 0, 0, Mathf.atan2(-dx, dy), <f32>k);
        }
    }
}
const KIND: Array<u32> = [0xE8503C, 0x2F6FB0, 0x3E7A5C]; // FAST, STARS, JUMPS
function gateway(g: Gfx, s: f32, good: i32): void {
    for (let e = -1; e <= 1; e += 2) {
        let x = <f32>e * 5.05; stand(s, x, 0.16, 5, 6);
        put(g, CYL, x, 2.8, s, 0.16, 5.6, 0.16, 0x2B2E3A); put(g, CYL, x, 0.25, s, 0.42, 0.5, 0.42, 0x2B2E3A); put(g, SPHERE, x, 5.7, s, 0.30, 0.30, 0.30, 0xF6C63A, 0, M_PAINT);
    }
    hang(g, BOX, 0, 4.85, s, 10.0, 1.25, 0.12, KIND[good]); for (let e = -1; e <= 1; e += 2) hang(g, BOX, 0, 4.85 + <f32>e * 0.63, s, 10.1, 0.09, 0.18, 0xFFF3DC);
    banner(g, WAYS[good], 4.85, s - 0.10, 0.84, 0xFFF6E6, GAS[good]);
    for (let e = -1; e <= 1; e += 2) hang(g, STARM, <f32>e * 3.9, 4.85, s - 0.10, 0.75, 0.75, 0.30, 0xF6C63A);
}
// the point where two ways part: a board with an arrow to either side, flowers round its foot, trees behind for as long as there is room for no more
function nose(g: Gfx, side: f32, s0: f32, s1: f32, back: bool): void {
    for (let s = s0; s < s1; s += 5.2) {
        let x = side * split(s), room = gap(s), end = back ? s + 5.2 >= s1 : s == s0;
        if (end) {
            stand(s, x, 0.55, 1.8, 6); put(g, CYL, x, 0.30, s, 1.5, 0.60, 1.5, 0xE9D8B6, 0, M_STONE);
            for (let k = 0; k < 6; k++) { let a = <f32>k * 1.047; put(g, CROWN, x + 0.5 * Mathf.cos(a), 0.72, s + 0.5 * Mathf.sin(a), 0.5, 0.45, 0.5, k % 2 == 0 ? 0xD8405A : 0xF2C62E, 0x3F6B35, M_CROWN, 1, 0, 0, 0, <f32>k, 0.02); }
            if (back) { put(g, CYL, x, 1.9, s, 0.13, 3.4, 0.13, 0x2B2E3A); put(g, SPHERE, x, 3.7, s, 0.5, 0.5, 0.5, 0xFFF6DE, 0xFFD890, M_LAMP, 1, 0, 0, 0, 1); continue; }
            put(g, BOX, x, 1.95, s - 0.1, 2.1, 0.95, 0.12, 0xF6C63A); put(g, BOX, x, 1.95, s - 0.13, 1.96, 0.81, 0.12, 0x1B1842);
            for (let e = -1; e <= 1; e += 2) { let f = <f32>e; put(g, BOX, x + f * 0.30, 1.95, s - 0.18, 0.42, 0.16, 0.10, 0xF6C63A); put(g, CONE, x + f * 0.66, 1.95, s - 0.18, 0.46, 0.34, 0.10, 0xF6C63A, 0, 0, 1, 0, 0, -f * PI / 2); }
        } else if (room > 7.5) { stand(s, x, 1.1, 1, 5); put(g, CYL, x, 0.34, s, 2.4, 0.68, 2.4, 0xE9D8B6, 0, M_STONE); put(g, CYL, x, 0.62, s, 2.0, 0.16, 2.0, 0x5FB4C8, 0, M_PAINT); put(g, CYL, x, 1.1, s, 0.34, 1.5, 0.34, 0xE9D8B6, 0, M_STONE); put(g, SPHERE, x, 1.95, s, 0.5, 0.6, 0.5, 0x8FD0E0, 0, M_PAINT); }
        else if (<i32>(s / 5.2) % 2 == 0) blossom(g, x, s, 4.6, <i32>s); else { cypress(g, x, s, 5.5); planter(g, x, s + 1.9, 1.7); }
    }
}
// beside the way of the stars there are gardens: a low wall, lemon trees and cypresses, the houses standing back
function orto(g: Gfx, s0: f32, f: f32, c: i32): void {
    put(g, BOX, f * 6.15, 0.45, s0 + 10, 0.42, 1.0, 20, 0xE3CBA0, 0xB89A72, M_STONE); put(g, BOX, f * 6.15, 0.98, s0 + 10, 0.56, 0.10, 20, 0xF0E0C0);
    for (let k = 0; k < 4; k++) {
        let s = s0 + 2.5 + 5 * <f32>k, n = c * 4 + k;
        if (n % 3 == 0) cypress(g, f * 8.0, s, 7); else {
            put(g, CYL, f * 7.9, 0.9, s, 0.20, 1.8, 0.20, 0x7A5840, 0x46322A, M_BARK); put(g, CROWN, f * 7.9, 2.3, s, 2.1, 1.9, 2.1, 0x6FA23A, 0x37662F, M_CROWN, 1, 0, 0, 0, <f32>n, 0.02);
            for (let j = 0; j < 7; j++) { let a = <f32>j * 0.9; put(g, SPHERE, f * (7.9 - 0.92 * Mathf.cos(a)), 2.0 + 0.55 * Mathf.sin(<f32>j * 2.1), s + 0.92 * Mathf.sin(a), 0.22, 0.26, 0.22, 0xFFD23A); }
        }
        put(g, CROWN, f * 6.15, 1.20, s + 2.3, 0.6, 0.55, 1.9, k % 2 == 0 ? 0xB8405E : 0x85B045, 0x3F6B35, M_CROWN, 1, 0, 0, 0, s, 0.02);
        if (k % 2 == 0) casa(g, f * 13.5, s + 1.5, -f, 5.2, n + 3, false); else blossom(g, f * 11.5, s, 5.4, n);
    }
}
// the blank end of a row of houses, from x0 to x1: shuttered windows, and ivy from the ground up. e: which way it faces along the course
function flank(g: Gfx, x0: f32, x1: f32, s: f32, e: f32, n: i32): void {
    let w = Mathf.abs(x1 - x0), m = w > 4.6 ? 2 : 1;
    for (let j = 0; j < 2; j++) for (let k = 0; k < m; k++) {
        let x = lerp(x0, x1, (<f32>k + 0.5) / <f32>m), y: f32 = 4.3 + 2.5 * <f32>j, z = s + e * 0.05;
        put(g, BOX, x, y, z, 1.0, 1.35, 0.12, 0xFFF3DC); put(g, BOX, x, y, z + e * 0.04, 0.76, 1.12, 0.12, 0x6E9CAE, 0xFFC766, M_LAMP, 1, 0, 0, 0, 0.4);
        for (let q = -1; q <= 1; q += 2) put(g, BOX, x + <f32>q * 0.66, y, z + e * 0.05, 0.32, 1.25, 0.08, PERSIANE[n % 5], 0, M_WOOD);
    }
    let c = <i32>(w / 0.72) + 1; for (let k = 0; k < c; k++) put(g, CROWN, lerp(x0, x1, (<f32>k + 0.5) / <f32>c), 0.9 + 1.1 * Mathf.abs(Mathf.sin(<f32>k * 1.3 + <f32>n)), s + e * 0.05, 1.25, 1.9 + 0.8 * Mathf.sin(<f32>k * 2.1), 0.42, k % 2 == 0 ? 0x6FA23A : 0x85B045, 0x37662F, M_CROWN, 1, 0, 0, 0, <f32>k, 0.02);
}
function buildWays(g: Gfx): void {
    for (let c = 0; c < CHUNKS; c++) {
        g.mark(c);
        let s0 = <f32>c * 20, m = split(s0 + 10), f3 = three(s0 + 10), fork = s0 < 400 ? 0 : (s0 < 760 ? 1 : 2), one = m < 0.01;
        for (let e = -1; e <= 1; e += 2) {
            let f = <f32>e; along(e);
            if (!one && m > 5 && GOOD[fork * 3 + e + 1] == 1) { orto(g, s0, f, c); continue; }
            let z = s0; for (let k = 0; k < 4; k++) { let w: f32 = k == 1 ? 5.4 : (k == 2 ? 5.0 : 4.8); casa(g, f * FACE, z + w / 2, -f, w, c * 4 + k + (e > 0 ? 2 : 9), false); z += w; }
            lantern(g, f * FACE, s0 + 10, -f);
        }
        // the houses between the ways, back to back
        if (!one) for (let way = -1; way <= 1; way++) for (let e = -1; e <= 1; e += 2) {
            if (way == 0 && !f3 || way == e) continue;
            along(way); let f = <f32>e, z = s0;
            for (let k = 0; k < 4; k++) {
                let w: f32 = k == 1 ? 5.4 : (k == 2 ? 5.0 : 4.8), room = Mathf.min(gap(z), gap(z + w));
                if (room > 3.6) {
                    let dep = Mathf.min(7.9, room / 2); casa(g, f * FACE, z + w / 2, -f, w, c * 4 + k + way * 5 + (e > 0 ? 30 : 41), false, dep);
                    let past: f32 = k == 2 ? 5.4 : (k == 3 ? 5.0 : 4.8), next: f32 = k == 0 ? 5.4 : (k == 1 ? 5.0 : 4.8); // how wide the neighbours are
                    if (gap(z - past) <= 3.6) flank(g, f * (FACE + 0.3), f * (FACE + dep), z, -1, c + way);
                    if (gap(z + w + next) <= 3.6) flank(g, f * (FACE + 0.3), f * (FACE + dep), z + w, 1, c + way);
                }
                z += w;
            }
            if (gap(s0 + 10) > 4) lantern(g, f * FACE, s0 + 10, -f);
        }
        for (let way = -1; way <= 1; way++) {
            if (way == 0 && !one && !f3 || way != 0 && one) continue;
            along(way); let good = one ? 2 : GOOD[fork * 3 + way + 1];
            if (one ? split(s0) + split(s0 + 20) < 0.01 : gap(s0 + 1) > 4 && gap(s0 + 19) > 4) {
                if (good == 0 && c % 3 == 0) vault(g, s0 + 14);
                else if (good != 1) { flags(g, s0 + 1.5, 6.4, 5.7, c + way); flags(g, s0 + 8.2, 5.6, 6.5, c + 3); if (c % 2 == 0) flags(g, s0 + 18, 6.2, 6.2, c + 5); }
            }
        }
        // where they part and where they meet
        along(0);
        for (let j = 0; j < 3; j++) {
            let a = FORKS[j * 5], r = FORKS[j * 5 + 2], e = FORKS[j * 5 + 1], a0: f32 = 0, a1: f32 = 0, e0: f32 = 0, e1: f32 = 0;
            for (let s = a; s < a + r; s += 0.5) { if (a0 == 0 && gap(s) > -2.4) a0 = s; if (a1 == 0 && gap(s) > 3.6) a1 = s; }
            for (let s = e - r; s < e; s += 0.5) { if (gap(s) > 3.6) e0 = s; if (gap(s) > -2.4) e1 = s; }
            // up to the first whole house
            a1 = Mathf.ceil(a1 / 5) * 5 - 1; e0 = Mathf.floor(e0 / 5) * 5 + 1.5;
            if (a0 >= s0 && a0 < s0 + 20) {
                if (FORKS[j * 5 + 4] > 0) { nose(g, -0.5, a0, a1, false); nose(g, 0.5, a0, a1, false); } else nose(g, 0, a0, a1, false);
                for (let way = -1; way <= 1; way++) if (way != 0 || FORKS[j * 5 + 4] > 0) { along(way); gateway(g, a0 + 6, GOOD[j * 3 + way + 1]); }
                along(0);
            }
            if (e1 >= s0 && e1 < s0 + 20) { if (FORKS[j * 5 + 4] > 0) { nose(g, -0.5, e0, e1, true); nose(g, 0.5, e0, e1, true); } else nose(g, 0, e0, e1, true); }
        }
    }
    along(0);
    g.mark(CHUNKS);
}
// ---- the city: an avenue between towers of glass, with signs hung out over the pavement one above another, screens as big as
// houses on the corners, a crossing every 120 m, the railway overhead, and cherry trees in between
const SKIN: Array<u32> = [0xA9C0D4, 0xF0E8DA, 0x7F92AC, 0xF6EEDC, 0xE6B59C, 0xDCC6AC, 0x5C7092, 0xCFDCE6];
const GLASS: Array<u32> = [0x4E86B4, 0x3F6F9E, 0x5FA0B8, 0x486A98];
const KANA: Array<string> = ["r|mn", "sj", "kfe", "kmr", "owl", "r|mn", "MOTO", "CITY"];
const PANEL: Array<u32> = [0xE8344E, 0x1E2A5A, 0xFFC61E, 0x16A5A0, 0xF4F1EA, 0x7A3FC8, 0xFF7A2A];
const WRIT: Array<u32> = [0xFFF6E6, 0xFFF6E6, 0xC4202E, 0xFFF6E6, 0xD8253A, 0xFFF6E6, 0xFFF6E6];
const KERB: f32 = 10.7; // from the middle of the road to the shop fronts
// a sign that hangs out over the pavement: a box with letters one under another, on both faces
function blade(g: Gfx, x: f32, y: f32, s: f32, z: f32, n: i32): void {
    let t = KANA[n % 8], c = n % 7, h = z * (1.32 * <f32>t.length + 0.25), w = z * 1.05;
    hang(g, BOX, x, y, s, w, h, 0.34, PANEL[c], 0, M_PAINT); for (let e = -1; e <= 1; e += 2) { hang(g, BOX, x + <f32>e * w / 2, y, s, 0.07, h + 0.1, 0.40, 0x2A2F40, GAS[n % 6], M_NEON, 1, 0, 0, 0, <f32>n); hang(g, BOX, x, y + <f32>e * h / 2, s, w + 0.1, 0.07, 0.40, 0x2A2F40, GAS[n % 6], M_NEON, 1, 0, 0, 0, <f32>n); }
    word(g, t, x, y - gnd(x, s), s - 0.19, z * 0.72, 0, WRIT[c], c == 2 || c == 4 ? 0xFF3048 : 0xFFF0D0);
}
// one tower. f: which side of the road, s its middle, w how wide it stands along it, h how high
function tower_(g: Gfx, f: f32, s: f32, w: f32, h: f32, n: i32, corner: bool): void {
    let x = f * KERB, d: f32 = 13, m = x + f * d / 2, kind = <f32>(n % 3), wall = SKIN[n % 8], id = <f32>(n % 97), gl = GLASS[n % 4];
    // the street floor: glass full of light, a lintel over it, and the shop's name along that
    hang(g, BOX, m, 2.0, s, d - 0.5, 5.0, w - 0.1, wall, gl, M_TOWER, 1, 0, 0, 0, 3, id); hang(g, BOX, m, 5.0, s, d + 0.3, 1.30, w, PANEL[(n * 3) % 7], 0, M_PAINT);
    hang(g, BOX, x - f * 0.65, 4.30, s, 1.5, 0.12, w - 0.6, 0x2A2F40, 0, M_PAINT); hang(g, BOX, x - f * 1.42, 4.30, s, 0.06, 0.09, w - 0.6, 0x3A4258, GAS[(n + 2) % 6], M_NEON, 1, 0, 0, 0, id);
    let c = (n * 3) % 7; word(g, KANA[(n * 5 + 2) % 8].replace("|", "-"), x - f * 0.22, 5.0 - gnd(x, s), s, 0.86, -f, WRIT[c], c == 2 || c == 4 ? 0xFF3048 : 0xFFF0D0);
    for (let e = -1; e <= 1; e += 2) hang(g, BOX, x + f * 0.15, 2.2, s + <f32>e * (w / 2 - 0.2), 0.5, 4.8, 0.45, wall, 0, M_STONE);
    // the tower stands a little back; some step back again near the top
    let step_ = n % 4 == 2 && h > 26, h0 = step_ ? h * 0.7 : h;
    hang(g, BOX, m + f * 0.4, (h0 + 5.6) / 2, s, d, h0 - 5.6, w - 0.5, wall, gl, M_TOWER, 1, 0, 0, 0, kind, id); hang(g, BOX, m + f * 0.4, h0 + 0.2, s, d + 0.3, 0.5, w - 0.2, 0xE4E2DC);
    if (step_) { hang(g, BOX, m + f * 1.4, (h0 + h) / 2, s, d - 3, h - h0, w - 2.4, wall, gl, M_TOWER, 1, 0, 0, 0, 0, id + 1); hang(g, BOX, m + f * 1.4, h, s, d - 2.7, 0.5, w - 2.1, 0xE4E2DC); }
    // what stands on roofs: tanks, plant, masts with a red lamp
    hang(g, BOX, m, h + 1.2, s + 1.0, 3.4, 2.2, 2.6, 0xB8BEC6, 0, M_STONE); if (n % 3 == 0) { hang(g, CYL, m - f * 3, h + 1.7, s - 1.6, 2.2, 2.8, 2.2, 0xD8D2C4, 0, M_PAINT); hang(g, CONE, m - f * 3, h + 3.5, s - 1.6, 2.4, 0.9, 2.4, 0x9AA2AC); }
    if (n % 3 == 1) { hang(g, CYL, m, h + 5, s, 0.22, 9, 0.22, 0xD84A3A, 0xFFF6E6, 0, 0.5); hang(g, SPHERE, m, h + 9.6, s, 0.5, 0.5, 0.5, 0xFF4A3A, 0xFF3A2A, M_LAMP, 1, 0, 0, 0, 1); }
    if (n % 5 == 0) { for (let k = 0; k < 4; k++) hang(g, BOX, x + f * 1.0, h0 + 1.2, s + (<f32>k - 1.5) * 2.2, 0.14, 2.2, 0.14, 0x3A4258); hang(g, BOX, x + f * 0.9, h0 + 3.6, s, 0.3, 3.4, w - 1.2, 0x20263A, 0, M_TOWER, 1, 0, 0, 0, 5, id); }
    // signs, hung out one above another
    for (let k = 0; k < 3; k++) { let z = rnd(0.72, 1.05), y = 7.9 + 5.4 * <f32>k; if (y > h0 - 3 || (n + k) % 4 == 3) continue; blade(g, x - f * (0.10 + z * 0.55), y, s + (k % 2 == 0 ? -w * 0.36 : w * 0.10) as f32, z, n * 3 + k); }
    // air conditioners and a drain pipe
    for (let k = 0; k < 4; k++) if (kind == 2) hang(g, BOX, x + f * 0.22, 8.2 + 3.4 * <f32>k, s + w * 0.36, 0.4, 0.7, 0.9, 0xE4E2DC, 0, M_PAINT);
    // on a corner: a screen across the end wall, looking at who comes up the road
    if (corner) { let y: f32 = 12; hang(g, BOX, x + f * 5.6, y, s - w / 2 - 0.10, 10.4, 7.6, 0.5, 0x2A2F40, 0, M_PAINT); hang(g, BOX, x + f * 5.6, y, s - w / 2 - 0.22, 9.8, 7.0, 0.5, 0x20263A, 0, M_TOWER, 1, 0, 0, 0, 5, id); word(g, n % 2 == 0 ? "CITY" : "MOTO", x + f * 5.6, y + 7.9, s - w / 2 - 0.3, 1.05, 0, 0xFFF6E6, GAS[n % 6]); }
}
// a machine with cold drinks
function vending(g: Gfx, x: f32, s: f32, f: f32, n: i32): void {
    stand(s, x, 0.55, 2, 11); let c: Array<u32> = [0xD8253A, 0xF4F1EA, 0x2458B8];
    put(g, BOX, x, 0.98, s, 0.80, 1.92, 1.06, c[n % 3], 0, M_PAINT); put(g, BOX, x + f * 0.39, 1.30, s, 0.06, 0.96, 0.92, 0xF6FAFF, 0xDDF2FF, M_LAMP, 1, 0, 0, 0, 0.75);
    for (let k = 0; k < 12; k++) put(g, CYL, x + f * 0.43, 1.02 + 0.30 * <f32><i32>(k / 4), s - 0.33 + 0.22 * <f32>(k % 4), 0.10, 0.21, 0.10, GOODS[(k * 5 + n) % 7], 0, M_PAINT); put(g, BOX, x + f * 0.40, 0.36, s, 0.05, 0.22, 0.66, 0x20263A);
}
function mast(g: Gfx, x: f32, s: f32, f: f32): void {
    stand(s, x, 0.18, 6, 1); put(g, CYL, x, 0.35, s, 0.34, 0.9, 0.34, 0x3A4258); put(g, CYL, x, 3.4, s, 0.16, 6.8, 0.16, 0x56607A, 0, M_PAINT, 0.7);
    put(g, BOX, x + f * 0.5, 6.72, s, 1.2, 0.08, 0.12, 0x56607A, 0, M_PAINT); put(g, BOX, x + f * 0.9, 6.62, s, 0.9, 0.12, 0.30, 0xFFF6E6, 0xFFE6B8, M_LAMP, 1, 0, 0, 0, 1);
    for (let e = -1; e <= 1; e += 2) put(g, BOX, x, 4.2, s + <f32>e * 0.42, 0.05, 1.7, 0.62, <i32>(s / 40) % 2 == 0 ? 0xE8344E : 0xF7A6C8, 0, M_PAINT);
}
function signals(g: Gfx, x: f32, s: f32, f: f32): void {
    stand(s, x, 0.16, 5, 12); put(g, CYL, x, 3.0, s, 0.17, 6.0, 0.17, 0xC9CDD4); put(g, BOX, x + f * 1.9, 5.75, s, 3.8, 0.10, 0.10, 0xC9CDD4);
    let c: Array<u32> = [0x2EE6A0, 0x6A5020, 0x6A2420]; put(g, BOX, x + f * 3.0, 5.75, s, 1.65, 0.56, 0.30, 0x2A2F40, 0, M_PAINT);
    for (let k = 0; k < 3; k++) put(g, CYL, x + f * 3.0 + 0.50 * (<f32>k - 1), 5.75, s - 0.16, 0.38, 0.06, 0.38, c[k], c[k], k == 0 ? M_NEON : M_PAINT, 1, 0, PI / 2);
}
// a car waiting at the kerb of a side street
// kind 0 a taxi with a lit sign, 1 a racer with a wing and light under it, 2 a saloon. The rest is painted by auto() in toon.wgsl
function cab(g: Gfx, x: f32, s: f32, ry: f32, kind: i32, n: i32): void {
    let paint: Array<u32> = [0xFFC018, 0xF1EFEA, 0xC8242E, 0xFFC018, 0x2A48C8, 0x1E8F6A, 0xFFC018, 0x6A2FD0, 0x30384E], gas: Array<u32> = [0x20E0FF, 0xFF2E9A, 0x8A4CFF], c = paint[(n % 3) * 3 + kind], u = gas[n % 3];
    let co = Mathf.cos(ry), si = Mathf.sin(ry); for (let e = -1; e <= 1; e += 2) stand(s - 1.1 * <f32>e * co, x + 1.1 * <f32>e * si, 1.0, 1.5, 5);
    put(g, CAR, x, 0, s, 1, 1, 1, c, u, M_CAR, 1, ry, 0, 0, <f32>kind, <f32>(n % 17));
    // where a piece of it lies that is a across and b_ towards the back
    let ax = (a: f32, b_: f32, co: f32, si: f32): f32 => a * co + b_ * si, as_ = (a: f32, b_: f32, co: f32, si: f32): f32 => a * si - b_ * co;
    if (kind == 0) {
        put(g, BOX, x + ax(0, 0.20, co, si), 1.415, s + as_(0, 0.20, co, si), 0.62, 0.05, 0.24, 0x20222C, 0, M_PAINT, 1, ry);
        put(g, BOX, x + ax(0, 0.20, co, si), 1.515, s + as_(0, 0.20, co, si), 0.54, 0.17, 0.17, 0xFFF6E6, 0xFFC860, M_NEON, 0.82, ry, 0, 0, 20);
    } else if (kind == 1) {
        for (let e = -1; e <= 1; e += 2) { let a = <f32>e * 0.52; put(g, BOX, x + ax(a, 1.92, co, si), 1.07, s + as_(a, 1.92, co, si), 0.03, 0.26, 0.16, 0x20222C, 0, M_PAINT, 1, ry); put(g, BOX, x + ax(a * 1.46, 1.96, co, si), 1.20, s + as_(a * 1.46, 1.96, co, si), 0.025, 0.17, 0.34, 0x20222C, 0, M_PAINT, 1, ry); }
        put(g, BOX, x + ax(0, 1.96, co, si), 1.205, s + as_(0, 1.96, co, si), 1.52, 0.035, 0.30, 0x20222C, 0, M_PAINT, 1, ry, 0.10); put(g, BOX, x + ax(0, 2.12, co, si), 1.20, s + as_(0, 2.12, co, si), 1.48, 0.020, 0.02, 0xFFF3DC, 0xFF2A3A, M_NEON, 1, ry, 0, 0, 20);
        // tubes of light under its sills
        for (let e = -1; e <= 1; e += 2) put(g, BOX, x + ax(<f32>e * 0.80, 0, co, si), 0.165, s + as_(<f32>e * 0.80, 0, co, si), 0.035, 0.035, 1.70, 0xFFF3DC, u, M_NEON, 1, ry, 0, 0, 20);
    }
}
// the railway: a bridge of green steel over the avenue, with a train on it
function railway(g: Gfx, s: f32): void {
    for (let e = -1; e <= 1; e += 2) { for (let q = -1; q <= 1; q += 2) { let x = <f32>e * 9.6; stand(s + <f32>q * 2.0, x, 0.55, 8, 5); hang(g, BOX, x, 3.6, s + <f32>q * 2.0, 1.0, 8.0, 1.0, 0xB8BEC6, 0, M_STONE); } hang(g, BOX, 0, 8.3, s + <f32>e * 2.9, 58, 1.5, 0.30, 0x2E8F78, 0, M_PAINT); for (let k = 0; k < 23; k++) hang(g, BOX, -27.5 + 2.5 * <f32>k, 8.3, s + <f32>e * 3.08, 0.14, 1.5, 0.12, 0x257562, 0, M_PAINT); hang(g, BOX, 0, 9.10, s + <f32>e * 2.9, 58, 0.14, 0.55, 0x3AA68C, 0, M_PAINT); }
    hang(g, BOX, 0, 7.75, s, 58, 0.5, 5.6, 0x8A929E, 0, M_STONE); for (let k = 0; k < 5; k++) word(g, "METRO".charAt(k), 1.25 * (<f32>k - 2), 8.3, s - 3.22, 1.0, 0, 0xFFF6E6, 0xFFF0D0);
    for (let k = 0; k < 3; k++) {
        let x: f32 = -20 + 20 * <f32>k; hang(g, BOX, x, 10.6, s, 19.4, 2.9, 2.9, 0xE4E8EC, 0, M_PAINT); hang(g, BOX, x, 9.75, s, 19.45, 0.42, 2.96, 0x7CC23A, 0, M_PAINT); hang(g, BOX, x, 12.1, s, 19.0, 0.25, 2.5, 0xA8B0BA);
        for (let j = 0; j < 7; j++) for (let e = -1; e <= 1; e += 2) hang(g, BOX, x - 8.1 + 2.7 * <f32>j, 11.0, s + <f32>e * 1.44, 1.9, 1.05, 0.08, 0x2A3A52, 0xFFE9B8, M_LAMP, 1, 0, 0, 0, 0.7);
    }
}
function torii(g: Gfx, x: f32, s: f32, z: f32, w: f32): void {
    for (let e = -1; e <= 1; e += 2) { stand(s, x + <f32>e * w, 0.4 * z, 8, 10); hang(g, CYL, x + <f32>e * w, 3.4 * z, s, 0.72 * z, 7.4 * z, 0.72 * z, 0xE8432E, 0, M_PAINT, 0.88, 0, 0, <f32>e * 0.03); hang(g, CYL, x + <f32>e * w, 0.45 * z, s, 0.95 * z, 0.9 * z, 0.95 * z, 0x2A2F40); }
    hang(g, BOX, x, 5.7 * z, s, w * 2 + 1.8 * z, 0.55 * z, 0.45 * z, 0xE8432E, 0, M_PAINT); hang(g, BOX, x, 6.45 * z, s, 0.7 * z, 1.1 * z, 0.3 * z, 0x2A2F40, 0xFFC61E, M_PAINT);
    for (let k = -3; k <= 3; k++) { let q = <f32>k / 3, l = (w * 2 + 3.4 * z) / 7; for (let j = 0; j < 2; j++) hang(g, BOX, x + q * l * 3, (7.25 + 0.42 * <f32>j) * z + 0.42 * z * q * q, s, l + 0.12, 0.44 * z, (0.62 + 0.24 * <f32>j) * z, j == 0 ? 0xE8432E : 0x2A2F40, 0, M_PAINT, 1, 0, 0, 0.28 * q * z / l); }
}
// the tower everybody knows, orange and white, on four legs
// a piece of something large: its place from (x, s) and its size are given at a smaller scale
function big(g: Gfx, mesh: i32, x: f32, s: f32, dx: f32, y: f32, at: f32, sx: f32, sy: f32, sz: f32, c: u32, c2: u32 = 0, mat: f32 = 0, taper: f32 = 1, ry: f32 = 0, rx: f32 = 0, rz: f32 = 0, p1: f32 = 0, p2: f32 = 0): void {
    const Z: f32 = 1.65; hang(g, mesh, x + dx * Z, y * Z, s + (at - s) * Z, sx * Z, sy * Z, sz * Z, c, c2, mat, taper, ry, rx, rz, p1, p2);
}
function needle(g: Gfx, x: f32, s: f32): void {
    let half = (y: f32): f32 => 1.0 + 12.5 * Mathf.pow(Mathf.max(0, 1 - y / 78), 2.3);
    for (let k = 0; k < 13; k++) {
        let y0 = 6 * <f32>k, y1 = y0 + 6, a = half(y0), c = half(y1), col: u32 = k % 4 == 3 ? 0xFFF6EC : 0xFF5A2A, th = 1.25 - 0.055 * <f32>k;
        for (let e = -1; e <= 1; e += 2) for (let q = -1; q <= 1; q += 2) { let r = Mathf.atan2(a - c, 6); big(g, BOX, x, s, 0 + <f32>e * (a + c) / 2, (y0 + y1) / 2, s + <f32>q * (a + c) / 2, th, 6.3, th, col, 0, M_PAINT, 1, 0, <f32>q * r, <f32>e * r); }
        for (let e = -1; e <= 1; e += 2) { big(g, BOX, x, s, 0, y1, s + <f32>e * c, 2 * c, 0.4, 0.4, col, 0, M_PAINT); big(g, BOX, x, s, 0 + <f32>e * c, y1, s, 0.4, 0.4, 2 * c, col, 0, M_PAINT);
            for (let q = -1; q <= 1; q += 2) { let l = Mathf.sqrt((a + c) * (a + c) + 36), r = Mathf.atan2(a + c, 6) * <f32>q; big(g, BOX, x, s, 0, (y0 + y1) / 2, s + <f32>e * (a + c) / 2, 0.28, l, 0.28, col, 0, M_PAINT, 1, 0, 0, r); big(g, BOX, x, s, 0 + <f32>e * (a + c) / 2, (y0 + y1) / 2, s, 0.28, l, 0.28, col, 0, M_PAINT, 1, 0, r); } }
        if (k % 2 == 1) for (let e = 0; e < 4; e++) big(g, SPHERE, x, s, 0 + (e % 2 == 0 ? -c : c) as f32, y1, s + (e < 2 ? -c : c) as f32, 0.9, 0.9, 0.9, 0xFFE6C0, 0xFFA040, M_LAMP, 1, 0, 0, 0, 1);
    }
    for (let k = 0; k < 2; k++) { let y: f32 = k == 0 ? 36 : 61, w: f32 = k == 0 ? 12 : 6; big(g, BOX, x, s, 0, y, s, w, 3.6, w, 0xF4F1EA, 0x3A5A80, M_TOWER, 1, 0, 0, 0, 1, 5); big(g, BOX, x, s, 0, y + 2, s, w + 0.8, 0.5, w + 0.8, 0xFFF6EC, 0, M_PAINT); }
    big(g, CYL, x, s, 0, 88, s, 1.4, 22, 1.4, 0xFF5A2A, 0, M_PAINT, 0.3); big(g, SPHERE, x, s, 0, 99.5, s, 1.3, 1.3, 1.3, 0xFF4A3A, 0xFF3A2A, M_LAMP, 1, 0, 0, 0, 1);
}
function buildCity(g: Gfx): void {
    for (let c = 0; c < CHUNKS; c++) {
        g.mark(c);
        let s0 = <f32>c * 20, cross_ = c % 6 == 5, park = c % 18 == 7 ? -1 : (c % 18 == 15 ? 1 : 0);
        for (let e = -1; e <= 1; e += 2) {
            let f = <f32>e, n = c * 7 + (e > 0 ? 0 : 3);
            if (cross_) {
                // a side street: its lights, a cab waiting in it, and a tower at the end
                signals(g, f * 7.0, s0 + (e > 0 ? 2.2 : 17.8) as f32, -f); 
                // the first three wait at the line, two more drive off (cars() in toon.wgsl lights the road round them)
                let n0 = c / 6 * 2 + (e > 0 ? 0 : 1); for (let k = 0; k < 3; k++) cab(g, f * (12.3 + 5.4 * <f32>k), s0 + 10 - f * 2.0, PI / 2 * f, (n0 + k) % 3, n0 + k * 2);
                for (let k = 0; k < 2; k++) cab(g, f * (15.0 + 7.5 * <f32>k), s0 + 10 + f * 2.0, -PI / 2 * f, (n0 + 1 + k) % 3, n0 + 3 + k);
                vending(g, f * 11.2, s0 + 17, -f, c + 1); // not on the near side, where it would hide the cars
                if (e < 0 || c != 11) hang(g, BOX, f * 56, 26, s0 + 10, 14, 60, 18, SKIN[n % 8], GLASS[n % 4], M_TOWER, 1, 0, 0, 0, <f32>(n % 2), <f32>n);
                continue;
            }
            if (park == e) {
                // a small shrine garden
                torii(g, f * 14.5, s0 + 10, 0.62, 2.6); for (let k = 0; k < 5; k++) blossom(g, f * (k % 2 == 0 ? 11.4 : 17.5) as f32, s0 + 1.5 + 4.2 * <f32>k, rnd(5.5, 7), 2);
                put(g, BOX, f * 21, 1.7, s0 + 10, 5, 3.4, 6.5, 0xE4D8C0, 0, M_WOOD); for (let q = -1; q <= 1; q += 2) put(g, BOX, f * 21, 4.1, s0 + 10 + <f32>q * 2.0, 6.6, 0.3, 4.8, 0x35505E, 0, M_TILE, 1, 0, <f32>q * 0.5);
                for (let k = 0; k < 2; k++) { let q = s0 + 6.4 + 7.2 * <f32>k; stand(q, f * 10.6, 0.35, 1.8, 5); put(g, BOX, f * 10.6, 0.7, q, 0.35, 1.4, 0.35, 0xB8BEC6, 0, M_STONE); put(g, BOX, f * 10.6, 1.55, q, 0.55, 0.45, 0.55, 0xFFF6DE, 0xFFD890, M_LAMP, 1, 0, 0, 0, 1); put(g, CONE, f * 10.6, 1.95, q, 1.0, 0.4, 1.0, 0x8A929E, 0, 0, 1, PI / 4); }
                continue;
            }
            // lower on the side the sun comes from
            // and where the road bends away from the great tower, so that it stands over the roofs ahead
            let view = e > 0 && c > 7 && c < 16, sunny = e < 0;
            for (let k = 0; k < 2; k++) { let h: f32 = view ? 11 + 2 * <f32>((n + k) % 3) : (sunny && (c % 6 != 0 || k > 0) ? 13 : 25) + <f32>((n * 5 + k * 11) % 5) * (sunny ? 4.5 : 8.5); tower_(g, f, s0 + 5 + 10 * <f32>k, 9.7, h, n + k * 5, c % 6 == 0 && k == 0 && !view); }
            // behind them higher ones, and higher again
            if (!view) hang(g, BOX, f * 36, 24 + 6 * <f32>(n % 4), s0 + 6, 15, 58 + 12 * <f32>(n % 4), 13, SKIN[(n + 3) % 8], GLASS[(n + 1) % 4], M_TOWER, 1, 0, 0, 0, <f32>((n + 1) % 3), <f32>(n % 89));
            if (c % 2 == 0 && !view) { let h = 90 + 22 * <f32>(n % 3); hang(g, BOX, f * 74, h / 2 - 8, s0 + 10, 22, h, 20, SKIN[(n + 5) % 8], GLASS[n % 4], M_TOWER, 1, 0, 0, 0, <f32>(n % 2), <f32>(n % 83)); hang(g, SPHERE, f * 65, h - 7, s0 + 2, 1.2, 1.2, 1.2, 0xFF4A3A, 0xFF3A2A, M_LAMP, 1, 0, 0, 0, 1); }
            if (n % 3 == 1) vending(g, f * 10.15, s0 + 10, -f, n); else if (n % 3 == 0) bin(g, f * 10.1, s0 + 10.2);
            if (c % 2 == (e > 0 ? 0 : 1)) blossom(g, f * 7.7, s0 + 4.5, rnd(5.2, 6.2), 2); else planter(g, f * 7.5, s0 + 13, 2.2);
        }
        if (c % 2 == 1) for (let e = -1; e <= 1; e += 2) if (!cross_) mast(g, <f32>e * 7.3, s0, <f32>-e);
        if (c % 18 == 10) railway(g, s0 + 12);
        if (c == 13) needle(g, 76, s0 + 12);
        if (c % 27 == 2) torii(g, 0, s0 + 16, 1.18, 7.4);
    }
    g.mark(CHUNKS);
}
// ---- the pass ------------------------------------------------------------------------------------
// a mountain pine: a bare trunk and flat shelves of needles
function pine(g: Gfx, x: f32, s: f32, h: f32): void { pineAt(g, x, 0, s, h); }
function pineAt(g: Gfx, x: f32, y0: f32, s: f32, h: f32): void {
    let l = rnd(-0.06, 0.06), a = rnd(0, TAU);
    put(g, CYL, x, y0 + h * 0.46, s, h * 0.045, h * 0.96, h * 0.045, 0x6E4632, 0x3E2C28, M_BARK, 0.5, a, 0, l);
    for (let k = 0; k < 5; k++) {
        let q = a + <f32>k * 2.4, z = h * (0.36 - 0.052 * <f32>k), y = h * (0.42 + 0.14 * <f32>k);
        put(g, CROWN, x + Mathf.cos(q) * z * 0.22 - l * y, y0 + y, s + Mathf.sin(q) * z * 0.22, z, h * 0.13, z, 0x3F6E3C, 0x18382C, M_CROWN, 1, q, 0, 0, q, 0.02);
    }
}
const WOOD: Array<u32> = [0x5C8F3C, 0x47793A, 0x6E9A40, 0x3C6C3C];
function shrub(g: Gfx, x: f32, s: f32, z: f32, n: i32): void {
    const top: Array<u32> = [0x629A3A, 0x4A823A, 0x759F3E, 0x3F7440], low: Array<u32> = [0x24562F, 0x1B4530, 0x2F6434, 0x173B2C];
    put(g, CROWN, x, z * 0.28, s, z * 1.2, z, z * 1.15, top[n % 4], low[n % 4], M_CROWN, 1, rnd(0, 6), 0, 0, rnd(0, 6), 0.02);
}
// the road goes under the rock
function bridge(g: Gfx, s: f32): void {
    for (let r = 0; r < 3; r++) for (let k = 0; k < 6; k++) {
        let x = -9.5 + 4.0 * <f32>k, y: f32 = 11.6 - 0.10 * (x - 1) * (x - 1) * 0.35;
        hang(g, CROWN, x, y + rnd(-0.3, 0.6), s + (<f32>r - 1) * 3.4, 6.4, rnd(5.0, 6.4), 5.6, 0x86685A, 0x5C5A66, M_ROCK, 1, rnd(0, 6), rnd(-0.1, 0.1), 0, 0, 1);
    }
    for (let r = 0; r < 3; r++) for (let k = 0; k < 4; k++) hang(g, CROWN, 11.6 + rnd(-0.3, 0.5), 7 - 5.2 * <f32>k, s + (<f32>r - 1) * 3.2, 6.6, 8.0, 5.6, 0x7C6058, 0x565663, M_ROCK, 1, rnd(0, 6), 0, 0, 0, 1);
    for (let k = 0; k < 9; k++) hang(g, CROWN, rnd(-7, 10), 14.6 + rnd(-0.4, 0.5), s + rnd(-4, 4), rnd(2, 3.6), rnd(1.6, 2.6), rnd(2, 3.4), 0x6FA83C, 0x24562F, M_CROWN, 1, rnd(0, 6), 0, 0, rnd(0, 6), 0.02);
}
// Five metres of tunnel: a vault of eight slabs on two walls, a rib round it, a line of paint along it. mouth: the ring of stones at its end
function vaulted(g: Gfx, s: f32, z: f32, mouth: bool): void {
    let n = 10, px: f32 = 6.95, py: f32 = -0.3;
    for (let k = 1; k <= n; k++) {
        let q = <f32>(k - 1) / <f32>(n - 2) * PI, x = k == n ? -6.95 as f32 : 6.95 * Mathf.cos(q), y = k == n ? -0.3 as f32 : 3.2 + 4.1 * Mathf.sin(q);
        let dx = x - px, dy = y - py, l = Mathf.sqrt(dx * dx + dy * dy), nx = dy / l, ny = -dx / l, a = Mathf.atan2(dy, dx) as f32, mx = (x + px) / 2, my = (y + py) / 2;
        if (mouth) hang(g, BOX, mx + nx * 0.35, my + ny * 0.35, s, l + 0.24, 1.15, 1.3, k % 2 == 0 ? 0xD9C7AC : 0xBCA78E, 0, 0, 1, 0, 0, a);
        else {
            hang(g, BOX, mx + nx * 0.28, my + ny * 0.28, s, l + 0.16, 0.56, z + 0.06, k == 1 || k == n ? 0xCFC4B4 : (k % 2 == 0 ? 0xA3968A : 0x978A80), 0, 0, 1, 0, 0, a);
            hang(g, BOX, mx + nx * 0.02, my + ny * 0.02, s, l + 0.06, 0.26, 0.42, 0x7E7470, 0, 0, 1, 0, 0, a);
        }
        px = x; py = y;
    }
    if (mouth) return;
    for (let e = -1; e <= 1; e += 2) {
        let f = <f32>e;
        hang(g, BOX, f * 6.89, 1.15, s, 0.06, 0.26, z + 0.02, 0xFF6A3C, 0, M_PAINT); hang(g, BOX, f * 6.55, 0.10, s, 0.62, 0.24, z + 0.02, 0xE4DDD0);
        hang(g, BOX, f * 6.84, 0.72, s, 0.05, 0.10, 0.22, 0xFFC04A, 0xFFD070, M_LAMP, 1, 0, 0, 0, 0.8);
    }
}
// the mountain over a tunnel: rock heaped from cliff to cliff, a face of it round each mouth, and a wood on top
function mountain(g: Gfx, s: f32): void {
    let red = 0x7C6058, grey = 0x5C5E6A;
    for (let j = -8; j <= 8; j++) {
        let end = Mathf.abs(<f32>j) > 7.5, at = s + <f32>j * 4.1;
        for (let k = -2; k <= 2; k++) {
            let c = (j * 3 + k + 60) % 5 < 2 ? red : grey;
            hang(g, CROWN, <f32>k * 4.7 + rnd(-0.5, 0.5), 12.6 + rnd(-0.2, 0.8) - 0.25 * <f32>(k * k), at, 7, rnd(7, 8), 6.4, c, 0x46424E, M_ROCK, 1, rnd(0, 6), rnd(-0.1, 0.1), 0, 0, 1);
            if (k != 2 && k != -2 || !end) hang(g, CROWN, <f32>k * 4.9, 17.6 + rnd(-0.4, 1.2) - 0.5 * <f32>(k * k), at, 7.2, rnd(6, 8), 6.6, (j + k + 60) % 4 == 0 ? red : grey, 0x4C6A3A, M_ROCK, 1, rnd(0, 6), rnd(-0.1, 0.1), 0, 0, 1);
        }
        if (end) for (let e = -1; e <= 1; e += 2) for (let q = 0; q < 3; q++) hang(g, CROWN, <f32>e * (10.7 + 0.5 * <f32>q), 1.2 + 4.2 * <f32>q, at, 5.0, 6.4, 5.4, q == 1 ? red : grey, 0x46424E, M_ROCK, 1, rnd(0, 6), 0, 0, 0, 1);
        for (let k = 0; k < 4; k++) { let z = rnd(1.8, 3.8), c = (k + j + 40) % 4; hang(g, CROWN, rnd(-11, 11), 20.4 + rnd(-0.6, 0.8), at + rnd(-2, 2), z * 1.2, z, z * 1.1, WOOD[c], 0x1F4A2C, M_CROWN, 1, rnd(0, 6), 0, 0, rnd(0, 6), 0.02); }
        if (j % 2 == 0) { let x = rnd(-9, 9); pineAt(g, x, 20 - gnd(x, at), at, rnd(6, 9)); }
        if (end) for (let k = 0; k < 7; k++) { let z = rnd(0.9, 1.9), x = rnd(-9, 9); hang(g, CROWN, x, 9.6 - 0.02 * x * x + rnd(0, 5), at + iff(j > 0, 3.2, -3.2), z * 1.3, z, z, WOOD[k % 4], 0x1F4A2C, M_CROWN, 1, rnd(0, 6), 0, 0, rnd(0, 6), 0.02); }
    }
}
// a road on arches over the road: two tall piers, three spans, a parapet
function viaduct(g: Gfx, s: f32): void {
    let pale = 0xCDB79A, dark = 0xA38B74;
    for (let e = -1; e <= 1; e += 2) for (let q = 0; q < 2; q++) {
        let x = <f32>e * (9.4 + 17 * <f32>q);
        for (let k = 0; k < 9; k++) hang(g, BOX, x, -1.2 + 1.12 * <f32>k, s, 2.5 - 0.04 * <f32>k, 1.08, 4.6, (k + q) % 2 == 0 ? pale : 0xC0A98C);
        hang(g, BOX, x, 8.5, s, 3.0, 0.34, 5.0, dark);
    }
    // the arches, stone by stone
    for (let q = -1; q <= 1; q++) {
        let half: f32 = q == 0 ? 8.1 : 7.2, cx = <f32>q * 17.9, up: f32 = 3.4;
        for (let k = 0; k < 13; k++) {
            let a = (<f32>k + 0.5) / 13 * PI, x = half * Mathf.cos(a), y = up * Mathf.sin(a), t = Mathf.atan2(up * Mathf.cos(a), -half * Mathf.sin(a)) as f32;
            hang(g, BOX, cx + x * 1.05, 8.6 + y + 0.3, s, half * 0.262, 0.95, 4.9, k % 2 == 0 ? 0xE0CDB2 : 0xC4AE92, 0, 0, 1, 0, 0, t);
            let top: f32 = 12.9, h = top - (8.9 + y); if (h > 0.5) hang(g, BOX, cx + x * 1.05, top - h / 2 + 0.2, s, half * 0.25, h, 4.4, (k + q + 5) % 3 == 0 ? 0xB9A287 : 0xC8B296);
        }
    }
    hang(g, BOX, 0, 13.25, s, 74, 0.42, 5.6, dark);
    for (let e = -1; e <= 1; e += 2) { hang(g, BOX, 0, 13.85, s + <f32>e * 2.5, 74, 0.80, 0.34, pale); hang(g, BOX, 0, 14.32, s + <f32>e * 2.5, 74, 0.16, 0.50, 0xE8D8BE); }
    for (let k = 0; k < 12; k++) { let z = rnd(0.7, 1.5); hang(g, CROWN, rnd(-26, 26), 12.7 + rnd(-0.8, 0.4), s - 2.5, z * 1.3, z * 1.6, z * 0.5, WOOD[k % 4], 0x1F4A2C, M_CROWN, 1, 0, 0, 0, rnd(0, 6), 0.02); }
}
function buildPass(g: Gfx): void {
    for (let c = 0; c < CHUNKS; c++) {
        g.mark(c);
        let s0 = <f32>c * 20, wd = wooded(s0 + 10), hole = off(s0 + 10, TUNNELS);
        for (let e = -1; e <= 1; e += 2) {
            // the woods: trees of every kind right down to the road, undergrowth, grass and flowers
            let f = <f32>e, much = wd * wd; if (wd < 0.04) break;
            for (let k = 0; k < 6; k++) if (rnd(0, 1) < much) { let x = f * (8.6 + 1.1 * <f32>k + rnd(0, 1.4)), s = s0 + 3.3 * <f32>k + rnd(0, 3); let q = (c * 3 + k + e + 1) % 4; if (q == 0) lone(g, x, s, rnd(7, 10)); else if (q == 1) oak(g, x, s, rnd(7, 10)); else pine(g, x, s, rnd(9, 14)); }
            for (let k = 0; k < 12; k++) if (rnd(0, 1) < much) { let x = f * rnd(15, 42), s = s0 + rnd(0, 20); if (k % 3 == 0) oak(g, x, s, rnd(8, 12)); else pine(g, x, s, rnd(10, 16)); }
            for (let k = 0; k < 9; k++) if (rnd(0, 1) < much) shrub(g, f * rnd(7.9, 12), s0 + rnd(0, 20), rnd(0.6, 1.7), k + c);
            for (let k = 0; k < 130; k++) { let t = rnd(0, 1); t = 0.3 + 8 * t * Mathf.sqrt(t); if (e < 0 && t < 2 || rnd(0, 1) > wd) continue; blades(g, LAWN, f * (6.4 + t), s0 + rnd(0, 20), rnd(0.95, 1.5), rnd(0.14, 0.30), 0.05, 1); }
            for (let k = 0; k < 60; k++) { if (rnd(0, 1) > wd) continue; let z = rnd(0.45, 0.95); blades(g, TUFT, f * (6.8 + 7 * rnd(0, 1)), s0 + rnd(0, 20), z * 1.15, z, 0.10, 0); }
            for (let k = 0; k < 16; k++) { if (rnd(0, 1) > much) continue; let z = rnd(0.10, 0.16); put(g, STARM, f * rnd(7, 10.5), rnd(0.26, 0.42), s0 + <f32><i32>(k / 5) * 6 + rnd(0, 3), z, z, z, k % 3 == 0 ? 0xFFD84A : 0xFFFFFF, 0, 0, 1, rnd(0, 6), -PI / 2 + 0.4); }
            if (wd > 0.5) for (let k = 0; k < 2; k++) { let s = s0 + 5 + 10 * <f32>k; put(g, BOX, f * 6.35, 0.45, s, 0.13, 0.95, 0.09, 0xF6F4EC); put(g, BOX, f * 6.35, 0.74, s - 0.05, 0.09, 0.16, 0.03, 0xFF5A3C, 0xFF7A4A, M_LAMP, 1, 0, 0, 0, 0.7); }
        }
        for (let k = 0; k < 4; k++) {
            let s = s0 + 2.5 + 5 * <f32>k; if (off(s, TUNNELS) > 35.5) continue;
            vaulted(g, s, 5, false);
            if (k % 2 == 0) { let y: f32 = 7.05; hang(g, BOX, 0, y, s0 + 10 * <f32><i32>(k / 2), 1.9, 0.12, 0.50, 0xFFF2D0, 0xFFD890, M_LAMP, 1, 0, 0, 0, 1); }
        }
        for (let k = 0; k < 2; k++) { let m = TUNNELS[k]; if (m >= s0 && m < s0 + 20) mountain(g, m); for (let e = -1; e <= 1; e += 2) { let s = m + <f32>e * 35.6; if (s >= s0 && s < s0 + 20) vaulted(g, s, 1, true); } }
        if (c == 6 || c == 34) viaduct(g, s0 + 12);
        // the parapet: rough stone with a pale coping, and the steel rail in front of it
        for (let k = 0; k < 8; k++) {
            let s = s0 + 1.25 + 2.5 * <f32>k, m = rnd(-0.03, 0.03); if (wooded(s) > 0.55 || off(s, TUNNELS) < 36.4) continue;
            put(g, BOX, 6.62, 0.36, s, 0.42, 0.86, 2.52, k % 2 == 0 ? 0x9A7F6C : 0x8C7262, 0, 0);
            for (let j = 0; j < 2; j++) put(g, BOX, 6.40, 0.22 + 0.34 * <f32>j, s - 0.62 + 1.24 * <f32>((j + k) % 2) + m, 0.05, 0.27, rnd(0.8, 1.1), j == 0 ? 0xAA8E78 : 0x7F6A60, 0, 0);
            put(g, BOX, 6.62, 0.83, s, 0.56, 0.11, 2.52, 0xD8C4A8, 0, 0);
            put(g, BOX, 6.20, 0.36, s, 0.09, 0.80, 0.12, 0x6C7680, 0, M_PAINT);
            put(g, BOX, 6.13, 0.66, s, 0.05, 0.13, 2.52, 0xD6DEE4, 0, M_PAINT); put(g, BOX, 6.13, 0.50, s, 0.05, 0.10, 2.52, 0xAEB9C2, 0, M_PAINT);
            if (k % 4 == 1) put(g, BOX, 6.10, 0.58, s, 0.04, 0.09, 0.14, 0xFF5A3C, 0xFF7A4A, M_LAMP, 1, 0, 0, 0, 0.7);
        }
        // the cliff's foot: what has come down, and rock that stands out of the wall
        if (hole > 40) for (let k = 0; k < 7; k++) rock(g, -rnd(7.3, 8.4), s0 + rnd(0, 20), rnd(0.16, 0.62));
        for (let k = 0; k < 5; k++) {
            let s = s0 + 4 * <f32>k + rnd(0, 2.5), x = -rnd(10.6, 13.2), red = rnd(0, 1) < 0.5; if (wd > 0.3 || hole < 40) continue;
            hang(g, CROWN, x, gnd(x, s) * rnd(0.35, 0.95), s, rnd(3.6, 5.4), rnd(6, 13), rnd(3.4, 6), red ? 0x8A6352 : 0x646674, red ? 0x5A4A4C : 0x3E4250, M_ROCK, 1, rnd(0, 6), rnd(-0.08, 0.08), rnd(-0.10, 0.10), 0, 1);
        }
        // whatever can hold on to it
        if (wd < 0.3 && hole > 40) for (let k = 0; k < 9; k++) shrub(g, -rnd(9.6, 13.4), s0 + rnd(0, 20), rnd(0.8, 2.1), k + c);
        for (let k = 0; k < 7; k++) shrub(g, -rnd(14.6, 17.5), s0 + rnd(0, 20), rnd(1.8, 3.6), k + c);
        for (let k = 0; k < 3; k++) pine(g, -rnd(14.8, 17), s0 + rnd(0, 20), rnd(7, 11));
        for (let k = 0; k < 3; k++) pine(g, -rnd(21, 30), s0 + rnd(0, 20), rnd(9, 13));
        // grass along the foot
        if (hole > 40) for (let k = 0; k < 70; k++) { let t = rnd(0, 1); blades(g, LAWN, -(6.4 + 1.9 * t), s0 + rnd(0, 20), rnd(0.9, 1.4), rnd(0.14, 0.28), 0.05, 1); }
        if (hole > 40) for (let k = 0; k < 34; k++) { let z = rnd(0.40, 0.85); blades(g, TUFT, -(6.7 + 1.8 * rnd(0, 1)), s0 + rnd(0, 20), z * 1.15, z, 0.10, 0); }
        // over the wall: bushes that look in, and the tops of the woods going down
        for (let k = 0; k < 7; k++) if (rnd(0, 1) < 0.72 && wd < 0.4 && hole > 46) shrub(g, rnd(8.3, 9.6), s0 + rnd(0, 20), rnd(2.4, 3.6), k + c * 3);
        if (wd < 0.4 && hole > 50) for (let k = 0; k < 9; k++) { let x = rnd(11, 24), s = s0 + rnd(0, 20), z = rnd(4.2, 6.4); put(g, CROWN, x, z * 0.40, s, z, z * 0.95, z, WOOD[(k + c) % 4], 0x1B4230, M_CROWN, 1, rnd(0, 6), 0, 0, rnd(0, 6), 0.03); }
        if (wd < 0.6) for (let k = 0; k < 10; k++) { let x = rnd(24, 75), s = s0 + rnd(0, 20), z = rnd(6.5, 10); put(g, CROWN, x, z * 0.36, s, z, z * 0.85, z, k % 3 == 0 ? 0x7FA63C : 0x4C8240, 0x173C2E, M_CROWN, 1, rnd(0, 6), 0, 0, rnd(0, 6), 0.03); }
        if (c % 2 == 0) for (let k = 0; k < 2; k++) pine(g, rnd(10, 20), s0 + rnd(0, 20), rnd(10, 14));
        // a lamp on the parapet every other piece, matching lamps() in toon.wgsl
        if (c % 2 == 0 && off(s0 + 20, TUNNELS) > 38) {
            put(g, CYL, 6.95, 2.9, s0 + 20, 0.13, 5.4, 0.13, 0x3C4A44); put(g, BOX, 6.68, 5.45, s0 + 20, 0.70, 0.09, 0.13, 0x3C4A44);
            put(g, SPHERE, 6.4, 5.32, s0 + 20, 0.46, 0.28, 0.46, 0xFFF6DE, 0xFFD890, M_LAMP, 1, 0, 0, 0, 1);
        }
        if (c == 12 || c == 38) bridge(g, s0 + 10);
        let cv = curve(s0 + 40);
        if (Mathf.abs(cv) > 0.0120 && c % 2 == 0 && hole > 48) sign(g, -7.1, s0 + 3, cv > 0 ? 1 : -1);
        if (c % 11 == 6 && wd < 0.1) balloon(g, rnd(90, 150), rnd(8, 30), s0, GOODS[c % 7]);
    }
    g.mark(CHUNKS);
}
export function buildForest(g: Gfx): void {
    along(0);
    if (PLACE == 1) { buildTown(g); return; }
    if (PLACE == 4) { buildWays(g); return; }
    if (PLACE == 2) { buildCity(g); return; }
    if (PLACE == 3) { buildPass(g); return; }
    let bloom: Array<u32> = [0xFFFFFF, 0xFFD84A, 0xF28BC0, 0x9A8BF2];
    for (let c = 0; c < CHUNKS; c++) {
        g.mark(c);
        let s0 = <f32>c * 20;
        // town or country, one or the other for the whole piece
        let city = pave(s0) > 0.5 && pave(s0 + 20) > 0.5;
        if (city) front(g, c, s0);
        for (let e = -1; e <= 1; e += 2) {
            let f = <f32>e;
            // a few dark trees, far apart
            if (!city) for (let k = 0; k < 4; k++) {
                let s = s0 + rnd(0, 20), t: f32 = k == 0 ? rnd(4.5, 8) : rnd(30, 95);
                if (e < 0 && lake(s) > 0.05 || e > 0 && rocky(s) > 0.05 && t < 30) continue;
                if (k == 0 && (c + e) % 3 != 0) continue;
                if (k % 2 == 0) lone(g, f * (6.6 + t), s, rnd(6, 9.5)); else oak(g, f * (6.6 + t), s, rnd(6.5, 9.5));
            }
            // The grass: a lawn of short blades, clumps standing in it, and tall stalks gone to seed. Green by the
            // woods, bleached to gold in the open country, and never one colour for more than a few steps.
            if (!city) for (let k = 0; k < 160; k++) {
                let s = s0 + rnd(0, 20), t = rnd(0, 1); t = 0.45 + 9.5 * t * Mathf.sqrt(t);
                let z = rnd(0.95, 1.5), h = rnd(0.13, 0.24) + 0.05 * Mathf.min(t, 3);
                if (e < 0 && lake(s) > 0.2 && t > 8.5) continue;
                blades(g, LAWN, f * (6.5 + t), s, z, h, 0.05, 1);
            }
            if (!city) for (let k = 0; k < 120; k++) {
                let s = s0 + rnd(0, 20), t = rnd(0, 1), gold = field(s); t = 0.7 + (gold > 0.3 ? 15 : 11) * t * t;
                if (gold < 0.3 && k > 84) continue;
                if (e < 0 && lake(s) > 0.2 && (t > 9 || k % 2 != 0 && gold < 0.5)) continue;
                // it grows in drifts
                if (Mathf.sin(s * 0.42 + f) + Mathf.sin(s * 0.17 + f * 2) + rnd(-0.6, 1.1) + gold * 1.6 + 0.5 < 0) continue;
                let z = rnd(0.42, 0.90) * iff(t < 1.4, 0.7, 1) * (1 + 0.35 * gold);
                blades(g, TUFT, f * (6.5 + t), s, z * 1.15, z, 0.10, 0);
            }
            if (!city) for (let k = 0; k < 60; k++) {
                let s = s0 + rnd(0, 20), t = rnd(0, 1), gold = field(s); t = 1.1 + 12 * t * t;
                if (k > 12 + 48 * gold || Mathf.sin(s * 0.31 + f * 3) + rnd(-0.6, 1) + gold < 0) continue;
                if (e < 0 && lake(s) > 0.2 && t > 9.5) continue;
                let z = rnd(0.75, 1.25);
                blades(g, SEED, f * (6.5 + t), s, z, z, 0.13, 2);
            }
            if (e > 0 && !city) for (let k = 0; k < 2; k++) bush(g, 6.6 + rnd(4.5, 8), s0 + rnd(0, 20), rnd(0.8, 1.5));
            // stones lying about in twos and threes
            if (!city) for (let k = 0; k < 2; k++) {
                let x = f * (6.6 + rnd(0.5, 8)), s = s0 + rnd(0, 20);
                for (let j = 0; j < 3; j++) rock(g, x + rnd(-0.6, 0.6), s + rnd(-0.6, 0.6), rnd(0.12, 0.42));
            }
            if (!city && c % 2 == (e > 0 ? 0 : 1)) rock(g, f * (6.6 + rnd(2.5, 9)), s0 + rnd(0, 20), rnd(0.7, 2.2));
            let many = e > 0 && meadow(s0 + 10) > 0.3 ? 26 : 9;
            let fx: f32 = 0, fs: f32 = 0;
            if (!city) for (let k = 0; k < many * 2; k++) {
                // flowers keep company with their own kind
                if (k % 6 == 0) { fx = rnd(1.0, many > 9 ? 19 : 6); fs = s0 + rnd(1, 19); }
                let z = rnd(0.09, 0.15);
                put(g, STARM, f * (6.6 + Mathf.max(0.5, fx + rnd(-0.8, 0.8))), rnd(0.24, 0.40), fs + rnd(-0.9, 0.9), z, z, z, bloom[(k / 6 + c) % 4], 0, 0, 1, rnd(0, 6), -PI / 2 + 0.4);
            }
        }
        // white posts with red eyes along the verge
        if (!city) for (let k = 0; k < 2; k++) for (let e = -1; e <= 1; e += 2) {
            let x = <f32>e * 6.35, s = s0 + 5 + <f32>k * 10; stand(s, x, 0.08, 0.9, 10);
            put(g, BOX, x, 0.45, s, 0.13, 0.95, 0.09, 0xF6F4EC);
            put(g, BOX, x, 0.74, s - 0.05, 0.09, 0.16, 0.03, 0xFF5A3C, 0xFF7A4A, M_LAMP, 1, 0, 0, 0, 0.7);
        }
        // a lamp every other piece, matching lamps() in toon.wgsl
        if (c % 2 == 0 && !city) {
            stand(s0 + 20, 7.4, 0.12, 5, 1); put(g, CYL, 7.4, 2.7, s0 + 20, 0.13, 5.6, 0.13, 0x3C4A44);
            put(g, BOX, 6.9, 5.45, s0 + 20, 1.2, 0.09, 0.13, 0x3C4A44);
            put(g, SPHERE, 6.4, 5.32, s0 + 20, 0.46, 0.28, 0.46, 0xFFF6DE, 0xFFD890, M_LAMP, 1, 0, 0, 0, 1);
        }
        // a rail beside the lake
        if (!city && lake(s0 + 10) > 0.4 && field(s0 + 10) < 0.5) {
            for (let k = 0; k < 5; k++) put(g, BOX, -7.0, 0.42, s0 + 2 + <f32>k * 4, 0.16, 1.1, 0.16, 0x9C6B42, 0, M_WOOD);
            for (let k = 0; k < 5; k++) for (let h = 0; h < 2; h++) {
                b.reset(); b.x = -6.98; b.y = 0.45 + 0.42 * <f32>h; b.z = -(s0 + 4 * <f32>k + 2);
                g.still[BOX].add(b, 0.08, 0.15, 4.1, 0xB98253, 0, M_WOOD, 1, 0, 0);
            }
        }
        // poles down the left, wires between them
        if (c % 2 == 0 && !city && pave(s0 + 40) < 0.5 && rocky(s0) < 0.3 && rocky(s0 + 40) < 0.3) {
            let x: f32 = -9.4, y = gnd(x, s0), y2 = gnd(x, s0 + 40);
            put(g, CYL, x, 4.4, s0, 0.24, 9.4, 0.24, 0x6B4A36, 0x3B2A26, M_BARK, 0.75);
            put(g, BOX, x, 8.4, s0, 2.3, 0.16, 0.16, 0x5B4030, 0, M_WOOD);
            for (let h = -1; h <= 1; h++) { put(g, CYL, x + <f32>h * 0.95, 8.6, s0, 0.09, 0.26, 0.09, 0xDDE6E4); wire(g, x + <f32>h * 0.95, s0, y + 8.72, s0 + 40, y2 + 8.72); }
        }
        // one stretch of cliffs on the right
        for (let k = 0; k < 7; k++) {
            let s = s0 + <f32>k * 2.9 + rnd(-1, 1), q = rocky(s);
            if (q < 0.35) continue;
            let h = rnd(6, 10) * q;
            cliff(g, 13.4 + rnd(0, 2), s, rnd(5, 7), h);
            cliff(g, 19 + rnd(0, 3), s, rnd(8, 11), h * 1.7);
        }
        // The town: a row of houses along the road in their gardens, more above them on the hill
        let town = rocky(s0 + 10) < 0.02 && meadow(s0 + 10) < 0.5;
        for (let e = -1; e <= 1; e += 2) {
            let f = <f32>e, n = c * 5 + (e > 0 ? 0 : 3);
            if (e < 0 && (lake(s0) > 0.02 || lake(s0 + 20) > 0.02)) continue;
            if (!city && (e < 0 || town)) {
                if (c % 5 != 2) { house(g, f * rnd(20.0, 21.5), s0 + 10, -f, rnd(8.5, 10.5), 7.0, n % 3 != 0, n, true); pickets(g, f * 12.6, s0 + 1.5, s0 + 8.4); pickets(g, f * 12.6, s0 + 11.6, s0 + 18.5); }
                else palm(g, f * 14, s0 + 10, rnd(6.5, 8.5));
                palm(g, f * rnd(11.0, 12.0), s0 + 0.4, rnd(5.5, 8));
            }
            if (e > 0 && rocky(s0 + 10) > 0.02) continue;
            // the old town climbs the hill, one roof looking over the next
            for (let r = 0; r < 5; r++) for (let k = 0; k < 2; k++) {
                if ((c * 3 + r * 5 + k) % 11 == 0) { oak(g, f * (33 + 11.5 * <f32>r), s0 + 5 + 10 * <f32>k, rnd(6, 8)); continue; }
                cube(g, f * (33 + 11.5 * <f32>r + rnd(-1.8, 1.8)), s0 + 5 + 10 * <f32>k + 4.6 * <f32>(r % 2) + rnd(-0.6, 0.6), -f, rnd(6.6, 9.0), n + r * 3 + k * 7 + 1);
            }
        }
        // the beach and what is left lying on it
        if (lake(s0) > 0.98 && lake(s0 + 20) > 0.98) {
            if (c % 2 == 0) palm(g, -rnd(16.5, 19), s0 + rnd(2, 18), rnd(6, 9));
            for (let k = 0; k < 2; k++) parasol(g, -rnd(22, 28), s0 + 4 + 10 * <f32>k + rnd(-1.5, 1.5), DOORS[(c + k * 2) % 4]);
            if (c % 7 == 3) for (let k = 0; k < 6; k++) hut(g, -20.4, s0 + 1.8 + 3.0 * <f32>k, c + k);
            if (c % 8 == 1) tower(g, -25, s0 + 10);
            if (c % 5 == 0) boat(g, -29, s0 + rnd(4, 16), 0, DOORS[c % 4], false);
            if (c % 4 == 1) { let x = -rnd(75, 210), s = s0 + 10; boat(g, x, s, -hill(s) - gnd(x, s), DOORS[(c / 4) % 4], true); }
            if (c == 6 || c == 41) pier(g, s0 + 10);
            if (c == 6) bigwheel(g, -92, s0 + 10);
            if (c == 24 || c == 29 || c == 30) for (let k = 0; k < 3; k++) { let x = -rnd(45, 80), s = s0 + rnd(0, 20), z = rnd(9, 15); hang(g, CROWN, x, -hill(s) + z * 0.35, s, z, z * 1.7, z, 0xE3A163, 0xA8693F, M_ROCK, 1, rnd(0, 6), 0, rnd(-0.1, 0.1), 0, 1); }
            if (c == 18) lighthouse(g, -150, s0 + 10);
            for (let k = 0; k < 2; k++) if (rnd(0, 1) < 0.4) rock(g, -rnd(24, 40), s0 + rnd(0, 20), rnd(0.8, 2.4));
        }
        if (c == 27) arch(g, s0 + 13);
        if (c % 9 == 4) balloon(g, <f32>(c % 2 == 0 ? -1 : 1) * rnd(55, 130), rnd(38, 56), s0, GOODS[c % 7]);
        let cv = curve(s0 + 45);
        if (Mathf.abs(cv) > 0.0120 && c % 2 == 0) sign(g, 7.6, s0 + 3, cv > 0 ? 1 : -1);
    }
    g.mark(CHUNKS);
}

// ---- the hours -----------------------------------------------------------------------------------
// sun direction, sun colour, sky ambient, ground ambient, fog, rim, sky top, sky horizon, disc direction
const DAY: StaticArray<f32> = [
    -0.60, 0.50, 0.12, 1.04, 0.79, 0.47, 0.37, 0.43, 0.57, 0.34, 0.30, 0.29, 0.86, 0.80, 0.74, 0.42, 0.31, 0.16,
    0.05, 0.27, 0.74, 0.86, 0.82, 0.76, -0.66, 0.36, -0.66];
const DUSK: StaticArray<f32> = [
    -0.62, 0.42, -0.24, 1.02, 0.55, 0.22, 0.40, 0.36, 0.48, 0.36, 0.25, 0.22, 0.97, 0.70, 0.46, 0.50, 0.28, 0.10,
    0.30, 0.38, 0.68, 1.00, 0.70, 0.42, -0.30, 0.17, -0.93];
const NIGHT: StaticArray<f32> = [
    0.36, 0.80, -0.20, 0.17, 0.24, 0.36, 0.17, 0.23, 0.38, 0.11, 0.14, 0.22, 0.10, 0.16, 0.27, 0.16, 0.22, 0.36,
    0.025, 0.050, 0.14, 0.14, 0.24, 0.40, 0.30, 0.34, -0.88];

const NOON: StaticArray<f32> = [
    -0.26, 0.92, 0.28, 1.10, 1.00, 0.84, 0.40, 0.48, 0.62, 0.36, 0.35, 0.31, 0.74, 0.84, 0.90, 0.28, 0.28, 0.24,
    0.03, 0.25, 0.76, 0.66, 0.83, 0.94, -0.30, 0.86, -0.42];
// t: -1 noon, the sun overhead; 0 a summer afternoon, the sun already low and gold, 1 an autumn evening, 2 night
// alley: between houses the sun has to come more along the street, or it would never reach the stones
// a shut sky: the sun is gone behind it, its light comes from everywhere and is grey, and the air is thick
export function shut(l: Look, rain: f32, snow: f32): void {
    let c = Mathf.max(rain, snow * 0.82); if (c < 0.01) return;
    let day = 1 - 0.80 * l.night, set: Array<StaticArray<f32>> = [l.skyTop, l.skyHor, l.fog];
    for (let s = 0; s < 3; s++) {
        let a = set[s], g = (a[0] * 0.30 + a[1] * 0.50 + a[2] * 0.20) * (s == 0 ? 0.95 : 0.92) as f32 * (1 - 0.10 * rain * day + 0.22 * snow * day);
        a[0] = lerp(a[0], g * 0.90, c); a[1] = lerp(a[1], g * 0.98, c); a[2] = lerp(a[2], g * 1.12, c);
    }
    let m = (l.sunCol[0] + l.sunCol[1] + l.sunCol[2]) / 3;
    for (let j = 0; j < 3; j++) {
        l.sunCol[j] = lerp(l.sunCol[j], m * (0.94 + 0.05 * <f32>j), c) * (1 - (0.66 * rain + 0.42 * snow) * lerp(1, 0.5, l.night));
        l.skyAmb[j] = lerp(l.skyAmb[j], (l.skyAmb[0] * 0.3 + l.skyAmb[1] * 0.4 + l.skyAmb[2] * 0.3) * (0.95 + 0.06 * <f32>j), c * 0.6) * (1 + (0.22 * rain + 0.30 * snow) * day);
        l.gndAmb[j] *= 1 + 0.45 * snow * day; l.rim[j] *= 1 - 0.6 * c;
    }
    l.sun[3] *= 1 - 0.45 * c; l.fog[3] *= 1 + 1.5 * rain + 1.9 * snow; l.leak *= 1 - c; l.gndAmb[3] *= 1 - c;
}
export function light(l: Look, t: f32, alley: bool): void { // in the city by day pale walls all round send light back into the shade
    let a = t < 1 ? DAY : DUSK;
    let c = t < 0 ? NOON : (t < 1 ? DUSK : NIGHT);
    let k = t < 0 ? -t : (t < 1 ? t : t - 1);
    let set: Array<StaticArray<f32>> = [l.sun, l.sunCol, l.skyAmb, l.gndAmb, l.fog, l.rim, l.skyTop, l.skyHor, l.disc];
    for (let s = 0; s < 9; s++) {
        for (let j = 0; j < 3; j++) set[s][j] = lerp(a[s * 3 + j], c[s * 3 + j], k);
    }
    // one light sinks as the other rises: the shadows fade out through the swap
    if (t > 1) {
        let from = k < 0.5 ? DUSK : NIGHT;
        for (let j = 0; j < 3; j++) {
            l.sun[j] = from[j];
            l.disc[j] = from[24 + j];
        }
        let dip = Mathf.abs(k - 0.5) * 2;
        for (let j = 0; j < 3; j++) l.sunCol[j] *= smooth(0, 0.6, dip);
        l.disc[1] -= (1 - smooth(0, 0.7, dip)) * 0.32;
    }
    if (alley) { let q = t < 0 ? 1 as f32 : 1 - clamp(t - 1, 0, 1); l.sun[0] *= 1 - 0.42 * q; l.sun[1] *= 1 + 0.25 * q; l.sun[2] += lerp(0.42, -0.45, smooth(0.2, 0.8, t)) * q; }
    if (PLACE == 2) { let q = 1 - clamp(t - 1, 0, 1); for (let j = 0; j < 3; j++) l.skyAmb[j] *= 1 + (0.42 - 0.08 * <f32>j) * q; }
    norm(l.sun);
    norm(l.disc);
    l.night = smooth(1.15, 1.7, t);
    l.gndAmb[3] = Mathf.max(0.34, smooth(0.2, 0.9, t)) * (1 - smooth(1.2, 1.9, t)); // autumn
    l.sun[3] = lerp(0.90, 0.75, l.night);
    l.fog[3] = lerp(0.0045, 0.0062, clamp(t, 0, 1));
    l.disc[3] = t > 1.5 ? 0.045 : lerp(0.05, 0.075, clamp(t, 0, 1));
    l.leak = lerp(0.24, 0.32, clamp(t, 0, 1)) * (1 - l.night);
}
function norm(v: StaticArray<f32>): void {
    let l = Mathf.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    v[0] /= l; v[1] /= l; v[2] /= l;
}
