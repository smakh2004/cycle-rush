// The unit shapes everything is built from, a metre across and centred on the origin.
// Vertex: position, shading normal, outline normal (smooth across hard edges).
import { clamp, iff, PI, TAU } from "./util";

export const SPHERE: i32 = 0;
export const LIMB: i32 = 1;   // a capsule along y
export const BOX: i32 = 2;    // rounded
export const CONE: i32 = 3;   // apex at +y
export const CYL: i32 = 4;
export const BLOB: i32 = 5;   // lumpy foliage
export const GABLE: i32 = 6;  // the three-cornered end of a house, ridge along z
export const TUFT: i32 = 7;   // a clump of thin grass
export const FROND: i32 = 8;  // one drooping fern leaf along +z
export const PINE: i32 = 9;   // a fir's boughs, tier on tier
export const STARM: i32 = 10; // a fat five-pointed star facing z
// grass: the second normal holds how far across the blade, and a number of the blade's own (over 0.68: a seed head)
export const SEED: i32 = 11;  // tall stalks with heads of seed
export const LAWN: i32 = 12;  // a patch of short grass
export const CROWN: i32 = 13;  // a leafy head, finer than BLOB
export const WHEEL: i32 = 14;  // tyre, rim, spokes and hub, axle along x
export const NUGGET: i32 = 15; // a thick star with round points and bevelled edges, to pick up
export const HULL: i32 = 16;   // a plate with its corners cut and its edges bevelled, flat to z: what bike bodies are made of
export const CAR: i32 = 17;    // a whole car in metres, standing on its wheels, nose to -z. The second normal's x is a tenth of which part it is
export const MESHES: i32 = 18;

export class Mesh {
    v: Array<f32> = [];
    i: Array<i32> = [];

    vert(x: f32, y: f32, z: f32, nx: f32, ny: f32, nz: f32, sx: f32, sy: f32, sz: f32): i32 {
        let l = Mathf.sqrt(nx * nx + ny * ny + nz * nz);
        let k = Mathf.sqrt(sx * sx + sy * sy + sz * sz);
        if (l < 0.0001) l = 1;
        if (k < 0.0001) k = 1;
        this.v.push(x); this.v.push(y); this.v.push(z);
        this.v.push(nx / l); this.v.push(ny / l); this.v.push(nz / l);
        this.v.push(sx / k); this.v.push(sy / k); this.v.push(sz / k);
        return this.v.length / 9 - 1;
    }
    tri(a: i32, b: i32, c: i32): void { this.i.push(a); this.i.push(b); this.i.push(c); }
    // a grid of (rows + 1) x (cols + 1) vertices already pushed from `first`, rows from bottom to top
    grid(first: i32, rows: i32, cols: i32): void {
        for (let r = 0; r < rows; r++) {
            for (let c = 0; c < cols; c++) {
                let a = first + r * (cols + 1) + c;
                let b = a + cols + 1;
                this.tri(a, b, b + 1);
                this.tri(a, b + 1, a + 1);
            }
        }
    }
    // normals from the triangles, shared by position across the seam of a grid
    smoothGrid(rows: i32, cols: i32): void {
        let n = this.v.length / 9;
        let acc = new StaticArray<f32>(n * 3);
        for (let t = 0; t < this.i.length; t += 3) {
            let a = this.i[t] * 9, b = this.i[t + 1] * 9, c = this.i[t + 2] * 9;
            let ux = this.v[b] - this.v[a], uy = this.v[b + 1] - this.v[a + 1], uz = this.v[b + 2] - this.v[a + 2];
            let wx = this.v[c] - this.v[a], wy = this.v[c + 1] - this.v[a + 1], wz = this.v[c + 2] - this.v[a + 2];
            let nx = uy * wz - uz * wy, ny = uz * wx - ux * wz, nz = ux * wy - uy * wx;
            for (let k = 0; k < 3; k++) {
                let q = this.i[t + k] * 3;
                acc[q] += nx; acc[q + 1] += ny; acc[q + 2] += nz;
            }
        }
        for (let r = 0; r <= rows; r++) {
            let p = r * (cols + 1) * 3;
            let q = p + cols * 3;
            for (let k = 0; k < 3; k++) {
                let s = acc[p + k] + acc[q + k];
                acc[p + k] = s; acc[q + k] = s;
            }
        }
        for (let j = 0; j < n; j++) {
            let x = acc[j * 3], y = acc[j * 3 + 1], z = acc[j * 3 + 2];
            let l = Mathf.sqrt(x * x + y * y + z * z);
            if (l < 0.000001) {
                x = this.v[j * 9]; y = this.v[j * 9 + 1]; z = this.v[j * 9 + 2];
                l = Mathf.max(0.0001, Mathf.sqrt(x * x + y * y + z * z));
            }
            for (let o = 3; o <= 6; o += 3) {
                this.v[j * 9 + o] = x / l; this.v[j * 9 + o + 1] = y / l; this.v[j * 9 + o + 2] = z / l;
            }
        }
    }
}

function ball(m: Mesh, rows: i32, cols: i32, shape: (x: f32, y: f32, z: f32) => f32, own: bool): void {
    for (let r = 0; r <= rows; r++) {
        let a = -PI / 2 + PI * <f32>r / <f32>rows;
        for (let c = 0; c <= cols; c++) {
            let b = TAU * <f32>(c % cols) / <f32>cols;
            let x = Mathf.cos(a) * Mathf.sin(b);
            let y = Mathf.sin(a);
            let z = Mathf.cos(a) * Mathf.cos(b);
            let k = shape(x, y, z) * 0.5;
            m.vert(x * k, y * k, z * k, x, y, z, x, y, z);
        }
    }
    // (b runs from +z to +x, so the outside winds the other way round from grid's)
    for (let r = 0; r < rows; r++) {
        for (let c = 0; c < cols; c++) {
            let a = r * (cols + 1) + c;
            let b = a + cols + 1;
            m.tri(a, a + 1, b + 1);
            m.tri(a, b + 1, b);
        }
    }
    if (own) m.smoothGrid(rows, cols);
}

// a lathe: radius and height by row, from the bottom up
function lathe(m: Mesh, rad: Array<f32>, hgt: Array<f32>, cols: i32): void {
    let rows = rad.length - 1;
    for (let r = 0; r <= rows; r++) {
        let p = r > 0 ? r - 1 : r;
        let q = r < rows ? r + 1 : r;
        let dr = rad[q] - rad[p];
        let dh = hgt[q] - hgt[p];
        for (let c = 0; c <= cols; c++) {
            let b = TAU * <f32>(c % cols) / <f32>cols;
            let x = Mathf.sin(b);
            let z = Mathf.cos(b);
            m.vert(x * rad[r], hgt[r], z * rad[r], x * dh, -dr, z * dh, x * dh, -dr, z * dh);
        }
    }
    for (let r = 0; r < rows; r++) {
        for (let c = 0; c < cols; c++) {
            let a = r * (cols + 1) + c;
            let b = a + cols + 1;
            m.tri(a, a + 1, b + 1);
            m.tri(a, b + 1, b);
        }
    }
}

// an outline pressed out of the plane: ring after ring, each sc of its size at height zs, the same on both faces, every facet flat
function press(m: Mesh, px: Array<f32>, py: Array<f32>, sc: Array<f32>, zs: Array<f32>): void {
    let n = px.length;
    for (let e = -1; e <= 1; e += 2) for (let r = e > 0 ? 0 : 1; r < sc.length - 1; r++) for (let k = 0; k < n; k++) {
        let j = (k + 1) % n, z = <f32>e, p = m.v.length / 9;
        let ax = px[k] * sc[r], ay = py[k] * sc[r], bx = px[j] * sc[r], by = py[j] * sc[r], cx = px[j] * sc[r + 1], cy = py[j] * sc[r + 1], dx = px[k] * sc[r + 1], dy = py[k] * sc[r + 1], z0 = zs[r] * iff(r == 0, 1, z), z1 = zs[r + 1] * z;
        // across the slope: (b - a) x (d - a)
        let ux = bx - ax, uy = by - ay, wx = dx - ax, wy = dy - ay, wz = z1 - z0, nx = uy * wz, ny = -ux * wz, nz = ux * wy - uy * wx;
        if (nx * (ax + bx) + ny * (ay + by) + nz * z < 0) { nx = -nx; ny = -ny; nz = -nz; }
        m.vert(ax, ay, z0, nx, ny, nz, ax, ay, 0); m.vert(bx, by, z0, nx, ny, nz, bx, by, 0); m.vert(cx, cy, z1, nx, ny, nz, cx, cy, z); m.vert(dx, dy, z1, nx, ny, nz, dx, dy, z);
        // wound so that the normal is the front
        let f = (ux * wy - uy * wx) * nz + uy * wz * nx - ux * wz * ny;
        if (f > 0) { m.tri(p, p + 1, p + 2); m.tri(p, p + 2, p + 3); } else { m.tri(p, p + 2, p + 1); m.tri(p, p + 3, p + 2); }
    }
}
export function build(kind: i32): Mesh {
    let m = new Mesh();
    if (kind == SPHERE) {
        ball(m, 14, 22, (x: f32, y: f32, z: f32): f32 => 1, false);
    } else if (kind == LIMB) {
        let rad: Array<f32> = [];
        let hgt: Array<f32> = [];
        for (let k = 0; k <= 4; k++) {
            let a = PI / 2 * <f32>k / 4;
            rad.push(0.5 * Mathf.sin(a)); hgt.push(-0.5 + 0.2 * (1 - Mathf.cos(a)));
        }
        for (let k = 0; k <= 4; k++) {
            let a = PI / 2 * <f32>k / 4;
            rad.push(0.5 * Mathf.cos(a)); hgt.push(0.3 + 0.2 * Mathf.sin(a));
        }
        lathe(m, rad, hgt, 14);
    } else if (kind == BOX) {
        // six gridded faces of a cube pulled in to a rounded one
        let n = 4;
        let round: f32 = 0.09;
        for (let f = 0; f < 6; f++) {
            let first = m.v.length / 9;
            for (let r = 0; r <= n; r++) {
                for (let c = 0; c <= n; c++) {
                    let table: Array<f32> = [-0.5, -0.41, 0, 0.41, 0.5];
                    let a = table[c];
                    let b = table[r];
                    let x: f32 = 0, y: f32 = 0, z: f32 = 0;
                    if (f == 0) { x = a; y = b; z = 0.5; }
                    else if (f == 1) { x = -a; y = b; z = -0.5; }
                    else if (f == 2) { x = 0.5; y = b; z = -a; }
                    else if (f == 3) { x = -0.5; y = b; z = a; }
                    else if (f == 4) { x = a; y = 0.5; z = -b; }
                    else { x = a; y = -0.5; z = b; }
                    let k = 0.5 - round;
                    let ix = clamp(x, -k, k), iy = clamp(y, -k, k), iz = clamp(z, -k, k);
                    let nx = x - ix, ny = y - iy, nz = z - iz;
                    let l = Mathf.sqrt(nx * nx + ny * ny + nz * nz);
                    nx /= l; ny /= l; nz /= l;
                    m.vert(ix + nx * round, iy + ny * round, iz + nz * round, nx, ny, nz, x, y, z);
                }
            }
            for (let r = 0; r < n; r++) {
                for (let c = 0; c < n; c++) {
                    let a = first + r * (n + 1) + c;
                    let b = a + n + 1;
                    m.tri(a, a + 1, b + 1);
                    m.tri(a, b + 1, b);
                }
            }
        }
    } else if (kind == CONE) {
        lathe(m, [0, 0.4, 0.5, 0.40, 0.24, 0.10, 0], [-0.5, -0.5, -0.42, -0.18, 0.14, 0.38, 0.5], 10);
    } else if (kind == CYL) {
        lathe(m, [0, 0.47, 0.5, 0.5, 0.47, 0], [-0.5, -0.5, -0.47, 0.47, 0.5, 0.5], 12);
    } else if (kind == BLOB) {
        ball(m, 12, 18, (x: f32, y: f32, z: f32): f32 => {
            let a = Mathf.sin(x * 5 + 1) * Mathf.sin(y * 6 + 2) * Mathf.sin(z * 5 + 3);
            let b = Mathf.sin(x * 9 + y * 4) * Mathf.sin(z * 8 - y * 5);
            return 0.92 + a * 0.13 + b * 0.05;
        }, true);
    } else if (kind == GABLE) {
        for (let e = -1; e <= 1; e += 2) {
            let z = <f32>e * 0.5, f = <f32>e;
            let q = m.vert(-0.5, -0.5, z, 0, 0, f, 0, 0, f); m.vert(0.5, -0.5, z, 0, 0, f, 0, 0, f); m.vert(0, 0.5, z, 0, 0, f, 0, 0, f);
            if (e > 0) m.tri(q, q + 1, q + 2); else m.tri(q, q + 2, q + 1);
            q = m.vert(f * 0.5, -0.5, 0.5, f, 0.5, 0, f, 0.5, 0); m.vert(f * 0.5, -0.5, -0.5, f, 0.5, 0, f, 0.5, 0); m.vert(0, 0.5, -0.5, f, 0.5, 0, f, 0.5, 0); m.vert(0, 0.5, 0.5, f, 0.5, 0, f, 0.5, 0);
            if (e > 0) { m.tri(q, q + 1, q + 2); m.tri(q, q + 2, q + 3); } else { m.tri(q, q + 2, q + 1); m.tri(q, q + 3, q + 2); }
        }
    } else if (kind == FROND) {
        // a spine that rises and falls, with a pair of leaflets at every step
        for (let k = 0; k < 11; k++) {
            let t = (<f32>k + 0.5) / 11;
            let z0 = Mathf.sin(t * 1.45), y0 = 0.42 * Mathf.sin(t * 2.4) - 0.55 * t * t;
            let ln = 0.36 * Mathf.sin(PI * (0.14 + 0.80 * t));
            for (let e = -1; e <= 1; e += 2) {
                let x = <f32>e;
                let p = m.vert(0, y0, z0 - 0.075, x * 0.5, 1, 0, x * 0.5, 1, 0);
                m.vert(0, y0 - 0.02, z0 + 0.065, x * 0.5, 1, 0, x * 0.5, 1, 0);
                m.vert(x * ln, y0 - 0.12 - ln * 0.35, z0 + 0.17, x * 0.7, 0.7, 0, x * 0.7, 0.7, 0);
                m.tri(p, p + 1, p + 2);
            }
        }
    } else if (kind == PINE) {
        // skirts of boughs, each a ragged star that droops to its points; closed underneath
        let tiers = 8, n = 11;
        for (let q = 0; q < tiers; q++) {
            let f = <f32>q / <f32>tiers;
            let r = 0.5 * Mathf.pow(1 - f, 0.85) + 0.03, y0 = -0.5 + f * 0.93, top = y0 + 0.20 - 0.05 * f;
            let turn = <f32>q * 1.3;
            for (let side = 0; side < 2; side++) {
                let up: f32 = side == 0 ? 1 : -1;
                let o = m.vert(0, side == 0 ? top : y0 + 0.07, 0, 0, up, 0, 0, up, 0);
                for (let c = 0; c <= 2 * n; c++) {
                    let a = <f32>(c % (2 * n)) * PI / <f32>n + turn;
                    let tip = c % 2 == 0;
                    let k = r * iff(tip, 0.90 + 0.10 * Mathf.sin(<f32>(c % (2 * n)) * 2.7 + <f32>q), 0.66);
                    let x = Mathf.sin(a), z = Mathf.cos(a);
                    m.vert(x * k, y0 + iff(tip, -0.022, 0.022), z * k, x, 0.75 * up, z, x, up, z);
                }
                for (let c = 0; c < 2 * n; c++) if (side == 0) m.tri(o, o + 1 + c, o + 2 + c); else m.tri(o, o + 2 + c, o + 1 + c);
            }
        }
    } else if (kind == CROWN) {
        ball(m, 16, 24, (x: f32, y: f32, z: f32): f32 => {
            let a = Mathf.abs(Mathf.sin(x * 4.2 + y * 2 + 1) * Mathf.sin(y * 4.6 - z * 2 + 2) * Mathf.sin(z * 4.4 + x + 3));
            let b = Mathf.abs(Mathf.sin(x * 9 + y * 5) * Mathf.sin(z * 9 - y * 7));
            return 0.80 + a * 0.26 + b * 0.09 - (y < -0.4 ? (-0.4 - y) * 0.4 : 0) as f32;
        }, true);
    } else if (kind == WHEEL) {
        // two rings: the tyre and the rim inside it
        for (let q = 0; q < 2; q++) {
            let R: f32 = q == 0 ? 0.478 : 0.446, w: f32 = q == 0 ? 0.022 : 0.016, h: f32 = q == 0 ? 0.022 : 0.020;
            let first = m.v.length / 9, n = 40, j = 8;
            for (let r = 0; r <= n; r++) for (let c = 0; c <= j; c++) {
                let a = <f32>(r % n) * TAU / <f32>n, t = <f32>(c % j) * TAU / <f32>j;
                let ca = Mathf.cos(a), sa = Mathf.sin(a), k = R + Mathf.cos(t) * h;
                m.vert(Mathf.sin(t) * w, sa * k, ca * k, Mathf.sin(t), sa * Mathf.cos(t), ca * Mathf.cos(t), 0, 0, 1);
            }
            for (let r = 0; r < n; r++) for (let c = 0; c < j; c++) {
                let a = first + r * (j + 1) + c, b = a + j + 1;
                m.tri(a, b + 1, b); m.tri(a, a + 1, b + 1);
            }
        }
        for (let k = 0; k < 18; k++) {
            let a = <f32>k * TAU / 18, e: f32 = k % 2 == 0 ? 0.045 : -0.045;
            let y = Mathf.sin(a), z = Mathf.cos(a), dy = z * 0.0035, dz = -y * 0.0035;
            for (let side = -1; side <= 1; side += 2) {
                let f = <f32>side;
                let p = m.vert(e, y * 0.03 + dy, z * 0.03 + dz, f, 0, 0, f, 0, 0);
                m.vert(e, y * 0.03 - dy, z * 0.03 - dz, f, 0, 0, f, 0, 0);
                m.vert(0, y * 0.44 - dy, z * 0.44 - dz, f, 0, 0, f, 0, 0);
                m.vert(0, y * 0.44 + dy, z * 0.44 + dz, f, 0, 0, f, 0, 0);
                if (side > 0) { m.tri(p, p + 2, p + 1); m.tri(p, p + 3, p + 2); } else { m.tri(p, p + 1, p + 2); m.tri(p, p + 2, p + 3); }
            }
        }
    } else if (kind == STARM) {
        for (let k = 0; k < 10; k++) {
            let a = <f32>k * TAU / 10, b = <f32>(k + 1) * TAU / 10;
            let ra: f32 = k % 2 == 0 ? 0.5 : 0.25;
            let rb: f32 = k % 2 == 0 ? 0.25 : 0.5;
            let ax = Mathf.sin(a) * ra, ay = Mathf.cos(a) * ra, bx = Mathf.sin(b) * rb, by = Mathf.cos(b) * rb;
            for (let e = -1; e <= 1; e += 2) {
                let z = <f32>e;
                let mx = (ax + bx), my = (ay + by);
                let p = m.vert(0, 0, z * 0.2, mx, my, z * 0.9, 0, 0, z);
                m.vert(ax, ay, 0, mx, my, z * 0.9, ax, ay, 0);
                m.vert(bx, by, 0, mx, my, z * 0.9, bx, by, 0);
                if (e > 0) m.tri(p, p + 2, p + 1); else m.tri(p, p + 1, p + 2);
            }
        }
    } else if (kind == NUGGET) {
        let px: Array<f32> = [], py: Array<f32> = [];
        for (let k = 0; k < 5; k++) {
            let a = <f32>k * TAU / 5;
            for (let j = 0; j < 5; j++) { let q = a + (<f32>j - 2) * 0.46; px.push(Mathf.sin(a) * 0.40 + Mathf.sin(q) * 0.10); py.push(Mathf.cos(a) * 0.40 + Mathf.cos(q) * 0.10); }
            px.push(Mathf.sin(a + TAU / 10) * 0.265); py.push(Mathf.cos(a + TAU / 10) * 0.265);
        }
        // its edge, an inked slope, a bright bevel, a face that swells to the middle
        press(m, px, py, [1, 1, 0.88, 0.76, 0], [-0.10, 0.10, 0.135, 0.185, 0.215]);
    } else if (kind == HULL) {
        press(m, [-0.5, -0.5, -0.38, 0.36, 0.5, 0.5, 0.42, -0.30], [-0.20, 0.26, 0.5, 0.5, 0.22, -0.30, -0.5, -0.5], [1, 1, 0.91, 0.90, 0], [-0.30, 0.30, 0.49, 0.5, 0.5]);
    } else if (kind == CAR) {
        car(m);
    } else if (kind == LAWN) {
        for (let k = 0; k < 40; k++) {
            let a = <f32>k * 2.4, r = 0.50 * Mathf.sqrt((<f32>k + 0.5) / 40), w = own(k, 5.3);
            blade(m, Mathf.cos(a) * r, Mathf.sin(a) * r, a + 5 * own(k, 7.1), 0.55 + 0.45 * w, 0.05 + 0.13 * own(k, 3.7), 0.0105, 2, own(k, 9.7));
        }
    } else if (kind == SEED) {
        for (let k = 0; k < 6; k++) {
            let a = <f32>k * 2.4 + 0.5, r = 0.05 + 0.09 * own(k, 2.3), h = 0.66 + 0.34 * own(k, 5.3), lean = 0.10 + 0.24 * own(k, 3.1);
            let x = Mathf.cos(a) * r, z = Mathf.sin(a) * r;
            blade(m, x, z, a, h, lean, 0.0050, 3, own(k, 9.7));
            // the head: two crossed leaves of seed, nodding on past the end of the stalk
            let tx = x + Mathf.cos(a) * lean, tz = z + Mathf.sin(a) * lean, ty = -0.5 + h, dx = Mathf.cos(a) * 0.055, dz = Mathf.sin(a) * 0.055;
            for (let e = 0; e < 2; e++) {
                let b = a + PI / 2 * <f32>e + 0.6, wx = Mathf.cos(b) * 0.020, wz = Mathf.sin(b) * 0.020;
                let q = tip(m, tx - dx * 0.8, ty - 0.055, tz - dz * 0.8, 0);
                tip(m, tx - wx, ty + 0.010, tz - wz, -0.5); tip(m, tx + wx, ty + 0.010, tz + wz, 0.5); tip(m, tx + dx * 1.7, ty + 0.095, tz + dz * 1.7, 0);
                m.tri(q, q + 1, q + 2); m.tri(q + 1, q + 3, q + 2);
            }
        }
        for (let k = 0; k < 5; k++) blade(m, 0.05 * Mathf.cos(<f32>k * 2.4), 0.05 * Mathf.sin(<f32>k * 2.4), <f32>k * 2.4, 0.34 + 0.2 * own(k, 4.4), 0.24, 0.012, 3, own(k, 8.8));
    } else {
        // a clump: blades of every length out of one root, bowing over further the longer they are
        for (let k = 0; k < 18; k++) {
            let a = <f32>k * 2.4, r = 0.17 * Mathf.sqrt((<f32>k + 0.5) / 18), w = own(k, 5.3);
            let h: f32 = 0.42 + 0.58 * w;
            blade(m, Mathf.cos(a) * r, Mathf.sin(a) * r, a + 1.2 * (own(k, 7.7) - 0.5), h, 0.08 + 0.36 * own(k, 3.1), 0.0165, 3, own(k, 9.7));
        }
    }
    return m;
}
// ---- the car ---
// four corners, a b c d round the outside, each with its own normal; part: 0 body, 1 cabin, 2 tyre, 3 rim, 4 black trim, 5 plain paint
function patch(m: Mesh, p: Array<f32>, n: Array<f32>, part: i32): void {
    let q = m.v.length / 9, id = <f32>part * 0.1, w = Mathf.sqrt(1 - id * id);
    for (let k = 0; k < 4; k++) m.vert(p[k * 3], p[k * 3 + 1], p[k * 3 + 2], n[k * 3], n[k * 3 + 1], n[k * 3 + 2], id, 0, w);
    m.tri(q, q + 1, q + 2); m.tri(q, q + 2, q + 3);
}
// which way four corners look; length 0 if there is nothing between them
function facing(p: Array<f32>): Array<f32> {
    let ax = p[6] - p[0], ay = p[7] - p[1], az = p[8] - p[2], bx = p[9] - p[3], by = p[10] - p[4], bz = p[11] - p[5];
    let x = ay * bz - az * by, y = az * bx - ax * bz, z = ax * by - ay * bx, l = Mathf.sqrt(x * x + y * y + z * z);
    return l < 0.00001 ? [0, 0, 0] : [x / l, y / l, z / l];
}
function flat(m: Mesh, p: Array<f32>, part: i32): void { let f = facing(p); if (f[0] == 0 && f[1] == 0 && f[2] == 0) return; patch(m, p, [f[0], f[1], f[2], f[0], f[1], f[2], f[0], f[1], f[2], f[0], f[1], f[2]], part); }
function block(m: Mesh, x: f32, y: f32, z: f32, a: f32, b: f32, c: f32, part: i32): void {
    flat(m, [x - a, y - b, z + c, x + a, y - b, z + c, x + a, y + b, z + c, x - a, y + b, z + c], part); flat(m, [x + a, y - b, z - c, x - a, y - b, z - c, x - a, y + b, z - c, x + a, y + b, z - c], part);
    flat(m, [x + a, y - b, z + c, x + a, y - b, z - c, x + a, y + b, z - c, x + a, y + b, z + c], part); flat(m, [x - a, y - b, z - c, x - a, y - b, z + c, x - a, y + b, z + c, x - a, y + b, z - c], part);
    flat(m, [x - a, y + b, z + c, x + a, y + b, z + c, x + a, y + b, z - c, x - a, y + b, z - c], part); flat(m, [x - a, y - b, z - c, x + a, y - b, z - c, x + a, y - b, z + c, x - a, y - b, z + c], part);
}
const AXLE: f32 = 1.32;
// half a slice across the body at z: from the middle underneath, out round the sill and the flank, to the middle of the top
function slice(z: f32, first: bool, last: bool, arch: bool): Array<f32> {
    let e = Mathf.max(0, Mathf.abs(z) - 1.80) / 0.35, w = 0.835 - 0.075 * e * e;
    let top: f32 = z < -0.85 ? 0.925 - 0.120 * Mathf.pow((-0.85 - z) / 1.3, 1.6) : (z > 1.35 ? 0.930 + 0.035 * clamp((z - 1.35) / 0.7, 0, 1) : 0.93);
    let d = Mathf.abs(Mathf.abs(z) - AXLE), a: f32 = arch ? 0.33 + Mathf.sqrt(Mathf.max(0, 0.1521 - d * d)) : 0, fl = 0.050 * Mathf.exp(-Mathf.pow(d / 0.50, 4));
    let x: Array<f32> = [0, w - 0.07, w - 0.012, w + fl, w + fl, w + fl * 0.7 + 0.012, w - 0.006, w - 0.020, w - 0.045, w - 0.11, 0];
    let y: Array<f32> = [0.20, 0.20, 0.225, 0.29, 0.565, 0.600, 0.622, top - 0.075, top - 0.025, top, top + 0.018];
    let o: Array<f32> = [];
    for (let k = 0; k < 11; k++) {
        let h = k < 7 ? Mathf.max(y[k], a) : y[k];
        // the bumpers stand out; above them nose and tail lean in
        let lean = (h < 0.60 ? 0.045 : (h > 0.63 ? -0.28 * (h - 0.63) : 0)) as f32;
        o.push(x[k]); o.push(h); o.push(z + (first ? -lean : (last ? lean : 0)) as f32);
    }
    return o;
}
function car(m: Mesh): void {
    // slices close together over the wheels, where the arches are cut
    let zs: Array<f32> = [-2.15], ar: Array<bool> = [false], N = 11;
    zs.push(-2.06); ar.push(false); zs.push(-1.90); ar.push(false);
    for (let q = -1; q <= 1; q += 2) {
        let c = <f32>q * AXLE; zs.push(c - 0.3905); ar.push(false);
        for (let k = 0; k <= 14; k++) { zs.push(c - 0.39 * Mathf.cos(PI * <f32>k / 14)); ar.push(true); }
        zs.push(c + 0.3905); ar.push(false);
        if (q < 0) for (let k = 0; k < 7; k++) { zs.push(-0.85 + 0.27 * <f32>k); ar.push(false); }
    }
    zs.push(1.90); ar.push(false); zs.push(2.06); ar.push(false); zs.push(2.15); ar.push(false);
    let n = zs.length, S: Array<Array<f32>> = [];
    for (let k = 0; k < n; k++) S.push(slice(zs[k], k == 0, k == n - 1, ar[k]));
    for (let e = -1; e <= 1; e += 2) for (let j = 0; j < N - 1; j++) {
        // corners of each facet along this strip, wound to look outwards on either side
        let P: Array<Array<f32>> = [], F: Array<Array<f32>> = [], f = <f32>e;
        for (let k = 0; k < n - 1; k++) {
            let a = S[k], b = S[k + 1], i = j * 3, u = i + 3;
            P.push(e > 0 ? [a[i], a[i + 1], a[i + 2], a[u], a[u + 1], a[u + 2], b[u], b[u + 1], b[u + 2], b[i], b[i + 1], b[i + 2]] : [f * a[i], a[i + 1], a[i + 2], f * b[i], b[i + 1], b[i + 2], f * b[u], b[u + 1], b[u + 2], f * a[u], a[u + 1], a[u + 2]]);
            F.push(facing(P[k]));
        }
        for (let k = 0; k < n - 1; k++) {
            let o = F[k]; if (o[0] == 0 && o[1] == 0 && o[2] == 0) continue;
            // smooth along the car, but not round a corner
            let nr: Array<f32> = [];
            for (let q = -1; q <= 1; q += 2) {
                let i = k + q, g = i < 0 || i >= n - 1 ? o : F[i], dot_ = g[0] * o[0] + g[1] * o[1] + g[2] * o[2], s: f32 = dot_ > 0.86 ? 1 : 0;
                nr.push(o[0] + g[0] * s); nr.push(o[1] + g[1] * s); nr.push(o[2] + g[2] * s);
            }
            let A: Array<f32> = [nr[0], nr[1], nr[2]], B: Array<f32> = [nr[3], nr[4], nr[5]];
            patch(m, P[k], e > 0 ? [A[0], A[1], A[2], A[0], A[1], A[2], B[0], B[1], B[2], B[0], B[1], B[2]] : [A[0], A[1], A[2], B[0], B[1], B[2], B[0], B[1], B[2], A[0], A[1], A[2]], j == 0 ? 4 : 0);
        }
    }
    // nose and tail
    for (let j = 0; j < N - 1; j++) {
        let i = j * 3, u = i + 3, a = S[0], b = S[n - 1];
        flat(m, [a[i], a[i + 1], a[i + 2], -a[i], a[i + 1], a[i + 2], -a[u], a[u + 1], a[u + 2], a[u], a[u + 1], a[u + 2]], 0);
        flat(m, [-b[i], b[i + 1], b[i + 2], b[i], b[i + 1], b[i + 2], b[u], b[u + 1], b[u + 2], -b[u], b[u + 1], b[u + 2]], 0);
    }
    // the cabin: rings with their corners cut off, one over another
    let Y: Array<f32> = [0.90, 1.335, 1.368, 1.385], X: Array<f32> = [0.765, 0.590, 0.545, 0.28], Zf: Array<f32> = [-0.88, -0.26, -0.20, 0.05], Zr: Array<f32> = [1.44, 0.88, 0.81, 0.56], R: Array<Array<f32>> = [];
    for (let k = 0; k < 4; k++) {
        let x = X[k], c: f32 = 0.055, a = Zf[k], b = Zr[k];
        R.push([x, a + c, x, b - c, x - c, b, c - x, b, -x, b - c, -x, a + c, c - x, a, x - c, a]);
    }
    for (let k = 0; k < 3; k++) for (let i = 0; i < 8; i++) {
        let j = (i + 1) % 8, a = R[k], b = R[k + 1];
        flat(m, [a[j * 2], Y[k], a[j * 2 + 1], a[i * 2], Y[k], a[i * 2 + 1], b[i * 2], Y[k + 1], b[i * 2 + 1], b[j * 2], Y[k + 1], b[j * 2 + 1]], 1);
    }
    let r = R[3], y = Y[3]; flat(m, [r[6], y, r[7], r[4], y, r[5], r[14], y, r[15], r[12], y, r[13]], 1);
    flat(m, [r[4], y, r[5], r[2], y, r[3], r[0], y, r[1], r[14], y, r[15]], 1); flat(m, [r[8], y, r[9], r[6], y, r[7], r[12], y, r[13], r[10], y, r[11]], 1);
    // wheels: tread, shoulder, wall, the lip of the rim and its dish
    let pr: Array<f32> = [0.20, 0.315, 0.330, 0.330, 0.312, 0.245, 0.236, 0.222, 0.215, 0.0], px: Array<f32> = [-0.11, -0.11, -0.09, 0.075, 0.100, 0.108, 0.112, 0.104, 0.045, 0.062], T = 24;
    for (let w = 0; w < 4; w++) {
        let e: f32 = w % 2 == 0 ? 1 : -1, z0 = (w < 2 ? -AXLE : AXLE) as f32;
        for (let j = 0; j < 9; j++) for (let k = 0; k < T; k++) {
            let a0 = TAU * <f32>k / <f32>T, a1 = TAU * <f32>(k + 1) / <f32>T, dr = pr[j + 1] - pr[j], dx = px[j + 1] - px[j], P: Array<f32> = [], Q: Array<f32> = [];
            for (let c = 0; c < 4; c++) {
                let i = c == 0 || c == 3 ? j : j + 1, a = (e > 0 ? c >= 2 : c < 2) ? a0 : a1, co = Mathf.cos(a), si = Mathf.sin(a);
                P.push(e * (0.755 + px[i])); P.push(0.33 + pr[i] * co); P.push(z0 + pr[i] * si); Q.push(-e * dr); Q.push(dx * co); Q.push(dx * si);
            }
            patch(m, P, Q, j < 5 ? 2 : 3);
        }
        // the brake behind it
        block(m, e * 0.775, 0.45, z0 + 0.06, 0.018, 0.055, 0.075, 6);
    }
    // a splitter, a diffuser, sills, mirrors on their stalks, two pipes
    block(m, 0, 0.185, -2.13, 0.74, 0.012, 0.13, 4); block(m, 0, 0.200, 2.10, 0.60, 0.012, 0.12, 4);
    for (let e = -1; e <= 1; e += 2) {
        let f = <f32>e; block(m, f * 0.845, 0.200, 0, 0.035, 0.018, 0.88, 4); block(m, f * 0.82, 0.955, -0.60, 0.07, 0.012, 0.022, 4); block(m, f * 0.915, 0.990, -0.60, 0.080, 0.050, 0.045, 5); block(m, f * 0.915, 0.990, -0.552, 0.068, 0.038, 0.004, 4);
        block(m, f * 0.46, 0.255, 2.20, 0.055, 0.030, 0.03, 4);
    }
}
function own(k: i32, s: f32): f32 { return Mathf.abs(Mathf.sin(<f32>k * s + 1)); }
function tip(m: Mesh, x: f32, y: f32, z: f32, across: f32): i32 { return m.vert(x, y, z, x, 0.8, z, across, 0.75, Mathf.sqrt(0.4375 - across * across)); }
// one blade of grass from its root, bowed towards a: a curve in n joints that narrows to a point, seen from both sides
function blade(m: Mesh, x: f32, z: f32, a: f32, h: f32, lean: f32, wide: f32, n: i32, id: f32): void {
    let ca = Mathf.cos(a), sa = Mathf.sin(a), sy = 0.6 * id;
    let first = m.v.length / 9;
    for (let j = 0; j <= n; j++) {
        let t = <f32>j / <f32>n, w = wide * (1 - t * t * 0.75), d = lean * t * t, y = -0.5 + h * (t - 0.16 * lean * t * t);
        for (let e = -1; e <= 1; e += 2) {
            if (j == n && e > 0) break;
            let f: f32 = j == n ? 0 : <f32>e, sx = 0.6 * f;
            m.vert(x + ca * d - sa * w * f, y, z + sa * d + ca * w * f, ca * 0.35 - sa * f * 0.35, 0.85, sa * 0.35 + ca * f * 0.35, sx, sy, Mathf.sqrt(1 - sx * sx - sy * sy));
        }
    }
    for (let j = 0; j < n; j++) {
        let q = first + j * 2;
        m.tri(q, q + 1, q + 2);
        if (j < n - 1) m.tri(q + 1, q + 3, q + 2);
    }
}
