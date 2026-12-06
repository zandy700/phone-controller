// Renders compose.html to frames. Usage: node render.mjs <compose.html> <out.mp4|stills-dir> [fps] [t1,t2,...]
import { launch, sleep } from "./cdp.mjs";
import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
const [page, out, fpsArg, stills] = process.argv.slice(2);
const fps = +(fpsArg || 30);
const prof = fs.mkdtempSync(path.join((await import("node:os")).tmpdir(), "pc-render-"));
const c = await launch(9334, prof);
await c.send("Page.enable");
await c.send("Emulation.setDeviceMetricsOverride", { width: 1080, height: 1920, deviceScaleFactor: 1, mobile: false });
await c.send("Page.navigate", { url: "file://" + path.resolve(page) });
await sleep(1500);
const shot = async t => { await c.evaluate(`seek(${t})`); await c.evaluate(`new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))`);
  return Buffer.from((await c.send("Page.captureScreenshot", { format: "png" })).data, "base64"); };
if (stills) {
  fs.mkdirSync(out, { recursive: true });
  for (const t of stills.split(",")) fs.writeFileSync(`${out}/t${t}.png`, await shot(+t));
} else {
  const dur = await c.evaluate("DURATION"), n = Math.round(dur * fps);
  const ff = spawn("ffmpeg", ["-loglevel", "error", "-y", "-f", "image2pipe", "-framerate", String(fps), "-i", "-",
    "-c:v", "libx264", "-preset", "slow", "-crf", "16", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out], { stdio: ["pipe", "inherit", "inherit"] });
  for (let i = 0; i < n; i++) {
    const buf = await shot(i / fps);
    if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once("drain", r));
    if (i % 90 === 0) console.log(`frame ${i}/${n}`);
  }
  ff.stdin.end(); await new Promise(r => ff.on("close", r));
}
c.close(); await sleep(800); try { fs.rmSync(prof, { recursive: true, force: true }); } catch {} process.exit(0);
