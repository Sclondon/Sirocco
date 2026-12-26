// Release-check measuring hook, added by serve.js ahead of the game's own scripts (the build files are not changed).
// window.__rec: GPU allocations (textures, renderbuffers, buffers) as WebGL is asked for them, the wasm heap,
// draw calls and triangles, the first frames, and every console error or warning.
(function () {
	// ?dpr=3 makes the page report that pixel ratio, so the engine renders as on a 3x phone screen
	const dpr = parseFloat(new URLSearchParams(location.search).get("dpr") || "0");
	if (dpr > 0) Object.defineProperty(window, "devicePixelRatio", { get: () => dpr, configurable: true });
	const raf = window.requestAnimationFrame.bind(window); const cbs = []; window.__cbs = cbs; window.requestAnimationFrame = (f) => raf((t) => { const a0 = performance.now(); f(t); cbs.push(performance.now() - a0); if (cbs.length > 6000) cbs.shift(); });
	const rec = { log: [], t0: performance.now(), tex: 0, rb: 0, buf: 0, peakGpu: 0, peakAt: 0, peakTop: [],
		draws: 0, tris: 0, frames: 0, firstDraw: 0, firstBusy: 0, wasm: null, texMap: new Map(), lastSnap: 0 };
	window.__rec = rec;
	for (const k of ["error", "warn"]) {
		const o = console[k].bind(console);
		console[k] = (...a) => { rec.log.push([Math.round(performance.now()), k, a.map(String).join(" ").slice(0, 400)]); o(...a); };
	}
	const ol = console.log.bind(console);
	console.log = (...a) => { const s = a.map(String).join(" "); if (/ERROR|WARNING|SCRIPT/.test(s)) rec.log.push([Math.round(performance.now()), "log", s.slice(0, 400)]); ol(...a); };
	window.addEventListener("error", (e) => rec.log.push([Math.round(performance.now()), "uncaught", String(e.message)]));
	window.addEventListener("unhandledrejection", (e) => rec.log.push([Math.round(performance.now()), "rejection", String(e.reason)]));

	// the wasm heap: catch the Memory however it is made
	const WA = window.WebAssembly;
	const OM = WA.Memory;
	WA.Memory = function (d) { const m = new OM(d); rec.wasm = m; return m; };
	WA.Memory.prototype = OM.prototype;
	const grab = (r) => { try { const ex = (r.instance || r).exports; for (const k in ex) if (ex[k] instanceof OM) rec.wasm = ex[k]; } catch (e) {} return r; };
	const oi = WA.instantiate.bind(WA), ois = WA.instantiateStreaming && WA.instantiateStreaming.bind(WA);
	WA.instantiate = (...a) => oi(...a).then(grab);
	if (ois) WA.instantiateStreaming = (...a) => ois(...a).then(grab);

	const BPP = { 0x8058: 4, 0x8C43: 4, 0x8051: 4, 0x8C41: 4, 0x1908: 4, 0x1907: 4, 0x1909: 1, 0x190A: 2, 0x1906: 1, 0x8229: 1, 0x822B: 2,
		0x822D: 2, 0x822F: 4, 0x822E: 4, 0x8230: 8, 0x881A: 8, 0x8814: 16, 0x881B: 8, 0x8815: 16, 0x8C3A: 4, 0x8059: 4, 0x81A6: 4,
		0x88F0: 4, 0x8CAC: 4, 0x81A5: 2, 0x8056: 2, 0x8D62: 2, 0x8057: 2, 0x8CAD: 8, 0x1902: 4, 0x84F9: 4, 0x8C3D: 4 };
	const bpp = (ifmt, type) => {
		if (ifmt === 0x1908 || ifmt === 0x1907) { if (type === 0x1406) return 16; if (type === 0x140B || type === 0x8D61) return 8; }
		return BPP[ifmt] || 4;
	};
	const st = { unit: 0, bound: {}, rbBound: null, bufBound: {}, rbs: new Map(), bufs: new Map() };
	const cube = (t) => (t >= 0x8515 && t <= 0x851A ? 0x8513 : t);
	const boundTex = (t) => st.bound[st.unit + ":" + cube(t)];
	const gpu = () => rec.tex + rec.rb + rec.buf;
	const bump = () => {
		const g = gpu();
		if (g > rec.peakGpu) {
			rec.peakGpu = g; rec.peakAt = performance.now();
			if (g - rec.lastSnap > 2 * 1048576) { rec.lastSnap = g; rec.peakTop = top(12); }
		}
	};
	const top = (n) => [...rec.texMap.values()].sort((a, b) => b.bytes - a.bytes).slice(0, n).map((e) => e.desc + " " + (e.bytes / 1048576).toFixed(2) + "MB");
	const setTex = (t, slot, bytes, desc) => {
		if (!t) return;
		let e = rec.texMap.get(t);
		if (!e) { e = { slots: new Map(), bytes: 0, desc: "" }; rec.texMap.set(t, e); }
		const old = e.slots.get(slot) || 0;
		e.slots.set(slot, bytes); e.bytes += bytes - old; rec.tex += bytes - old; if (desc && (!e.desc || /:0$/.test(slot) || slot === "s")) e.desc = desc;
		bump();
	};
	const mips = (w, h, levels, b) => { let s = 0; for (let l = 0; l < levels; l++) s += Math.max(1, w >> l) * Math.max(1, h >> l) * b; return s; };
	const patch = (P) => {
		if (!P || P.__rc) return; P.__rc = true;
		const wrap = (name, fn) => { const o = P[name]; if (o) P[name] = function (...a) { fn.call(this, a); return o.apply(this, a); }; };
		wrap("activeTexture", (a) => { st.unit = a[0]; });
		wrap("bindTexture", (a) => { st.bound[st.unit + ":" + a[0]] = a[1]; });
		wrap("deleteTexture", (a) => { const e = rec.texMap.get(a[0]); if (e) { rec.tex -= e.bytes; rec.texMap.delete(a[0]); } });
		wrap("texImage2D", (a) => {
			let w, h, ifmt = a[2], type;
			if (a.length >= 8) { w = a[3]; h = a[4]; type = a[7]; } else { const src = a[5]; w = src.width || src.videoWidth || 0; h = src.height || src.videoHeight || 0; type = a[4]; }
			setTex(boundTex(a[0]), a[0] + ":" + a[1], w * h * bpp(ifmt, type), w + "x" + h + " f" + ifmt.toString(16));
		});
		wrap("texStorage2D", (a) => {
			const faces = a[0] === 0x8513 ? 6 : 1;
			setTex(boundTex(a[0]), "s", mips(a[3], a[4], a[1], bpp(a[2])) * faces, a[3] + "x" + a[4] + " L" + a[1] + " f" + a[2].toString(16) + (faces > 1 ? " cube" : ""));
		});
		wrap("compressedTexImage2D", (a) => {
			const d = a[6]; const bytes = typeof d === "number" ? d : !d ? 0 : a.length >= 9 && a[8] ? a[8] * (d.BYTES_PER_ELEMENT || 1) : a.length >= 8 && a[7] ? d.byteLength - a[7] * (d.BYTES_PER_ELEMENT || 1) : d.byteLength;
			setTex(boundTex(a[0]), a[0] + ":" + a[1], bytes, a[3] + "x" + a[4] + " cmp" + a[2].toString(16));
		});
		wrap("texImage3D", (a) => { setTex(boundTex(a[0]), a[0] + ":" + a[1], a[3] * a[4] * a[5] * bpp(a[2], a[8]), a[3] + "x" + a[4] + "x" + a[5]); });
		wrap("texStorage3D", (a) => { setTex(boundTex(a[0]), "s", mips(a[3], a[4], a[1], bpp(a[2])) * a[5], a[3] + "x" + a[4] + "x" + a[5] + " L" + a[1]); });
		wrap("bindRenderbuffer", (a) => { st.rbBound = a[1]; });
		const rbSet = (bytes) => { const r = st.rbBound; if (!r) return; rec.rb += bytes - (st.rbs.get(r) || 0); st.rbs.set(r, bytes); bump(); };
		wrap("renderbufferStorage", (a) => rbSet(a[2] * a[3] * bpp(a[1])));
		wrap("renderbufferStorageMultisample", (a) => rbSet(a[3] * a[4] * bpp(a[2]) * Math.max(1, a[1])));
		wrap("deleteRenderbuffer", (a) => { const b = st.rbs.get(a[0]); if (b) { rec.rb -= b; st.rbs.delete(a[0]); } });
		wrap("bindBuffer", (a) => { st.bufBound[a[0]] = a[1]; });
		wrap("bufferData", (a) => {
			const b = st.bufBound[a[0]]; if (!b) return;
			const bytes = typeof a[1] === "number" ? a[1] : !a[1] ? 0 : a.length >= 5 && a[4] ? a[4] * (a[1].BYTES_PER_ELEMENT || 1) : a.length >= 4 && a[3] ? a[1].byteLength - a[3] * (a[1].BYTES_PER_ELEMENT || 1) : a[1].byteLength;
			rec.buf += bytes - (st.bufs.get(b) || 0); st.bufs.set(b, bytes); bump();
		});
		wrap("deleteBuffer", (a) => { const b = st.bufs.get(a[0]); if (b) { rec.buf -= b; st.bufs.delete(a[0]); } });
		const draw = (count, inst, mode) => {
			rec.draws++;
			if (mode === 4) rec.tris += (count / 3) * (inst || 1);
			if (!rec.firstDraw) rec.firstDraw = performance.now();
		};
		wrap("drawElements", (a) => draw(a[1], 1, a[0]));
		wrap("drawArrays", (a) => draw(a[2], 1, a[0]));
		wrap("drawElementsInstanced", (a) => draw(a[1], a[4], a[0]));
		wrap("drawArraysInstanced", (a) => draw(a[2], a[3], a[0]));
	};
	patch(window.WebGL2RenderingContext && WebGL2RenderingContext.prototype);
	patch(window.WebGLRenderingContext && WebGLRenderingContext.prototype);

	// frames: my own rAF loop counts frames and keeps the frame-to-frame times; the first "busy" frame (many draws)
	// stands for the first real picture
	rec.ft = [];
	let lastT = 0, lastDraws = 0;
	const tick = (t) => {
		rec.frames++;
		if (lastT) { rec.ft.push(t - lastT); if (rec.ft.length > 6000) rec.ft.shift(); }
		const d = rec.draws - lastDraws;
		if (!rec.firstBusy && d >= 12) rec.firstBusy = performance.now();
		lastT = t; lastDraws = rec.draws;
		raf(tick);
	};
	raf(tick);

	// a sample over the next ms milliseconds: frame times, draws and triangles per frame, memory now
	window.__sample = (ms) => new Promise((res) => {
		const f0 = rec.frames, d0 = rec.draws, tr0 = rec.tris, n0 = rec.ft.length;
		setTimeout(() => {
			const ft = rec.ft.slice(-(rec.frames - f0)).sort((a, b) => a - b);
			const n = Math.max(1, rec.frames - f0);
			res({
				fps: +(n / (ms / 1000)).toFixed(1),
				ft_avg: +(ft.reduce((s, x) => s + x, 0) / Math.max(1, ft.length)).toFixed(2),
				ft_p95: +(ft[Math.floor(ft.length * 0.95)] || 0).toFixed(2),
				ft_max: +(ft[ft.length - 1] || 0).toFixed(2),
				draws: Math.round((rec.draws - d0) / n), ktris: Math.round((rec.tris - tr0) / n / 1000),
				mem: window.__mem(),
			});
		}, ms);
	});
	window.__mem = () => ({
		gpuMB: +((rec.tex + rec.rb + rec.buf) / 1048576).toFixed(1), texMB: +(rec.tex / 1048576).toFixed(1),
		rbMB: +(rec.rb / 1048576).toFixed(1), bufMB: +(rec.buf / 1048576).toFixed(1),
		peakGpuMB: +(rec.peakGpu / 1048576).toFixed(1),
		wasmMB: rec.wasm ? +(rec.wasm.buffer.byteLength / 1048576).toFixed(1) : null,
		jsMB: performance.memory ? +(performance.memory.usedJSHeapSize / 1048576).toFixed(1) : null,
	});
	// textures alive now, grouped by size and format (largest first) and summed by format, in MB
	window.__texReport = (n) => {
		const g = {}, fm = {};
		for (const e of rec.texMap.values()) {
			const key = e.desc.replace(/ L\d+/, "");
			g[key] = g[key] || { n: 0, mb: 0 }; g[key].n++; g[key].mb += e.bytes / 1048576;
			const f = (e.desc.match(/(cmp\w+|f\w+)/) || ["?"])[0];
			fm[f] = (fm[f] || 0) + e.bytes / 1048576;
		}
		return { count: rec.texMap.size,
			byFormat: Object.fromEntries(Object.entries(fm).map(([a, b]) => [a, +b.toFixed(1)])),
			groups: Object.entries(g).sort((a, b) => b[1].mb - a[1].mb).slice(0, n || 25).map(([a, b]) => a + " x" + b.n + " = " + b.mb.toFixed(1)) };
	};
})();
