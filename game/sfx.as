// Sounds by name. The songs, the forest, the rush of speed and the slipstream are looped by hand.
import { Context } from "rive/host";
import { Audio, AudioSound, AudioSource } from "rive/audio";
import { damp } from "./util";

const LOOPS: Array<string> = ["", "woods", "rush", "roar", "rain", "snow"];
// a song for every place and hour: how many seconds after its start it comes round again, as tools/make_music.py says.
// The files go on for two seconds more, dying away over the next round
const SONGS: StaticArray<f64> = [
    96.0 * 60 / 94, 128.0 * 60 / 118, 112.0 * 60 / 104,
    144.0 * 60 / 132, 128.0 * 60 / 140, 112.0 * 60 / 112,
    128.0 * 60 / 128, 128.0 * 60 / 126, 144.0 * 60 / 132,
    96.0 * 60 / 90, 128.0 * 60 / 122, 112.0 * 60 / 96,
    96.0 * 60 / 102, 160.0 * 60 / 152, 128.0 * 60 / 124];

export class Sfx {
    src: Map<string, AudioSource> = new Map<string, AudioSource>();
    mute: bool = false;
    rain: f32 = 0; snow: f32 = 0; // how much of either is to be heard
    on: Array<AudioSound?> = [null, null, null, null, null, null];
    vol: StaticArray<f32> = [0, 0, 0, 0, 0, 0];
    duck: f32 = 1;            // less than 1 while somebody speaks
    want: i32 = 0;            // the song there should be: place * 3 + hour
    private song: i32 = -1;   // the one there is
    private next: f64 = 0;    // when, on the sound engine's clock, it comes round
    private tail: AudioSound? = null; // the round before

    load(ctx: Context): void {
        let names: Array<string> = ["woods", "rush", "roar", "rain", "snow", "jump", "land", "carve", "wipe", "star", "star2", "can", "trick",
            "barrel", "horn", "win", "cheer", "tick", "select"];
        for (let k = 0; k < SONGS.length; k++) names.push("song" + (k / 3).toString() + (k % 3).toString());
        for (let k = 0; k < names.length; k++) {
            let a = ctx.audio(names[k]);
            if (a != null) this.src.set(names[k], a);
        }
    }
    private last: Map<string, f64> = new Map<string, f64>();
    play(name: string, vol: f32 = 1): void {
        if (this.mute || !this.src.has(name)) return;
        // the same sound again at once is left out, and soon after is softer: a row of bumps does not rattle
        let now = Audio.time(), gap: f64 = this.last.has(name) ? now - this.last.get(name) : 9;
        if (gap < 0.06) return;
        this.last.set(name, now);
        let s = Audio.play(this.src.get(name));
        if (s != null) s.volume = vol * (gap < 0.35 ? 0.6 : 0.85) as f32;
    }
    // dt: seconds since the last time; calm: 1 is the song as loud as it gets
    beds(speed: f32, tube: bool, boost: bool, calm: f32, dt: f32): void {
        if (this.mute) return;
        this.music(calm, dt);
        let now = Audio.time();
        for (let k = 1; k < 6; k++) {
            let want: f32 = this.want >= 6 && this.want < 9 ? 0.07 : 0.20; // few birds in the city
            if (k == 2) want = speed * speed * 0.24 + (boost ? 0.16 : 0) as f32;
            if (k == 3) want = tube ? 0.26 : 0;
            if (k == 1) want *= 1 - 0.85 * Mathf.max(this.rain, this.snow);
            if (k == 4) want = this.rain * 0.30 * calm;
            if (k == 5) want = this.snow * 0.24 * calm;
            this.vol[k] = damp(this.vol[k], want, 2.6, dt);
            let s = this.on[k];
            // the next round is laid down before this one ends, to the sample, so that there is no gap
            if (this.src.has(LOOPS[k]) && now >= this.due[k] - 0.4) {
                let a = this.src.get(LOOPS[k]);
                if (now > this.due[k]) this.due[k] = now;
                let n = Audio.playAtTime(a, this.due[k]);
                if (n != null) { this.old[k] = s; s = n; this.on[k] = n; }
                this.due[k] += a.duration;
            }
            let o = this.old[k];
            if (o != null) o.volume = this.vol[k];
            if (s != null) s.volume = this.vol[k];
        }
    }
    private due: StaticArray<f64> = [0, 0, 0, 0, 0, 0];
    private old: Array<AudioSound?> = [null, null, null, null, null, null];
    private loud: f32 = 0;
    private music(calm: f32, dt: f32): void {
        let now = Audio.time();
        if (this.want != this.song) {
            // the old one fades for a second and more while the new one swells
            this.hush(1.4); this.loud = 0;
            this.song = this.want; this.next = now + (this.song < 0 ? 0 : 0.35);
        }
        this.loud = damp(this.loud, 0.42 * calm * this.duck, this.duck < 1 ? 7 : 2.2, dt);
        let a = this.on[0], b = this.tail;
        if (a != null) a.volume = this.loud;
        if (b != null) b.volume = this.loud;
        if (this.song < 0 || now < this.next - 0.5) return;
        let name = "song" + (this.song / 3).toString() + (this.song % 3).toString();
        if (!this.src.has(name)) return;
        // to the sample, so that the beat goes straight on; unless we were away and it is long past
        if (now > this.next) this.next = now;
        let s = Audio.playAtTime(this.src.get(name), this.next);
        if (s == null) { this.next = now + 1; return; }
        s.volume = this.loud;
        this.tail = this.on[0]; this.on[0] = s;
        this.next += SONGS[this.song];
    }
    private hush(d: f64): void {
        let a = this.on[0], b = this.tail;
        if (a != null) a.stop(Audio.sampleRate() * d);
        if (b != null) b.stop(Audio.sampleRate() * d);
        this.on[0] = null; this.tail = null;
    }
    toggle(): void {
        this.mute = !this.mute;
        if (!this.mute) return;
        this.hush(0.25); this.song = -1;
        for (let k = 1; k < 6; k++) {
            let s = this.on[k];
            let o = this.old[k], d = Audio.sampleRate() * 0.25;
            if (s != null) s.stop(d);
            if (o != null) o.stop(d);
            this.on[k] = null; this.old[k] = null; this.due[k] = 0; this.vol[k] = 0;
        }
    }
}
