// Release-check server (see README.md beside it). /tip/ and /live/ serve two web exports unchanged from disk;
// index.html gets hook.js added as it is served. /h?b=tip|live[&w=390&h=844][&dpr=3] is a phone-sized frame of either.
// node tools/rc_check/serve.js <tipDir> <liveDir>   (127.0.0.1:8765; stop it when done)
const http = require("http"), fs = require("fs"), path = require("path");
const roots = { tip: process.argv[2], live: process.argv[3] };
const hook = path.join(__dirname, "hook.js");
// The build to check must have its GL ids patched (tools/patch_web_gl.js): unpatched, the JS heap grows ~15 MB a minute.
const tipJs = path.join(roots.tip || "", "index.js");
if (!fs.existsSync(tipJs) || !fs.readFileSync(tipJs, "utf8").includes("table.__free") || !fs.readFileSync(tipJs, "utf8").includes("__grows")) {
	console.error("RELEASE CHECK FAILS: " + tipJs + " is not patched. Run: node tools/patch_web_gl.js " + tipJs);
	process.exit(1);
}
const types = { ".html": "text/html", ".js": "text/javascript", ".wasm": "application/wasm", ".png": "image/png", ".pck": "application/octet-stream" };
http.createServer((req, res) => {
	const u = new URL(req.url, "http://x");
	const send = (code, type, body) => { res.writeHead(code, { "Content-Type": type, "Cache-Control": "no-store" }); res.end(body); };
	if (u.pathname === "/hook.js") return send(200, "text/javascript", fs.readFileSync(hook));
	if (u.pathname === "/h") {
		const b = u.searchParams.get("b") === "live" ? "live" : "tip";
		const w = parseInt(u.searchParams.get("w") || "390"), h = parseInt(u.searchParams.get("h") || "844");
		const dpr = parseFloat(u.searchParams.get("dpr") || "0");
		const q = dpr > 0 ? "?dpr=" + dpr : "";
		return send(200, "text/html", `<!DOCTYPE html><body style="margin:0;background:#222"><iframe id="g" src="/${b}/index.html${q}" style="width:${w}px;height:${h}px;border:0;display:block"></iframe></body>`);
	}
	const m = u.pathname.match(/^\/(tip|live)\/(.*)$/);
	if (!m) return send(404, "text/plain", "no");
	const file = path.join(roots[m[1]], m[2] || "index.html");
	if (!file.startsWith(roots[m[1]]) || !fs.existsSync(file)) return send(404, "text/plain", "no");
	let body = fs.readFileSync(file);
	if (file.endsWith("index.html")) body = body.toString().replace("<head>", '<head><script src="/hook.js"></script>');
	send(200, types[path.extname(file)] || "application/octet-stream", body);
}).listen(8765, "127.0.0.1", () => console.log("serving on 8765"));
