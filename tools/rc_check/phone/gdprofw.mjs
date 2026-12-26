// A stand-in for the Godot editor's debugger, to profile scripts inside the real frame: listens for a game
// run with --remote-debug tcp://127.0.0.1:PORT, switches on the script profiler (and with VISUAL=1 the
// visual one), and sums each script function's self time over the frames between the game printing
// PROFILE START and PROFILE STOP (tools/profile_spot.gd does), printing the top ones.
//     node tools/gdprof.mjs PORT OUTFILE [top]   then run the game, see tools/profile_spot.gd
import net from "node:net";
import fs from "node:fs";

const PORT = +process.argv[2] || 6070;
const OUT = process.argv[3] || "prof.txt";
const TOP = +process.argv[4] || 60;

function decode(buf, pos) {
  const head = buf.readUInt32LE(pos); pos += 4;
  const type = head & 0xff;
  const f64 = (head & (1 << 16)) !== 0;
  const pad = (n) => (4 - (n % 4)) % 4;
  const str = () => { const n = buf.readUInt32LE(pos); pos += 4; const s = buf.toString("utf8", pos, pos + n); pos += n + pad(n); return s; };
  const real = () => { if (f64) { const v = buf.readDoubleLE(pos); pos += 8; return v; } const v = buf.readFloatLE(pos); pos += 4; return v; };
  const reals = (k) => { const a = []; for (let i = 0; i < k; i++) a.push(real()); return a; };
  const ints = (k) => { const a = []; for (let i = 0; i < k; i++) { a.push(buf.readInt32LE(pos)); pos += 4; } return a; };
  // typed containers (4.4+): bits 16-17 key type kind, 18-19 value kind (array: 16-17)
  const containerType = (shift) => {
    const kind = (head >> shift) & 3;
    if (kind === 1) { pos += 4; } else if (kind === 2 || kind === 3) { str(); }
  };
  switch (type) {
    case 0: return [null, pos];
    case 1: { const v = buf.readUInt32LE(pos) !== 0; return [v, pos + 4]; }
    case 2: if (f64) { const v = Number(buf.readBigInt64LE(pos)); return [v, pos + 8]; } return [buf.readInt32LE(pos), pos + 4];
    case 3: { const v = real(); return [v, pos]; }
    case 4: case 21: { const v = str(); return [v, pos]; }
    case 5: return [reals(2), pos];
    case 6: return [ints(2), pos];
    case 7: return [reals(4), pos];
    case 8: return [ints(4), pos];
    case 9: return [reals(3), pos];
    case 10: return [ints(3), pos];
    case 11: return [reals(6), pos];
    case 12: return [reals(4), pos];
    case 13: return [ints(4), pos];
    case 14: return [reals(4), pos];
    case 15: return [reals(4), pos];
    case 16: return [reals(6), pos];
    case 17: return [reals(9), pos];
    case 18: return [reals(12), pos];
    case 19: return [reals(16), pos];
    case 20: { const a = []; for (let i = 0; i < 4; i++) { a.push(buf.readFloatLE(pos)); pos += 4; } return [a, pos]; }
    case 22: { // NodePath
      const n = buf.readUInt32LE(pos); pos += 4;
      if (n & 0x80000000) { const names = buf.readUInt32LE(pos); pos += 4; const subs = buf.readUInt32LE(pos); pos += 4; pos += 4; const total = names + subs; const parts = []; for (let i = 0; i < total; i++) parts.push(str()); return [parts.join("/"), pos]; }
      return ["?path", pos];
    }
    case 23: return [Number(buf.readBigUInt64LE(pos)), pos + 8];
    case 24: {
      if (f64) return [Number(buf.readBigUInt64LE(pos)), pos + 8];
      const cls = str(); if (cls === "") return [null, pos];
      const props = buf.readUInt32LE(pos); pos += 4; const o = { cls };
      for (let i = 0; i < props; i++) { const k = str(); const r = decode(buf, pos); o[k] = r[0]; pos = r[1]; }
      return [o, pos];
    }
    case 25: return [null, pos];
    case 26: { const n = str(); pos += 8; return [n, pos]; }
    case 27: {
      containerType(16); containerType(18);
      const n = buf.readUInt32LE(pos) & 0x7fffffff; pos += 4; const d = {};
      for (let i = 0; i < n; i++) { const k = decode(buf, pos); pos = k[1]; const v = decode(buf, pos); pos = v[1]; d[String(k[0])] = v[0]; }
      return [d, pos];
    }
    case 28: {
      containerType(16);
      const n = buf.readUInt32LE(pos) & 0x7fffffff; pos += 4; const a = [];
      for (let i = 0; i < n; i++) { const r = decode(buf, pos); a.push(r[0]); pos = r[1]; }
      return [a, pos];
    }
    case 29: { const n = buf.readUInt32LE(pos); pos += 4; const v = buf.subarray(pos, pos + n); pos += n + pad(n); return [v, pos]; }
    case 30: { const n = buf.readUInt32LE(pos); pos += 4; return [ints(n), pos]; }
    case 31: { const n = buf.readUInt32LE(pos); pos += 4; const a = []; for (let i = 0; i < n; i++) { a.push(Number(buf.readBigInt64LE(pos))); pos += 8; } return [a, pos]; }
    case 32: { const n = buf.readUInt32LE(pos); pos += 4; const a = []; for (let i = 0; i < n; i++) { a.push(buf.readFloatLE(pos)); pos += 4; } return [a, pos]; }
    case 33: { const n = buf.readUInt32LE(pos); pos += 4; const a = []; for (let i = 0; i < n; i++) { a.push(buf.readDoubleLE(pos)); pos += 8; } return [a, pos]; }
    case 34: { const n = buf.readUInt32LE(pos); pos += 4; const a = []; for (let i = 0; i < n; i++) a.push(str()); return [a, pos]; }
    case 35: { const n = buf.readUInt32LE(pos); pos += 4; pos += n * 8; return [n, pos]; }
    case 36: { const n = buf.readUInt32LE(pos); pos += 4; pos += n * 12; return [n, pos]; }
    case 37: { const n = buf.readUInt32LE(pos); pos += 4; pos += n * 16; return [n, pos]; }
    case 38: { const n = buf.readUInt32LE(pos); pos += 4; pos += n * 16; return [n, pos]; }
  }
  throw new Error("type " + type);
}

function enc(v) {
  const parts = [];
  const u32 = (x) => { const b = Buffer.alloc(4); b.writeUInt32LE(x >>> 0); parts.push(b); };
  const walk = (x) => {
    if (x === null) u32(0);
    else if (typeof x === "boolean") { u32(1); u32(x ? 1 : 0); }
    else if (typeof x === "number") { u32(2); const b = Buffer.alloc(4); b.writeInt32LE(x); parts.push(b); }
    else if (typeof x === "string") { u32(4); const s = Buffer.from(x, "utf8"); u32(s.length); parts.push(s); const p = (4 - (s.length % 4)) % 4; if (p) parts.push(Buffer.alloc(p)); }
    else if (Array.isArray(x)) { u32(28); u32(x.length); x.forEach(walk); }
  };
  walk(v);
  const body = Buffer.concat(parts);
  const len = Buffer.alloc(4); len.writeUInt32LE(body.length);
  return Buffer.concat([len, body]);
}

const sigs = new Map();
const totals = new Map();
let frames = 0;const worst=[];
let frameSums = [0, 0, 0, 0, 0];
const kinds = new Map();
const srv = new Map();
const vis = new Map();
let vframes = 0;
let vsample = null;
let collecting = false;
let sampleFrame = null;

const server = net.createServer((sock) => {
  let acc = Buffer.alloc(0);
  const send = (msg, data) => sock.write(enc([msg, 1, data]));
  const send2 = (msg, data) => sock.write(enc([msg, data]));
  setTimeout(() => {
    send("profiler:servers", [true, [512, false]]);
    if (process.env.VISUAL) send("profiler:visual", [true]);
  }, 200);
  sock.on("data", (chunk) => {
    acc = Buffer.concat([acc, chunk]);
    while (acc.length >= 4) {
      const n = acc.readUInt32LE(0);
      if (acc.length < 4 + n) break;
      const pkt = acc.subarray(4, 4 + n);
      acc = acc.subarray(4 + n);
      let msg;
      try { msg = decode(pkt, 0)[0]; } catch (e) { kinds.set("!undecoded", (kinds.get("!undecoded") || 0) + 1); continue; }
      const name = msg[0];
      const data = msg[msg.length - 1];
      kinds.set(name, (kinds.get(name) || 0) + 1);
      if (name === "error" && !JSON.stringify(data).includes("reload") && !JSON.stringify(data).includes("material")) process.stdout.write("ERR " + JSON.stringify(data).slice(0,600) + "\n");
      if (name === "debug_enter") send("continue", []);
      if (name === "output") {
        const lines = data[0] || [];
        for (const l of lines) {
          if (String(l).startsWith("PROFILE START")) collecting = true;
          if (String(l).startsWith("PROFILE STOP")) collecting = false;
          process.stdout.write("game: " + l + "\n");
        }
      }
      if (name === "servers:function_signature") {
        // data: [sig, id, sig, id...] or dictionary
        if (Array.isArray(data)) for (let i = 0; i + 1 < data.length; i += 2) sigs.set(data[i + 1], data[i]);
        else if (data && typeof data === "object") for (const k in data) sigs.set(data[k], k);
      }
      if (name === "visual:profile_frame" && collecting) {
        vframes++;
        if (!vsample) vsample = data;
        for (let i = 2; i + 2 < data.length; i += 3) { const k = String(data[i]); const t = vis.get(k) || [0, 0]; t[0] += +data[i + 1] || 0; t[1] += +data[i + 2] || 0; vis.set(k, t); }
      }
      if (name === "servers:profile_frame" && collecting) {
        if (!sampleFrame) sampleFrame = data;
        let p = 0;
        const head = data.slice(0, 6); p = 6;
        for (let i = 0; i < 5; i++) frameSums[i] += +head[i + 1] || 0;
        const servers = data[p++];
        for (let s = 0; s < servers; s++) { const sname = data[p++]; const k = data[p++]; for (let j = 0; j < k; j += 2) { const key = sname + "/" + data[p + j]; srv.set(key, (srv.get(key) || 0) + (+data[p + j + 1] || 0)); } p += k; }
        const count = data[p++];
        const rest = data.length - p;
        const stride = rest > 0 && count > 0 ? Math.round(count / (rest / (count / (count / rest)))) : 4;
        // stride: entries per function; count is functions*stride and equals rest
        let st = 4;
        for (const cand of [5, 4]) { if (count % cand === 0 && typeof data[p + cand] === "number" && sigs.has(data[p + cand]) ) { st = cand; break; } }
        const fr=[];worst.push([+head[1]*1000,frames,fr]);for (let i = p; i + st - 1 < p + count; i += st) {fr.push([data[i],data[i+1],data[i+2]*1000,data[i+3]*1000]);
          const id = data[i], calls = data[i + 1], self = data[i + 2], total = data[i + 3];
          const t = totals.get(id) || { calls: 0, self: 0, total: 0 };
          t.calls += calls; t.self += self; t.total += total;
          totals.set(id, t);
        }
        frames++;
      }
    }
  });
  sock.on("close", () => finish());
  sock.on("error", () => finish());
});
let done = false;
function finish() {
  if (done) return; done = true;
  const rows = [...totals.entries()].map(([id, t]) => ({ sig: sigs.get(id) || ("#" + id), ...t }));
  rows.sort((a, b) => b.self - a.self);
  const lines = [];
  lines.push(`frames ${frames}; per frame: frame ${(frameSums[0] / frames * 1000).toFixed(2)} ms  process ${(frameSums[1] / frames * 1000).toFixed(2)}  physics ${(frameSums[2] / frames * 1000).toFixed(2)}  physics frame ${(frameSums[3] / frames * 1000).toFixed(2)}  script ${(frameSums[4] / frames * 1000).toFixed(2)}`);
  lines.push("messages: " + [...kinds.entries()].map(([k, v]) => k + "=" + v).join(" "));
  let sumSelf = 0; for (const r of rows) sumSelf += r.self;
  lines.push(`script self time per frame, all functions: ${(sumSelf / frames * 1000).toFixed(2)} ms`);
  for (const r of rows.slice(0, TOP)) lines.push(`${(r.self / frames * 1000).toFixed(3).padStart(8)} ms self  ${(r.total / frames * 1000).toFixed(3).padStart(8)} ms total  ${(r.calls / frames).toFixed(1).padStart(8)} calls  ${r.sig}`);
  worst.sort((a,b)=>b[0]-a[0]);for(const w of worst.slice(0,+process.env.NW||4)){lines.push("WORST frame "+w[1]+" "+w[0].toFixed(1)+" ms");for(const f of w[2].sort((a,b)=>b[3]-a[3]).slice(0,14))lines.push("   "+f[3].toFixed(1)+" tot "+f[2].toFixed(1)+" self x"+f[1]+" "+(sigs.get(f[0])||f[0]).replace("res://scripts/",""))}
  const sr = [...srv.entries()].sort((a, b) => b[1] - a[1]).slice(0, 30);
  for (const [k, v] of sr) lines.push("SERVER " + (v / frames * 1000).toFixed(3).padStart(8) + " ms  " + k);
  for (const [k, v] of [...vis.entries()]) lines.push("VISUAL " + (v[0] / Math.max(vframes, 1)).toFixed(3).padStart(8) + " ms cpu " + (v[1] / Math.max(vframes, 1)).toFixed(3).padStart(8) + " ms gpu  " + k);
  if (vsample) lines.push("visual sample: " + JSON.stringify(vsample));
  if (sampleFrame) lines.push("sample frame head: " + JSON.stringify(sampleFrame.slice(0, 12)));
  fs.writeFileSync(OUT, lines.join("\n") + "\n");
  console.log(lines.slice(0, 4).join("\n"));
  server.close();
  process.exit(0);
}
server.listen(PORT, "127.0.0.1", () => console.log("listening " + PORT));
setTimeout(finish, 600000);
