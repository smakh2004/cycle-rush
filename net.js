// Rooms of five, made by the players. rooms/r1, r2 ... : a number that nobody sits in any more is used for the next one.
//
//   rooms/rN        race (its name), at (when it goes, server time; 0 while they wait), made, place, spot, sky, bots,
//                   slots/s0..s4 { uid, name, rider, bike, since, on }   on: the race they are riding in, "" while they wait
//   live/rN/s0..s4  "race|packed bike", ten times a second; the game packs and unpacks them (game/net.as)
//
// Whoever has been in the room longest chooses the road and starts. A seat is given back by the server itself when a
// page is closed or loses its line.
import { initializeApp } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-app.js";
import { initializeAuth, signInAnonymously, browserSessionPersistence } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-auth.js";
import { getDatabase, ref, get, set, update, remove, push, onValue, onChildAdded, onChildChanged, onDisconnect } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-database.js";
import { firebaseConfig } from "./config.js";

export const SEATS = ["s0", "s1", "s2", "s3", "s4"];
export const LEAD = 5000;  // the game draws its curtain this long before GO
const START = 7000;        // from the button to GO
const OVER = 7 * 60000, OLD = 2 * 3600000, AGAIN = 20000;
const ROOMS = 200;

const app = initializeApp(firebaseConfig);
const auth = initializeAuth(app, { persistence: browserSessionPersistence });
const db = getDatabase(app);
let signed = null;
const sign = () => signed ||= signInAnonymously(auth).then(c => c.user.uid, e => { signed = null; throw e; });
sign().catch(() => {}); // while the game is loading, so that the rooms are there at once
let skew = 0, online = false, back = [];
onValue(ref(db, ".info/serverTimeOffset"), s => { skew = s.val() || 0; });
onValue(ref(db, ".info/connected"), s => { const was = online; online = s.val() === true; if (online && !was) back.forEach(f => f()); });
// how the line is: each word we send is answered by the server, and the time that takes tells
const SLOW = 450, STUCK = 1200; // ms; an ordinary line takes 50 to 250
const line = { waits: new Set(), took: [] };
function sent(p) { const w = { t: performance.now() }; line.waits.add(w); const end = () => { if (!line.waits.has(w)) return; for (const o of line.waits) if (o.t <= w.t) line.waits.delete(o); line.took.push(performance.now() - w.t); if (line.took.length > 15) line.took.shift(); }; p.then(end, end); }
export function quality() {
  let oldest = 0; for (const w of line.waits) oldest = Math.max(oldest, performance.now() - w.t);
  if (navigator.onLine === false || !online || oldest > 4000) return "lost";
  const mid = [...line.took].sort((a, b) => a - b)[line.took.length >> 1] || 0;
  return oldest > STUCK || mid > SLOW ? "weak" : "good";
}
export const now = () => Date.now() + skew;

const ok = p => p.then(() => true, () => false);
const stale = r => !r || !r.slots || (r.at > 0 ? r.at < now() - OVER : !(r.made > now() - OLD));
export const sitting = r => SEATS.filter(s => r?.slots?.[s]);
export const leader = r => sitting(r).sort((a, b) => r.slots[a].since - r.slots[b].since || (a < b ? -1 : 1))[0];

// every room there is, now and after each change; gives back how to stop
export async function rooms(tell) {
  await sign();
  return onValue(ref(db, "rooms"), s => {
    const all = s.val() || {};
    tell(Object.keys(all).filter(k => !stale(all[k])).sort((a, b) => a.slice(1) - b.slice(1)).map(k => ({ name: k, ...all[k] })));
  });
}

export class Room {
  constructor() { this.name = ""; this.seat = ""; this.data = null; this.go = null; this.off = []; this.heard = {}; this.change = () => {}; this.word = () => {}; }

  async sign(me) { const uid = await sign(); this.me = { uid, ...me, since: now(), on: "" }; }
  async make(me, road) {
    await this.sign(me);
    const all = (await get(ref(db, "rooms"))).val() || {};
    for (let n = 1; n <= ROOMS; n++) {
      if (!stale(all["r" + n])) continue;
      const first = { race: push(ref(db, "rooms")).key, at: 0, made: now(), ...road, slots: { s0: this.me } };
      if (await ok(set(ref(db, "rooms/r" + n), first))) { await this.sit("r" + n, "s0"); return true; } // refused if somebody was quicker
    }
    return false;
  }
  // false when it is full, has gone or is on the road by now
  async join(name, me) {
    await this.sign(me);
    for (let n = 0; n < 7; n++) {
      const r = (await get(ref(db, "rooms/" + name))).val();
      if (stale(r) || r.at > 0) return false;
      const s = SEATS.find(s => r.slots[s]?.uid === this.me.uid) || SEATS.find(s => !r.slots[s]);
      if (!s) return false;
      if (await ok(set(ref(db, `rooms/${name}/slots/${s}`), this.me))) { await this.sit(name, s); return true; }
    }
    return false;
  }
  async sit(name, seat) {
    this.name = name; this.seat = seat; this.heard = {};
    const mine = this.mine = ref(db, `rooms/${name}/slots/${seat}`);
    await onDisconnect(mine).remove();
    // the line was lost and is back: sit down again, unless somebody else has
    const again = async () => {
      if (this.mine !== mine) return;
      await onDisconnect(mine).remove();
      const s = (await get(mine)).val();
      if (!s && this.mine === mine) set(mine, this.me).catch(() => {});
    };
    back.push(again);
    this.off.push(() => { back = back.filter(f => f !== again); });
    await new Promise(ready => this.off.push(onValue(ref(db, "rooms/" + name), s => { const r = s.val(); if (r) { this.data = r; this.change(); ready(); } })));
    const hear = s => {
      const [race, word] = String(s.val()).split("|");
      if (!this.go || race !== this.go.race || s.key === this.seat) return;
      this.heard[s.key] = performance.now(); this.word(s.key, word);
    };
    this.off.push(onChildAdded(ref(db, "live/" + name), hear), onChildChanged(ref(db, "live/" + name), hear));
  }
  leads() { return leader(this.data) === this.seat; }
  choose(what) { update(ref(db, "rooms/" + this.name), what).catch(() => {}); }
  start() { set(ref(db, `rooms/${this.name}/at`), now() + START).catch(() => {}); }
  // off: from here on this race is what counts, whatever becomes of the room meanwhile
  ride() { this.go = { race: this.data.race, at: this.data.at }; line.waits.clear(); line.took = []; this.heard = {}; this.me.on = this.go.race; update(this.mine, { on: this.go.race }).catch(() => {}); }
  // back from the race into the waiting room
  async rest() {
    this.go = null; this.me.on = ""; await ok(update(this.mine, { on: "" })); this.open();
  }
  // the race is run: the room waits for the next one
  open() { const d = this.data; if (d && d.at > 0 && d.at < now() - AGAIN) update(ref(db, "rooms/" + this.name), { race: push(ref(db, "rooms")).key, at: 0, made: now() }).catch(() => {}); }
  riding(seat, uid) { const s = this.data?.slots?.[seat]; return !!s && s.uid === uid && (s.on === this.go.race || now() < this.go.at + 6000); }
  // the one in the lowest seat we still hear from looks after the bots
  host() {
    const racing = now() - this.go.at > 3000;
    for (const s of sitting(this.data)) if (s === this.seat || (racing ? performance.now() - (this.heard[s] || -1e9) < 2500 : this.cast?.includes(s))) return s === this.seat;
    return true;
  }
  // who of the others has not been heard for a while, though our own line is fine
  faint() {
    if (!this.go || now() - this.go.at < 4000) return "";
    const s = (this.cast || []).find(s => s !== this.seat && this.data.slots?.[s]?.on === this.go.race && performance.now() - (this.heard[s] || 0) > 1500);
    return s ? this.data.slots[s].name : "";
  }
  tell(words) {
    if (!online || !this.mine || !this.go) return;
    const s = this.data.slots || {};
    for (const w of words.split(";")) {
      const i = w.indexOf("="), k = "s" + w.slice(0, i);
      if (k === this.seat || !s[k] || !s[k].on) sent(set(ref(db, `live/${this.name}/${k}`), this.go.race + "|" + w.slice(i + 1)));
    }
  }
  async leave() {
    const mine = this.mine; this.mine = null; this.off.forEach(f => f()); this.off = [];
    if (mine) { await remove(mine).catch(() => {}); await onDisconnect(mine).cancel().catch(() => {}); }
  }
}

// the same without anybody: one rider and four bots, and nothing of it leaves this computer
export class Alone {
  constructor() { this.name = ""; this.seat = "s0"; this.solo = true; this.go = null; this.change = () => {}; }
  async make(me, road) { this.data = { race: "b" + Date.now(), at: 0, ...road, bots: 1, slots: { s0: { uid: "me", ...me, on: "" } } }; return true; }
  leads() { return true; }
  choose(what) { Object.assign(this.data, what); this.change(); }
  start() { this.data.race = "b" + Date.now(); this.data.at = now() + LEAD; this.change(); }
  ride() { this.go = { race: this.data.race, at: this.data.at }; }
  async rest() { this.go = null; this.data.at = 0; }
  open() {} riding() { return true; } host() { return true; } tell() {} async leave() {}
}
