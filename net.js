// Rooms of five. Room r1 is filled first, then r2 and so on; a room that everybody has left is used again.
//
//   rooms/rN        race (its name), at (when it goes, server time), place, spot, sky, slots/s0..s4 { uid, name, rider, bike }
//   live/rN/s0..s4  "race|packed bike", ten times a second; the game packs and unpacks them (game/net.as)
//
// A seat is given back by the server itself when a page is closed or loses its line.
import { initializeApp } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-app.js";
import { initializeAuth, signInAnonymously, browserSessionPersistence } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-auth.js";
import { getDatabase, ref, get, set, update, remove, push, onValue, onChildAdded, onChildChanged, onDisconnect } from "https://www.gstatic.com/firebasejs/13.5.1/firebase-database.js";
import { firebaseConfig } from "./config.js";

export const SEATS = ["s0", "s1", "s2", "s3", "s4"];
const WAIT = 18000;   // from the first one in to GO
const FULL = 8000;    // once all five are in
const SHUT = 6500;    // nobody gets in later than this before GO
const OVER = 7 * 60000;
const ROOMS = 200;

const app = initializeApp(firebaseConfig);
const auth = initializeAuth(app, { persistence: browserSessionPersistence });
const db = getDatabase(app);
let signed = null;
const sign = () => signed ||= signInAnonymously(auth).then(c => c.user.uid, e => { signed = null; throw e; });
sign().catch(() => {}); // while the game is loading, so that the first room is found at once
let skew = 0, uid = "", online = false, back = [];
onValue(ref(db, ".info/serverTimeOffset"), s => { skew = s.val() || 0; });
onValue(ref(db, ".info/connected"), s => { const was = online; online = s.val() === true; if (online && !was) back.forEach(f => f()); });
export const now = () => Date.now() + skew;

const pick = a => a[Math.floor(Math.random() * a.length)];
const stale = r => !r || !r.slots || !r.at || r.at < now() - OVER;
const open = r => stale(r) || r.at - now() > SHUT && SEATS.some(s => !r.slots[s]);

export class Room {
  constructor() { this.name = ""; this.seat = ""; this.data = null; this.off = []; this.heard = {}; this.change = () => {}; this.word = () => {}; }

  async enter(me) {
    uid = await sign();
    this.me = { uid, ...me };
    const all = (await get(ref(db, "rooms"))).val() || {};
    for (let n = 1; n <= ROOMS; n++) {
      const name = "r" + n;
      if (!open(all[name])) continue;
      if (await this.take(name)) return;
    }
    throw new Error("every room is taken");
  }
  async take(name) {
    // no transactions: the rules of the database refuse whoever comes second, and that is one short question and answer
    const room = ref(db, "rooms/" + name), ok = p => p.then(() => true, () => false);
    let data = (await get(room)).val(), seat = "";
    if (stale(data)) {
      // the first one in opens it, and decides where and when
      const first = { race: push(ref(db, "rooms")).key, at: now() + WAIT, place: Math.floor(Math.random() * 5), spot: pick([0, -1, 2]), sky: pick([0, 0, 0, 1, 2]), slots: { s0: this.me } };
      if (await ok(set(room, first))) seat = "s0"; else data = (await get(room)).val();
    }
    for (let n = 0; n < 7 && !seat; n++) {
      if (!data || !data.slots || !open(data)) return false;
      const s = SEATS.find(s => data.slots[s] && data.slots[s].uid === uid) || SEATS.find(s => !data.slots[s]);
      if (await ok(set(ref(db, `rooms/${name}/slots/${s}`), this.me))) seat = s; else data = (await get(room)).val();
    }
    if (!seat) return false;
    data = (await get(room)).val();
    if (!data || !data.slots || !data.slots[seat]) return false;
    if (SEATS.every(s => data.slots[s]) && data.at > now() + FULL) set(ref(db, `rooms/${name}/at`), now() + FULL).catch(() => {});
    this.name = name; this.seat = seat; this.data = data; this.race = this.data.race; this.heard = {};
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
    this.off.push(onValue(ref(db, "rooms/" + name), s => { const r = s.val(); if (r && r.race === this.race) { this.data = r; this.change(); } }));
    const hear = s => {
      const [race, word] = String(s.val()).split("|");
      if (race !== this.race || s.key === this.seat) return;
      this.heard[s.key] = performance.now(); this.word(s.key, word);
    };
    this.off.push(onChildAdded(ref(db, "live/" + name), hear), onChildChanged(ref(db, "live/" + name), hear));
    return true;
  }
  rename(name) { this.me.name = name; if (this.mine) update(this.mine, { name }).catch(() => {}); }
  people() { const s = this.data && this.data.slots || {}; return SEATS.filter(k => s[k]); }
  // the one in the lowest seat we still hear from looks after the bots
  host(racing) {
    for (const s of this.people()) if (s === this.seat || !racing || performance.now() - (this.heard[s] || -1e9) < 2500) return s === this.seat;
    return true;
  }
  tell(words) {
    if (!online || !this.name) return;
    const o = {}, s = this.data.slots || {};
    for (const w of words.split(";")) { const i = w.indexOf("="), k = "s" + w.slice(0, i); if (k === this.seat || !s[k]) o[k] = this.race + "|" + w.slice(i + 1); }
    for (const k in o) set(ref(db, `live/${this.name}/${k}`), o[k]).catch(() => {});
  }
  async leave() {
    const mine = this.mine; this.mine = null; this.name = ""; this.off.forEach(f => f()); this.off = []; this.data = null;
    if (mine) { await remove(mine).catch(() => {}); await onDisconnect(mine).cancel().catch(() => {}); }
  }
}
