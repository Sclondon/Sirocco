// Mixes the voice into a film of the event box: reads the SYL lines `tools/holo_talk_v2.gd --clip` printed (frame,
// voice, syllable, pitch, db), drops any closer than Voice.MIN_GAP as the game does, and lays each syllable's wav
// (assets/sounds/voices/<voice>_<k>.wav, pitched by resampling as AudioStreamPlayer.pitch_scale does) at its
// frame's time under the frames f%03d.png. Nothing is played.
// node tools/holo_talk_mix.js <frames dir> <log> <out.mp4> [fps=30]
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const [dir, log, out, fpsArg] = process.argv.slice(2);
const fps = Number(fpsArg || 30);
const FF = "C:/Projects/scareathon/trailer/node_modules/ffmpeg-static/ffmpeg.exe";
const VOICES = path.join(__dirname, "..", "assets", "sounds", "voices");
const MIN_GAP = 0.075;

const syl = [];
let last = -1;
for (const line of fs.readFileSync(log, "utf8").split(/\r?\n/)) {
	const m = line.match(/^SYL (\d+) (\S+) (\d+) ([\d.]+) (-?[\d.]+)/);
	if (!m) continue;
	const t = Number(m[1]) / fps;
	if (last >= 0 && t - last < MIN_GAP) continue;
	last = t;
	syl.push({ t, voice: m[2], k: Number(m[3]), pitch: Number(m[4]), db: Number(m[5]) });
}
if (!syl.length) throw new Error("no SYL lines in " + log);

const args = ["-y", "-loglevel", "error", "-framerate", String(fps), "-i", path.join(dir, "f%03d.png")];
const parts = [];
syl.forEach((s, i) => {
	args.push("-i", path.join(VOICES, `${s.voice}_${s.k}.wav`));
	const ms = Math.round(s.t * 1000);
	parts.push(`[${i + 1}:a]aresample=44100,asetrate=${Math.round(44100 * s.pitch)},aresample=44100,` +
		`volume=${s.db}dB,adelay=${ms}:all=1[a${i}]`);
});
const mix = syl.map((_, i) => `[a${i}]`).join("") + `amix=inputs=${syl.length}:normalize=0,apad[aout]`;
args.push("-filter_complex", parts.join(";") + ";" + mix, "-map", "0:v", "-map", "[aout]", "-shortest",
	"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-c:a", "aac", "-b:a", "128k", out);
execFileSync(FF, args, { stdio: "inherit" });
console.log(`MIX ${syl.length} syllables -> ${out}`);
