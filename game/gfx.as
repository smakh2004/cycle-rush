// The renderer: shadow map, toon scene into MSAA, effects, bloom and the final grade.
import { Context } from "rive/host";
import {
    GPUCanvas, GPUPipeline, GPUPipelineDesc, GPUColorTargetDesc, GPUBuffer, GPUBindGroup, GPUBindGroupUBO,
    GPUBindGroupTexture, GPUBindGroupSampler, GPUBindGroupLayout, GPUColorAttachment, GPUPassDesc, GPUTexture,
    GPUTextureDesc, GPUTextureView, GPUTextureViewDesc, GPUSampler, GPUShaderModule, GPUDepthStencilDesc,
    GPUVertexBufferLayout, GPUVertexAttribute, GPUBlendState, GPURenderPass,
} from "rive/gpu";
import {
    TextureFormat, BufferUsage, StoreOp, CompareFunction, VertexFormat, VertexStepMode, CullMode,
    BlendFactor, Filter, WrapMode, IndexFormat, TextureAspect, LoadOp,
} from "rive/gpu_enums";
import { Mat4 } from "rive/mat4";
import { Bone, lerp, PI, TAU, iff } from "./util";
import { PLACE } from "./track";
import { build, MESHES, TUFT, FROND, SEED, LAWN, BOX, CYL, CROWN, CAR, HULL } from "./mesh";

export const CHUNKS: i32 = 54; // the roadside in 20 m pieces
const WCOL: i32 = 60;   // the land's grid, across and along; as in toon.wgsl
const WROW: i32 = 320;
const SCOL: i32 = 104, SROW: i32 = 220; // the sea's
const SECTORS: i32 = 24; // the far mountains, in slices (tools/terrain.py)

const STRIDE: i32 = 72;
const SHADOW: u32 = 2048;
const FMT = TextureFormat.rgba8unorm;
const SKYW: u32 = 3072, SKYH: u32 = 512; // the clouds' picture
const STRIPS: i32 = 48;                  // and in how many frames it is painted

export const M_PLAIN: f32 = 0;
export const M_HEAD: f32 = 1;
export const M_SHIRT: f32 = 2;   // p1 pattern, 0 none
export const M_PAINT: f32 = 3;   // a bike's enamel; p2 glow
export const M_LEAF: f32 = 4;
export const M_TILE: f32 = 7;   // roofs
export const M_HOLO: f32 = 17;  // dark glass and running light; p1 0 arrows, 1 a tube, 2 a banner
export const M_WALL: f32 = 18;   // painted boards
export const M_GRAF: f32 = 30;   // spray paint: p1 the piece + 10 x how it lies (0 disc, 1 box, 2 frame panel), p2 its length over its height
export const M_STONE: f32 = 19;  // walls and kerbs in courses
export const M_NEON: f32 = 21;   // tubes of gas: colA what they look like switched off, colB their light
export const M_HULL: f32 = 22;   // lacquered shells with things cut into them (HULL in mesh.as); p1 which cuts, p2 how much light comes out of them
export const M_TOWER: f32 = 23;  // fronts of tall buildings; p1 which kind: 0 glass, 1 bands of windows, 2 flats, 3 shop glass, 5 a great screen; p2 a number of its own
export const M_CAR: f32 = 24;    // CAR in mesh.as: colA the paint, colB its light; p1 0 taxi, 1 racer, 2 saloon; p2 a number of its own
export const M_GOLD: f32 = 20;   // the stars
export const M_LAMP: f32 = 5;    // lit at night
export const M_HAIR: f32 = 6;
export const M_FROND: f32 = 8;
export const M_STRIPE: f32 = 9;  // awnings, umbrellas, ramps
export const M_GLOW: f32 = 10;   // p1 how much
export const M_ROCK: f32 = 11;
export const M_WOOD: f32 = 12;
export const M_PINE: f32 = 13;   // p2 the tree's height
export const M_BARK: f32 = 14;   // p1 1 birch
export const M_CROWN: f32 = 15;
export const M_WHEEL: f32 = 16;  // p1 how blurred the spokes are; p2 1 no spokes, 2 a ring of light and no hub, 3 cream tyres

// 0xRRGGBB to the bytes a unorm8x4 attribute reads
function pack(c: u32): u32 {
    return 0xFF000000 | ((c & 0xFF) << 16) | (c & 0xFF00) | ((c >> 16) & 0xFF);
}

// One rider this frame: which model, its bones and colours.
export const BONES: i32 = 13;
const BODY: i32 = 51; // vec4s: bones 39, colours 7, mood/blink/wind/top, size, fingers 3
export class Body {
    raw: ArrayBuffer = new ArrayBuffer(BODY * 16);
    f: Float32Array;
    buf: GPUBuffer;
    group: GPUBindGroup;
    mirror: GPUBindGroup; // the same body for the camera under the road
    model: i32 = -1;
    far: bool = false;
    constructor(l: GPUBindGroupLayout, u: GPUBuffer, u2: GPUBuffer) {
        this.f = Float32Array.wrap(this.raw);
        this.buf = new GPUBuffer(BufferUsage.uniform, BODY * 16);
        this.group = new GPUBindGroup(l, [new GPUBindGroupUBO(0, u), new GPUBindGroupUBO(1, this.buf)]);
        this.mirror = new GPUBindGroup(l, [new GPUBindGroupUBO(0, u2), new GPUBindGroupUBO(1, this.buf)]);
    }
    // bone k is `now`, and was unturned at (x, y, z) when it was sculpted
    bone(k: i32, now: Bone, x: f32, y: f32, z: f32): void {
        let f = this.f, o = k * 12;
        f[o] = now.ax; f[o + 1] = now.bx; f[o + 2] = now.cx; f[o + 3] = now.x - now.ax * x - now.bx * y - now.cx * z;
        f[o + 4] = now.ay; f[o + 5] = now.by; f[o + 6] = now.cy; f[o + 7] = now.y - now.ay * x - now.by * y - now.cy * z;
        f[o + 8] = now.az; f[o + 9] = now.bz; f[o + 10] = now.cz; f[o + 11] = now.z - now.az * x - now.bz * y - now.cz * z;
    }
    set(at: i32, x: f32, y: f32, z: f32, w: f32): void { let f = this.f, o = at * 4; f[o] = x; f[o + 1] = y; f[o + 2] = z; f[o + 3] = w; }
    colour(k: i32, c: u32): void { this.set(39 + k, <f32>((c >> 16) & 255) / 255, <f32>((c >> 8) & 255) / 255, <f32>(c & 255) / 255, 1); }
}
class Model {
    vb: GPUBuffer; ib: GPUBuffer; n: u32; wide: bool;
    constructor(b: ArrayBuffer) {
        let h = Uint32Array.wrap(b, 0, 2);
        let nv = h[0];
        this.n = h[1];
        this.wide = nv > 65535;
        let ibytes = this.n * (this.wide ? 4 : 2);
        this.vb = new GPUBuffer(BufferUsage.vertex, nv * 20, b.slice(8, 8 + <i32>nv * 20), true);
        this.ib = new GPUBuffer(BufferUsage.index, (ibytes + 3) & ~3, b.slice(8 + <i32>nv * 20, 8 + <i32>(nv * 20 + ((ibytes + 3) & ~3))), true);
    }
}

// the mountains and the town across the bay
class Range {
    vb: GPUBuffer; ib: GPUBuffer; off: StaticArray<u32> = new StaticArray<u32>(SECTORS + 1);
    constructor(b: ArrayBuffer) {
        let h = Uint32Array.wrap(b, 0, 4 + SECTORS), at = 4 * (4 + SECTORS), nv = <i32>h[0], na = <i32>h[1], nr = <i32>h[2], ring = na * nr;
        let p = Int16Array.wrap(b, at, nv * 8), wide = na / SECTORS as i32, i = new Uint32Array(na * (nr - 1) * 6 + (nv - ring) / 4 * 6), n = 0;
        for (let k = 0; k < SECTORS; k++) {
            this.off[k] = <u32>n;
            // the town first and the land from near to far, so that what they hide need not be painted
            for (let q = <i32>h[3 + k]; q < <i32>h[4 + k]; q++) { let a = <u32>(ring + q * 4); i[n] = a; i[n + 1] = a + 1; i[n + 2] = a + 2; i[n + 3] = a; i[n + 4] = a + 2; i[n + 5] = a + 3; n += 6; }
            for (let r = 0; r < nr - 1; r++) for (let c = k * wide; c < (k + 1) * wide; c++) {
                let a = c * nr + r, e = (c + 1) % na * nr + r;
                // nothing under the bay
                if (ring < nv && p[a * 8 + 1] < -180 && p[e * 8 + 1] < -180 && p[a * 8 + 9] < -180 && p[e * 8 + 9] < -180) continue;
                i[n] = <u32>a; i[n + 1] = <u32>(a + 1); i[n + 2] = <u32>e; i[n + 3] = <u32>e; i[n + 4] = <u32>(a + 1); i[n + 5] = <u32>(e + 1); n += 6;
            }
        }
        this.off[SECTORS] = <u32>n;
        this.vb = new GPUBuffer(BufferUsage.vertex, <u32>(nv * 16), b.slice(at, at + nv * 16), true);
        this.ib = new GPUBuffer(BufferUsage.index, <u32>(n * 4), i.buffer.slice(0, n * 4), true);
    }
}

// Instances of one mesh. Static batches upload once, live ones are refilled every frame.
export class Batch {
    raw: ArrayBuffer;
    f: Float32Array;
    c: Uint32Array;
    n: i32 = 0;
    cap: i32;
    buf: GPUBuffer? = null;
    fixed: bool;

    constructor(cap: i32, fixed: bool) {
        this.cap = cap;
        this.fixed = fixed;
        this.raw = new ArrayBuffer(cap * STRIDE);
        this.f = Float32Array.wrap(this.raw);
        this.c = Uint32Array.wrap(this.raw);
    }

    add(b: Bone, sx: f32, sy: f32, sz: f32, ca: u32, cb: u32, mat: f32, taper: f32, p1: f32, p2: f32): void {
        if (this.n >= this.cap) return;
        let o = this.n * (STRIDE / 4);
        let f = this.f;
        f[o] = b.ax * sx; f[o + 1] = b.ay * sx; f[o + 2] = b.az * sx; f[o + 3] = mat;
        f[o + 4] = b.bx * sy; f[o + 5] = b.by * sy; f[o + 6] = b.bz * sy; f[o + 7] = taper;
        f[o + 8] = b.cx * sz; f[o + 9] = b.cy * sz; f[o + 10] = b.cz * sz; f[o + 11] = p1;
        f[o + 12] = b.x; f[o + 13] = b.y; f[o + 14] = b.z; f[o + 15] = p2;
        this.c[o + 16] = pack(ca);
        this.c[o + 17] = pack(cb);
        this.n++;
    }

    upload(): GPUBuffer? {
        if (this.n == 0) return null;
        let b = this.buf;
        if (b == null) {
            b = new GPUBuffer(BufferUsage.vertex, <u32>(this.cap * STRIDE));
            this.buf = b;
            b.update(0, this.raw, 0, <u32>(this.n * STRIDE));
        } else if (!this.fixed) {
            b.update(0, this.raw, 0, <u32>(this.n * STRIDE));
        }
        return b;
    }
}

// What the frame hands the renderer besides geometry.
export class Look {
    sun: StaticArray<f32> = new StaticArray<f32>(4);
    sunCol: StaticArray<f32> = new StaticArray<f32>(4);
    skyAmb: StaticArray<f32> = new StaticArray<f32>(4);
    gndAmb: StaticArray<f32> = new StaticArray<f32>(4);
    fog: StaticArray<f32> = new StaticArray<f32>(4);
    rim: StaticArray<f32> = new StaticArray<f32>(4);
    skyTop: StaticArray<f32> = new StaticArray<f32>(4);
    skyHor: StaticArray<f32> = new StaticArray<f32>(4);
    disc: StaticArray<f32> = new StaticArray<f32>(4);
    night: f32 = 0;
    leak: f32 = 0;
}

export class Gfx {
    ctx: Context;
    ok: bool = false;
    w: u32 = 0;
    h: u32 = 0;
    canvas: GPUCanvas;
    vb: Array<GPUBuffer> = [];
    ib: Array<GPUBuffer> = [];
    ni: Array<u32> = [];
    live: Array<Batch> = [];
    still: Array<Batch> = [];

    u: ArrayBuffer = new ArrayBuffer(848);
    // the road as a mirror: everything once more, seen by a camera as far under the road as ours is over it
    ru: ArrayBuffer = new ArrayBuffer(848); ruf: Float32Array; rubo: GPUBuffer; g0r: GPUBindGroup;
    rv: ArrayBuffer = new ArrayBuffer(128); rvf: Float32Array; rvbo: GPUBuffer; gAddR: GPUBindGroup;
    g1r: Array<GPUBindGroup> = []; refV: GPUTextureView? = null; refM: GPUTextureView? = null; refD: GPUTextureView? = null;
    rvp: Mat4 = Mat4.identity(); rview: Mat4 = Mat4.identity();
    wet: f32 = 0;    // how wet the road is
    rain: f32 = 0; snow: f32 = 0; ride: f32 = 0; run: f32 = 0; // what falls, how fast we go through it and how far we have come
    pFall: GPUPipeline;
    slope: f32 = 0;  // how it climbs ahead
    l1: GPUBindGroupLayout; cs: GPUSampler; wrap: GPUSampler; shD: GPUTextureView;
    uf: Float32Array;
    ubo: GPUBuffer;
    g0: GPUBindGroup;
    g1: Array<GPUBindGroup> = []; // one for each pair of cloud pictures
    // the clouds: three pictures of the sky, two on show and one being painted (clouds.wgsl)
    skyV: Array<GPUTextureView> = [];
    pCloud: GPUPipeline;
    cu: GPUBuffer;
    gCloud: GPUBindGroup;
    craw: ArrayBuffer = new ArrayBuffer(32);
    now: i32 = 0; strip: i32 = -1;
    // the light in the air, painted afresh every frame (air.wgsl)
    airV: GPUTextureView; pAir: GPUPipeline; au: GPUBuffer; gAir: GPUBindGroup;
    araw: ArrayBuffer = new ArrayBuffer(32);
    range: Range; gorge: Range; pRange: GPUPipeline;
    shView: GPUTextureView;
    pShadow: GPUPipeline;
    pLive: GPUPipeline; pHull: GPUPipeline; pBush: GPUPipeline; // what moves: most of it, lacquered shells, leaves
    pBody: GPUPipeline;
    pBodySh: GPUPipeline;
    bodies: Array<Body> = [];
    models: Array<Model> = []; // near then far, rider by rider
    pGrass: GPUPipeline;
    pGround: GPUPipeline;
    pSky: GPUPipeline;
    pLand: GPUPipeline; pStreet: GPUPipeline; pAvenue: GPUPipeline;
    pStill: GPUPipeline; pCity: GPUPipeline; pCrown: GPUPipeline; pCar: GPUPipeline; // what stands by the road
    pStillSh: GPUPipeline;
    from: StaticArray<i32> = new StaticArray<i32>(MESHES * (CHUNKS + 1));

    // effects
    v: ArrayBuffer = new ArrayBuffer(128);
    vf: Float32Array;
    vbo: GPUBuffer;
    pAdd: GPUPipeline;
    pMix: GPUPipeline;
    pRib: GPUPipeline;
    gAdd: GPUBindGroup;
    gMix: GPUBindGroup;
    gRib: GPUBindGroup;
    addB: GPUBuffer;
    mixB: GPUBuffer;
    ribB: GPUBuffer;
    nAdd: u32 = 0;
    nMix: u32 = 0;
    nRib: u32 = 0;

    // targets and post
    msaa: GPUTextureView? = null;
    depth: GPUTextureView? = null;
    scene: GPUTextureView? = null;
    bA: GPUTextureView? = null;
    bB: GPUTextureView? = null;
    texs: Array<GPUTexture> = [];
    smp: GPUSampler;
    pBright: GPUPipeline;
    pBlur: GPUPipeline;
    pFinal: GPUPipeline;
    pu: Array<GPUBuffer> = [];
    pg: Array<GPUBindGroup> = [];
    praw: ArrayBuffer = new ArrayBuffer(64);
    pf: Float32Array;
    // focus x, y, speed lines, white flash, impact frame, vignette, zoom blur, saturation
    post: StaticArray<f32> = [0.5, 0.5, 0, 0, 0, 0.30, 0, 1.0];

    vp: Mat4 = Mat4.identity();
    view: Mat4 = Mat4.identity();
    proj: Mat4 = Mat4.identity();
    lvp: Mat4 = Mat4.identity();
    clip: StaticArray<f32> = new StaticArray<f32>(4);
    time: f32 = 0;

    constructor(ctx: Context, canvas: GPUCanvas, toon: GPUShaderModule, fx: GPUShaderModule, post: GPUShaderModule, clouds: GPUShaderModule, air: GPUShaderModule) {
        this.ctx = ctx;
        this.canvas = canvas;
        this.uf = Float32Array.wrap(this.u);
        this.vf = Float32Array.wrap(this.v);
        this.pf = Float32Array.wrap(this.praw);
        this.ruf = Float32Array.wrap(this.ru); this.rvf = Float32Array.wrap(this.rv);
        this.ubo = new GPUBuffer(BufferUsage.uniform, 848); this.rubo = new GPUBuffer(BufferUsage.uniform, 848); this.rvbo = new GPUBuffer(BufferUsage.uniform, 128);
        this.vbo = new GPUBuffer(BufferUsage.uniform, 128);
        for (let k = 0; k < MESHES; k++) {
            this.live.push(new Batch(700, false));
            let m = build(k);
            let va = new Float32Array(m.v.length);
            for (let j = 0; j < m.v.length; j++) va[j] = m.v[j];
            let ia = new Uint32Array(m.i.length);
            for (let j = 0; j < m.i.length; j++) ia[j] = <u32>m.i[j];
            this.vb.push(new GPUBuffer(BufferUsage.vertex, <u32>va.byteLength, va.buffer, true));
            this.ib.push(new GPUBuffer(BufferUsage.index, <u32>ia.byteLength, ia.buffer, true));
            this.ni.push(<u32>m.i.length);
        }

        // ---- the toon pipelines share one uniform layout; only the lit ones read the shadow map
        let l0 = GPUBindGroupLayout.fromShader(toon, 0)!;
        let l1 = GPUBindGroupLayout.fromShader(toon, 1)!;
        for (let k = 0; k < 7; k++) this.bodies.push(new Body(l0, this.ubo, this.rubo));
        this.g0 = this.bodies[6].group; this.g0r = this.bodies[6].mirror;
        for (let k = 0; k < 5; k++) this.models.push(new Model(ctx.blob("rider" + k.toString())!.toArrayBuffer()));
        let sd = new GPUTextureDesc();
        sd.width = SHADOW;
        sd.height = SHADOW;
        sd.format = TextureFormat.depth32float;
        sd.renderTarget = true;
        let st = new GPUTexture(sd);
        this.shView = st.view();
        let dv = new GPUTextureViewDesc();
        dv.aspect = TextureAspect.depthOnly;
        let cs = new GPUSampler(Filter.linear, Filter.linear, Filter.nearest, WrapMode.clampToEdge,
            WrapMode.clampToEdge, CompareFunction.lessEqual);
        let wrap = new GPUSampler(Filter.linear, Filter.linear, Filter.nearest, WrapMode.repeat, WrapMode.clampToEdge);
        for (let k = 0; k < 3; k++) {
            let cd = new GPUTextureDesc();
            cd.width = SKYW; cd.height = SKYH; cd.format = FMT; cd.renderTarget = true;
            this.skyV.push(new GPUTexture(cd).view());
        }
        let ad = new GPUTextureDesc();
        ad.width = 256; ad.height = 128; ad.format = FMT; ad.renderTarget = true;
        this.airV = new GPUTexture(ad).view();
        let al = GPUBindGroupLayout.fromShader(air, 0)!;
        this.pAir = this.full(air, "fs", al, FMT);
        this.au = new GPUBuffer(BufferUsage.uniform, 32);
        this.gAir = new GPUBindGroup(al, [new GPUBindGroupUBO(0, this.au)]);
        this.l1 = l1; this.cs = cs; this.wrap = wrap; this.shD = st.view(dv);
        this.g1r = this.lit(this.airV); // the mirror cannot look into itself
        let cl = GPUBindGroupLayout.fromShader(clouds, 0)!;
        this.pCloud = this.full(clouds, "fs", cl, FMT);
        this.cu = new GPUBuffer(BufferUsage.uniform, 32);
        this.gCloud = new GPUBindGroup(cl, [new GPUBindGroupUBO(0, this.cu)]);

        let mv = new GPUVertexBufferLayout();
        mv.stride = 36;
        mv.attributes = [new GPUVertexAttribute(VertexFormat.float3, 0, 0),
            new GPUVertexAttribute(VertexFormat.float3, 1, 12), new GPUVertexAttribute(VertexFormat.float3, 2, 24)];
        let iv = new GPUVertexBufferLayout();
        iv.stride = STRIDE;
        iv.stepMode = VertexStepMode.instance;
        iv.attributes = [new GPUVertexAttribute(VertexFormat.float4, 3, 0),
            new GPUVertexAttribute(VertexFormat.float4, 4, 16), new GPUVertexAttribute(VertexFormat.float4, 5, 32),
            new GPUVertexAttribute(VertexFormat.float4, 6, 48), new GPUVertexAttribute(VertexFormat.unorm8x4, 7, 64),
            new GPUVertexAttribute(VertexFormat.unorm8x4, 8, 68)];
        let both: Array<GPUVertexBufferLayout> = [mv, iv];

        let d = new GPUPipelineDesc();
        d.vertexModule = toon;
        d.fragmentModule = toon;
        d.vertexEntryPoint = "vs_shadow";
        d.fragmentEntryPoint = "fs_shadow";
        d.vertexBuffers = both;
        d.bindGroupLayouts = [l0];
        d.cullMode = CullMode.none;
        let ds = new GPUDepthStencilDesc();
        ds.format = TextureFormat.depth32float;
        ds.compare = CompareFunction.less;
        ds.write = true;
        ds.depthBias = 2;
        ds.depthBiasSlopeScale = 1.5;
        d.depthStencil = ds;
        this.pShadow = new GPUPipeline(d);
        d.vertexEntryPoint = "vs_still_shadow";
        this.pStillSh = new GPUPipeline(d);
        let sv = new GPUVertexBufferLayout();
        sv.stride = 20;
        sv.attributes = [new GPUVertexAttribute(VertexFormat.sint16x4, 0, 0), new GPUVertexAttribute(VertexFormat.snorm8x4, 1, 8),
            new GPUVertexAttribute(VertexFormat.uint8x4, 2, 12), new GPUVertexAttribute(VertexFormat.unorm8x4, 3, 16)];
        d.vertexEntryPoint = "vs_body_shadow";
        d.vertexBuffers = [sv];
        this.pBodySh = new GPUPipeline(d);
        this.pBody = this.pipe(toon, "vs_body", "fs_body", [sv], [l0, l1], CullMode.back, true, 0);

        this.pLive = this.pipe(toon, "vs", "fs_live", both, [l0, l1], CullMode.back, true, 0);
        this.pHull = this.pipe(toon, "vs", "fs_hull", both, [l0, l1], CullMode.back, true, 0);
        this.pBush = this.pipe(toon, "vs", "fs_crown", both, [l0, l1], CullMode.back, true, 0);
        this.pStill = this.pipe(toon, "vs_still", "fs_still", both, [l0, l1], CullMode.back, true, 0);
        this.pCity = this.pipe(toon, "vs_still", "fs_city", both, [l0, l1], CullMode.back, true, 0);
        this.pCrown = this.pipe(toon, "vs_still", "fs_crown", both, [l0, l1], CullMode.back, true, 0);
        this.pCar = this.pipe(toon, "vs_still", "fs_car", both, [l0, l1], CullMode.back, true, 0);
        this.pGrass = this.pipe(toon, "vs_still", "fs_grass", both, [l0, l1], CullMode.none, true, 0);
        this.pGround = this.pipe(toon, "vs_ground", "fs_ground", [], [l0, l1], CullMode.none, true, 0);
        this.pSky = this.pipe(toon, "vs_sky", "fs_sky", [], [l0, l1], CullMode.none, false, 0);
        this.pFall = this.pipe(toon, "vs_fall", "fs_fall", [], [l0, l1], CullMode.none, false, 1);
        this.pLand = this.pipe(toon, "vs_land", "fs_land", [], [l0, l1], CullMode.none, true, 0);
        this.pStreet = this.pipe(toon, "vs_land", "fs_street", [], [l0, l1], CullMode.none, true, 0);
        this.pAvenue = this.pipe(toon, "vs_land", "fs_avenue", [], [l0, l1], CullMode.none, true, 0);

        this.range = new Range(ctx.blob("range")!.toArrayBuffer()); this.gorge = new Range(ctx.blob("gorge")!.toArrayBuffer());
        let gv = new GPUVertexBufferLayout();
        gv.stride = 16;
        gv.attributes = [new GPUVertexAttribute(VertexFormat.sint16x4, 0, 0), new GPUVertexAttribute(VertexFormat.snorm8x4, 1, 8), new GPUVertexAttribute(VertexFormat.unorm8x4, 2, 12)];
        this.pRange = this.pipe(toon, "vs_range", "fs_range", [gv], [l0, l1], CullMode.none, true, 0);

        // ---- effects
        let fv = new GPUVertexBufferLayout();
        fv.stride = 64;
        fv.stepMode = VertexStepMode.instance;
        fv.attributes = [new GPUVertexAttribute(VertexFormat.float4, 0, 0),
            new GPUVertexAttribute(VertexFormat.float4, 1, 16), new GPUVertexAttribute(VertexFormat.float4, 2, 32),
            new GPUVertexAttribute(VertexFormat.float4, 3, 48)];
        this.pAdd = this.pipe(fx, "vs", "fs_add", [fv], [], CullMode.none, false, 2);
        this.pMix = this.pipe(fx, "vs", "fs_mix", [fv], [], CullMode.none, false, 1);
        let rv = new GPUVertexBufferLayout();
        rv.stride = 36;
        rv.attributes = [new GPUVertexAttribute(VertexFormat.float3, 0, 0),
            new GPUVertexAttribute(VertexFormat.float2, 1, 12), new GPUVertexAttribute(VertexFormat.float4, 2, 20)];
        this.pRib = this.pipe(fx, "vs_rib", "fs_rib", [rv], [], CullMode.none, false, 2);
        this.gAdd = new GPUBindGroup(this.pAdd.getBindGroupLayout(0), [new GPUBindGroupUBO(0, this.vbo)]);
        this.gAddR = new GPUBindGroup(this.pAdd.getBindGroupLayout(0), [new GPUBindGroupUBO(0, this.rvbo)]);
        this.gMix = new GPUBindGroup(this.pMix.getBindGroupLayout(0), [new GPUBindGroupUBO(0, this.vbo)]);
        this.gRib = new GPUBindGroup(this.pRib.getBindGroupLayout(0), [new GPUBindGroupUBO(0, this.vbo)]);
        this.addB = new GPUBuffer(BufferUsage.vertex, 64 * 1400);
        this.mixB = new GPUBuffer(BufferUsage.vertex, 64 * 1400);
        this.ribB = new GPUBuffer(BufferUsage.vertex, 36 * 1200);

        // ---- post
        this.smp = new GPUSampler(Filter.linear, Filter.linear, Filter.nearest, WrapMode.clampToEdge, WrapMode.clampToEdge);
        let pl = GPUBindGroupLayout.fromShader(post, 0)!;
        this.postLayout = pl;
        this.pBright = this.full(post, "fs_bright", pl, FMT);
        this.pBlur = this.full(post, "fs_blur", pl, FMT);
        this.pFinal = this.full(post, "fs_final", pl, <TextureFormat>canvas.format);
        for (let k = 0; k < 10; k++) this.pu.push(new GPUBuffer(BufferUsage.uniform, 64));
        this.ok = true;
    }
    postLayout: GPUBindGroupLayout;
    private lit(mirror: GPUTextureView): Array<GPUBindGroup> {
        let o: Array<GPUBindGroup> = [];
        for (let k = 0; k < 3; k++) o.push(new GPUBindGroup(this.l1, [], [new GPUBindGroupTexture(0, this.shD), new GPUBindGroupTexture(2, this.skyV[(k + 2) % 3]), new GPUBindGroupTexture(3, this.skyV[k]), new GPUBindGroupTexture(5, this.airV), new GPUBindGroupTexture(6, mirror)], [new GPUBindGroupSampler(1, this.cs), new GPUBindGroupSampler(4, this.wrap)]));
        return o;
    }

    // blend: 0 none, 1 covered (keeps the scene's glow), 2 half covered, half added, and glowing
    private pipe(s: GPUShaderModule, vs: string, fs: string, vb: Array<GPUVertexBufferLayout>,
        bl: Array<GPUBindGroupLayout?>, cull: CullMode, write: bool, blend: i32): GPUPipeline {
        let t = new GPUColorTargetDesc();
        t.format = FMT;
        if (blend > 0) {
            let b = new GPUBlendState();
            b.dstColor = BlendFactor.oneMinusSrcAlpha;
            b.srcAlpha = blend == 1 ? BlendFactor.zero : BlendFactor.one;
            b.dstAlpha = blend == 1 ? BlendFactor.oneMinusSrcAlpha : BlendFactor.one;
            t.blend = b;
        }
        let ds = new GPUDepthStencilDesc();
        ds.format = TextureFormat.depth32float;
        ds.compare = CompareFunction.lessEqual;
        ds.write = write;
        let d = new GPUPipelineDesc();
        d.vertexModule = s;
        d.fragmentModule = s;
        d.vertexEntryPoint = vs;
        d.fragmentEntryPoint = fs;
        d.vertexBuffers = vb;
        d.colorTargets = [t];
        d.bindGroupLayouts = bl;
        d.cullMode = cull;
        d.depthStencil = ds;
        d.sampleCount = 4;
        return new GPUPipeline(d);
    }

    private full(s: GPUShaderModule, fs: string, l: GPUBindGroupLayout, fmt: TextureFormat): GPUPipeline {
        let t = new GPUColorTargetDesc();
        t.format = fmt;
        let d = new GPUPipelineDesc();
        d.vertexModule = s;
        d.fragmentModule = s;
        d.vertexEntryPoint = "vs";
        d.fragmentEntryPoint = fs;
        d.colorTargets = [t];
        d.bindGroupLayouts = [l];
        return new GPUPipeline(d);
    }

    private sets: Array<Array<Batch>> = [[], [], [], [], []];
    private froms: Array<StaticArray<i32>> = [new StaticArray<i32>(MESHES * (CHUNKS + 1)), new StaticArray<i32>(MESHES * (CHUNKS + 1)), new StaticArray<i32>(MESHES * (CHUNKS + 1)), new StaticArray<i32>(MESHES * (CHUNKS + 1)), new StaticArray<i32>(MESHES * (CHUNKS + 1))];
    // the scenery of place p (track.as) comes on; true if it has yet to be built
    place(p: i32): bool {
        let a = this.sets[p], fresh = a.length == 0;
        if (fresh) for (let k = 0; k < MESHES; k++) a.push(new Batch(k == TUFT || k == LAWN ? 18000 : (k == SEED ? 8000 : (k == CROWN ? (p >= 3 ? 11000 : 6500) : (k == FROND ? 6000 : (k == CYL ? (p == 4 ? 15000 : 9000) : (k == BOX ? (p == 4 ? 70000 : (p > 0 ? 40000 : 26000)) : (p == 4 ? 12000 : 4000)))))), true));
        this.still = a; this.from = this.froms[p];
        return fresh;
    }
    // scenery is added piece by piece in course order; mark(c) notes where piece c begins
    mark(c: i32): void { for (let k = 0; k < MESHES; k++) this.from[k * (CHUNKS + 1) + c] = this.still[k].n; }

    resize(w: u32, h: u32): void {
        if (w == 0 || h == 0 || (w == this.w && h == this.h)) return;
        if (!this.canvas.resize(w, h)) return;
        this.w = w;
        this.h = h;
        for (let k = 0; k < this.texs.length; k++) this.texs[k].release();
        this.texs = [];
        this.msaa = this.target(w, h, FMT, 4);
        this.depth = this.target(w, h, TextureFormat.depth32float, 4);
        let sc = this.target(w, h, FMT, 1);
        let qw = Math.max(1, w / 4) as u32;
        let qh = Math.max(1, h / 4) as u32;
        let a = this.target(qw, qh, FMT, 1);
        let b = this.target(qw, qh, FMT, 1);
        this.scene = sc;
        this.bA = a;
        this.bB = b;
        // bright: scene to A; blurs: A to B, B to A, twice, wider the second time; final: scene + A
        // and the same at a sixteenth, for the glow that fills the street
        let ww = Math.max(1, w / 16) as u32, wh = Math.max(1, h / 16) as u32, c = this.target(ww, wh, FMT, 1), e = this.target(ww, wh, FMT, 1);
        this.wA = c; this.wB = e;
        this.pg = [this.pgroup(0, sc, sc, sc), this.pgroup(1, a, a, a), this.pgroup(2, b, b, b), this.pgroup(3, a, a, a),
            this.pgroup(4, b, b, b), this.pgroup(5, a, a, a), this.pgroup(6, c, c, c), this.pgroup(7, e, e, e), this.pgroup(8, c, c, c), this.pgroup(9, sc, a, e)];
        let hw = Math.max(1, w / 2) as u32, hh = Math.max(1, h / 2) as u32, r = this.target(hw, hh, FMT, 1);
        this.refM = this.target(hw, hh, FMT, 4); this.refD = this.target(hw, hh, TextureFormat.depth32float, 4); this.refV = r;
        this.g1 = this.lit(r);
    }
    wA: GPUTextureView? = null; wB: GPUTextureView? = null;
    private pgroup(k: i32, a: GPUTextureView, b: GPUTextureView, c: GPUTextureView): GPUBindGroup {
        return new GPUBindGroup(this.postLayout, [new GPUBindGroupUBO(0, this.pu[k])],
            [new GPUBindGroupTexture(1, a), new GPUBindGroupTexture(2, b), new GPUBindGroupTexture(4, c)], [new GPUBindGroupSampler(3, this.smp)]);
    }
    private target(w: u32, h: u32, f: TextureFormat, samples: u32): GPUTextureView {
        let d = new GPUTextureDesc();
        d.width = w;
        d.height = h;
        d.format = f;
        d.renderTarget = true;
        d.sampleCount = samples;
        let t = new GPUTexture(d);
        this.texs.push(t);
        return t.view();
    }

    begin(): void {
        for (let k = 0; k < MESHES; k++) this.live[k].n = 0;
        for (let k = 0; k < 6; k++) this.bodies[k].model = -1;
        this.back = 0;
    }
    add(mesh: i32, b: Bone, sx: f32, sy: f32, sz: f32, ca: u32, cb: u32 = 0, mat: f32 = 0, taper: f32 = 1,
        p1: f32 = 0, p2: f32 = 0): void {
        this.live[mesh].add(b, sx, sy, sz, ca, cb, mat, taper, p1, p2);
    }

    v4(at: i32, x: f32, y: f32, z: f32, w: f32): void {
        let f = this.uf;
        f[at] = x; f[at + 1] = y; f[at + 2] = z; f[at + 3] = w;
    }
    private a4(at: i32, a: StaticArray<f32>): void { this.v4(at, a[0], a[1], a[2], a[3]); }
    blob(k: i32, x: f32, y: f32, z: f32, r: f32): void { this.v4(64 + k * 4, x, y, z, r); }
    lamp(k: i32, x: f32, y: f32, z: f32, s: f32): void { this.v4(112 + k * 4, x, y, z, s); }
    flash(x: f32, y: f32, z: f32, r: f32, cr: f32, cg: f32, cb: f32): void {
        this.v4(144, x, y, z, r);
        this.v4(148, cr, cg, cb, 0);
    }
    // the player's place on the course, the bend there, its slope and the road's height
    origin(s: f32, b0: f32, b1: f32, h0: f32): void { this.v4(176, s, b0, b1, this.back); this.h0 = h0; this.uf[171] = h0; }
    back: f32 = 0; // how much further behind the player the land is drawn
    h0: f32 = 0;   // the road's height where the player is

    // roll tips the camera about its own axis; fov is vertical, in radians
    camera(ex: f32, ey: f32, ez: f32, tx: f32, ty: f32, tz: f32, fov: f32, roll: f32): void {
        let asp: f32 = this.h > 0 ? <f32>this.w / <f32>this.h : 1.777;
        let fx = tx - ex, fy = ty - ey, fz = tz - ez;
        let l = Mathf.sqrt(fx * fx + fy * fy + fz * fz);
        fx /= l; fy /= l; fz /= l;
        let rx = -fz, rz = fx;
        let k = Mathf.sqrt(rx * rx + rz * rz);
        rx /= k; rz /= k;
        let ux = -rz * fy, uy = rz * fx - rx * fz, uz = rx * fy;
        let c = Mathf.cos(roll), s = Mathf.sin(roll);
        let ax = rx * c + ux * s, ay = uy * s, az = rz * c + uz * s;
        let bx = ux * c - rx * s, by = uy * c, bz = uz * c - rz * s;
        Mat4.lookAtInto(this.view, ex, ey, ez, tx, ty, tz, bx, by, bz);
        Mat4.perspectiveInto(this.proj, fov, asp, 0.2, 2600);
        Mat4.multiply(this.vp, this.proj, this.view);
        Mat4.perspectiveInto(this.proj2, fov, asp, 0.2, 2600);
        let t = Mathf.tan(fov / 2);
        this.v4(32, ex, ey, ez, this.time);
        this.v4(160, ax, ay, az, t * asp);
        this.v4(164, bx, by, bz, t);
        this.v4(168, fx, fy, fz, this.h0);
        let v = this.vf;
        v[16] = ex; v[17] = ey; v[18] = ez; v[19] = this.time;
        v[20] = ax; v[21] = ay; v[22] = az;
        v[24] = bx; v[25] = by; v[26] = bz;
    }

    // world to 0..1 screen space in clip[0], clip[1]; clip[3] < 0 is behind the camera
    project(x: f32, y: f32, z: f32): bool {
        this.vp.transformVec4(this.clip, x, y, z, 1);
        let w = this.clip[3];
        if (w < 0.1) return false;
        this.clip[0] = this.clip[0] / w * 0.5 + 0.5;
        this.clip[1] = 0.5 - this.clip[1] / w * 0.5;
        // where the lens puts it when it stretches (fs_final in post.wgsl)
        for (let k = 0; k < 2; k++) { let e = this.clip[k] - 0.5, q = e, s = this.post[4] * iff(k == 0, 0.68, 0.26); for (let j = 0; j < 3; j++) q = e / Mathf.max(0.3, 1 - s * q * q); this.clip[k] = q + 0.5; }
        return true;
    }

    private riders(pass: GPURenderPass, mirror: bool): void {
        for (let k = 0; k < 6; k++) {
            let b = this.bodies[k];
            if (b.model < 0) continue;
            let m = this.models[b.model];
            pass.setBindGroup(0, mirror ? b.mirror : b.group);
            pass.setVertexBuffer(0, m.vb);
            pass.setIndexBuffer(m.ib, <u32>(m.wide ? IndexFormat.uint32 : IndexFormat.uint16));
            pass.drawIndexed(m.n);
        }
        pass.setBindGroup(0, mirror ? this.g0r : this.g0);
    }
    // the program that knows the materials this mesh is made of (fs_live and on in toon.wgsl)
    private looks(k: i32, still: bool): GPUPipeline {
        if (k == TUFT || k == SEED || k == LAWN || k == FROND) return this.pGrass;
        if (k == CROWN) return still ? this.pCrown : this.pBush;
        if (k == CAR) return this.pCar;
        if (k == HULL) return this.pHull;
        return still ? (PLACE == 2 ? this.pCity : this.pStill) : this.pLive;
    }
    private instances(pass: GPURenderPass, seen: bool): void {
        let last: GPUPipeline? = null;
        for (let k = 0; k < MESHES; k++) {
            let b = this.live[k];
            let buf = b.buf;
            if (b.n == 0 || buf == null) continue;
            if (seen) { let p = this.looks(k, false); if (p !== last) { pass.setPipeline(p); last = p; } }
            pass.setVertexBuffer(0, this.vb[k]);
            pass.setVertexBuffer(1, buf);
            pass.setIndexBuffer(this.ib[k], <u32>IndexFormat.uint32);
            pass.drawIndexed(this.ni[k], <u32>b.n);
        }
    }
    // the roadside from piece a, n pieces on, going round the loop
    private wayside(pass: GPURenderPass, a: i32, n: i32, leaves: bool, seen: bool): void {
        let last: GPUPipeline? = null;
        for (let k = 0; k < MESHES; k++) {
            let leafy = k == TUFT || k == SEED || k == LAWN || k == FROND;
            if (leafy != leaves) continue;
            let buf = this.still[k].buf;
            if (buf == null || this.still[k].n == 0) continue;
            if (seen) { let p = this.looks(k, true); if (p !== last) { pass.setPipeline(p); last = p; } }
            let c = (a + CHUNKS) % CHUNKS;
            // short grass is only worth drawing near by, and throws no shadow to speak of (toon.wgsl lets it sink away)
            let left = k == LAWN ? (n < 4 ? 0 : (n < 7 ? n : 7)) : n;
            while (left > 0) {
                let e = c + left < CHUNKS ? c + left : CHUNKS;
                let i0 = this.from[k * (CHUNKS + 1) + c], i1 = this.from[k * (CHUNKS + 1) + e];
                if (i1 > i0) {
                    pass.setVertexBuffer(0, this.vb[k]);
                    pass.setVertexBuffer(1, buf, <u32>(i0 * STRIDE));
                    pass.setIndexBuffer(this.ib[k], <u32>IndexFormat.uint32);
                    pass.drawIndexed(this.ni[k], <u32>(i1 - i0));
                }
                left -= e - c;
                c = 0;
            }
        }
    }

    private quad(k: i32, view: GPUTextureView?, p: GPUPipeline): void {
        this.pu[k].update(0, this.praw);
        let c = new GPUColorAttachment();
        c.view = view;
        let d = new GPUPassDesc();
        d.color = [c];
        let pass = this.canvas.beginRenderPass(d);
        pass.setPipeline(p);
        pass.setBindGroup(0, this.pg[k]);
        pass.draw(3);
        pass.finish();
    }

    // the slices of the far mountains that can be seen from here
    private far(pass: GPURenderPass): void {
        let f = this.uf, r = PLACE == 3 ? this.gorge : this.range, half = Mathf.atan(f[163]) * 1.12 + 0.12 + PI / <f32>SECTORS, look = Mathf.atan2(f[168], -f[170]) + Mathf.atan(f[178]);
        pass.setPipeline(this.pRange);
        pass.setVertexBuffer(0, r.vb);
        for (let k = 0; k < SECTORS; k++) {
            let d = (<f32>k + 0.5) / <f32>SECTORS * TAU - PI - look;
            d -= TAU * Mathf.round(d / TAU);
            let n = r.off[k + 1] - r.off[k];
            if (Mathf.abs(d) > half || n == 0) continue;
            pass.setIndexBuffer(r.ib, <u32>IndexFormat.uint32, r.off[k] * 4);
            pass.drawIndexed(n);
        }
    }
    private air(look: Look): void {
        let f = Float32Array.wrap(this.araw), s = look.disc;
        f[0] = s[0]; f[1] = s[1]; f[2] = s[2]; f[3] = lerp(24, 0.55, look.night);
        f[4] = 1.5; f[5] = 0.075;
        this.au.update(0, this.araw);
        let c = new GPUColorAttachment();
        c.view = this.airV;
        let d = new GPUPassDesc();
        d.color = [c];
        let pass = this.canvas.beginRenderPass(d);
        pass.setPipeline(this.pAir);
        pass.setBindGroup(0, this.gAir);
        pass.draw(3);
        pass.finish();
    }

    // paints one strip of the picture nobody sees yet; when it is whole it becomes the one being faded to
    private cloud(look: Look): void {
        let first = this.strip < 0;
        if (first || this.strip == 0) {
            let f = Float32Array.wrap(this.craw), s = look.disc, y = Mathf.max(s[1], 0.12), l = Mathf.sqrt(s[0] * s[0] + y * y + s[2] * s[2]);
            f[0] = this.time; f[1] = -0.080;
            f[4] = s[0] / l; f[5] = y / l; f[6] = s[2] / l;
            this.cu.update(0, this.craw);
        }
        let sw = SKYW / <u32>STRIPS;
        for (let k = first ? 0 : 2; k < 3; k++) {
            let c = new GPUColorAttachment();
            c.view = this.skyV[first ? k : (this.now + 1) % 3];
            c.loadOp = first ? LoadOp.clear : LoadOp.load;
            let d = new GPUPassDesc();
            d.color = [c];
            let pass = this.canvas.beginRenderPass(d);
            pass.setPipeline(this.pCloud);
            pass.setBindGroup(0, this.gCloud);
            if (!first) pass.setScissor(<u32>this.strip * sw, 0, sw, SKYH);
            pass.draw(3);
            pass.finish();
        }
        this.strip = first ? 0 : this.strip + 1;
        if (this.strip == STRIPS) { this.strip = 0; this.now = (this.now + 1) % 3; }
        this.uf[151] = <f32>this.strip / <f32>STRIPS;
    }

    // the camera under the road. It stands upright in its own world, so its picture is the mirror's turned left for right,
    // and rvp says where in it anything is to be found
    private mirrored(): void {
        let f = this.uf, r = this.ruf, l = Mathf.sqrt(1 + this.slope * this.slope), ny = 1 / l, nz = this.slope / l;
        for (let k = 0; k < 180; k++) r[k] = f[k];
        let flip = (o: i32, f: Float32Array, r: Float32Array, ny: f32, nz: f32): void => { let q = 2 * (f[o + 1] * ny + f[o + 2] * nz); r[o] = f[o]; r[o + 1] = f[o + 1] - q * ny; r[o + 2] = f[o + 2] - q * nz; };
        flip(32, f, r, ny, nz); flip(160, f, r, ny, nz); flip(164, f, r, ny, nz); flip(168, f, r, ny, nz);
        for (let k = 160; k < 163; k++) r[k] = -r[k];
        Mat4.lookAtInto(this.rview, r[32], r[33], r[34], r[32] + r[168], r[33] + r[169], r[34] + r[170], r[164], r[165], r[166]);
        Mat4.multiply(this.rvp, this.proj2, this.rview);
        // nothing under the road is in the mirror: depth is the height over it, seen from here
        let m = this.rvp.m, k: f32 = 0.12;
        m[2] = 0; m[6] = k * ny; m[10] = k * nz; m[14] = k * 0.03;
        for (let j = 0; j < 16; j++) { r[j] = m[j]; r[180 + j] = m[j]; f[180 + j] = m[j]; }
        f[196] = this.wet; r[196] = 0; f[197] = PLACE == 4 ? 1.25 : <f32>PLACE; r[197] = f[197]; f[198] = this.rain; r[198] = this.rain; f[199] = this.snow; r[199] = this.snow; f[200] = this.ride; f[201] = this.run;
        let v = this.vf, q = this.rvf;
        for (let j = 0; j < 32; j++) q[j] = v[j];
        for (let j = 0; j < 16; j++) q[j] = m[j];
        for (let j = 0; j < 3; j++) { q[16 + j] = r[32 + j]; q[20 + j] = r[160 + j]; q[24 + j] = r[164 + j]; }
    }
    proj2: Mat4 = Mat4.identity();
    private reflect(at: i32): void {
        let c = new GPUColorAttachment();
        c.view = this.refM; c.resolveTarget = this.refV; c.storeOp = StoreOp.discard;
        let d = new GPUPassDesc();
        d.color = [c]; d.depthView = this.refD;
        let pass = this.canvas.beginRenderPass(d);
        pass.setPipeline(this.pLive);
        pass.setBindGroup(0, this.g0r);
        pass.setBindGroup(1, this.g1r[this.now]);
        this.instances(pass, true);
        pass.setPipeline(this.pBody);
        this.riders(pass, true);
        this.wayside(pass, at - 1, 8, false, true); // 140 m is as far as a puddle shows
        this.far(pass);
        pass.setPipeline(this.pSky);
        pass.draw(3);
        if (this.nAdd > 0) { pass.setPipeline(this.pAdd); pass.setBindGroup(0, this.gAddR); pass.setVertexBuffer(0, this.addB); pass.draw(6, this.nAdd); }
        pass.finish();
    }

    render(look: Look, excite: f32): void {
        if (this.w == 0 || this.pg.length < 10) return;
        this.cloud(look);
        this.air(look);
        for (let k = 0; k < MESHES; k++) {
            this.live[k].upload();
            this.still[k].upload();
        }
        // the sun's box covers the road ahead and the verges beside it
        let s = look.sun;
        Mat4.lookAtInto(this.view, s[0] * 50, s[1] * 50, s[2] * 50 - 15, 0, 0, -15, 0, 0, -1);
        Mat4.orthoInto(this.proj, -24, 24, -26, 26, 1, 110);
        Mat4.multiply(this.lvp, this.proj, this.view);
        for (let k = 0; k < 16; k++) {
            this.uf[k] = this.vp.m[k];
            this.uf[16 + k] = this.lvp.m[k];
            this.vf[k] = this.vp.m[k];
        }
        this.a4(36, look.sun);
        this.a4(40, look.sunCol);
        this.a4(44, look.skyAmb);
        this.a4(48, look.gndAmb);
        this.a4(52, look.fog);
        this.v4(56, look.night, Mathf.max(1.2, <f32>this.h / 1080 * 2.3), <f32>this.h, excite);
        this.a4(60, look.rim);
        this.a4(152, look.skyTop);
        this.a4(156, look.skyHor);
        this.a4(172, look.disc);
        for (let k = 0; k < 3; k++) {
            this.vf[28 + k] = Mathf.min(1.1, look.skyAmb[k] + look.sunCol[k] * 0.9 + look.night * 0.35);
        }
        this.mirrored();
        this.ubo.update(0, this.u); this.rubo.update(0, this.ru); this.rvbo.update(0, this.rv);
        for (let k = 0; k < 6; k++) if (this.bodies[k].model >= 0) this.bodies[k].buf.update(0, this.bodies[k].raw);
        this.vbo.update(0, this.v);

        let sp = new GPUPassDesc();
        sp.depthView = this.shView;
        sp.depthStoreOp = StoreOp.store;
        let pass = this.canvas.beginRenderPass(sp);
        pass.setPipeline(this.pShadow);
        pass.setBindGroup(0, this.g0);
        this.instances(pass, false);
        pass.setPipeline(this.pBodySh);
        this.riders(pass, false);
        let at = <i32>(this.uf[176] / 20);
        pass.setPipeline(this.pStillSh);
        this.wayside(pass, at - 2, 6, false, false);
        this.wayside(pass, at - 1, 3, true, false);
        pass.finish();
        if (this.wet > 0.01) this.reflect(at);

        let c = new GPUColorAttachment();
        c.view = this.msaa;
        c.resolveTarget = this.scene;
        c.storeOp = StoreOp.discard;
        let d = new GPUPassDesc();
        d.color = [c];
        d.depthView = this.depth;
        pass = this.canvas.beginRenderPass(d);
        pass.setPipeline(this.pLive);
        pass.setBindGroup(0, this.g0);
        pass.setBindGroup(1, this.g1[this.now]);
        this.instances(pass, true);
        pass.setPipeline(this.pBody);
        this.riders(pass, false);
        let from = this.back > 0 ? 4 : 1;
        this.wayside(pass, at - from, 17 + from, false, true);
        this.wayside(pass, at - from, 9 + from, true, true);
        pass.setPipeline(PLACE == 2 ? this.pAvenue : (PLACE == 1 || PLACE == 4 ? this.pStreet : this.pLand));
        pass.draw(<u32>(WCOL * WROW * 6));
        if (PLACE != 3) { pass.setPipeline(this.pGround); pass.draw(<u32>(SCOL * SROW * 6)); }
        this.far(pass);
        pass.setPipeline(this.pSky);
        pass.draw(3);
        if (this.rain > 0.01 || this.snow > 0.01) { pass.setPipeline(this.pFall); pass.draw(<u32>((3000 + (this.rain > this.snow ? 420 : 0)) * 6)); }
        if (this.nMix > 0) {
            pass.setPipeline(this.pMix);
            pass.setBindGroup(0, this.gMix);
            pass.setVertexBuffer(0, this.mixB);
            pass.draw(6, this.nMix);
        }
        if (this.nRib > 0) {
            pass.setPipeline(this.pRib);
            pass.setBindGroup(0, this.gRib);
            pass.setVertexBuffer(0, this.ribB);
            pass.draw(this.nRib);
        }
        if (this.nAdd > 0) {
            pass.setPipeline(this.pAdd);
            pass.setBindGroup(0, this.gAdd);
            pass.setVertexBuffer(0, this.addB);
            pass.draw(6, this.nAdd);
        }
        pass.finish();

        let p = this.pf;
        p[0] = 1 / <f32>this.w; p[1] = 1 / <f32>this.h; p[2] = 0; p[3] = 0;
        this.quad(0, this.bA, this.pBright);
        p[0] = 4 / <f32>this.w; p[1] = 4 / <f32>this.h;
        p[2] = 1; p[3] = 0;
        this.quad(1, this.bB, this.pBlur);
        p[2] = 0; p[3] = 1;
        this.quad(2, this.bA, this.pBlur);
        p[2] = 2.6; p[3] = 0;
        this.quad(3, this.bB, this.pBlur);
        p[2] = 0; p[3] = 2.6;
        this.quad(4, this.bA, this.pBlur);
        p[0] = 8 / <f32>this.w; p[1] = 8 / <f32>this.h; p[2] = 1; p[3] = 0; this.quad(5, this.wA, this.pBlur);
        p[0] = 16 / <f32>this.w; p[1] = 16 / <f32>this.h; p[2] = 0; p[3] = 1; this.quad(6, this.wB, this.pBlur);
        p[2] = 1.7; p[3] = 0; this.quad(7, this.wA, this.pBlur);
        p[2] = 0; p[3] = 1.7; this.quad(8, this.wB, this.pBlur);
        // where the sun stands in the picture, for the haze of light round it
        let q = this.post, e = this.vf, seen = this.project(e[16] + look.disc[0] * 900, e[17] + look.disc[1] * 900, e[18] + look.disc[2] * 900);
        p[0] = seen ? 1 : 0; p[2] = this.clip[0]; p[3] = this.clip[1];
        p[4] = q[0]; p[5] = q[1]; p[6] = q[2]; p[7] = <f32>this.w / <f32>this.h;
        p[8] = q[3]; p[9] = q[4]; p[10] = q[5]; p[11] = this.time;
        p[12] = look.leak; p[13] = look.night; p[14] = q[6]; p[15] = q[7];
        this.quad(9, null, this.pFinal);
    }
}
