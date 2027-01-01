// What stands on the road when it snows and when it rains, instead of what stands there on a fine day: three looks (Item.look)
// for what must be ridden round, for what can be hopped and for what flies off. Each place dresses some of them its own way.
// b stands at the foot of the thing, square to the road.
import { Bone, iff, lerp, PI, TAU } from "./util";
import { Gfx, M_BARK, M_HOLO, M_LAMP, M_LEAF, M_PAINT, M_WOOD } from "./gfx";
import { BLOB, BOX, CONE, CYL, SPHERE } from "./mesh";
import { BUOY, Item, LOG, RAMP, ROCK, World } from "./state";
import { F_GLOW, O_FACE } from "./fx";
import { part } from "./props";
import { grade, PLACE, town, wide } from "./track";

const SNOW: u32 = 0xDDE7F4, SHADE: u32 = 0xB9CAE2, ICE: u32 = 0x8FC4E8;
const q = new Bone();
export const COLD: Array<string> = ["Mind the snowman", "Mind the snowdrift", "Mind the ice", "Hop the log, or go round", "Hop the snow wall, or go round", "Hop the sledge, or go round"];
export const WET: Array<string> = ["Mind the sandbags", "Mind the branches", "Mind the flood sign", "Hop the branch, or go round", "Hop the sandbags, or go round", "Hop the barrier, or go round"];
// says whether it has drawn the thing: if not, the fine day's one is wanted
export function dressed(g: Gfx, w: World, i: Item, b: Bone): bool {
    if (w.sky == 0) return false;
    let cold = w.sky == 2;
    if (i.kind == RAMP) { if (cold) kicker(g, w, i, b); return cold; }
    if (i.kind == ROCK) { b.ry(0.22 * Mathf.sin(i.seed * 3)); if (cold) heap(g, i, b); else bags(g, w, i, b); return true; }
    if (i.kind == LOG) { if (cold) frozen(g, i, b); else washed(g, w, i, b); return true; }
    if (i.kind == BUOY) { if (cold) flake(g, i, b); else puddle(g, i, b); return true; }
    return false;
}
// ---- snow ----------------------------------------------------------------------------------------
function heap(g: Gfx, i: Item, b: Bone): void {
    if (i.look == 0) {
        // a snowman, dressed as they dress there
        part(g, b, SPHERE, 0, 0.42, 0, 1.12, 0.98, 1.08, SNOW); part(g, b, SPHERE, 0, 1.08, 0, 0.80, 0.74, 0.78, SNOW); part(g, b, SPHERE, 0, 1.62, 0, 0.56, 0.54, 0.55, SNOW);
        part(g, b, CONE, 0.02, 1.60, 0.40, 0.11, 0.36, 0.11, 0xFF7A2A, 0, 0, 1, 0, PI / 2);
        for (let e = -1; e <= 1; e += 2) {
            part(g, b, CYL, <f32>e * 0.56, 1.22, 0, 0.05, 0.62, 0.05, 0x6A4632, 0x3E2C28, M_BARK, 0.7, 0, 0, <f32>e * -1.05); part(g, b, CYL, <f32>e * 0.78, 1.42, 0, 0.035, 0.24, 0.035, 0x6A4632, 0x3E2C28, M_BARK, 0.7, 0, 0, <f32>e * -0.35);
        }
        for (let k = 0; k < 3; k++) part(g, b, SPHERE, 0, 0.92 + 0.17 * <f32>k, 0.385 - 0.02 * <f32>k, 0.075, 0.075, 0.05, 0x23252F);
        let scarf: u32 = PLACE == 0 ? 0x2FB7B0 : (town() ? 0xD8392F : (PLACE == 2 ? 0xFF4A9A : 0xF2A62E));
        part(g, b, CYL, 0, 1.38, 0, 0.60, 0.13, 0.58, scarf); part(g, b, BOX, 0.17, 1.14, 0.36, 0.15, 0.44, 0.06, scarf, 0, 0, 1, 0, -0.12, 0.10);
        if (PLACE == 0) {
            // a straw hat, and dark glasses
            part(g, b, CYL, 0, 1.82, 0, 0.92, 0.05, 0.92, 0xE8C27A); part(g, b, CYL, 0, 1.94, 0, 0.48, 0.22, 0.48, 0xE8C27A, 0, 0, 0.86); part(g, b, CYL, 0, 1.87, 0, 0.50, 0.07, 0.50, 0xFF6A4C);
            for (let e = -1; e <= 1; e += 2) part(g, b, BOX, <f32>e * 0.115, 1.70, 0.255, 0.18, 0.11, 0.05, 0x1B1D28, 0, M_PAINT); part(g, b, BOX, 0, 1.72, 0.265, 0.10, 0.03, 0.03, 0x1B1D28);
        } else {
            for (let e = -1; e <= 1; e += 2) part(g, b, SPHERE, <f32>e * 0.10, 1.70, 0.245, 0.065, 0.065, 0.05, 0x23252F);
            if (town()) { part(g, b, SPHERE, 0.05, 1.87, 0, 0.66, 0.17, 0.62, 0x2F5FA8); part(g, b, CYL, 0.05, 1.98, 0, 0.04, 0.10, 0.04, 0x2F5FA8); } // a beret
            else if (PLACE == 2) {
                // headphones that glow
                for (let k = 0; k < 7; k++) { let a = <f32>k / 6 * PI; part(g, b, BOX, 0.31 * Mathf.cos(a), 1.65 + 0.31 * Mathf.sin(a), 0, 0.07, 0.17, 0.10, 0x22263A, 0, M_PAINT, 1, 0, 0, a); }
                for (let e = -1; e <= 1; e += 2) { part(g, b, CYL, <f32>e * 0.31, 1.62, 0, 0.26, 0.12, 0.26, 0x22263A, 0, M_PAINT, 1, 0, 0, PI / 2); part(g, b, CYL, <f32>e * 0.375, 1.62, 0, 0.19, 0.03, 0.19, 0x5CE8FF, 0, M_HOLO, 1, 0, 0, PI / 2, 1); }
            } else { part(g, b, CONE, 0, 2.02, 0, 0.52, 0.42, 0.52, 0xD8392F); part(g, b, CYL, 0, 1.85, 0, 0.58, 0.13, 0.57, 0xFFF6E6); part(g, b, SPHERE, 0, 2.24, 0, 0.17, 0.17, 0.17, 0xFFF6E6); } // a bobble hat
        }
    } else if (i.look == 1) {
        // what the plough has left, with the shovel still in it
        for (let k = 0; k < 7; k++) { let a = <f32>k * 0.95 + i.seed, r: f32 = k < 5 ? 0.55 : 0.12, z: f32 = 0.86 + 0.22 * Mathf.sin(<f32>k * 5 + i.seed); part(g, b, BLOB, r * Mathf.cos(a), k < 5 ? 0.22 : 0.58, r * 0.7 * Mathf.sin(a), z, z * 0.78, z * 0.9, k % 3 == 2 ? SHADE : SNOW, 0, 0, 1, a); }
        part(g, b, CYL, 0.34, 1.22, 0.16, 0.055, 1.15, 0.055, 0xC08A50, 0, M_WOOD, 1, 0, 0.12, -0.24); part(g, b, BOX, 0.48, 1.80, 0.23, 0.24, 0.07, 0.07, 0xE8402E, 0, M_PAINT, 1, 0, 0.12, -0.24); part(g, b, BOX, 0.20, 0.72, 0.10, 0.36, 0.40, 0.05, 0xE8402E, 0, M_PAINT, 1, 0, 0.12, -0.24);
    } else {
        // blocks of ice, stacked, snow on the top one
        for (let k = 0; k < 4; k++) {
            let x: f32 = k == 3 ? 0.05 : (<f32>k - 1) * 0.62, y: f32 = k == 3 ? 0.84 : 0.28, a: f32 = 0.16 * Mathf.sin(<f32>k * 4 + i.seed);
            part(g, b, BOX, x, y, 0, 0.58, 0.56, 0.60, k % 2 == 0 ? ICE : 0xA9D6F0, 0, M_PAINT, 1, a); part(g, b, BOX, x - 0.14, y + 0.05, 0.302, 0.07, 0.34, 0.02, 0xE6F5FF, 0, M_PAINT, 1, a, 0, 0.35);
            if (k != 1) part(g, b, SPHERE, x, y + 0.29, 0, 0.62, 0.16, 0.62, SNOW);
        }
    }
}
function frozen(g: Gfx, i: Item, b: Bone): void {
    let lw = 3.7 * wide();
    if (i.look == 0) {
        // a trunk with a night's snow along it
        part(g, b, CYL, 0, 0.21, 0, 0.42, lw, 0.42, 0x7A4E34, 0x46302A, M_BARK, 0.92, 0, 0, PI / 2);
        for (let k = 0; k < 7; k++) part(g, b, SPHERE, (<f32>k - 3) / 7 * lw, 0.38 + 0.02 * Mathf.sin(<f32>k * 3 + i.seed), 0, lw / 5.6, 0.17, 0.36, k % 3 == 1 ? 0xCBD9EC : SNOW);
        for (let e = -1; e <= 1; e += 2) part(g, b, CYL, <f32>e * (lw * 0.5 + 0.01), 0.21, 0, 0.34, 0.02, 0.34, 0xDDB27C, 0, 0, 1, 0, 0, PI / 2);
    } else if (i.look == 1) {
        // the wall of somebody's fort, a flag at each end
        let n = 6; for (let r = 0; r < 2; r++) for (let k = 0; k < n - r; k++) part(g, b, BOX, (<f32>k - <f32>(n - r - 1) / 2) * lw / <f32>n, 0.12 + 0.22 * <f32>r, 0, lw / <f32>n - 0.03, 0.21, 0.36, (k + r) % 2 == 0 ? SNOW : SHADE, 0, 0, 0.94, 0.05 * Mathf.sin(<f32>k * 7));
        for (let e = -1; e <= 1; e += 2) { part(g, b, CYL, <f32>e * lw * 0.46, 0.62, 0, 0.035, 0.90, 0.035, 0x6A4632); part(g, b, CONE, <f32>e * lw * 0.46 + 0.17, 0.95, 0, 0.24, 0.34, 0.03, e < 0 ? 0xFF6A4C : 0x2FA7D8, 0, 0, 1, 0, 0, -PI / 2); }
    } else {
        // a long sledge, across
        for (let e = -1; e <= 1; e += 2) {
            part(g, b, BOX, 0, 0.05, <f32>e * 0.24, lw * 0.92, 0.05, 0.06, 0xD8392F, 0, M_PAINT); part(g, b, BOX, lw * 0.48, 0.17, <f32>e * 0.24, 0.05, 0.30, 0.06, 0xD8392F, 0, M_PAINT, 1, 0, 0, -0.5);
            for (let k = -1; k <= 1; k++) part(g, b, BOX, <f32>k * lw * 0.32, 0.17, <f32>e * 0.24, 0.06, 0.22, 0.05, 0x9A6238);
        }
        for (let k = 0; k < 4; k++) part(g, b, BOX, 0, 0.31, -0.225 + 0.15 * <f32>k, lw * 0.90, 0.05, 0.12, k % 2 == 0 ? 0xD9A060 : 0xC98F52, 0, M_WOOD);
        part(g, b, SPHERE, -lw * 0.18, 0.35, 0, lw * 0.32, 0.12, 0.46, SNOW);
    }
}
function flake(g: Gfx, i: Item, b: Bone): void {
    if (i.look == 0) {
        // a cone the snow has found
        part(g, b, BOX, 0, 0.03, 0, 0.52, 0.06, 0.52, 0xE2571E); part(g, b, CONE, 0, 0.36, 0, 0.42, 0.64, 0.42, 0xFF6A2A); part(g, b, CYL, 0, 0.30, 0, 0.30, 0.10, 0.30, 0xFFF6E6, 0, 0, 0.80);
        part(g, b, SPHERE, 0, 0.60, 0, 0.23, 0.22, 0.23, SNOW); part(g, b, SPHERE, 0.10, 0.08, 0.12, 0.40, 0.12, 0.34, SNOW);
    } else if (i.look == 1) {
        // three snowballs, rolled and left
        part(g, b, SPHERE, 0, 0.23, 0, 0.50, 0.46, 0.50, SNOW); part(g, b, SPHERE, 0.03, 0.57, 0, 0.34, 0.32, 0.34, 0xCBD9EC); part(g, b, CONE, 0.03, 0.80, 0, 0.26, 0.24, 0.26, PLACE == 2 ? 0xFF4A9A : 0x2FA7D8); part(g, b, SPHERE, 0.03, 0.93, 0, 0.09, 0.09, 0.09, 0xFFF6E6);
    } else {
        // a snow pole
        part(g, b, SPHERE, 0, 0.07, 0, 0.56, 0.24, 0.56, SNOW); for (let k = 0; k < 5; k++) part(g, b, CYL, 0, 0.20 + 0.20 * <f32>k, 0, 0.11, 0.20, 0.11, k % 2 == 0 ? 0xE8402E : 0xFFF6E6, 0, M_PAINT); part(g, b, SPHERE, 0, 1.12, 0, 0.16, 0.12, 0.16, SNOW);
    }
}
// a ramp of beaten snow between two banks
function kicker(g: Gfx, w: World, i: Item, b: Bone): void {
    let gr = grade(i.s), x = b.x, y = b.y, z = b.z, t = w.time;
    for (let e = -1; e <= 1; e += 2) for (let k = 0; k < 4; k++) { q.reset(); q.x = x + <f32>e * 1.40; q.y = y; q.z = z + 1.15 - 0.76 * <f32>k; let h = 0.24 + 0.24 * <f32>k; part(g, q, BLOB, 0, h * 0.40, 0, 0.50, h, 0.92, k % 2 == 0 ? SNOW : SHADE, 0, 0, 1, <f32>k); }
    q.reset(); q.x = x; q.y = y; q.z = z - 0.98; part(g, q, BOX, 0, 0.34, 0, 2.56, 0.70, 0.60, SHADE); part(g, q, BOX, 0, 0.18, 0.62, 2.56, 0.36, 0.70, SHADE);
    b.y += 0.36; b.rx(0.30 + gr); part(g, b, BOX, 0, 0.02, 0, 2.60, 0.12, 2.74, SNOW);
    for (let j = 0; j < 2; j++) for (let e = -1; e <= 1; e += 2) part(g, b, BOX, <f32>e * 0.36, 0.09, 0.45 - 0.95 * <f32>j, 0.26, 0.03, 1.06, 0xFF6A4C, 0, M_PAINT, 1, <f32>e * -0.75);
    for (let e = -1; e <= 1; e += 2) { q.reset(); q.x = x + <f32>e * 1.44; q.y = y + 0.95; q.z = z - 1.24; part(g, q, CYL, 0, 0, 0, 0.06, 1.9, 0.06, 0xE8402E); part(g, q, CONE, <f32>e * 0.27, 0.74, 0, 0.40, 0.52, 0.04, e < 0 ? 0x2FA7D8 : 0xFFC93C, 0, 0, 1, 0.25 * Mathf.sin(t * 4 + i.seed), 0, <f32>e * -PI / 2); }
}
// ---- rain ----------------------------------------------------------------------------------------
function bag(g: Gfx, b: Bone, x: f32, y: f32, z: f32, a: f32, n: i32): void {
    part(g, b, SPHERE, x, y, z, 0.66, 0.27, 0.42, n % 3 == 0 ? 0xB89A66 : (n % 3 == 1 ? 0xA68A5A : 0xC6AA78), 0, 0, 1, a); part(g, b, BOX, x + 0.31 * Mathf.cos(a), y + 0.02, z - 0.31 * Mathf.sin(a), 0.07, 0.10, 0.12, 0x8A6E44, 0, 0, 1, a);
}
function bags(g: Gfx, w: World, i: Item, b: Bone): void {
    let t = w.time;
    if (i.look == 0) {
        // sandbags against the water, a lantern on top
        let n = 0; for (let r = 0; r < 4; r++) for (let k = 0, m = r < 2 ? 3 : 2; k < m; k++) { bag(g, b, (<f32>k - <f32>(m - 1) / 2) * 0.60 + (r % 2 == 0 ? 0 : 0.06) as f32, 0.13 + 0.21 * <f32>r, 0.03 * Mathf.sin(<f32>n * 5), 0.14 * Mathf.sin(<f32>n * 3 + i.seed), n); n++; }
        let on: f32 = Mathf.sin(t * 6 + i.seed) > 0 ? 1 : 0; part(g, b, CYL, 0, 0.98, 0, 0.22, 0.14, 0.22, 0x2A2E3A, 0, M_PAINT); part(g, b, SPHERE, 0, 1.12, 0, 0.24, 0.26, 0.24, on > 0 ? 0xFFB02A : 0x8A5A20, 0xFFB02A, M_LAMP, 1, 0, 0, 0, on);
        w.fx.glyph(F_GLOW, O_FACE, b.x, b.y + 1.12, b.z + 0.15, 0.7, 0xFFB02A, 0.45 * on, 0);
    } else if (i.look == 1) {
        // branches the storm has brought down
        for (let k = 0; k < 6; k++) { let a = <f32>k * 1.05 + i.seed; part(g, b, CYL, 0.30 * Mathf.cos(a), 0.28 + 0.07 * <f32>(k % 3), 0.26 * Mathf.sin(a), 0.13, 1.25, 0.13, 0x6E4632, 0x3E2C28, M_BARK, 0.5, -a, 0, -1.15 + 0.2 * Mathf.sin(<f32>k * 3)); }
        for (let k = 0; k < 7; k++) { let a = <f32>k * 0.9 + i.seed, z: f32 = 0.50 + 0.14 * Mathf.sin(<f32>k * 5); part(g, b, BLOB, 0.62 * Mathf.cos(a) * iff(k == 6, 0.1, 1), k == 6 ? 0.80 : 0.34 + 0.12 * <f32>(k % 3), 0.46 * Mathf.sin(a), z * 1.15, z * 0.8, z, k % 2 == 0 ? 0x4F8A3C : 0x6A9A3E, 0x1F4A2C, M_LEAF, 1, a); }
    } else {
        // the sign that says the road is under water
        part(g, b, BOX, 0, 0.92, 0, 1.55, 0.78, 0.07, 0xF6C22E, 0, M_PAINT); part(g, b, BOX, 0, 0.92, 0.02, 1.43, 0.66, 0.06, 0x1B2030, 0, M_PAINT);
        for (let r = 0; r < 3; r++) for (let k = 0; k < 6; k++) part(g, b, BOX, (<f32>k - 2.5) * 0.21, 0.74 + 0.18 * <f32>r, 0.055, 0.225, 0.055, 0.03, r == 2 ? 0xF6C22E : 0x4FC3F0, 0, M_PAINT, 1, 0, 0, (k % 2 == 0 ? 0.38 : -0.38) as f32);
        for (let e = -1; e <= 1; e += 2) {
            part(g, b, BOX, <f32>e * 0.62, 0.30, 0.12, 0.07, 0.66, 0.07, 0x5A6070, 0, M_PAINT, 1, 0, 0.30); part(g, b, BOX, <f32>e * 0.62, 0.30, -0.12, 0.07, 0.66, 0.07, 0x5A6070, 0, M_PAINT, 1, 0, -0.30); bag(g, b, <f32>e * 0.62, 0.12, 0.02, 0.2 * <f32>e, e + 1);
            let on: f32 = Mathf.sin(t * 7) * <f32>e > 0 ? 1 : 0; part(g, b, SPHERE, <f32>e * 0.66, 1.42, 0, 0.20, 0.20, 0.14, on > 0 ? 0xFFB02A : 0x8A5A20, 0xFFB02A, M_LAMP, 1, 0, 0, 0, on); w.fx.glyph(F_GLOW, O_FACE, b.x + <f32>e * 0.66, b.y + 1.42, b.z + 0.15, 0.55, 0xFFB02A, 0.45 * on, 0);
        }
    }
}
function washed(g: Gfx, w: World, i: Item, b: Bone): void {
    let lw = 3.7 * wide(), t = w.time;
    if (i.look == 0) {
        // one long branch, its leaves still on it
        part(g, b, CYL, 0, 0.16, 0, 0.26, lw, 0.26, 0x6E4632, 0x3E2C28, M_BARK, 0.55, 0, 0, PI / 2);
        for (let k = 0; k < 7; k++) {
            let x = (<f32>k - 3) / 7 * lw, e: f32 = k % 2 == 0 ? 1 : -1; part(g, b, CYL, x, 0.24, 0.20 * e, 0.08, 0.60, 0.08, 0x6E4632, 0x3E2C28, M_BARK, 0.5, 0, e * 1.1, 0.4);
            part(g, b, BLOB, x - 0.08, 0.27, 0.36 * e, 0.46, 0.28, 0.40, k % 3 == 0 ? 0x7FA63E : 0x4F8A3C, 0x1F4A2C, M_LEAF, 1, <f32>k);
        }
    } else if (i.look == 1) {
        // a row of sandbags, and half a row on it
        for (let k = 0; k < 6; k++) bag(g, b, (<f32>k - 2.5) / 6 * lw, 0.13, 0, 0.12 * Mathf.sin(<f32>k * 4 + i.seed), k); for (let k = 0; k < 4; k++) bag(g, b, (<f32>k - 1.5) / 6 * lw, 0.33, 0, 0.12 * Mathf.sin(<f32>k * 6), k + 1);
    } else {
        // a boom that floats when the water comes
        for (let k = 0; k < 7; k++) part(g, b, CYL, (<f32>k - 3) / 7 * lw, 0.20 + 0.012 * Mathf.sin(t * 2.4 + <f32>k), 0, 0.36, lw / 7 - 0.05, 0.36, k % 2 == 0 ? 0xFF6A2A : 0xFFF6E6, 0, M_PAINT, 1, 0, 0, PI / 2);
        for (let e = -1; e <= 1; e += 2) part(g, b, SPHERE, <f32>e * lw * 0.5, 0.22, 0, 0.42, 0.42, 0.42, 0xF6C22E, 0, M_PAINT);
    }
}
function puddle(g: Gfx, i: Item, b: Bone): void {
    if (i.look == 0) {
        // the yellow board: slippery when wet
        for (let e = -1; e <= 1; e += 2) { part(g, b, BOX, 0, 0.36, <f32>e * 0.13, 0.44, 0.74, 0.04, 0xFFD02A, 0, M_PAINT, 0.86, 0, <f32>e * -0.30); part(g, b, CONE, 0, 0.42, <f32>e * 0.155, 0.28, 0.26, 0.03, 0x20222C, 0, 0, 1, 0, <f32>e * -0.30); part(g, b, BOX, 0, 0.19, <f32>e * 0.21, 0.28, 0.05, 0.03, 0x20222C, 0, 0, 1, 0, <f32>e * -0.30); }
    } else if (i.look == 1) {
        // an umbrella the wind has taken from somebody
        let c: u32 = PLACE == 0 ? 0x2FB7B0 : (town() ? 0xD8392F : (PLACE == 2 ? 0xFF4A9A : 0xF2A62E));
        q.from(b).move(0, 0.36, 0).rx(0.95).rz(0.35);
        for (let k = 0; k < 8; k++) { let a = <f32>k / 8 * TAU; part(g, q, BOX, 0.26 * Mathf.cos(a), 0.13, 0.26 * Mathf.sin(a), 0.54, 0.025, 0.40, k % 2 == 0 ? c : 0xFFF6E6, 0, M_PAINT, 1, -a, 0, -0.42); }
        part(g, q, CYL, 0, 0.30, 0, 0.03, 0.14, 0.03, 0x20222C); part(g, q, CYL, 0, -0.14, 0, 0.03, 0.74, 0.03, 0x3A3F4A); part(g, q, BOX, 0.05, -0.51, 0, 0.13, 0.05, 0.05, 0x8A5A34);
    } else {
        // a pair of rubber boots
        let c: u32 = PLACE == 2 ? 0x5CC8F0 : 0xF6C22E;
        for (let e = -1; e <= 1; e += 2) { let x = <f32>e * 0.15, a: f32 = 0.16 * <f32>e; part(g, b, CYL, x, 0.34, -0.05, 0.23, 0.56, 0.25, c, 0, M_PAINT, 1.10, a); part(g, b, SPHERE, x + 0.02 * <f32>e, 0.12, 0.10, 0.24, 0.23, 0.46, c, 0, M_PAINT, 1, a); part(g, b, BOX, x + 0.01 * <f32>e, 0.025, 0.05, 0.24, 0.05, 0.46, 0x2A2E3A, 0, 0, 1, a); part(g, b, CYL, x, 0.62, -0.05, 0.27, 0.05, 0.29, 0xFFF6E6, 0, M_PAINT, 1, a); part(g, b, CYL, x, lerp(0.60, 0.65, 0.6), -0.05, 0.20, 0.04, 0.22, 0x20222C); }
    }
}
