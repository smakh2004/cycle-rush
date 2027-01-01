import { Room, Alone, rooms, SEATS, LEAD, sitting, leader, now, quality } from "./net.js?v=4";

const $ = id => document.getElementById(id), canvas = $("game"), arg = new URLSearchParams(location.search);
const ORDER = [1, 0, 2, 3, 4], PLACES = ["PALM BAY", "VIA LIMONE", "CITY", "EAGLE PASS", "CROSSWAYS"], HOURS = [[0, "MORNING"], [-1, "DAY"], [2, "NIGHT"]], SKIES = ["CLEAR", "RAIN", "SNOW"];
const RIDERS = ["RUBY", "KAI", "NYX", "MILO", "SKYE"];
const auto = location.hostname === "localhost" && arg.has("auto"); // for checks: the game rides by itself

// phase: menu (the game's own pages), rooms (the list), room (waiting in one), race
let game = null, vm = null, room = null, phase = "menu", asked = 0, cast = null, sent = "", timer = 0, me = { rider: 0, bike: 0 }, unlist = null, busy = false;
let road = { place: 1, spot: 0, sky: 0, bots: 0 }; // as last chosen
const put = (k, v) => { const p = vm.string(k); if (p.value !== v) p.value = v; };

// ---- the name: capital letters and digits only, for these are what the game's letters have
const LAT = { А:"A",Б:"B",В:"V",Г:"G",Д:"D",Е:"E",Ё:"E",Ж:"ZH",З:"Z",И:"I",Й:"Y",К:"K",Л:"L",М:"M",Н:"N",О:"O",П:"P",Р:"R",С:"S",Т:"T",У:"U",Ф:"F",Х:"H",Ц:"TS",Ч:"CH",Ш:"SH",Щ:"SCH",Ъ:"",Ы:"Y",Ь:"",Э:"E",Ю:"YU",Я:"YA",Ў:"O",Қ:"Q",Ғ:"G",Ҳ:"H" };
const clean = s => [...s.normalize("NFC").toUpperCase()].map(c => LAT[c] ?? c).join("").normalize("NFD").replace(/[^A-Z0-9 _-]/g, "").slice(0, 12);
const store = { get: () => { try { return localStorage.getItem("name"); } catch { return ""; } }, set: v => { try { localStorage.setItem("name", v); } catch {} } };
let name = "";

// ---- the first thing asked
const hello = $("hello"), field = $("name");
function greet() {
  hello.hidden = false; field.value = clean(arg.get("name") || store.get() || "");
  if (matchMedia("(hover: hover)").matches) { field.focus(); field.select(); } // on a phone the keyboard waits for a tap
}
field.addEventListener("input", e => { if (e.isComposing) return; const v = clean(field.value); if (v !== field.value) field.value = v; });
field.addEventListener("compositionend", () => { field.value = clean(field.value); });
hello.addEventListener("submit", e => {
  e.preventDefault(); const v = clean(field.value).replace(/\s+/g, " ").trim();
  if (!/[A-Z0-9]/.test(v)) { field.value = ""; $("hint").textContent = "Write a name first: letters and numbers."; hello.classList.add("wrong"); field.focus(); return; }
  name = v; store.set(v); hello.hidden = true; field.blur(); canvas.focus();
});

function toast(t) { const e = $("toast"); e.textContent = t; e.hidden = false; clearTimeout(timer); timer = setTimeout(() => { e.hidden = true; }, 4500); }

function show(p) {
  phase = p; $("lobby").hidden = p !== "rooms" && p !== "room"; $("viewRooms").hidden = p !== "rooms"; $("viewRoom").hidden = p !== "room";
  if (p !== "rooms" && unlist) { unlist(); unlist = null; }
  if (p === "menu" || p === "race") canvas.focus(); else letGo();
}
const hourName = h => HOURS.find(x => x[0] === h)?.[1] || "", wait = (p, ms = 12000) => Promise.race([p, new Promise((_, no) => setTimeout(() => no(new Error("no answer")), ms))]);
const make = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
const lost = e => { console.error(e); toast("No connection to the rooms. Check the internet and try again."); };
// one thing at a time: the buttons rest until it is done
async function once(f) { if (busy) return; busy = true; $("lobby").classList.add("busy"); try { await f(); } catch (e) { lost(e); } finally { busy = false; $("lobby").classList.remove("busy"); } }

// ---- the list of rooms
async function list() {
  show("rooms"); if (!unlist) $("open").replaceChildren(make("li", "none", "Looking for rooms"));
  let gone = false; const stop = () => { gone = true; }; unlist?.(); unlist = stop;
  try {
    const off = await wait(rooms(all => { if (!gone) draw(all); }));
    if (gone) off(); else unlist = () => { gone = true; off(); };
  } catch (e) { if (!gone) { lost(e); $("open").replaceChildren(make("li", "none", "The rooms cannot be reached. You can still play against bots.")); } }
}
function draw(all) {
  // the ones you can get into first
  const free = r => r.at === 0 && sitting(r).length < 5;
  $("open").replaceChildren(...all.sort((a, b) => free(b) - free(a)).map(r => {
    const li = make("li"), img = make("img"), t = make("div", "what"), n = sitting(r).length, can = free(r);
    img.src = `img/place${r.place}.png`; img.alt = "";
    t.append(make("strong", "", r.slots[leader(r)].name + "'S ROOM"), make("span", "", `${PLACES[r.place]}, ${hourName(r.spot).toLowerCase()}, ${SKIES[r.sky].toLowerCase()}`));
    const b = make("button", can ? "hot" : "", can ? "JOIN" : r.at > 0 ? "RACING" : "FULL"); b.disabled = !can;
    b.addEventListener("click", () => once(async () => { const x = fresh(new Room()); if (await wait(x.join(r.name, { name, ...me }))) enter(x); else toast("That room has just filled up or started."); }));
    li.append(img, t, make("b", "", n + "/5"), b); return li;
  }));
  if (!all.length) $("open").append(make("li", "none", "No rooms yet. Create one: your friends will see it here."));
}
const fresh = r => { r.change = () => { if (r !== room) return; if (phase === "room") waiting(); seats(); }; r.word = (s, w) => { if (phase === "race" && r === room) put("p" + s[1], w); }; return r; };
function enter(r) { room = r; cast = null; show("room"); waiting(); }
$("make").addEventListener("click", () => once(async () => { const r = fresh(new Room()); if (await wait(r.make({ name, ...me }, road))) enter(r); else toast("Every room is taken. Try again in a minute."); }));
$("bots").addEventListener("click", () => once(async () => { const r = fresh(new Alone()); await r.make({ name, ...me }, road); enter(r); }));
$("back").addEventListener("click", () => show("menu"));

// ---- the waiting room
const tiles = [];
const tile = (box, key, v, text, pic) => {
  const b = make("button", "tile"); b.type = "button"; if (pic) { const i = make("img"); i.src = pic; i.alt = ""; b.append(i); } b.append(make("span", "", text));
  b.addEventListener("click", () => { if (!room?.leads() || room.data.at > 0) return; road = { ...road, [key]: v }; room.choose({ [key]: v }); }); $(box).append(b); tiles.push({ b, key, v });
};
ORDER.forEach(p => tile("places", "place", p, PLACES[p], `img/place${p}.png`)); HOURS.forEach(([h, t]) => tile("spots", "spot", h, t)); SKIES.forEach((t, i) => tile("skies", "sky", i, t));
const rows = SEATS.map((s, i) => {
  const li = make("li"); li.append(make("span", "n", i + 1), make("img"), make("span", "who"), make("em")); $("seats").append(li);
  return { li, img: li.children[1], who: li.children[2], tag: li.children[3] };
});
$("withBots").addEventListener("change", e => { road.bots = e.target.checked ? 1 : 0; room?.choose({ bots: road.bots }); });
$("start").addEventListener("click", () => { if (room && !$("start").disabled) room.start(); });
$("leave").addEventListener("click", () => { const r = room; room = null; cast = null; r?.leave(); list(); });
const here = d => SEATS.filter(s => d.slots?.[s] && !d.slots[s].on); // sitting here and not still out on the road

function waiting() {
  if (phase !== "room" || !room?.data) return;
  const d = room.data, lead = room.leads(), solo = room.solo, on = here(d), all = sitting(d), off = d.at > 0;
  $("roomName").textContent = solo ? "AGAINST BOTS" : lead ? "YOUR ROOM" : (d.slots?.[leader(d)]?.name || "") + "'S ROOM"; $("count").textContent = solo ? "" : all.length + "/5";
  $("roadHead").textContent = lead ? "CHOOSE YOUR ROAD" : "THE ROAD";
  tiles.forEach(t => { t.b.classList.toggle("on", d[t.key] === t.v); t.b.setAttribute("aria-pressed", d[t.key] === t.v); t.b.disabled = !lead || off; });
  SEATS.forEach((s, i) => {
    const p = d.slots?.[s], r = rows[i], mine = s === room.seat;
    r.li.className = mine ? "me" : p ? "" : "free"; r.img.style.visibility = p ? "" : "hidden"; r.img.alt = ""; if (p) r.img.src = `img/face${p.rider}.png`;
    r.who.textContent = p ? p.name : d.bots ? "Bot" : "Free seat"; r.tag.textContent = mine ? "YOU" : p ? p.on ? "still racing" : s === leader(d) ? "starts the race" : "" : "";
  });
  $("fill").hidden = solo || !lead; $("withBots").checked = !!d.bots;
  const enough = d.bots || on.length > 1; $("start").hidden = !lead; $("start").disabled = !enough || off;
  $("note").textContent = off ? "Here we go." : solo ? "Four bots are waiting." : !lead ? "Waiting for " + (d.slots?.[leader(d)]?.name || "") + " to start." : !enough ? "Your room is in the list now. Wait for a friend, or switch the bots on."
    : all.length === 5 ? "The room is full. Start when you like." : "Start now, or wait for more.";
}
function tick() {
  if (phase !== "room" || !room?.data) return;
  const d = room.data, left = d.at - now();
  if (d.at > 0 && left <= LEAD && left > 1500 && !(room.last === d.race)) launch(); else if (d.at > 0 && left < 0) room.open();
}
setInterval(tick, 150); setInterval(() => seats(), 1000);

// ---- the race: who sits where is settled now; whoever leaves later is ridden on by a bot under the same name
function launch() {
  const d = room.data, on = SEATS.filter(s => d.slots?.[s] && (!d.slots[s].on || d.slots[s].on === d.race)), left = [0, 1, 2, 3, 4].filter(r => !on.some(s => d.slots[s].rider === r)); let b = 0;
  cast = SEATS.map((s, i) => {
    if (on.includes(s)) return { ...d.slots[s], who: 1 };
    if (!d.bots || d.slots?.[s]) return { uid: "", rider: 0, bike: 0, name: "", who: 3 };
    const r = left.length ? left[b++ % left.length] : i; return { uid: "", rider: r, bike: (i * 2 + d.place) % 6, name: RIDERS[r] + " BOT", who: 2 };
  });
  for (let k = 0; k < 5; k++) put("p" + k, "");
  sent = vm.string("sent").value; room.last = d.race; room.cast = on; room.at = [d.place, d.spot, d.sky]; room.ride(); show("race"); seats();
}
function seats() {
  if (phase !== "race" || !cast || !room?.go) return;
  cast.forEach((c, i) => { if (c.uid && SEATS[i] !== room.seat) c.who = room.riding(SEATS[i], c.uid) ? 1 : 2; });
  put("room", [[room.go.race, ...room.at, room.seat[1], auto ? 1 : 0].join(";"), ...cast.map(c => [c.rider, c.bike, c.who, c.name].join(","))].join("|"));
}
// what the game's own buttons ask for
function next(rider, bike) { me = { rider, bike }; if (phase === "menu") list(); }
function again() { if (phase !== "race") return; if (!room) { list(); return; } cast = null; const r = room; show("room"); once(async () => { await r.rest(); if (room === r) waiting(); }); waiting(); }
function quit() { cast = null; const r = room; room = null; show("menu"); put("room", ""); r?.leave(); }
function frame() {
  requestAnimationFrame(frame);
  const say = vm.string("say").value;
  if (say) {
    const [n, what, a, b] = say.split(" ");
    if (+n !== asked) { asked = +n; if (what === "find") next(+a, +b); else if (what === "again") { if (phase === "menu") list(); else again(); } else if (what === "leave") quit(); }
  }
  if (phase !== "race" || !room?.go) return;
  vm.number("clock").value = (now() - room.go.at) / 1000;
  vm.boolean("host").value = room.host();
  const s = vm.string("sent").value;
  if (s && s !== sent) { sent = s; room.tell(s); }
}
// ---- the line, while playing with others: say so when it is weak, and whose it is
let bad = "", since = 0;
function watch() {
  const online = room && !room.solo, q = online ? quality() : "good", friend = online && q === "good" && phase === "race" ? room.faint() : "";
  const say = q === "lost" ? "NO INTERNET|Trying to reach your room again" : q === "weak" ? "WEAK INTERNET|Others may jump. Check your Wi‑Fi" : friend ? friend + " HAS WEAK INTERNET|Their bike may jump" : "";
  // a single hiccup is not worth a word, and the word stays long enough to be read
  const t = performance.now(), kind = say.split("|")[0];
  if (kind === bad) { since = t; return; }
  if (online && t - since < (bad && !kind ? 2500 : 1000)) return;
  since = t; bad = kind; $("line").hidden = !say;
  if (say) { const [a, b] = say.split("|"); $("line").querySelector("b").textContent = a; $("line").querySelector("span").textContent = b; $("line").className = q === "lost" ? "lost" : ""; }
}
setInterval(watch, 250);

// ---- keys
// They belong to the name and to the rooms while those are open, and to the game all the rest of the time.
// Rive hears keys only while something inside it has a focus of its own, and lets go of that when a button of the page is
// clicked, on Tab, or when the page was opened behind another window: then the bike rides on and nobody steers it. So no key
// is left to chance here: each is caught on its way, the game is given its focus back if need be, and the key is handed over.
const ours = () => !$("lobby").hidden || !hello.hidden, held = new Map();
addEventListener("blur", e => { if (e.target === canvas) e.stopImmediatePropagation(); }, true);
function listen() {
  const k = game?._keyboardInteractions, sm = k?.mainSm; if (!sm) return; // the runtime is pinned to one version, see load()
  if (!sm.focusState().hasFocus) sm.focusNext();
  k.focusDomainReleased = false; k.canvasHasFocus = true; k.setFocusSessionState("riveFocused");
}
const hand = (type, e) => canvas.dispatchEvent(new KeyboardEvent(type, { key: e.key, code: e.code, keyCode: e.keyCode, location: e.location, repeat: e.repeat, shiftKey: e.shiftKey, ctrlKey: e.ctrlKey, altKey: e.altKey, metaKey: e.metaKey }));
const release = k => { const e = held.get(k); if (e) { held.delete(k); hand("keyup", e); } };
const letGo = () => [...held.keys()].forEach(release);
addEventListener("keydown", e => {
  if (!e.isTrusted) return;
  e.stopImmediatePropagation();
  if (ours() || !game || e.isComposing) return;
  if (e.key === "Tab") { e.preventDefault(); return; }
  if (e.ctrlKey || e.metaKey || e.altKey || /^F\d/.test(e.key)) return; // the browser's own
  e.preventDefault(); if (document.activeElement !== canvas) canvas.focus();
  listen(); held.set(e.code, { key: e.key, code: e.code, keyCode: e.keyCode, location: e.location }); hand("keydown", e);
}, true);
addEventListener("keyup", e => { if (!e.isTrusted) return; e.stopImmediatePropagation(); release(e.code); }, true);
addEventListener("blur", e => { if (e.target === window) letGo(); });
document.addEventListener("visibilitychange", () => { if (document.hidden) letGo(); });

// ---- loading
// Rive draws on a thread of its own where the page may have one (that takes two headers, which GitHub Pages does not send)
const lib = window.crossOriginIsolated ? "webgl2-threads" : "webgl2";
const script = src => new Promise((ok, no) => { const e = document.createElement("script"); e.src = src; e.onload = ok; e.onerror = () => no(new Error("no " + src)); document.head.append(e); });
async function unpack(r) { // the game file, packed by tools/build.sh; some servers unpack it on the way
  const all = 1e6 * 30, rd = r.body.getReader(), parts = []; let got = 0;
  const size = +r.headers.get("content-length") || all;
  for (;;) { const { done, value } = await rd.read(); if (done) break; parts.push(value); got += value.length; $("bar").style.width = Math.min(100, got / size * 100) + "%"; }
  const b = new Blob(parts), head = new Uint8Array(await b.slice(0, 2).arrayBuffer());
  return head[0] === 0x1f && head[1] === 0x8b ? new Response(b.stream().pipeThrough(new DecompressionStream("gzip"))).arrayBuffer() : b.arrayBuffer();
}
async function load() {
  const [r] = await Promise.all([fetch("cycle-rush-online.riv.gz?v=4"), script(`https://cdn.jsdelivr.net/npm/@rive-app/${lib}@2.61.0/rive.js`)]);
  if (!r.ok) throw new Error("game file " + r.status);
  const buffer = await unpack(r);
  $("loadText").textContent = "Almost there";
  game = new rive.Rive({
    buffer, canvas, artboard: "Game", stateMachine: "State Machine", autoplay: true, autoBind: true, enableGPUCanvas: true,
    layout: new rive.Layout({ fit: rive.Fit.Layout }),
    onLoad: () => {
      vm = game.viewModelInstance; const fit = () => game.resizeDrawingSurfaceToCanvas(); fit(); addEventListener("resize", fit);
      $("load").style.opacity = 0; setTimeout(() => $("load").remove(), 450); greet(); requestAnimationFrame(frame);
      if (location.hostname === "localhost") window.test = { game, get vm() { return vm; }, get room() { return room; }, get phase() { return phase; }, next, quit };
    },
    onLoadError: e => fail(e),
  });
}
function fail(e) { console.error(e); $("loadText").textContent = "The game could not be loaded. Reload the page to try again."; }
// a browser may keep an older page for a while: two different versions in one room would not do
const VERSION = 7;
fetch("version.txt", { cache: "no-store" }).then(r => r.ok ? r.text() : "").then(t => {
  if (+t > VERSION && sessionStorage.getItem("renewed") !== t.trim()) { sessionStorage.setItem("renewed", t.trim()); location.replace(location.pathname + "?v=" + t.trim()); }
}).catch(() => {});
load().catch(fail);
