// What the riders say, and when they had better not. The recordings are sfx/v_<who>_<key><take>.mp3, made by tools/make_voices.py.
import { Context } from "rive/host";
import { Audio, AudioSound, AudioSource } from "rive/audio";

const WHO: Array<string> = ["ruby", "kai", "nyx", "milo", "skye"]; // in the order of RIDERS
// a moment: its name, how many takes there are of it, how much it matters (more cuts less short), how long until it may come again
class Cue { constructor(public key: string, public takes: i32, public rank: i32, public rest: f32) {} }
const CUES: Array<Cue> = [
    new Cue("pick", 2, 3, 0), new Cue("bike", 2, 2, 4), new Cue("go", 2, 3, 0), new Cue("bump", 3, 2, 5), new Cue("hit", 2, 2, 0),
    new Cue("crash", 2, 3, 0), new Cue("up", 2, 2, 0), new Cue("trick", 3, 1, 6), new Cue("near", 1, 1, 14), new Cue("boost", 2, 1, 12),
    new Cue("pass", 2, 1, 12), new Cue("lost", 1, 1, 16), new Cue("last", 1, 2, 0), new Cue("win", 1, 3, 0), new Cue("lose", 1, 3, 0)];

export class Voice {
    talk: f32 = 0;                  // seconds until whoever speaks is done: the music steps back so long
    private src: Map<string, AudioSource> = new Map<string, AudioSource>();
    private on: AudioSound? = null;
    private rank: i32 = 0;
    private quiet: f32 = 9;         // how long nobody has said anything
    private rest: StaticArray<f32> = new StaticArray<f32>(15);
    private take: StaticArray<i32> = new StaticArray<i32>(75);
    private soon: string = ""; private soonWho: i32 = 0; private soonT: f32 = 0; private soonV: f32 = 1;
    get busy(): bool { return this.talk > 0 || this.soon != ""; } // somebody speaks or is about to

    load(ctx: Context): void {
        for (let p = 0; p < WHO.length; p++) for (let k = 0; k < CUES.length; k++) for (let j = 0; j < CUES[k].takes; j++) {
            let n = "v_" + WHO[p] + "_" + CUES[k].key + j.toString(), a = ctx.audio(n);
            if (a != null) this.src.set(n, a);
            this.take[p * 15 + k] = <i32>(Math.random() * 2.99);
        }
    }
    // in a moment, unless something else is asked for before
    later(who: i32, key: string, t: f32, vol: f32 = 1): void { this.soonV = vol; this.soonWho = who; this.soon = key; this.soonT = t; }
    step(dt: f32, mute: bool): void {
        this.talk = Mathf.max(0, this.talk - dt);
        this.quiet = this.talk > 0 ? 0 : this.quiet + dt;
        for (let k = 0; k < 15; k++) this.rest[k] = Mathf.max(0, this.rest[k] - dt);
        if (mute) { this.hush(); this.soon = ""; return; }
        if (this.soon == "") return;
        this.soonT -= dt;
        if (this.soonT <= 0) { let s = this.soon; this.soon = ""; this.say(this.soonWho, s, 1, this.soonV); }
    }
    hush(): void { let a = this.on; if (a != null) a.stop(Audio.sampleRate() * 0.06); this.on = null; this.talk = 0; }
    // chance: how often it is said at all; true if it was
    say(who: i32, key: string, chance: f32 = 1, vol: f32 = 1): bool {
        let k = 0; while (k < CUES.length && CUES[k].key != key) k++;
        if (k == CUES.length || who < 0 || who >= WHO.length || this.rest[k] > 0) return false;
        let c = CUES[k];
        if (this.talk > 0 && c.rank <= this.rank && c.rank < 3) return false;
        if (c.rank == 1 && (this.quiet < 2.5 || this.soon != "") || <f32>Math.random() > chance) return false; // nobody chatters all the way
        let q = who * 15 + k; this.take[q] = (this.take[q] + 1) % c.takes;
        let n = "v_" + WHO[who] + "_" + key + this.take[q].toString();
        if (!this.src.has(n)) return false;
        this.hush();
        let a = this.src.get(n), s = Audio.play(a);
        if (s == null) return false;
        s.volume = vol; this.on = s; this.talk = <f32>a.duration; this.rank = c.rank; this.rest[k] = c.rest; this.soon = "";
        return true;
    }
}
