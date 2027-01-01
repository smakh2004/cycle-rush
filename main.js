import { Room, SEATS, now } from "./net.js";

const $ = id => document.getElementById(id), canvas = $("game"), arg = new URLSearchParams(location.search);
const PLACES = ["PALM BAY", "VIA LIMONE", "CITY", "EAGLE PASS", "CROSSWAYS"], HOURS = { "-1": "Day", 0: "Morning", 2: "Night" }, SKIES = ["clear sky", "rain", "snow"];
const RIDERS = ["RUBY", "KAI", "NYX", "MILO", "SKYE"];
const auto = location.hostname === "localhost" && arg.has("auto"); // for checks: the game rides by itself
const LEAD = 5000; // the game draws its curtain this long before GO

let vm = null, room = null, phase = "menu", asked = 0, cast = null, sent = "", timer = 0;
const put = (k, v) => { const p = vm.string(k); if (p.value !== v) p.value = v; };

// ---- the name: capital letters and digits only, for these are what the game's letters have
const LAT = { А:"A",Б:"B",В:"V",Г:"G",Д:"D",Е:"E",Ё:"E",Ж:"ZH",З:"Z",И:"I",Й:"Y",К:"K",Л:"L",М:"M",Н:"N",О:"O",П:"P",Р:"R",С:"S",Т:"T",У:"U",Ф:"F",Х:"H",Ц:"TS",Ч:"CH",Ш:"SH",Щ:"SCH",Ъ:"",Ы:"Y",Ь:"",Э:"E",Ю:"YU",Я:"YA",Ў:"O",Қ:"Q",Ғ:"G",Ҳ:"H" };
const clean = s => [...s.toUpperCase()].map(c => LAT[c] ?? c).join("").replace(/[^A-Z0-9 _-]/g, "").slice(0, 12);
const store = { get: () => { try { return localStorage.getItem("name"); } catch { return ""; } }, set: v => { try { localStorage.setItem("name", v); } catch {} } };
let name = clean(arg.get("name") || store.get() || "") || "RIDER " + (100 + Math.floor(Math.random() * 900));

function toast(t) { const e = $("toast"); e.textContent = t; e.hidden = false; clearTimeout(timer); timer = setTimeout(() => { e.hidden = true; }, 4500); }

// ---- the waiting room
const rows = SEATS.map((s, i) => {
  const li = document.createElement("li"); li.innerHTML = `<span class="n">${i + 1}</span><img alt=""><span class="who"></span><em></em>`;
  $("seats").append(li); return { li, img: li.querySelector("img"), who: li.querySelector(".who"), tag: li.querySelector("em") };
});
const field = document.createElement("input"); field.maxLength = 12; field.autocomplete = "off"; field.spellcheck = false; field.setAttribute("aria-label", "Your name");
field.addEventListener("input", () => { const v = clean(field.value); if (v !== field.value) field.value = v; });
field.addEventListener("change", () => { name = field.value.trim() || name; field.value = name; store.set(name); room?.rename(name); });
field.addEventListener("keydown", e => { if (e.key === "Enter") field.blur(); });

function lobby() {
  if (phase !== "wait" || !room?.data) return;
  const d = room.data, left = Math.max(0, d.at - now() - LEAD), n = room.people().length;
  $("roomName").textContent = "ROOM " + room.name.slice(1);
  $("count").textContent = Math.ceil(left / 1000);
  $("roadPic").src = `img/place${d.place}.png`; $("roadName").textContent = PLACES[d.place]; $("roadSky").textContent = `${HOURS[d.spot]}, ${SKIES[d.sky]}`;
  SEATS.forEach((s, i) => {
    const p = d.slots?.[s], r = rows[i], me = s === room.seat;
    r.li.className = me ? "me" : p ? "" : "free"; r.img.style.visibility = p ? "" : "hidden"; if (p) r.img.src = `img/face${p.rider}.png`;
    if (me) { if (field.parentNode !== r.who) { r.who.textContent = ""; r.who.append(field); field.value = name; } r.tag.textContent = "YOU"; }
    else { r.who.textContent = p ? p.name : "Free seat"; r.tag.textContent = p ? "" : "or a bot"; }
  });
  $("note").textContent = n === 5 ? "The room is full. Here we go." : n === 1 ? "Nobody else yet. You race against bots if it stays that way." : `${n} riders in. Bots take the other saddles.`;
  if (left <= 0) launch();
}
async function find(rider, bike) {
  if (phase === "find" || phase === "wait") return;
  phase = "find"; cast = null; $("lobby").hidden = false; $("roomName").textContent = "ROOM"; $("count").textContent = "--"; $("note").textContent = "Looking for a room";
  try {
    if (room) await room.leave();
    const r = new Room(); r.change = () => { lobby(); seats(); }; r.word = (s, w) => { if (phase === "race") put("p" + s[1], w); };
    await Promise.race([r.enter({ name, rider, bike }), new Promise((_, no) => setTimeout(() => no(new Error("no answer")), 15000))]);
    if (phase !== "find") { r.leave(); return; }
    room = r; phase = "wait"; lobby();
  } catch (e) {
    console.error(e); phase = "menu"; $("lobby").hidden = true; toast("No connection to the rooms. Check the internet and try again.");
  }
}
async function quit() { phase = "menu"; cast = null; $("lobby").hidden = true; put("room", ""); canvas.focus(); const r = room; room = null; if (r) await r.leave(); }
$("leave").addEventListener("click", quit);

// ---- the race: who sits where is settled now; whoever leaves later is ridden on by a bot under the same colours
function launch() {
  const d = room.data, left = [0, 1, 2, 3, 4].filter(r => !SEATS.some(s => d.slots?.[s]?.rider === r)); let b = 0;
  cast = SEATS.map((s, i) => { const p = d.slots?.[s]; if (p) return { ...p, who: 1 }; const r = left.length ? left[b++ % left.length] : i; return { uid: "", rider: r, bike: (i * 2 + d.place) % 6, name: RIDERS[r], who: 2 }; });
  phase = "race"; sent = ""; $("lobby").hidden = true; field.blur(); canvas.focus();
  for (let k = 0; k < 5; k++) put("p" + k, "");
  seats();
}
function seats() {
  if (phase !== "race" || !cast || !room?.data) return;
  const d = room.data;
  cast.forEach((c, i) => { if (c.uid && SEATS[i] !== room.seat) c.who = d.slots?.[SEATS[i]]?.uid === c.uid ? 1 : 2; });
  put("room", [[room.race, d.place, d.spot, d.sky, room.seat[1], auto ? 1 : 0].join(";"), ...cast.map(c => [c.rider, c.bike, c.who, c.name].join(","))].join("|"));
}
function frame() {
  requestAnimationFrame(frame);
  const say = vm.string("say").value;
  if (say) {
    const [n, what, a, b] = say.split(" ");
    if (+n !== asked) { asked = +n; if (what === "find" || what === "again") find(+a, +b); else if (what === "leave") quit(); }
  }
  if (phase !== "race" || !room?.data) return;
  vm.number("clock").value = (now() - room.data.at) / 1000;
  vm.boolean("host").value = room.host(now() - room.data.at > 3000);
  const s = vm.string("sent").value;
  if (s && s !== sent) { sent = s; room.tell(s); }
}
setInterval(lobby, 200);
// keys belong to the waiting room while it is open
for (const t of ["keydown", "keyup", "keypress"]) addEventListener(t, e => { if (!$("lobby").hidden && e.target !== field) e.stopImmediatePropagation(); else if (e.target === field) e.stopPropagation(); }, true);
field.addEventListener("keydown", e => e.stopPropagation());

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
  const [r] = await Promise.all([fetch("cycle-rush-online.riv.gz"), script(`https://cdn.jsdelivr.net/npm/@rive-app/${lib}@2.61.0/rive.js`)]);
  if (!r.ok) throw new Error("game file " + r.status);
  const buffer = await unpack(r);
  $("loadText").textContent = "Almost there";
  const game = new rive.Rive({
    buffer, canvas, artboard: "Game", stateMachine: "State Machine", autoplay: true, autoBind: true, enableGPUCanvas: true,
    layout: new rive.Layout({ fit: rive.Fit.Layout }),
    onLoad: () => {
      vm = game.viewModelInstance; const fit = () => game.resizeDrawingSurfaceToCanvas(); fit(); addEventListener("resize", fit);
      $("load").style.opacity = 0; setTimeout(() => $("load").remove(), 450); canvas.focus(); requestAnimationFrame(frame);
      if (location.hostname === "localhost") window.test = { game, get vm() { return vm; }, get room() { return room; }, get phase() { return phase; }, find, quit };
    },
    onLoadError: e => fail(e),
  });
}
function fail(e) { console.error(e); $("loadText").textContent = "The game could not be loaded. Reload the page to try again."; }
load().catch(fail);
