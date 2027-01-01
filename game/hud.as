// Everything flat: the menus and the readouts of the ride, all cut from leaning slabs of indigo and coral.
import { Context } from "rive/host";
import { Renderer } from "rive/renderer";
import { Path } from "rive/path";
import { Gradient, GradientStop, Paint, PaintStyle, StrokeCap, StrokeJoin } from "rive/paint";
import { Mat2D } from "rive/mat2d";
import { Vector } from "rive/vector";
import { Color } from "rive/color";
import { Image, ImageSampler } from "rive/image";
import { BlendMode } from "rive/paint";
import { Font, Text, TextRunStyle } from "rive/text";
import { clamp, damp, lerp, smooth, PI } from "./util";
import { Gfx } from "./gfx";
import { curve, lake, L, mid, PLACE, split, three } from "./track";
import { BIKE, BIKES, MODE, OVER, PICKS, READY, RIDE, RIDER, RIDERS, SPOT, HOURS, ORDER, PLACELINE, PLACES, SKIES, TIMES, TITLE, World } from "./state";
import { spotOf } from "./sim";

const INK: Color = 0xFF1B1842;
const WHITE: Color = 0xFFFFF6E8;
const HOT: Color = 0xFFFF7448;
const BLUE: Color = 0xFF49D9DC;
const LEAN: f32 = 0.2;   // how far everything leans over
let BOW: f32 = 0.17;   // how much the screen everything is on is curved round whoever looks at it
// where the middle of a capital sits below the top of its line
const MID: f32 = 0.65;
const ASK: Array<string> = ["CHOOSE YOUR RIDER", "CHOOSE YOUR BIKE", "CHOOSE YOUR MODE", "CHOOSE YOUR ROAD"];
const STATS: Array<string> = ["SPEED", "HANDLING", "AIR", "GRIP"];
const TH: Array<string> = ["st", "nd", "rd", "th", "th"];
const LEVELS: Array<string> = ["MELLOW", "KEEN", "FIERCE"];

class Line {
    t: Text;
    w: f32 = 0;
    // cut into letters, or into words if it is small print, with how far along each begins: so it can go round a curve
    bits: Array<Text> = []; at: Array<f32> = []; wd: Array<f32> = [];
    constructor(t: Text) { this.t = t; }
}
// what a click can mean
export const A_NEXT: i32 = 1;
export const A_LEFT: i32 = 2;
export const A_RIGHT: i32 = 3;
export const A_BACK: i32 = 4;
export const A_CAM: i32 = 5;
export const A_MENU: i32 = 6;
export const A_SOUND: i32 = 7;
export const A_PICK: i32 = 10;    // + which
export const A_RIVALS: i32 = 40;  // + how many
export const A_LEVEL: i32 = 50;   // + which
export const A_SKY: i32 = 60;     // + which

export class Hud {
    big: Font? = null;
    small: Font? = null;
    cache: Map<string, Line> = new Map<string, Line>();
    fill: Paint = new Paint();
    pen: Paint = new Paint();
    r: Renderer? = null;
    veil: Paint? = null;
    veilW: f32 = 0; veilA: f32 = 0;
    art: Map<string, Image> = new Map<string, Image>();
    wipe: f32 = -1;   // 0 to 1 while a page is changing
    head: string = ""; headT: f32 = 0;
    w: f32 = 0; h: f32 = 0; k: f32 = 1;
    hits: Array<f32> = [];   // x, y, w, h, action
    px: f32 = -1; py: f32 = -1;
    show: f32 = 0;
    page: i32 = -1; pageT: f32 = 0;
    t: f32 = 0;
    bars: StaticArray<f32> = [0, 0, 0, 0];
    speed: f32 = 0; boost: f32 = 0;
    place: i32 = 0; placeT: f32 = 0;

    load(ctx: Context): void {
        this.big = ctx.font("Display");
        this.small = ctx.font("Label");
        for (let k = 0; k < RIDERS.length; k++) this.take(ctx, "face" + k.toString());
        for (let k = 0; k < BIKES.length; k++) this.take(ctx, "bike" + k.toString());
        for (let k = 0; k < 3; k++) this.take(ctx, "time" + k.toString());
        for (let k = 0; k < 5; k++) this.take(ctx, "place" + k.toString());
        for (let k = 0; k < 2; k++) this.take(ctx, "mode" + k.toString());
        this.take(ctx, "logo");
        this.pen.style = PaintStyle.stroke;
        this.pen.join = StrokeJoin.round;
        this.pen.cap = StrokeCap.round;
        this.fill.style = PaintStyle.fill;
    }
    private take(ctx: Context, name: string): void { let im = ctx.image(name); if (im != null) this.art.set(name, im); }
    // ---- drawing ---------------------------------------------------------------------------------
    private line(s: string, size: f32, big: bool): Line? {
        let f = big ? this.big : this.small;
        if (f == null) return null;
        let q = Mathf.round(size);
        let key = (big ? "b" : "s") + q.toString() + "|" + s;
        if (this.cache.has(key)) return this.cache.get(key);
        if (this.cache.size > 300) this.cache.clear();
        let t = new Text();
        let st = new TextRunStyle(f);
        st.size = q;
        t.append(s, st);
        let l = new Line(t);
        if (t.lineCount > 0) l.w = t.line(0).width;
        this.cut(l, s, st, q > 26 * this.k);
        this.cache.set(key, l);
        return l;
    }
    private cut(l: Line, s: string, st: TextRunStyle, letters: bool): void {
        let i = 0;
        while (i < s.length) {
            let j = i + 1;
            if (!letters) { while (j < s.length && s.charAt(j) != " ") j++; }
            let part = s.substring(i, j), upTo = new Text(), own = new Text();
            if (part != " ") {
                upTo.append(s.substring(0, j), st); own.append(part, st);
                let w: f32 = own.lineCount > 0 ? own.line(0).width : 0, e: f32 = upTo.lineCount > 0 ? upTo.line(0).width : 0;
                l.bits.push(own); l.at.push(e - w); l.wd.push(w);
            }
            i = j;
        }
    }
    // ---- the curve: the middle of the screen stands further off than its sides, so what is level bows towards the middle
    private flat: i32 = 0; // over 0: drawn as it is
    private bend(x: f32): f32 { let u = (x - this.w / 2) / (this.w / 2); return this.flat > 0 ? 1 : (1 + BOW * Mathf.min(1.2, u * u)) / (1 + BOW); }
    private by(x: f32, y: f32): f32 { return this.h / 2 + (y - this.h / 2) * this.bend(x); }
    // what a small piece round x, y has done to it
    private local(x: f32, y: f32): Mat2D {
        if (this.flat > 0) return Mat2D.withTranslation(x, y);
        let d: f32 = 4, y0 = this.by(x, y);
        return Mat2D(1, (this.by(x + d, y) - this.by(x - d, y)) / (2 * d), 0, this.bend(x), x, y0);
    }
    // a run of corners, bent; long edges are cut up so that they follow
    private outline(a: Array<f32>, closed: bool, p: Path = new Path()): Path {
        let n = a.length, step = 26 * this.k, ends = closed ? n : n - 2;
        p.moveTo(Vector.xy(a[0], this.by(a[0], a[1])));
        for (let k = 0; k < ends; k += 2) {
            let x0 = a[k], y0 = a[k + 1], x1 = a[(k + 2) % n], y1 = a[(k + 3) % n], m = this.flat > 0 ? 1 : <i32>clamp(Mathf.ceil(Mathf.abs(x1 - x0) / step), 1, 48);
            for (let j = 1; j <= m; j++) { if (closed && k == n - 2 && j == m) break; let f = <f32>j / <f32>m, x = lerp(x0, x1, f); p.lineTo(Vector.xy(x, this.by(x, lerp(y0, y1, f)))); }
        }
        if (closed) p.close();
        return p;
    }
    wide(s: string, size: f32, big: bool): f32 {
        let l = this.line(s, size, big);
        return l == null ? 0 : l.w;
    }
    // y is the middle of the capitals; align 0 left, 0.5 centre, 1 right
    text(s: string, x: f32, y: f32, size: f32, col: Color, align: f32 = 0, big: bool = true, edge: f32 = 0, edgeCol: Color = INK): void {
        let r = this.r;
        let l = this.line(s, size, big);
        if (r == null || l == null || size < 2) return;
        let x0 = x - l.w * align, up = Mathf.round(size) * MID;
        this.pen.color = edgeCol; this.pen.thickness = edge; this.fill.color = col;
        if (this.flat > 0) {
            r.save();
            r.transform(Mat2D.withTranslation(x0, y - up));
            if (edge > 0) l.t.draw(r, this.pen);
            l.t.draw(r, this.fill);
            r.restore();
            return;
        }
        // all the edges first, so that no letter's edge lies on its neighbour
        for (let pass = edge > 0 ? 0 : 1; pass < 2; pass++) for (let k = 0; k < l.bits.length; k++) {
            let half = l.wd[k] / 2;
            r.save();
            r.transform(this.local(x0 + l.at[k] + half, y));
            r.transform(Mat2D.withTranslation(-half, -up));
            l.bits[k].draw(r, pass == 0 ? this.pen : this.fill);
            r.restore();
        }
    }
    private push(x: f32, y: f32, rot: f32 = 0, s: f32 = 1): void {
        let r = this.r!;
        r.save();
        r.transform(this.local(x, y));
        this.flat++;
        if (rot != 0) r.transform(Mat2D.withRotation(rot));
        if (s != 1) r.transform(Mat2D.withScale(s, s));
    }
    private pop(): void { this.r!.restore(); this.flat--; }
    // rounded; r is the corner
    private pill(x: f32, y: f32, w: f32, h: f32, col: Color, rad: f32 = 999): void {
        let r = this.r;
        if (r == null || w <= 0 || h <= 0) return;
        r.save(); r.transform(this.local(x + w / 2, y + h / 2)); r.drawPath(this.round(-w / 2, -h / 2, w, h, rad), this.paint(col)); r.restore();
    }
    private paint(col: Color): Paint { this.fill.color = col; return this.fill; }
    private round(x: f32, y: f32, w: f32, h: f32, rad: f32): Path {
        let q = Mathf.min(rad, Mathf.min(w, h) / 2), c = q * 0.448;
        let p = new Path();
        p.moveTo(Vector.xy(x + q, y));
        p.lineTo(Vector.xy(x + w - q, y)); p.cubicTo(Vector.xy(x + w - c, y), Vector.xy(x + w, y + c), Vector.xy(x + w, y + q));
        p.lineTo(Vector.xy(x + w, y + h - q)); p.cubicTo(Vector.xy(x + w, y + h - c), Vector.xy(x + w - c, y + h), Vector.xy(x + w - q, y + h));
        p.lineTo(Vector.xy(x + q, y + h)); p.cubicTo(Vector.xy(x + c, y + h), Vector.xy(x, y + h - c), Vector.xy(x, y + h - q));
        p.lineTo(Vector.xy(x, y + q)); p.cubicTo(Vector.xy(x, y + c), Vector.xy(x + c, y), Vector.xy(x + q, y));
        p.close();
        return p;
    }
    private poly(a: Array<f32>, col: Color): void {
        let r = this.r;
        if (r == null) return;
        // fills only show when they wind clockwise
        let n = a.length, area: f32 = 0;
        for (let k = 0; k < n; k += 2) area += a[k] * a[(k + 3) % n] - a[(k + 2) % n] * a[k + 1];
        let q = a;
        if (area < 0) { q = [a[0], a[1]]; for (let k = n - 2; k > 0; k -= 2) { q.push(a[k]); q.push(a[k + 1]); } }
        r.drawPath(this.outline(q, true), this.paint(col));
    }
    private stroke(a: Array<f32>, w: f32, col: Color): void {
        let r = this.r;
        if (r == null || a.length < 4) return;
        this.pen.color = col; this.pen.thickness = w;
        r.drawPath(this.outline(a, false), this.pen);
    }
    private oval(x: f32, y: f32, a: f32, b: f32, col: Color): void { this.pill(x - a, y - b, a * 2, b * 2, col); }
    private arc(x: f32, y: f32, r: f32, a0: f32, a1: f32, w: f32, col: Color): void {
        if (a1 - a0 < 0.01) return;
        let q: Array<f32> = [], n = <i32>Mathf.ceil((a1 - a0) / 0.12) + 1;
        for (let k = 0; k <= n; k++) { let a = lerp(a0, a1, <f32>k / <f32>n); q.push(x + r * Mathf.cos(a)); q.push(y + r * Mathf.sin(a)); }
        this.stroke(q, w, col);
    }
    private star(x: f32, y: f32, r: f32, col: Color, rot: f32 = 0): void {
        let q: Array<f32> = [];
        for (let k = 0; k < 10; k++) {
            let a = <f32>k * PI / 5 + rot;
            let e: f32 = k % 2 == 0 ? r : r * 0.52;
            q.push(x + Mathf.sin(a) * e); q.push(y - Mathf.cos(a) * e);
        }
        this.poly(q, col);
    }
    private hit(x: f32, y: f32, w: f32, h: f32, act: i32): bool {
        this.hits.push(x); this.hits.push(y); this.hits.push(w); this.hits.push(h); this.hits.push(<f32>act);
        let q = this.back(this.px, this.py);
        return this.px >= x && this.px <= x + w && q >= y && q <= y + h;
    }
    // where on the uncurved page a point of the screen is
    private back(x: f32, y: f32): f32 { return this.h / 2 + (y - this.h / 2) / this.bend(x); }
    action(px: f32, y: f32): i32 {
        let py = this.back(px, y);
        for (let k = this.hits.length - 5; k >= 0; k -= 5) {
            if (px >= this.hits[k] && px <= this.hits[k] + this.hits[k + 2] && py >= this.hits[k + 1] && py <= this.hits[k + 1] + this.hits[k + 3]) return <i32>this.hits[k + 4];
        }
        return 0;
    }

    draw(r: Renderer, w: World, g: Gfx, width: f32, height: f32, dt: f32): void {
        this.r = r;
        this.fit(width, height);
        this.t = w.time;
        this.hits = [];
        if (w.bare > 0) return;
        this.show = damp(this.show, 1, 9, dt);
        if (w.mode == TITLE) this.title(w);
        else if (w.mode < READY) this.choose(w, dt);
        else {
            if (w.mode != OVER) { this.tags(w, g); this.race(w, dt); this.shout(w); }
            if (w.mode == READY) this.count(w);
            if (this.touch || this.hand > 0) this.coach(w);
            if (w.mode == OVER) this.over(w);
            if (w.paused) this.pause(w);
        }
        if (this.wipe >= 0) this.curtain(this.wipe);
    }
    // The shape of the window: 0 a desk, 1 upright in the hand, 2 on its side in the hand. In the hand everything is larger and there is less of it
    hand: i32 = 0; touch: bool = false; knows: i32 = 0;
    private pt(a: f32, b: f32): f32 { return (this.hand == 2 ? b : a) * this.k; } // a upright, b on its side
    fit(width: f32, height: f32): void {
        this.w = width; this.h = height;
        this.hand = width < height ? 1 : (height < 540 ? 2 : 0);
        this.k = this.hand == 1 ? Mathf.min(width / 640, height / 1060) : (this.hand == 2 ? Mathf.min(height / 610, width / 1000) : Mathf.min(height / 944, width / 1270));
        BOW = this.hand == 1 ? 0.05 : (this.hand == 2 ? 0.11 : 0.17);
    }
    fresh(): void { this.show = 0; this.head = ""; }

    // ---- the slanted pieces everything is made of ------------------------------------------------
    // x is the lower left corner and x + w the upper right one
    private slab(x: f32, y: f32, w: f32, h: f32, col: Color): void {
        if (w > 0 && h > 0) this.poly(this.shape(x, y, w, h), col);
    }
    private shape(x: f32, y: f32, w: f32, h: f32): Array<f32> { let e = h * LEAN; return [x + e, y, x + w, y, x + w - e, y + h, x, y + h]; }
    private frame(x: f32, y: f32, w: f32, h: f32, t: f32, col: Color): void {
        this.slab(x - t * 1.2, y - t, w + t * 2.4, h + t * 2, col);
    }
    // dark, with a coral line under it
    private chip(x: f32, y: f32, w: f32, h: f32, over: bool = false, line: Color = HOT): void {
        let u = 4 * this.k;
        this.slab(x, y, w, h, over ? 0xF03C3780 : 0xF01B1842);
        this.slab(x, y + h - u, w - (h - u) * LEAN, u, line);
    }
    private fade(c: Color, a: f32): Color {
        return (<u32>(<f32>(c >> 24) * clamp(a, 0, 1)) << 24) | (c & 0xFFFFFF);
    }
    // a picture cropped to fill a slab
    private pic(name: string, x: f32, y: f32, w: f32, h: f32, dim: f32): void {
        let r = this.r;
        if (r == null) return;
        this.slab(x, y, w, h, 0xFF5A5490);
        if (!this.art.has(name)) return;
        let im = this.art.get(name);
        if (im.width == 0) return;
        let p = this.outline(this.shape(x, y, w, h), true);
        let iw = <f32>im.width, ih = <f32>im.height, s = Mathf.max(w / iw, h / ih) * 1.04;
        r.save();
        r.clipPath(p);
        r.transform(this.local(x + w / 2, y + h / 2)); r.transform(Mat2D.withTranslation(-iw * s / 2, -ih * s / 2 - (name.startsWith("face") ? Mathf.min((ih * s - h) / 2, ih * s * 0.10) : 0)));
        r.transform(Mat2D.withScale(s, s));
        r.drawImage(im, ImageSampler(), BlendMode.srcOver, 1);
        r.restore();
        if (dim > 0) this.slab(x, y, w, h, this.fade(0xFF1B1842, dim));
    }
    // a picture over its name; the chosen one stands out in coral
    private tile(name: string, art: string, x: f32, y: f32, w: f32, h: f32, foot: f32, size: f32, on: bool, act: i32): void {
        let k = this.k, over = this.hit(x, y, w, h, act), e = foot * LEAN;
        if (on) { this.frame(x, y, w, h, 7.5 * k, this.fade(BLUE, 0.35 + 0.25 * Mathf.sin(this.t * 3))); this.frame(x, y, w, h, 5 * k, HOT); }
        this.pic(art, x + e, y, w - e, h - foot, on ? 0 : (over ? 0.08 : 0.30));
        let f = foot * LEAN;
        this.slab(x, y + h - foot, w - (h - foot) * LEAN, foot, on ? HOT : 0xF01B1842);
        this.text(name, x + (w - (h - foot) * LEAN) / 2, y + h - foot / 2, size, on ? INK : WHITE, 0.5);
        if (!on) this.slab(x, y + h - 3 * k, w - (h - 3 * k) * LEAN, 3 * k, over ? HOT : 0xFFA09ACB);
    }
    private main_(s: string, x: f32, y: f32, w: f32, h: f32, act: i32): void {
        let over = this.hit(x, y, w, h, act);
        this.slab(x, y, w, h, over ? WHITE : HOT);
        // a glint crosses it every few seconds; two threads of light at its back
        let g = this.t * 0.42 % 1, z = smooth(0, 0.4, g) * (w + 60 * this.k) - 30 * this.k; if (g < 0.4 && z > 0 && z + 24 * this.k < w) this.slab(x + z, y, 24 * this.k + h * LEAN < w - z ? 24 * this.k + h * LEAN : w - z, h, 0x50FFFFFF);
        this.slab(x - 9 * this.k, y, 5 * this.k + h * LEAN, h, BLUE); this.text(s, x + w / 2, y + h / 2, h * 0.50, INK, 0.5);
    }
    private small_(s: string, x: f32, y: f32, w: f32, h: f32, act: i32): void {
        let over = this.hit(x, y, w, h, act), cx = x + w / 2, cy = y + h / 2 - 2 * this.k, q = h * 0.17, col = over ? HOT : WHITE;
        this.chip(x, y, w, h, over);
        if (s == "<") this.stroke([cx + q * 0.6, cy - q, cx - q * 0.7, cy, cx + q * 0.6, cy + q], 3.6 * this.k, col);
        else if (s == ">") this.stroke([cx - q * 0.6, cy - q, cx + q * 0.7, cy, cx - q * 0.6, cy + q], 3.6 * this.k, col);
        else this.text(s, cx, cy, (h > 60 * this.k ? 34 : 22) as f32 * this.k, col, 0.5);
    }
    // the page darkens towards the words, and the picture stays whole behind them
    private shade(a: f32): void {
        let r = this.r!, W: f32 = this.hand == 2 ? 0.80 : 0.62;
        if (this.veil == null || this.veilW != this.w + this.h * 7 || this.veilA != a) {
            let q = new Paint(), c = <u32>(a * 255);
            q.gradient = Gradient.linear(this.hand == 1 ? Vector.xy(0, this.h) : Vector.xy(0, 0), this.hand == 1 ? Vector.xy(0, this.h * 0.20) : Vector.xy(this.w * W, 0), [GradientStop(0, (c << 24) | 0x1B1842), GradientStop(this.hand == 1 ? 0.62 : 0.45, (<u32>(a * 190) << 24) | 0x1B1842), GradientStop(1, 0x001B1842)]);
            this.veil = q; this.veilW = this.w + this.h * 7; this.veilA = a;
        }
        let p = new Path(), x: f32 = this.hand == 1 ? this.w : this.w * W, y: f32 = this.hand == 1 ? this.h * 0.20 : 0;
        p.moveTo(Vector.xy(0, y)); p.lineTo(Vector.xy(x, y)); p.lineTo(Vector.xy(x, this.h)); p.lineTo(Vector.xy(0, this.h)); p.close();
        r.drawPath(p, this.veil!);
    }
    // from page to page: a leaning edge runs across, a thread of light first, then coral, then white, then ink over everything;
    // and off again the same way. Before a ride it stays a while and says where we are going
    far: bool = false;
    private curtain(t: f32): void {
        let k = this.k, W = this.w, H = this.h, e = H * LEAN, hold: f32 = this.far ? 0.21 : 0.46, all = W + e + 330 * k;
        let a = smooth(0, hold, t), c = smooth(1 - hold, 1, t), x = -290 * k + (all + 140 * k) * a, y = -160 * k + (all + 140 * k) * c - 150 * k * (1 - c);
        this.flat++;
        // the front of it is bowed forward like a wave
        let band = (p: f32, w: f32, col: Color, z: Hud, h: f32, l: f32): void => {
            let o: Array<f32> = [], n = 14;
            for (let i = 0; i <= n; i++) { let f = <f32>i / <f32>n, u = 2 * f - 1; o.push(p + w - l * f + (1 - u * u) * 130 * z.k); o.push(h * f); }
            for (let i = n; i >= 0; i--) { let f = <f32>i / <f32>n, u = 2 * f - 1; o.push(p - l * f + (1 - u * u) * 130 * z.k); o.push(h * f); }
            z.poly(o, col);
        };
        if (c <= 0) {
            band(-W - 400 * k, x + W + 401 * k, INK, this, H, e); band(x, 62 * k, WHITE, this, H, e); band(x + 61 * k, 70 * k, HOT, this, H, e); band(x + 146 * k, 5 * k, BLUE, this, H, e); band(x + 160 * k, 2 * k, BLUE, this, H, e);
        } else {
            band(y, W * 2 + 400 * k, INK, this, H, e); band(y - 61 * k, 62 * k, WHITE, this, H, e); band(y - 130 * k, 70 * k, HOT, this, H, e); band(y - 146 * k, 5 * k, BLUE, this, H, e);
        }
        this.flat--;
        if (!this.far) return;
        let q = clamp((t - hold) / (1 - 2 * hold), 0, 1), o = smooth(0, 0.14, q) * (1 - smooth(0.93, 1, q)), b = this.hand == 2 ? -380 * k : H - 944 * k, X = 57 * k + (1 - smooth(0, 0.2, q)) * 80 * k; if (o <= 0) return;
        for (let i = 0; i < 7; i++) this.poly([W * 0.52 + <f32>i * 120 * k, 0, W * 0.52 + <f32>i * 120 * k + 54 * k, 0, W * 0.52 + <f32>i * 120 * k + 54 * k - e, H, W * 0.52 + <f32>i * 120 * k - e, H], this.fade(0xFF2A2660, o * (0.30 + 0.30 * Mathf.sin(t * 9 - <f32>i))));
        this.text("GET READY", X, b + 610 * k, 25 * k, this.fade(HOT, o)); this.text(PLACES[this.going], X, b + 690 * k, (this.hand == 1 ? 100 : 128) as f32 * k, this.fade(WHITE, o)); this.text(PLACELINE[this.going], X, b + 768 * k, 23 * k, this.fade(WHITE, o), 0, false);
        let done = smooth(0.05, 0.92, q), w = (this.hand == 1 ? 520 : 560) as f32 * k; this.text((<i32>(done * 100)).toString() + "%", X + w, b + 822 * k, 23 * k, this.fade(BLUE, o), 1);
        for (let i = 0; i < 28; i++) this.slab(X + <f32>i * w / 28, b + 842 * k, w / 31, 13 * k, this.fade(<f32>i < done * 28 ? HOT : 0xFF3B3672, o));
    }
    going: i32 = 0;

    // ---- menus -----------------------------------------------------------------------------------
    private keys(x: f32, y: f32, gap: f32): void {
        let k = this.k;
        let a: Array<string> = ["W", "pedal", "A / D", "steer", "S", "brake", "SPACE", "hold, let go to hop", "SHIFT", "sprint", "C", "camera", "P", "pause", "M", "sound"];
        let c: Array<string> = ["A / D", "spin", "S", "backflip", "W", "frontflip", "J", "tabletop", "K", "superman", "L", "tailwhip", "U", "barspin", "I", "no hander", "O", "can-can"];
        let head = y - gap * 1.25, x2 = x + 316 * k;
        this.text("ON THE ROAD", x, head, 21 * k, BLUE); this.text("IN THE AIR", x2, head, 21 * k, BLUE);
        for (let i = 0; i < a.length; i += 2) { let yy = y + <f32><i32>(i / 2) * gap; this.text(a[i], x, yy, 22 * k, HOT); this.text(a[i + 1], x + 78 * k, yy, 18 * k, WHITE, 0, false); }
        for (let i = 0; i < c.length; i += 2) { let yy = y + <f32><i32>(i / 2) * gap; this.text(c[i], x2, yy, 22 * k, HOT); this.text(c[i + 1], x2 + 68 * k, yy, 18 * k, WHITE, 0, false); }
    }
    // the name of the game, art/logo.png, as large as goes into w by h; s: 0 to 1 while it comes in from the left
    private logo(x: f32, y: f32, w: f32, h: f32, s: f32 = 1): void {
        let r = this.r;
        if (r == null || !this.art.has("logo")) return;
        let im = this.art.get("logo");
        if (im.width == 0) return;
        let iw = <f32>im.width, ih = <f32>im.height, z = Mathf.min(w / iw, h / ih), q = z * (0.7 + 0.3 * s);
        r.save();
        r.transform(this.local(x + iw * z / 2 - (1 - s) * 420 * this.k, y + ih * z / 2)); r.transform(Mat2D.withTranslation(-iw * q / 2, -ih * q / 2)); r.transform(Mat2D.withScale(q, q));
        r.drawImage(im, ImageSampler(), BlendMode.srcOver, clamp(s * 1.5, 0, 1));
        r.restore();
    }
    private title(w: World): void {
        let k = this.k, b = this.h - 944 * k, x = 57 * k;
        this.shade(0.86);
        if (this.hand > 0) { this.titleHand(); return; }
        this.logo(x - 24 * k, 26 * k, 720 * k, 450 * k, this.show);
        this.text("Make a room for five, or take on the bots.", x, b + 520 * k, 23 * k, WHITE, 0, false);
        this.main_("RIDE", 49 * k, b + 550 * k, 200 * k, 74 * k, A_NEXT);
        if (this.touch) this.ways(x, b + 690 * k, 41 * k); else this.keys(x, b + 690 * k, 27.5 * k);
    }
    // four measures in ten blocks each, side by side on one dark bar; what somebody is good at is lit
    private stats(st: Array<f32>, x: f32, y: f32, dt: f32): void {
        let k = this.k, cell = 158 * k, h = 56 * k;
        this.slab(x, y, cell * 4 + 34 * k, h, 0xE61B1842); this.slab(x, y + h - 2 * k, cell * 4 + 34 * k - (h - 2 * k) * LEAN, 2 * k, this.fade(BLUE, 0.55));
        for (let i = 0; i < 4; i++) {
            this.bars[i] = damp(this.bars[i], st[i], 9, dt);
            let q = x + 27 * k + <f32>i * cell, good = st[i] >= 8, c = good ? HOT : WHITE;
            this.text(STATS[i], q, y + 19 * k, 20 * k, c); this.text((<i32>st[i]).toString(), q + 136 * k, y + 19 * k, 20 * k, good ? HOT : 0xFFA09ACB, 1);
            for (let j = 0; j < 10; j++) this.slab(q - 3 * k + <f32>j * 13.8 * k, y + 34 * k, 13.2 * k, 12 * k, <f32>j + 0.5 < this.bars[i] ? c : 0xFF45407C);
        }
    }
    private toggle(s: string, x: f32, y: f32, w: f32, on: bool, act: i32, h: f32 = 0): f32 {
        let k = this.k, big = h > 0; if (!big) h = 50 * k; let over = this.hit(x, y, w, h, act);
        if (on) this.slab(x, y, w, h, HOT); else this.chip(x, y, w, h, over);
        this.text(s, x + w / 2, y + h / 2 - (on ? 0 : 2 * k), (big ? 28 : 23) as f32 * k, on ? INK : WHITE, 0.5);
        return w + 6 * k;
    }
    private choose(w: World, dt: f32): void {
        let k = this.k, m = w.mode, b = this.h - 944 * k, x = 57 * k;
        this.going = w.place;
        this.shade(0.88);
        let race = w.pickM == 0;
        if (m != this.page) { this.page = m; this.pageT = 0; }
        this.pageT += dt;
        let head = m == RIDER ? RIDERS[w.pickR].name : (m == BIKE ? BIKES[w.pickB].name : (m == MODE ? (race ? "RACE" : "FREE RIDE") : PLACES[w.place]));
        let line = m == RIDER ? RIDERS[w.pickR].line : (m == BIKE ? BIKES[w.pickB].line : (m == MODE ? (race ? "Two laps. They are not here to wave." : "No clock and no finish. Just you and the road.") : PLACELINE[w.place]));
        if (head != this.head) { this.head = head; this.headT = 0; }
        this.headT += dt;
        if (this.hand > 0) { this.chooseHand(w, head, line, dt); return; }
        let top = b + (m == RIDER || m == BIKE ? 418 : 372) * k;
        // which page this is, and how many there are
        this.text(ASK[m - RIDER], x, top, 25 * k, HOT); let aw = x + this.wide(ASK[m - RIDER], 25 * k, true) + 18 * k;
        for (let i = 0; i < 2; i++) this.slab(aw + <f32>i * 27 * k, top - 5 * k, 26 * k, 9 * k, m == RIDER + i ? BLUE : (m > RIDER + i ? 0xFFF6EEE2 : 0x70A09ACB));
        // the name comes up out of the dark, a hair-thin bar of light running along under it
        let a = smooth(0, 0.26, this.headT), size = Mathf.min(126 * k, 126 * k * 640 * k / Mathf.max(1, this.wide(head, 126 * k, true)));
        this.text(head, x + (1 - a) * 26 * k, top + 76 * k, size, this.fade(WHITE, 0.10 + 0.90 * a));
        this.text(line, x, top + 150 * k, 23 * k, WHITE, 0, false);
        let run = smooth(0, 0.55, this.headT); if (run < 1) this.slab(x + run * 560 * k, top + 128 * k, 150 * k * (1 - run), 3 * k, BLUE);
        if (m == RIDER) {
            this.stats(RIDERS[w.pickR].st, x - 7 * k, b + 598 * k, dt);
            for (let i = 0; i < PICKS; i++) this.tile(RIDERS[i].name, "face" + i.toString(), x - 9 * k + <f32>i * 134 * k - this.late(i) * k, b + 670 * k, 148 * k, 136 * k, 32 * k, 24 * k, i == w.pickR, A_PICK + i);
        } else if (m == BIKE) {
            this.stats(BIKES[w.pickB].st, x - 7 * k, b + 598 * k, dt);
            for (let i = 0; i < BIKES.length; i++) this.tile(BIKES[i].name, "bike" + i.toString(), x - 9 * k + <f32>i * 122 * k - this.late(i) * k, b + 670 * k, 136 * k, 130 * k, 30 * k, 20 * k, i == w.pickB, A_PICK + i);
        } else if (m == MODE) {
            if (race) {
                let y = b + 556 * k, q = x + 92 * k;
                this.text("RIVALS", x, y + 24 * k, 25 * k, WHITE);
                for (let i = 2; i <= 4; i++) q += this.toggle(i.toString(), q, y, 58 * k, w.rivals == i, A_RIVALS + i);
                for (let i = 0; i < w.rivals; i++) this.pic("face" + (i + 1 == w.pickR ? 0 : i + 1).toString(), q + 12 * k + <f32>i * 62 * k, y, 70 * k, 48 * k, 0);
                y += 56 * k; q = x + 81 * k;
                this.text("PACE", x - 11 * k, y + 24 * k, 25 * k, WHITE);
                for (let i = 0; i < 3; i++) q += this.toggle(LEVELS[i], q, y, 122 * k, w.level == i, A_LEVEL + i);
            }
            for (let i = 0; i < 2; i++) this.tile(i == 0 ? "RACE" : "FREE RIDE", "mode" + i.toString(), x - 9 * k + <f32>i * 224 * k - this.late(i) * k, b + 676 * k, 244 * k, 132 * k, 34 * k, 26 * k, i == w.pickM, A_PICK + i);
        } else {
            // the hour above, the place below
            for (let i = 0; i < 3; i++) this.tile(TIMES[i], "time" + i.toString(), x + 15 * k + <f32>i * 146 * k - this.late(i) * k, b + 554 * k, 162 * k, 100 * k, 28 * k, 21 * k, HOURS[i] == w.spot, A_PICK + i);
            for (let i = 0; i < 3; i++) this.weather(w, i, x + 484 * k - <f32>i * 34.5 * k * LEAN - this.late(i + 1) * k, b + (554 + 34.5 * <f32>i) * k, 166 * k, 31 * k);
            for (let i = 0; i < 5; i++) { let o = ORDER[i]; this.tile(PLACES[o], "place" + o.toString(), x - 9 * k + <f32>i * 138 * k - this.late(i + 2) * k, b + 670 * k, 152 * k, 138 * k, 32 * k, 20.5 * k, o == w.place, A_PICK + 4 + o); }
        }
        let y = b + 826 * k;
        let W0: f32 = 186, X = x + (W0 - 186) * k;
        this.main_("NEXT", x - 8 * k, y, W0 * k, 72 * k, A_NEXT);
        this.small_("<", X + 176 * k, y + 10 * k, 68 * k, 52 * k, A_LEFT);
        this.small_(">", X + 248 * k, y + 10 * k, 68 * k, 52 * k, A_RIGHT);
        this.small_("BACK", X + 320 * k, y + 10 * k, 112 * k, 52 * k, A_BACK);
    }
    // one kind of weather: its sign, drawn, and its name
    private weather(w: World, i: i32, x: f32, y: f32, W: f32, h: f32, size: f32 = 22): void {
        let k = this.k, over = this.hit(x, y, W, h, A_SKY + i), on = w.sky == i, c = on ? INK : (over ? HOT : WHITE), cx = x + 36 * k, cy = y + h / 2;
        this.slab(x, y, W, h, on ? HOT : 0xF01B1842); if (!on) this.slab(x, y + h - 2 * k, W - (h - 2 * k) * LEAN, 2 * k, over ? HOT : 0xFFA09ACB);
        if (i == 0) for (let j = 0; j < 8; j++) { let a = <f32>j * PI / 4, u = Mathf.cos(a), v = Mathf.sin(a); this.stroke([cx + u * 6.5 * k, cy + v * 6.5 * k, cx + u * 10.5 * k, cy + v * 10.5 * k], 2.4 * k, c); this.stroke([cx + u * 3.4 * k, cy + v * 3.4 * k, cx - v * 3.4 * k, cy + u * 3.4 * k], 3.2 * k, c); }
        else if (i == 1) for (let j = -1; j <= 1; j++) { let q = cx + <f32>j * 7.5 * k, o: f32 = j == 0 ? 3.5 : -1; this.stroke([q + 2.2 * k, cy - 6 * k + o * k, q - 2.2 * k, cy + 5 * k + o * k], 2.8 * k, c); }
        else for (let j = 0; j < 3; j++) { let a = <f32>j * PI / 3 + PI / 6, u = Mathf.cos(a) * 10 * k, v = Mathf.sin(a) * 10 * k; this.stroke([cx - u, cy - v, cx + u, cy + v], 2.4 * k, c); }
        this.text(SKIES[i], x + 60 * k, cy, size * k, c);
    }
    // how far to the left the i-th thing on the page still is
    private late(i: i32): f32 { let q = 1 - smooth(0.05 * <f32>i, 0.05 * <f32>i + 0.38, this.pageT); return 520 * q * q; }

    // ---- on the road -----------------------------------------------------------------------------
    private clockText(t: f32): string {
        let s = <i32>t;
        let q = s % 60;
        return (s / 60).toString() + ":" + (q < 10 ? "0" : "") + q.toString();
    }
    private tenth(v: f32): string { let q = <i32>Mathf.round(Mathf.max(0, v) * 10); return (q / 10).toString() + "." + (q % 10).toString(); }
    private race(w: World, dt: f32): void {
        let k = this.k, p = w.me, ride = w.mode == RIDE;
        if (p.place != this.place) { this.place = p.place; this.placeT = 0; }
        this.placeT += dt;
        let y = 26 * k, h = 53 * k, x = this.pt(24, 54), end: f32 = 0, R = this.w - this.pt(24, 54);
        // the place, or the score when riding alone
        {
            let a = w.race ? p.place.toString() + TH[p.place - 1] : w.score.toString(), c = w.race ? "of " + w.n.toString() : "points";
            let s = 1 + 0.25 * (1 - smooth(0, 0.3, this.placeT)), aw = this.wide(a, 38 * k, true), cw = this.wide(c, 23 * k, true);
            this.chip(x, y, aw + cw + 58 * k, h); end = x + aw + cw + 68 * k;
            this.push(x + 23 * k, y + 25 * k, 0, s); this.text(a, 0, 0, 38 * k, HOT); this.pop();
            this.text(c, x + 36 * k + aw, y + 27 * k, 23 * k, WHITE);
        }
        // who is in the race, in their order on the road
        if (w.live) {
            let z = this.hand > 0 ? k * 1.2 : k, W: f32 = 0, top = y + h + 12 * k, g = 31 * z;
            for (let j = 0; j < w.n; j++) W = Mathf.max(W, this.wide(w.ps[j].name, 21 * z, true));
            W += 54 * z;
            for (let j = 0; j < w.n; j++) {
                let o = w.ps[j], yy = top + <f32>(o.place - 1) * g, me = j == 0;
                this.slab(x, yy, W, 28 * z, me ? HOT : 0xC81B1842);
                this.text(o.place.toString(), x + 19 * z, yy + 14 * z, 21 * z, me ? INK : HOT, 0.5); this.text(o.name, x + 36 * z, yy + 14 * z, 21 * z, me ? INK : WHITE);
            }
        }
        // the lap, the clock and the stars
        {
            let lap = <i32>clamp(p.prog / L, 0, <f32>(w.laps - 1)) + 1;
            let a = w.race ? "LAP " + lap.toString() + "/" + w.laps.toString() : "FREE RIDE", c = this.clockText(w.clock), d = p.stars.toString();
            let aw = this.wide(a, 24 * k, true), cw = this.wide(c, 38 * k, true), dw = this.wide(d, 24 * k, true);
            let tw = aw + cw + dw + 114 * k, q = Mathf.max(end, this.w / 2 - tw / 2);
            this.chip(q, y, tw, h);
            this.text(a, q + 23 * k, y + 26 * k, 24 * k, WHITE);
            this.text(c, q + 40 * k + aw, y + 25 * k, 38 * k, HOT);
            this.star(q + 68 * k + aw + cw, y + 24 * k, 12 * k, HOT, 0.2);
            this.text(d, q + 86 * k + aw + cw, y + 26 * k, 24 * k, WHITE);
        }
        if (this.hand == 0) this.map(w, this.w - 240 * k, 26 * k, 212 * k, 142 * k);
        else {
            // two bars: stop for a while
            if (this.hand == 1) this.map(w, R - 196 * k, 104 * k, 196 * k, 130 * k); else this.map(w, R - 306 * k, 26 * k, 206 * k, 136 * k);
            let o = this.hit(R - 90 * k, 6 * k, 90 * k, 90 * k, A_MENU); this.chip(R - 82 * k, y, 82 * k, 62 * k, o);
            for (let e = 0; e < 2; e++) this.slab(R - 56 * k + <f32>e * 17 * k, y + 15 * k, 15 * k, 27 * k, WHITE);
        }
        // speed: an arc of blocks round a number
        this.speed = damp(this.speed, p.v * 2.55, 10, dt);
        let n = 21, bot = this.h - 28 * k, gz = this.hand == 2 ? 30 * k : 0, v = clamp(this.speed / 86, 0, 1) * <f32>n;
        for (let i = 0; i < n; i++) {
            let a0 = 2.30 + <f32>i * 0.150, a1 = a0 + 0.115, lit = <f32>i < v, gx = 136 * k + gz, gy = bot - 70 * k, r0: f32 = 86 * k, r1 = (100 + 8 * <f32>i / <f32>n) * k;
            this.poly([gx + r0 * Mathf.cos(a0), gy + r0 * Mathf.sin(a0), gx + r1 * Mathf.cos(a0), gy + r1 * Mathf.sin(a0), gx + r1 * Mathf.cos(a1), gy + r1 * Mathf.sin(a1), gx + r0 * Mathf.cos(a1), gy + r0 * Mathf.sin(a1)], !lit ? 0xAA2E2A5C : (p.boosting || i > 15 ? BLUE : HOT));
        }
        this.text((<i32>this.speed).toString(), 134 * k + gz, bot - 74 * k, 84 * k, p.boosting ? 0xFFB4F5F2 : WHITE, 0.5, true, 7 * k, 0xCC1B1842);
        this.slab(100 * k + gz, bot - 28 * k, 70 * k, 27 * k, HOT);
        this.text("KM/H", 135 * k + gz, bot - 14.5 * k, 20 * k, INK, 0.5);
        // sprint
        this.boost = damp(this.boost, p.boost, 12, dt);
        if (this.hand > 0 || this.touch) this.thumb(w, bot); else this.meter(w, bot);
        if (this.hand == 0) this.corner(w, bot);
        // how far round, or how high, while flying
        if (p.air && p.airT > 0.45 && ride) {
            let deg = <i32>(Mathf.abs(p.spin) * 57.3);
            this.text(deg > 60 ? deg.toString() + "\u00B0" : this.tenth(p.y) + " M", this.w / 2, this.h * (w.popT < 2.2 ? <f32>0.385 : <f32>0.30), 54 * k, WHITE, 0.5, true, 10 * k, INK);
        }
    }
    private meter(w: World, bot: f32): void {
        let k = this.k, p = w.me;
        let bx = 270 * k, by = bot - 22 * k, ready = this.boost > 0.12;
        this.text("SPRINT", bx + 5 * k, by - 20 * k, 21 * k, WHITE, 0, true, 5 * k, 0xAA1B1842);
        this.slab(bx + 72 * k, by - 33 * k, 60 * k, 25 * k, INK);
        this.text("SHIFT", bx + 102 * k, by - 20.5 * k, 18 * k, ready ? BLUE : 0xFFA09ACB, 0.5);
        // one unbroken tube of light; its head burns white, and it breathes while it is spent
        let full: f32 = 236 * k, now = full * clamp(this.boost, 0, 1), th = 21 * k, br: f32 = p.boosting ? 0.75 + 0.25 * Mathf.sin(w.time * 14) : 1;
        this.slab(bx, by, full, th, 0xAA1B1842);
        if (now > th * 0.5) {
            for (let i = 3; i > 0; i--) this.slab(bx - <f32>i * 2.5 * k, by - <f32>i * 2.5 * k, now + <f32>i * 5 * k, th + <f32>i * 5 * k, this.fade(BLUE, (p.boosting ? 0.16 : 0.07) * br));
            this.slab(bx, by, now, th, BLUE); this.slab(bx + th * 0.12, by + 3 * k, now - th * 0.12, th * 0.30, 0xAAE8FFFF);
            this.slab(bx + Mathf.max(0, now - 26 * k), by, Mathf.min(26 * k, now), th, this.fade(0xFFFFFFFF, 0.85 * br));
        }
        if (p.tube > 0.3) this.text("IN THE SLIPSTREAM", bx + 146 * k, by - 20 * k, 21 * k, HOT, 0, true, 5 * k, 0xCC1B1842);
    }
    private corner(w: World, bot: f32): void {
        let k = this.k;
        let R = this.w - 28 * k, u = bot - 47 * k;
        let snd = w.sfx.mute ? "SOUND OFF" : "SOUND ON", sw = 154 * k;
        let o3 = this.hit(R - sw, u, sw, 48 * k, A_SOUND); this.chip(R - sw, u, sw, 48 * k, o3);
        this.speaker(R - sw + 32 * k, u + 22 * k, 15 * k, !w.sfx.mute);
        this.text(snd, R - sw + 54 * k, u + 22 * k, 22 * k, WHITE);
        let mx = R - sw - 124 * k, o2 = this.hit(mx, u, 118 * k, 48 * k, A_MENU);
        this.chip(mx, u, 118 * k, 48 * k, o2); this.text("MENU", mx + 59 * k, u + 22 * k, 22 * k, WHITE, 0.5);
        let cx = mx - 78 * k, o1 = this.hit(cx, u, 72 * k, 48 * k, A_CAM);
        this.chip(cx, u, 72 * k, 48 * k, o1);
        this.pill(cx + 17 * k, u + 14 * k, 22 * k, 17 * k, WHITE, 3 * k); this.poly([cx + 40 * k, u + 22 * k, cx + 48 * k, u + 15 * k, cx + 48 * k, u + 30 * k], WHITE);
        for (let i = 0; i < 3; i++) this.pill(cx + 52 * k, u + (28 - <f32>i * 7) * k, 8 * k, 3.4 * k, i == w.view ? HOT : 0xFF7A74B4, 0);
    }
    // the sprint: it fills as it is earned, and two taps anywhere spend it
    private thumb(w: World, bot: f32): void {
        let k = this.k, p = w.me, W = 206 * k, h = 116 * k, x = this.w - this.pt(24, 54) - W, y = bot - h - (this.hand == 0 ? 70 * k : 6 * k), e = clamp(this.boost, 0, 1);
        let ready = e > 0.3, beat = 0.5 + 0.5 * Mathf.sin(w.time * (p.boosting ? 14 : 5));
        if (ready || p.boosting) this.frame(x, y, W, h, (5 + 4 * beat) * k, this.fade(BLUE, 0.25 + 0.25 * beat));
        this.slab(x, y, W, h, 0xD01B1842);
        let now = h * LEAN + (W - h * LEAN) * e; if (e > 0.02) { this.slab(x, y, now, h, p.boosting ? BLUE : 0xE62FA9B4); if (p.boosting) this.slab(x, y, now, h, this.fade(WHITE, 0.25 * beat)); }
        this.slab(x, y + h - 5 * k, W - (h - 5 * k) * LEAN, 5 * k, ready ? WHITE : HOT);
        this.text("TAP TWICE", x + W / 2 - 7 * k, y + 84 * k, 23 * k, ready ? WHITE : 0xFFA09ACB, 0.5, true, 5 * k, 0xCC1B1842); this.text("SPRINT", x + W / 2 + 3 * k, y + 42 * k, 42 * k, e > 0.02 || ready ? WHITE : 0xFFA09ACB, 0.5, true, 7 * k, 0xCC1B1842);
        if (p.tube > 0.3) this.text("IN THE SLIPSTREAM", x + W, y - 28 * k, 24 * k, HOT, 1, true, 6 * k, 0xCC1B1842);
    }
    // what the fingers can do, each with its sign: 0 hold, 1 slide, 2 flick up, 3 pull down, 4 swipe any way, 5 tap twice
    private sign(i: i32, x: f32, y: f32, c: Color): void {
        let k = this.k, a = 11 * k, t = 3.6 * k;
        let arrow = (u: f32, v: f32, z: Hud, x: f32, y: f32, a: f32, t: f32, c: Color): void => {
            z.stroke([x + u * a * 0.5, y + v * a * 0.5, x + u * a * 1.5, y + v * a * 1.5], t, c);
            z.stroke([x + (u - v * 0.5) * a + u * a * 0.05, y + (v + u * 0.5) * a + v * a * 0.05, x + u * a * 1.5, y + v * a * 1.5, x + (u + v * 0.5) * a + u * a * 0.05, y + (v - u * 0.5) * a + v * a * 0.05], t, c);
        };
        if (i == 0) { this.oval(x, y, 7 * k, 7 * k, c); this.arc(x, y, 13 * k, 0, 2 * PI, 2.6 * k, c); return; }
        if (i == 5) { for (let e = -1; e <= 1; e += 2) { this.oval(x + <f32>e * 9 * k, y, 3.6 * k, 3.6 * k, c); this.arc(x + <f32>e * 9 * k, y, 7.5 * k, 0, 2 * PI, 2.2 * k, c); } return; }
        this.oval(x, y, 3.6 * k, 3.6 * k, c);
        if (i == 1 || i == 4) { arrow(-1, 0, this, x, y, a, t, c); arrow(1, 0, this, x, y, a, t, c); }
        if (i == 2 || i == 4) arrow(0, -1, this, x, y, a, t, c);
        if (i == 3 || i == 4) arrow(0, 1, this, x, y, a, t, c);
    }
    private ways(x: f32, y: f32, gap: f32): void {
        let k = this.k, a: Array<string> = ["HOLD", "pedal", "SLIDE", "steer", "FLICK UP", "hop", "PULL DOWN", "brake", "TAP TWICE", "sprint", "SWIPE IN THE AIR", "a trick each way"];
        for (let i = 0; i < 6; i++) { let q = y + <f32>i * gap; this.sign(i == 4 ? 5 : (i == 5 ? 4 : i), x + 20 * k, q, BLUE); this.text(a[i * 2], x + 54 * k, q, 26 * k, HOT); this.text(a[i * 2 + 1], x + 66 * k + this.wide(a[i * 2], 26 * k, true), q, 24 * k, WHITE, 0, false); }
    }
    // the first time out, one thing at a time, until it has been done
    private coachT: f32 = 0;
    private coach(w: World): void {
        if (w.paused || !this.touch && this.hand == 0 || w.me.fall > 0 || w.auto) return;
        let p = w.me, i = -1, s = "", e = this.knows;
        if (p.air) { if ((e & 8) == 0 && p.airT > 0.10) { i = 4; s = "SWIPE FOR A TRICK"; } }
        else if ((e & 1) == 0 || w.mode == READY && !p.pump) { i = 0; s = "HOLD ANYWHERE TO RIDE"; }
        else if (w.mode == READY) return;
        else if ((e & 2) == 0) { i = 1; s = "SLIDE TO STEER"; }
        else if ((e & 16) == 0 && p.boost > 0.3) { i = 5; s = "TAP TWICE TO SPRINT"; }
        else if ((e & 4) == 0 && w.mt < 30) { i = 2; s = "LET GO AND FLICK UP TO HOP"; }
        if (i < 0) return;
        let k = this.k, W = this.wide(s, 32 * k, true) + 112 * k, x = (this.w - W) / 2, y = this.h * (this.hand == 1 ? 0.70 : 0.84);
        this.slab(x, y - 30 * k, W, 60 * k, 0xD01B1842); this.slab(x, y + 27 * k, W - 57 * k * LEAN, 3 * k, BLUE);
        let m = Mathf.sin(this.t * 4) * 5 * k; this.sign(i, x + 48 * k + (i == 1 ? m : 0), y + (i == 2 ? m : 0), BLUE); this.text(s, x + 84 * k, y, 32 * k, WHITE);
    }

    // ---- in the hand -----------------------------------------------------------------------------
    private titleHand(): void {
        let k = this.k, tall = this.hand == 1, x = this.pt(30, 64), H = this.pt(104, 86), y = this.h - H - this.pt(44, 30);
        let top: f32 = tall ? 20 : 2, foot: f32 = tall ? 340 : 306;
        this.logo(x - 16 * k, top * k, tall ? this.w - 2 * x + 32 * k : 620 * k, y - foot * k, this.show);
        this.ways(x - 4 * k, y - 276 * k, 46 * k);
        this.main_("RIDE", x, y, tall ? this.w - 2 * x : 320 * k, H, A_NEXT);
    }
    private chooseHand(w: World, head: string, line: string, dt: f32): void {
        let k = this.k, m = w.mode, tall = this.hand == 1, x = this.pt(26, 64), W = tall ? this.w - 2 * x : 690 * k, gap = this.pt(16, 11), race = w.pickM == 0;
        let H = this.pt(94, 78), y = this.h - H - this.pt(38, 22), e = 8 * k;
        this.small_("BACK", x, y, 158 * k, H, A_BACK); this.main_("NEXT", x + 172 * k, y, (tall ? W : 480 * k) - 172 * k, H, A_NEXT);
        // tiles side by side, n to a row
        let row = (z: Hud, y: f32, n: i32, i: i32, h: f32, foot: f32, size: f32, name: string, art: string, on: bool, act: i32): void => {
            let g = 7 * k, c = (W + h * LEAN * 0.8 * <f32>(n - 1) / <f32>n) / <f32>n; z.tile(name, art, x + <f32>i * (W - c) / Mathf.max(1, <f32>(n - 1)) - z.late(i) * k, y, c - g, h, foot * k, size * k, on, act);
        };
        if (m == RIDER) {
            let h = this.pt(150, 138);
            if (tall) { // three above, two below
                y -= h + gap; for (let i = 3; i < PICKS; i++) row(this, y, 2, i - 3, h, 36, 27, RIDERS[i].name, "face" + i.toString(), i == w.pickR, A_PICK + i);
                y -= h + gap; for (let i = 0; i < 3; i++) row(this, y, 3, i, h, 36, 27, RIDERS[i].name, "face" + i.toString(), i == w.pickR, A_PICK + i);
            } else { y -= h + gap + 4 * k; for (let i = 0; i < PICKS; i++) row(this, y, PICKS, i, h, 36, 26, RIDERS[i].name, "face" + i.toString(), i == w.pickR, A_PICK + i); }
            y = this.statsHand(RIDERS[w.pickR].st, x, y - gap, W, dt);
        } else if (m == BIKE) {
            let h = this.pt(132, 138);
            if (tall) { for (let j = 1; j >= 0; j--) { y -= h + gap; for (let i = 0; i < 3; i++) row(this, y, 3, i, h, 36, 25, BIKES[j * 3 + i].name, "bike" + (j * 3 + i).toString(), j * 3 + i == w.pickB, A_PICK + j * 3 + i); } }
            else { y -= h + gap; for (let i = 0; i < BIKES.length; i++) row(this, y, BIKES.length, i, h, 34, 20, BIKES[i].name, "bike" + i.toString(), i == w.pickB, A_PICK + i); }
            y = this.statsHand(BIKES[w.pickB].st, x, y - gap, W, dt);
        } else if (m == MODE) {
            let h = this.pt(190, 136); y -= h + gap + 4 * k;
            for (let i = 0; i < 2; i++) row(this, y, 2, i, h, 42, 31, i == 0 ? "RACE" : "FREE RIDE", "mode" + i.toString(), i == w.pickM, A_PICK + i);
            if (race) {
                let c = (W - 106 * k) / 3 - 6 * k, q = x + 100 * k, b = 62 * k; y -= b + gap;
                this.text("PACE", x, y + b / 2, 28 * k, WHITE); for (let i = 0; i < 3; i++) q += this.toggle(LEVELS[i], q, y, c, w.level == i, A_LEVEL + i, b);
                y -= b + gap * 0.7; q = x + 112 * k;
                this.text("RIVALS", x + 10 * k, y + b / 2, 28 * k, WHITE); for (let i = 2; i <= 4; i++) q += this.toggle(i.toString(), q, y, c, w.rivals == i, A_RIVALS + i, b);
            }
        } else {
            let h = this.pt(118, 106);
            if (tall) { y -= h + gap * 0.8; for (let i = 3; i < 5; i++) row(this, y, 2, i - 3, h, 36, 27, PLACES[ORDER[i]], "place" + ORDER[i].toString(), ORDER[i] == w.place, A_PICK + 4 + ORDER[i]); y -= h + gap * 0.8; for (let i = 0; i < 3; i++) row(this, y, 3, i, h, 36, 25, PLACES[ORDER[i]], "place" + ORDER[i].toString(), ORDER[i] == w.place, A_PICK + 4 + ORDER[i]); }
            else { y -= h + gap; for (let i = 0; i < 5; i++) row(this, y, 5, i, h, 32, 22, PLACES[ORDER[i]], "place" + ORDER[i].toString(), ORDER[i] == w.place, A_PICK + 4 + ORDER[i]); }
            h = this.pt(112, 92); y -= h + gap;
            for (let i = 0; i < 3; i++) row(this, y, 3, i, h, 32, 25, TIMES[i], "time" + i.toString(), HOURS[i] == w.spot, A_PICK + i);
            h = this.pt(66, 54); y -= h + gap;
            for (let i = 0; i < 3; i++) this.weather(w, i, x + <f32>i * W / 3 - this.late(i) * k, y, W / 3 - 2 * k, h, 27);
        }
        // the words stand on what there is to choose from
        let a = smooth(0, 0.26, this.headT), most = this.pt(108, m == SPOT ? 84 : 104), size = Mathf.min(most, most * (W - 20 * k) / Mathf.max(1, this.wide(head, most, true)));
        y -= this.pt(34, 24); this.text(line, x + e, y, 26 * k, WHITE, 0, false);
        y -= 20 * k + most * 0.50; this.text(head, x + e + (1 - a) * 26 * k, y, size, this.fade(WHITE, 0.10 + 0.90 * a));
        y -= most * 0.48 + 16 * k; this.text(ASK[m - RIDER], x + e, y, 28 * k, HOT); let aw = x + e + this.wide(ASK[m - RIDER], 28 * k, true) + 18 * k;
        for (let i = 0; i < 2; i++) this.slab(aw + <f32>i * 30 * k, y - 5 * k, 29 * k, 10 * k, m == RIDER + i ? BLUE : (m > RIDER + i ? 0xFFF6EEE2 : 0x70A09ACB));
    }
    // the four measures, two by two; gives back where they begin
    private statsHand(st: Array<f32>, x: f32, bot: f32, W: f32, dt: f32): f32 {
        let k = this.k, h = 102 * k, y = bot - h, c = (W - 40 * k) / 2;
        this.slab(x, y, W, h, 0xE61B1842); this.slab(x, y + h - 2 * k, W - (h - 2 * k) * LEAN, 2 * k, this.fade(BLUE, 0.55));
        for (let i = 0; i < 4; i++) {
            this.bars[i] = damp(this.bars[i], st[i], 9, dt);
            let r = <f32>(i / 2 as i32), q = x + (30 - r * 9) * k + <f32>(i % 2) * c, v = y + (28 + r * 46) * k, good = st[i] >= 8, l = good ? HOT : WHITE, n = 118 * k, g = (c - n - 22 * k) / 10;
            this.text(STATS[i], q, v, 25 * k, l);
            for (let j = 0; j < 10; j++) this.slab(q + n + <f32>j * g, v - 8 * k, g - 0.6 * k, 17 * k, <f32>j + 0.5 < this.bars[i] ? l : 0xFF45407C);
        }
        return y;
    }
    private pauseHand(w: World): void {
        let k = this.k, tall = this.hand == 1, x = this.pt(40, 70), W = tall ? this.w - 2 * x : 560 * k, H = 92 * k, h = 70 * k, y = this.h - H - this.pt(60, 34);
        let top = tall ? this.h * 0.16 : 74 * k;
        this.text("MENU", x, top, 112 * k, WHITE); this.ways(x, top + 104 * k, this.pt(54, 37));
        this.small_("QUIT", x, y, 158 * k, H, A_BACK); this.main_("RESUME", x + 172 * k, y, W - 172 * k, H, A_NEXT);
        y -= h + 16 * k; let c = W / 2 - 4 * k;
        this.toggle("CAMERA " + (w.view + 1).toString(), x + 8 * k, y, c, false, A_CAM, h); this.toggle(w.sfx.mute ? "SOUND OFF" : "SOUND ON", x + 14 * k + c, y, c, false, A_SOUND, h);
    }

    private speaker(x: f32, y: f32, r: f32, on: bool): void {
        this.poly([x - r * 0.9, y - r * 0.35, x - r * 0.45, y - r * 0.35, x + r * 0.10, y - r * 0.85, x + r * 0.10, y + r * 0.85, x - r * 0.45, y + r * 0.35, x - r * 0.9, y + r * 0.35], WHITE);
        if (on) { this.arc(x + r * 0.15, y, r * 0.50, -0.8, 0.8, 2.6 * this.k, HOT); this.arc(x + r * 0.15, y, r * 0.92, -0.8, 0.8, 2.6 * this.k, HOT); }
        else this.stroke([x + r * 0.45, y - r * 0.35, x + r * 1.1, y + r * 0.35], 2.6 * this.k, 0xFFFF6A5A);
    }
    // the road ahead from above, the way you face being up
    private map(w: World, x: f32, y: f32, W: f32, H: f32): void {
        let r = this.r!, k = this.k, foot = 32 * k, e = H * LEAN;
        this.frame(x, y, W, H, 1.6 * k, HOT);
        this.slab(x, y, W, H, 0xFF1B1842);
        r.save(); r.clipPath(this.outline(this.shape(x, y, W, H), true));
        let cx = x + W / 2, cy = y + H - foot - 24 * k, z = 0.62 * k;
        let land: Array<f32> = [], roads: Array<Array<f32>> = [], u0 = mid(w.me.way, w.s0), forked = PLACE == 4;
        for (let g = forked ? -1 : 0; g <= (forked ? 1 : 0); g++) {
            let road: Array<f32> = [];
            for (let i = -8; i <= 24; i++) {
                let d = <f32>i * 10;
                // the one in the middle only where there is one
                if (g == 0 && forked && split(w.s0 + d) > 0.01 && !three(w.s0 + d)) { if (road.length > 2) roads.push(road); road = []; continue; }
                road.push(cx + (w.rel(d) + mid(g, w.s0 + d) - u0) * z); road.push(cy - d * z);
            }
            if (road.length > 2) roads.push(road);
        }
        // the land, cut off where the water starts
        for (let i = -8; i <= 24; i++) { let d = <f32>i * 10; land.push(cx + (w.rel(d) - lerp(150, 26, lake(w.s0 + d))) * z); land.push(cy - d * z); }
        land.push(x + W + 20 * k); land.push(y - 20 * k); land.push(x + W + 20 * k); land.push(y + H + 40 * k);
        this.poly(land, 0xFF3B3672);
        for (let j = 0; j < roads.length; j++) this.stroke(roads[j], 11 * k, 0xFF1B1842);
        for (let j = 0; j < roads.length; j++) this.stroke(roads[j], 6 * k, HOT);
        for (let j = w.n - 1; j > 0; j--) {
            let d = w.ps[j].prog - w.me.prog;
            if (d > -80 && d < 240) this.oval(cx + (w.rel(d) + w.ps[j].u - u0) * z, cy - d * z, 4.5 * k, 4.5 * k, BLUE);
        }
        this.oval(cx, cy, 15 * k, 15 * k, 0x66FF7448);
        this.poly([cx, cy - 12 * k, cx + 8 * k, cy + 8 * k, cx, cy + 4 * k, cx - 8 * k, cy + 8 * k], WHITE);
        this.poly([x, y + H - foot, x + W, y + H - foot, x + W, y + H, x, y + H], 0xF01B1842);
        r.restore();
        // the next bend, and what is left
        let to: f32 = -1, side: f32 = 1;
        for (let d: f32 = 0; d < 400; d += 10) { let c = curve(w.s0 + d); if (Mathf.abs(c) > 0.0110) { to = d; side = c > 0 ? 1 : -1; break; } }
        let ty = y + H - foot / 2 - 1 * k, tx = x + 24 * k;
        this.stroke([tx - 5 * k * side, ty + 8 * k, tx - 5 * k * side, ty - 4 * k, tx + 7 * k * side, ty - 4 * k], 2.6 * k, HOT);
        this.stroke([tx + 3 * k * side, ty - 8 * k, tx + 8 * k * side, ty - 4 * k, tx + 3 * k * side, ty], 2.6 * k, HOT);
        this.text(to < 5 ? "NOW" : (<i32>to).toString() + " m", tx + 16 * k, ty, 20 * k, HOT);
        let left = w.race ? L * <f32>w.laps - w.me.prog : w.me.prog;
        this.text(this.tenth(left / 1000) + " km", x + W - foot * LEAN - e * 0.8 - 6 * k, ty, 18 * k, 0xFFB9B2D8, 1);
        this.slab(x, y + H - 4 * k, W - (H - 4 * k) * LEAN, 4 * k, HOT);
    }
    private tags(w: World, g: Gfx): void {
        let k = this.k;
        this.flat++;
        let put: Array<f32> = []; // where tags already sit: x, y, width
        for (let j = w.n - 1; j > 0; j--) {
            let p = w.ps[j];
            let d = p.prog - w.me.prog;
            if (d < (w.live ? 0.3 : 1.5) as f32 || d > 170) continue;
            spotOf(w, p, 2.25 + Mathf.min(2, d * 0.03));
            if (!g.project(w.px, w.py, w.pz)) continue;
            let x = g.clip[0] * this.w, y = g.clip[1] * this.h;
            if (x < 0 || x > this.w || y < 0) continue;
            let s = clamp(1.10 - d * 0.004, 0.70, 1) * k;
            let a = w.live ? p.name : RIDERS[p.def].name, c = d > 8 ? (<i32>(d / 5) * 5).toString() + " m" : "";
            let aw = this.wide(a, 21 * s, true), bw = aw + (c != "" ? this.wide(c, 21 * s, true) + 8 * s : 0) + 26 * s;
            // bunched up riders get their names stacked
            for (let n = 0; n < 4; n++) for (let i = 0; i < put.length; i += 3) {
                if (Mathf.abs(put[i] - x) < (put[i + 2] + bw) / 2 + 4 * k && Mathf.abs(put[i + 1] - y) < 31 * k) y = put[i + 1] - 32 * k;
            }
            if (y < 110 * k) continue;
            put.push(x); put.push(y); put.push(bw);
            this.slab(x - bw / 2, y - 14 * s, bw, 28 * s, 0xE61B1842);
            this.slab(x - bw / 2, y + 11.5 * s, bw - 25 * s * LEAN, 2.6 * s, HOT);
            this.text(a, x - bw / 2 + 12 * s, y - 1 * s, 21 * s, WHITE);
            if (c != "") this.text(c, x - bw / 2 + 20 * s + aw, y - 1 * s, 21 * s, HOT);
        }
        this.flat--;
    }
    private shout(w: World): void {
        let t = w.popT;
        if (t > 1.9 || w.pop == "" || w.paused) return;
        let k = this.k, s = lerp(1.35, 1, smooth(0, 0.16, t)), a = smooth(0, 0.10, t) * (1 - smooth(1.55, 1.9, t));
        if (a < 0.02) return;
        s *= Mathf.min(1, this.w * 0.92 / Mathf.max(1, Mathf.max(this.wide(w.pop, 72 * k, true), this.wide(w.popSub, 27 * k, true))));
        this.push(this.w / 2, this.h * 0.215 - smooth(1.4, 1.9, t) * 22 * k, 0, s);
        this.text(w.pop, 0, 0, 72 * k, this.fade(w.pop == "CRASH" ? WHITE : HOT, a), 0.5, true, 13 * k, this.fade(INK, a));
        if (w.popSub != "") this.text(w.popSub, 0, 52 * k, 27 * k, this.fade(WHITE, a), 0.5, true, 8 * k, this.fade(INK, a));
        this.pop();
    }
    private count(w: World): void {
        let n = 3 - <i32>w.mt;
        if (w.live && w.netT < -3) return;
        if (n < 1) return;
        let f = w.mt % 1, k = this.k, a = 1 - smooth(0.75, 1, f);
        this.push(this.w / 2, this.h * 0.24, 0, lerp(1.6, 1, smooth(0, 0.18, f)));
        this.text(n.toString(), 0, 0, 150 * k, this.fade(HOT, a), 0.5, true, 20 * k, this.fade(INK, a));
        this.pop();
    }
    private pause(w: World): void {
        let k = this.k, b = this.h - 944 * k, x = 57 * k;
        this.flat++; this.poly([-10, -10, this.w + 10, -10, this.w + 10, this.h + 10, -10, this.h + 10], 0xB81B1842); this.flat--;
        this.hits = [];
        if (this.hand > 0) { this.pauseHand(w); return; }
        this.logo(x - 14 * k, b + 60 * k, 380 * k, 240 * k);
        this.text("MENU", x, b + 372 * k, 124 * k, WHITE);
        this.text("The others ride on.", x, b + 443 * k, 22 * k, WHITE, 0, false);
        if (this.touch) this.ways(x, b + 520 * k, 46 * k); else this.keys(x, b + 530 * k, 30 * k);
        this.main_("RESUME", x, b + 824 * k, 210 * k, 70 * k, A_NEXT);
        this.small_("QUIT", x + 216 * k, b + 833 * k, 108 * k, 52 * k, A_BACK);
    }
    private over(w: World): void {
        if (w.mt < 0.5) return;
        let was = this.k; if (this.hand == 2) this.k = this.h / 745; // all of it has to go in
        let k = this.k, p = w.me, q = smooth(0.5, 0.95, w.mt), W = 540 * k;
        let x = this.w - W - 50 * k + (1 - q) * 700 * k, y = Mathf.max(40 * k, (this.h - (560 + 58 * <f32>w.n) * k) * (this.hand == 1 ? 0.92 : 0.5) as f32);
        let line = p.place == 1 ? "First to the cake stop." : (p.place == 2 ? "One good slipstream short." : "The road will be there tomorrow.");
        this.text("FINISH", x + 30 * k, y + 14 * k, 25 * k, HOT, 0, true, 6 * k, 0xCC1B1842);
        this.text(p.place.toString() + TH[p.place - 1].toUpperCase() + " PLACE", x + 30 * k, y + 90 * k, 118 * k, WHITE, 0, true, 9 * k, 0xCC1B1842);
        this.text(line, x + 24 * k, y + 160 * k, 22 * k, WHITE, 0, false, 6 * k, 0xCC1B1842);
        let y0 = y + 196 * k;
        for (let n = 1; n <= w.n; n++) for (let j = 0; j < w.n; j++) {
            let o = w.ps[j];
            if (o.place != n) continue;
            let yy = y0 + <f32>(n - 1) * 58 * k, h = 52 * k, c: Color = j == 0 ? INK : WHITE, late = (1 - smooth(0.6 + <f32>n * 0.09, 1.0 + <f32>n * 0.09, w.mt)) * 600 * k;
            this.slab(x + late, yy, W, h, j == 0 ? HOT : 0xF01B1842);
            this.text(n.toString(), x + late + 34 * k, yy + h / 2, 30 * k, j == 0 ? INK : HOT, 0.5);
            this.pic("face" + o.def.toString(), x + late + 58 * k, yy, 72 * k, h, 0);
            this.text(w.live ? o.name : RIDERS[o.def].name, x + late + 144 * k, yy + h / 2, 28 * k, c);
            let gap = "+" + (<i32>Mathf.max(1, p.prog - o.prog)).toString() + " m";
            this.text(o.done ? this.clockText(o.doneT) + "." + (<i32>(o.doneT * 10) % 10).toString() : gap, x + late + W - 28 * k, yy + h / 2, 26 * k, c, 1);
        }
        let ys = y0 + <f32>w.n * 58 * k + 8 * k;
        let a: Array<string> = ["SCORE", "STARS", "TRICKS", "BEST SPIN", "SLIPSTREAM"];
        let c: Array<string> = [w.score.toString(), p.stars.toString(), w.tricks.toString(), w.bestSpin.toString() + "\u00B0", this.tenth(w.tubeBest) + " s"];
        this.slab(x, ys, W, 88 * k, 0xF01B1842);
        for (let i = 0; i < 5; i++) {
            let xx = x + 62 * k + <f32>i * 103 * k;
            this.text(c[i], xx + 3 * k, ys + 34 * k, 34 * k, i == 0 ? HOT : WHITE, 0.5);
            this.text(a[i], xx - 3 * k, ys + 66 * k, 17 * k, 0xFFC9C2DC, 0.5);
        }
        this.main_("NEXT RACE", x, ys + 108 * k, 190 * k, 70 * k, A_NEXT);
        this.small_("HOME", x + 196 * k, ys + 117 * k, 112 * k, 52 * k, A_BACK);
        this.k = was;
    }
}
