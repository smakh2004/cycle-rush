// What lies and hangs over the road besides the plainest of it, which things() in game.as draws: two more looks for every
// rock, log and cone in each place on a fine day (weather.as has the others) and speed pads.
// b stands at the foot of the thing, square to the road.
import { Bone, PI } from "./util";
import { Gfx, M_BARK, M_CROWN, M_HOLO, M_LAMP, M_LEAF, M_PAINT, M_ROCK, M_STRIPE, M_WOOD } from "./gfx";
import { BLOB, BOX, CONE, CROWN, CYL, SPHERE } from "./mesh";
import { BUOY, Item, LOG, PAD, ROCK, World } from "./state";
import { F_GLOW, O_FACE, O_FLAT } from "./fx";
import { grade, PLACE, town, wide } from "./track";

const m = new Bone();
export function part(g: Gfx, b: Bone, mesh: i32, x: f32, y: f32, z: f32, sx: f32, sy: f32, sz: f32, c: u32, c2: u32 = 0, mat: f32 = 0, taper: f32 = 1, ry: f32 = 0, rx: f32 = 0, rz: f32 = 0, p1: f32 = 0, p2: f32 = 0): void {
    m.from(b).move(x, y, z); if (ry != 0) m.ry(ry); if (rx != 0) m.rx(rx); if (rz != 0) m.rz(rz);
    g.add(mesh, m, sx, sy, sz, c, c2, mat, taper, p1, p2);
}
export function prop(g: Gfx, w: World, i: Item, b: Bone): void {
    if (i.kind == ROCK) block(g, w, i, b); else if (i.kind == LOG) bar(g, w, i, b); else if (i.kind == BUOY) small(g, i, b);
    else if (i.kind == PAD) pad(g, w, i, b);
}
// stands in the way: ride round it
function block(g: Gfx, w: World, i: Item, b: Bone): void {
    let one = i.look == 1, t = w.time; b.ry(0.22 * Mathf.sin(i.seed * 3));
    if (PLACE == 0 && one) {
        // a castle of sand with a flag on it
        let c: u32 = 0xE8C684, d: u32 = 0xD6AE6A;
        part(g, b, BOX, 0, 0.16, 0, 1.75, 0.34, 1.30, d); part(g, b, BOX, 0, 0.46, 0, 1.30, 0.40, 0.95, c);
        for (let k = 0; k < 4; k++) { let x: f32 = k % 2 == 0 ? -0.66 : 0.66, z: f32 = k < 2 ? -0.46 : 0.46; part(g, b, CYL, x, 0.44, z, 0.42, 0.84, 0.42, c, 0, 0, 0.88); part(g, b, CONE, x, 1.00, z, 0.46, 0.34, 0.46, d); }
        part(g, b, CYL, 0, 0.92, 0, 0.52, 0.62, 0.52, c, 0, 0, 0.88); part(g, b, CONE, 0, 1.42, 0, 0.56, 0.42, 0.56, d); part(g, b, BOX, 0, 0.42, 0.49, 0.30, 0.42, 0.04, 0x8A6238);
        part(g, b, CYL, 0, 1.78, 0, 0.03, 0.50, 0.03, 0xFFF6E6); part(g, b, CONE, 0.14, 1.92, 0, 0.18, 0.28, 0.03, 0xFF5A48, 0, 0, 1, 0, 0, -PI / 2);
    } else if (PLACE == 0) {
        // a cool box, a pile of coconuts and a board stuck in the middle
        part(g, b, BOX, -0.42, 0.32, 0, 0.92, 0.60, 0.62, 0x2FA7B8, 0, M_PAINT); part(g, b, BOX, -0.42, 0.67, 0, 0.98, 0.14, 0.68, 0xFFF6E6, 0, M_PAINT); part(g, b, BOX, -0.42, 0.40, 0.32, 0.94, 0.10, 0.03, 0xFF6A4C, 0, M_PAINT);
        for (let k = 0; k < 4; k++) part(g, b, SPHERE, 0.44 + (k == 3 ? 0 : 0.17 * Mathf.cos(<f32>k * 2.1)) as f32, k == 3 ? 0.44 : 0.17, 0.10 + (k == 3 ? 0 : 0.17 * Mathf.sin(<f32>k * 2.1)) as f32, 0.34, 0.33, 0.34, 0x6B4630, 0x3F2A20, M_BARK);
        part(g, b, SPHERE, 0.30, 0.98, -0.42, 0.56, 2.10, 0.09, 0xFFC93C, 0, M_PAINT, 1, 0, 0.10, -0.12); part(g, b, BOX, 0.30, 0.98, -0.37, 0.08, 1.85, 0.05, 0xFF5A7A, 0, M_PAINT, 1, 0, 0.10, -0.12);
    } else if (town() && one) {
        // a flower seller's barrow
        part(g, b, BOX, 0, 0.62, 0, 1.55, 0.30, 0.80, 0x3F8A78, 0, M_WOOD); part(g, b, BOX, 0, 0.79, 0, 1.64, 0.07, 0.88, 0xE8D2A8, 0, M_WOOD);
        for (let e = -1; e <= 1; e += 2) { part(g, b, CYL, <f32>e * 0.84, 0.36, 0, 0.70, 0.07, 0.70, 0x8A5A34, 0x5A3826, M_WOOD, 1, 0, 0, PI / 2); part(g, b, CYL, <f32>e * 0.90, 0.36, 0, 0.16, 0.06, 0.16, 0x3A3F4A, 0, 0, 1, 0, 0, PI / 2); }
        let c: Array<u32> = [0xFF5A7A, 0xFFD23A, 0xFFFFFF, 0xB77BE6, 0xFF8A4A];
        for (let k = 0; k < 5; k++) { let x = -0.60 + 0.30 * <f32>k; part(g, b, BLOB, x, 0.98, 0, 0.34, 0.30, 0.50, 0x4F8A3C, 0x2F5E34, M_LEAF); for (let j = 0; j < 4; j++) part(g, b, SPHERE, x + 0.10 * Mathf.sin(<f32>j * 2.4), 1.10 + 0.03 * <f32>(j % 2), -0.18 + 0.12 * <f32>j, 0.12, 0.11, 0.12, c[k]); }
    } else if (town()) {
        // barrels standing, one on two
        for (let k = 0; k < 3; k++) {
            let x: f32 = k == 2 ? 0 : (<f32>k - 0.5) * 0.84, y: f32 = k == 2 ? 1.24 : 0.42;
            part(g, b, CYL, x, y, 0, 0.62, 0.82, 0.62, 0xA56B3E, 0x5A3826, M_WOOD); part(g, b, CYL, x, y, 0, 0.72, 0.44, 0.72, 0xB0764A, 0x5A3826, M_WOOD);
            for (let e = -1; e <= 1; e += 2) part(g, b, CYL, x, y + 0.27 * <f32>e, 0, 0.70, 0.06, 0.70, 0x3A3F4A);
        }
    } else if (PLACE == 2 && one) {
        // somebody's deliveries
        let c: Array<u32> = [0xD9A464, 0xC98F52, 0xE2B478, 0xD29A5A];
        for (let k = 0; k < 6; k++) {
            let x: f32 = k < 3 ? (<f32>k - 1) * 0.66 : (k < 5 ? (<f32>k - 3.5) * 0.70 : 0.06), y: f32 = k < 3 ? 0.27 : (k < 5 ? 0.78 : 1.22), z: f32 = k < 5 ? 0.54 : 0.40;
            part(g, b, BOX, x, y, 0, 0.62, z, 0.60, c[k % 4], 0, 0, 1, 0.12 * Mathf.sin(<f32>k * 5)); part(g, b, BOX, x, y, 0.005, 0.12, z + 0.02, 0.62, k == 3 ? 0xFF5A9A : 0x38C8E0, 0, M_PAINT, 1, 0.12 * Mathf.sin(<f32>k * 5));
        }
    } else if (PLACE == 2) {
        // a block of concrete with a sign of light on it: this way or that
        part(g, b, BOX, 0, 0.36, 0, 1.70, 0.72, 0.62, 0x8E93A2, 0, 0, 0.82); part(g, b, BOX, 0, 0.98, 0, 1.56, 0.56, 0.12, 0x1B2030, 0, M_PAINT);
        let run = <i32>(t * 6) % 3; for (let k = 0; k < 3; k++) for (let e = -1; e <= 1; e += 2) part(g, b, BOX, (<f32>k - 1) * 0.46, 0.98 + 0.10 * <f32>e, 0.08, 0.09, 0.30, 0.05, k == run ? 0xFFB02A : 0x6A4A20, 0, k == run ? M_HOLO : 0, 1, 0, 0, <f32>e * 0.75, 1);
        w.fx.glyph(F_GLOW, O_FACE, b.x, b.y + 1.0, b.z + 0.12, 0.9, 0xFFB02A, 0.28, 0);
    } else if (one) {
        // a slip of stones, and the triangle that says so
        for (let k = 0; k < 7; k++) { let a = <f32>k * 0.9 + i.seed, r: f32 = k < 5 ? 0.62 : 0.14, z: f32 = 0.55 + 0.32 * Mathf.abs(Mathf.sin(<f32>k * 7 + i.seed)); part(g, b, BLOB, r * Mathf.cos(a), k < 5 ? 0.20 : 0.62, r * 0.75 * Mathf.sin(a), z, z * 0.82, z * 0.9, k % 2 == 0 ? 0x9A7A66 : 0x7E8088, 0x5A6A44, M_ROCK, 1, a); }
        part(g, b, CYL, -0.98, 0.55, 0.40, 0.05, 1.10, 0.05, 0xC9CDD0); part(g, b, CONE, -0.98, 1.25, 0.40, 0.74, 0.66, 0.05, 0xE8402E, 0, M_PAINT); part(g, b, CONE, -0.98, 1.21, 0.425, 0.48, 0.42, 0.05, 0xFFF6E6, 0, M_PAINT); part(g, b, BOX, -0.98, 1.20, 0.455, 0.06, 0.20, 0.03, 0x20222C);
    } else {
        // the stump of a great tree, roots and all, with a young one growing out of it
        part(g, b, CYL, 0, 0.42, 0, 1.10, 0.88, 1.05, 0x7A4E34, 0x46302A, M_BARK, 0.80); part(g, b, CYL, 0, 0.865, 0, 0.84, 0.03, 0.80, 0xDDB27C); part(g, b, CYL, 0, 0.885, 0, 0.50, 0.02, 0.48, 0xC4935C);
        for (let k = 0; k < 6; k++) { let a = <f32>k * 1.05 + i.seed; part(g, b, CYL, 0.56 * Mathf.cos(a), 0.14, 0.56 * Mathf.sin(a), 0.26, 0.90, 0.24, 0x6E4632, 0x3E2C28, M_BARK, 0.4, -a, 0, -1.15); }
        part(g, b, BLOB, -0.36, 0.34, 0.42, 0.55, 0.34, 0.30, 0x6E9A40, 0x3C6C3C, M_LEAF); part(g, b, CYL, 0.22, 1.16, -0.08, 0.05, 0.60, 0.05, 0x6E4632); part(g, b, CROWN, 0.22, 1.52, -0.08, 0.55, 0.50, 0.55, 0x6E9A40, 0x2F6434, M_CROWN, 1, 0, 0, 0, i.seed, 0.02);
        for (let k = 0; k < 3; k++) { part(g, b, CYL, 0.36 + 0.13 * <f32>k, 0.52 + 0.05 * <f32>k, 0.44, 0.04, 0.16, 0.04, 0xFFF0DC); part(g, b, SPHERE, 0.36 + 0.13 * <f32>k, 0.61 + 0.05 * <f32>k, 0.44, 0.15, 0.09, 0.15, 0xE8402E, 0, M_PAINT); }
    }
}
// lies across: hop it or go round
function bar(g: Gfx, w: World, i: Item, b: Bone): void {
    let one = i.look == 1, lw = 3.7 * wide(), t = w.time;
    if (PLACE == 0 && one) {
        // surfboards laid out over two trestles
        for (let e = -1; e <= 1; e += 2) for (let f = -1; f <= 1; f += 2) part(g, b, BOX, <f32>e * lw * 0.30, 0.14, <f32>f * 0.14, 0.07, 0.36, 0.07, 0xB98A5A, 0, M_WOOD, 1, 0, <f32>f * -0.5);
        part(g, b, SPHERE, 0, 0.36, 0, lw, 0.13, 0.62, 0xFFF6E6, 0, M_PAINT); part(g, b, BOX, 0, 0.415, 0, lw * 0.90, 0.03, 0.10, 0xFF5A48, 0, M_PAINT); for (let k = 0; k < 2; k++) part(g, b, BOX, lw * (0.24 + 0.08 * <f32>k), 0.41, 0, 0.12, 0.05, 0.48, 0x2FA7B8, 0, M_PAINT);
    } else if (PLACE == 0) {
        // a rope of floats, orange and white
        for (let k = 0; k < 9; k++) { let x = (<f32>k - 4) / 8 * lw; part(g, b, SPHERE, x, 0.17 + 0.02 * Mathf.sin(t * 2 + <f32>k), 0.06 * Mathf.sin(<f32>k * 1.7 + i.seed), 0.38, 0.33, 0.33, k % 2 == 0 ? 0xFF6A3C : 0xFFF6E6, 0, M_PAINT); }
        part(g, b, CYL, 0, 0.17, 0, 0.05, lw, 0.05, 0xC9A870, 0, 0, 1, 0, 0, PI / 2);
    } else if (town() && one) {
        // a trough of geraniums from under somebody's window
        part(g, b, BOX, 0, 0.13, 0, lw, 0.26, 0.38, 0xC4603C, 0, 0, 1.1); part(g, b, BOX, 0, 0.26, 0, lw + 0.06, 0.05, 0.46, 0xD9774E);
        for (let k = 0; k < 8; k++) { let x = (<f32>k - 3.5) / 8 * lw; part(g, b, BLOB, x, 0.33, 0, 0.42, 0.22, 0.40, 0x5E9440, 0x2F5E34, M_LEAF); part(g, b, SPHERE, x + 0.08, 0.43, 0.06, 0.13, 0.10, 0.13, k % 2 == 0 ? 0xFF4A5A : 0xFF9AB8); part(g, b, SPHERE, x - 0.10, 0.42, -0.05, 0.11, 0.09, 0.11, 0xFFE9F0); }
    } else if (town()) {
        // a ladder left lying on two crates
        for (let e = -1; e <= 1; e += 2) { part(g, b, BOX, <f32>e * lw * 0.40, 0.13, 0, 0.40, 0.26, 0.50, 0xC08A50, 0x8A5A34, M_WOOD); part(g, b, BOX, 0, 0.32, <f32>e * 0.19, lw, 0.08, 0.06, 0xE2B983, 0, M_WOOD); }
        for (let k = 0; k < 9; k++) part(g, b, CYL, (<f32>k - 4) / 9 * lw, 0.32, 0, 0.045, 0.38, 0.045, 0xC79258, 0, 0, 1, 0, PI / 2);
    } else if (PLACE == 2 && one) {
        // a bar of light between two posts
        for (let e = -1; e <= 1; e += 2) { let x = <f32>e * lw * 0.5; part(g, b, BOX, x, 0.30, 0, 0.18, 0.60, 0.24, 0x1B2030, 0, M_PAINT); part(g, b, BOX, x, 0.62, 0, 0.20, 0.05, 0.26, 0xFF4A7A, 0, M_HOLO, 1, 0, 0, 0, 1); }
        for (let k = 0; k < 2; k++) part(g, b, CYL, 0, 0.18 + 0.20 * <f32>k, 0, 0.05, lw, 0.05, 0xFF3A6E, 0, M_HOLO, 1, 0, 0, PI / 2, 1);
        w.fx.glyph(F_GLOW, O_FLAT, b.x, b.y + 0.05, b.z, 1.6, 0xFF3A6E, 0.30 + 0.06 * Mathf.sin(t * 9), 0);
    } else if (PLACE == 2) {
        // pipes waiting to go under the street
        for (let k = 0; k < 3; k++) { part(g, b, CYL, 0, k == 2 ? 0.34 : 0.13, k == 2 ? 0 : (<f32>k - 0.5) * 0.27, 0.25, lw, 0.25, k == 2 ? 0x38B8C8 : 0x2C9AB0, 0, M_PAINT, 1, 0, 0, PI / 2); for (let e = -1; e <= 1; e += 2) part(g, b, CYL, <f32>e * (lw * 0.5 + 0.005), k == 2 ? 0.34 : 0.13, k == 2 ? 0 : (<f32>k - 0.5) * 0.27, 0.18, 0.02, 0.18, 0x14202C, 0, 0, 1, 0, 0, PI / 2); }
    } else if (one) {
        // the boom of a level crossing, down
        part(g, b, BOX, 0, 0.36, 0, lw, 0.16, 0.08, 0xE8402E, 0xFFF6E6, M_STRIPE, 1, 0, 0, 0, 6); part(g, b, BOX, -lw * 0.5, 0.42, 0, 0.28, 0.84, 0.34, 0x3A3F4A, 0, M_PAINT); part(g, b, BOX, lw * 0.42, 0.14, 0, 0.08, 0.30, 0.08, 0x3A3F4A);
        let on = Mathf.sin(t * 8) > 0; for (let e = -1; e <= 1; e += 2) { let lit = e > 0 == on; part(g, b, SPHERE, -lw * 0.5 + 0.12 * <f32>e, 0.95, 0.10, 0.18, 0.18, 0.12, lit ? 0xFF4A3A : 0x5A1A18, 0xFF4A3A, M_LAMP, 1, 0, 0, 0, lit ? 1 : 0); }
    } else {
        // a low wall of field stones
        for (let k = 0; k < 9; k++) { let x = (<f32>k - 4) / 9 * lw, z: f32 = 0.42 + 0.10 * Mathf.sin(<f32>k * 4 + i.seed); part(g, b, BLOB, x, 0.15, 0.04 * Mathf.sin(<f32>k * 9), z * 1.15, 0.38, 0.44, k % 3 == 0 ? 0x9A7A66 : (k % 3 == 1 ? 0xA9A597 : 0x7E8088), 0x5F7A42, M_ROCK, 1, <f32>k); }
    }
}
// flies off when it is hit
function small(g: Gfx, i: Item, b: Bone): void {
    let one = i.look == 1;
    if (PLACE == 0 && one) {
        // a bucket turned over, with its spade
        part(g, b, CYL, 0, 0.24, 0, 0.50, 0.48, 0.50, 0xFFC93C, 0, M_PAINT, 0.76); part(g, b, CYL, 0, 0.05, 0, 0.56, 0.08, 0.56, 0xFF7A3C, 0, M_PAINT); part(g, b, BOX, 0.30, 0.34, 0.10, 0.05, 0.66, 0.05, 0x2FA7B8, 0, M_PAINT, 1, 0, 0, -0.22); part(g, b, BOX, 0.225, 0.06, 0.10, 0.18, 0.24, 0.05, 0x2FA7B8, 0, M_PAINT, 1, 0, 0, -0.22);
    } else if (town() && one) {
        // a jar of oil
        part(g, b, SPHERE, 0, 0.30, 0, 0.48, 0.60, 0.48, 0xD9774E); part(g, b, CYL, 0, 0.64, 0, 0.20, 0.20, 0.20, 0xC4603C, 0, 0, 1.25); part(g, b, CYL, 0, 0.36, 0, 0.485, 0.10, 0.485, 0x3B78C2, 0xFFF6E6, M_STRIPE, 1, 0, 0, 0, 99);
        for (let e = -1; e <= 1; e += 2) part(g, b, CYL, <f32>e * 0.20, 0.58, 0, 0.05, 0.24, 0.05, 0xC4603C, 0, 0, 1, 0, 0, <f32>e * 0.6);
    } else if (PLACE == 2 && one) {
        // a post of light
        part(g, b, CYL, 0, 0.04, 0, 0.44, 0.08, 0.44, 0x20242F); part(g, b, CYL, 0, 0.42, 0, 0.16, 0.72, 0.16, 0x2C3348, 0, M_PAINT); for (let k = 0; k < 2; k++) part(g, b, CYL, 0, 0.44 + 0.20 * <f32>k, 0, 0.175, 0.08, 0.175, k == 0 ? 0x5CE8FF : 0xFF5CB0, 0, M_HOLO, 1, 0, 0, 0, 1);
    } else if (PLACE == 3 && one) {
        // a milestone: white, with a red cap
        part(g, b, BOX, 0, 0.26, 0, 0.42, 0.52, 0.24, 0xF4EEE2, 0, M_PAINT); part(g, b, CYL, 0, 0.52, 0, 0.42, 0.24, 0.42, 0xE8402E, 0, M_PAINT, 1, 0, PI / 2); part(g, b, BOX, 0, 0.28, 0.13, 0.20, 0.06, 0.02, 0x20222C); part(g, b, BOX, 0, 0.18, 0.13, 0.26, 0.04, 0.02, 0x20222C);
    } else {
        // three old tyres, the top one painted
        for (let k = 0; k < 3; k++) { let x: f32 = 0.04 * Mathf.sin(<f32>k * 4 + i.seed), c: u32 = k == 2 ? (town() ? 0xF6C63A : 0xFF6A4C) : 0x24262E; part(g, b, CYL, x, 0.10 + 0.19 * <f32>k, 0, 0.56, 0.18, 0.56, c); part(g, b, CYL, x, 0.10 + 0.19 * <f32>k, 0, 0.60, 0.08, 0.60, k == 2 ? c : 0x30333D); }
        part(g, b, CYL, 0.04 * Mathf.sin(8 + i.seed), 0.575, 0, 0.30, 0.02, 0.30, 0x101218);
    }
}
// ride over it: arrows of light in the road
function pad(g: Gfx, w: World, i: Item, b: Bone): void {
    b.move(0, 0.035, 0).rx(grade(i.s));
    g.add(BOX, b, 2.10, 0.05, 3.40, 0xFFC23C, 0xFF3D7A, M_HOLO, 1, 0);
    // three arrows run up it, the lit one ahead of the others
    let run = <i32>(w.time * 7) % 3;
    for (let k = 0; k < 3; k++) for (let e = -1; e <= 1; e += 2) part(g, b, BOX, <f32>e * 0.42, 0.045, 1.0 - 1.0 * <f32>k, 1.05, 0.05, 0.30, k == run ? 0xFFE07A : 0xFF7A2A, 0, M_HOLO, 1, <f32>e * -0.62, 0, 0, 1);
    for (let e = -1; e <= 1; e += 2) { part(g, b, BOX, <f32>e * 1.10, 0.03, 0, 0.09, 0.09, 3.50, 0xFFB43C, 0, M_HOLO, 1, 0, 0, 0, 1); w.fx.glyph(F_GLOW, O_FLAT, b.x + <f32>e * 0.6, b.y + 0.06, b.z, 1.7, 0xFF7A4A, 0.22, 0); }
}
