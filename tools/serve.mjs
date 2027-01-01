// node tools/serve.mjs [port] [plain] - the page on this computer; plain: without the two headers threads need, as on GitHub Pages
import http from "node:http"; import fs from "node:fs"; import path from "node:path"; import { fileURLToPath } from "node:url";
const root = path.join(path.dirname(fileURLToPath(import.meta.url)), ".."), port = +process.argv[2] || 5055;
const T = { html: "text/html", js: "text/javascript", css: "text/css", png: "image/png", jpeg: "image/jpeg", ttf: "font/ttf" };
http.createServer((q, r) => {
  const p = path.join(root, decodeURIComponent(new URL(q.url, "http://x").pathname)), f = p.endsWith(path.sep) ? p + "index.html" : p;
  if (!f.startsWith(root) || !fs.existsSync(f)) { r.writeHead(404); return r.end(); }
  r.writeHead(200, { "content-type": T[f.split(".").pop()] || "application/octet-stream", "content-length": fs.statSync(f).size, ...(process.argv[3] === "plain" ? {} : { "cross-origin-opener-policy": "same-origin", "cross-origin-embedder-policy": "require-corp" }), "cache-control": "no-cache" });
  fs.createReadStream(f).pipe(r);
}).listen(port, "127.0.0.1", () => console.log("http://localhost:" + port));
