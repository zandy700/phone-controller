// Captures scripted 30 fps frame sequences of the real controller page (dry-run helper, no real keys).
import { launch, sleep } from "./cdp.mjs";
import fs from "node:fs";
const [url, outRoot, only] = process.argv.slice(2);
const W = 874, H = 402;
const motion = deg => { const a = deg * Math.PI / 180; return `window.dispatchEvent(new DeviceMotionEvent("devicemotion",{accelerationIncludingGravity:{x:${9.8 * Math.cos(a)},y:${9.8 * Math.sin(a)},z:0}}))`; };
const touch = (type, id, x, y) => `(() => { const s = document.getElementById("surface"); const t = new Touch({identifier:${id}, target:s, clientX:${x}, clientY:${y}}); s.dispatchEvent(new TouchEvent("${type}", {changedTouches:[t], touches:[t], cancelable:true, bubbles:true})); })()`;
const ease = t => t < .5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;

async function session(name, n, script) {
  if (only && only !== name) return;
  const dir = `${outRoot}/${name}`; fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
  const prof = `${process.env.S}/prof-${name}`; fs.rmSync(prof, { recursive: true, force: true });
  const c = await launch(9333, prof);
  await c.send("Page.enable");
  await c.send("Emulation.setDeviceMetricsOverride", { width: W, height: H, deviceScaleFactor: 2, mobile: true, screenOrientation: { type: "landscapePrimary", angle: 90 } });
  await c.send("Emulation.setTouchEmulationEnabled", { enabled: true, maxTouchPoints: 5 });
  await c.send("Page.navigate", { url }); await sleep(1500);
  await c.evaluate(`document.getElementById("go").click()`);
  await c.evaluate(motion(0)); await sleep(400);
  const mouse = (type, x, y) => c.send("Input.dispatchMouseEvent", { type, x, y, button: "left", buttons: type === "mouseReleased" ? 0 : 1, clickCount: 1, pointerType: "mouse" });
  const click = async sel => c.evaluate(`document.querySelector(${JSON.stringify(sel)}).click()`);
  const center = sel => c.evaluate(`(() => { const r = document.querySelector(${JSON.stringify(sel)}).getBoundingClientRect(); return [r.left + r.width/2, r.top + r.height/2]; })()`);
  await script.setup?.({ c, click, mouse, center });
  for (let f = 0; f < n; f++) {
    await script.frame(f, { c, click, mouse, center });
    await sleep(script.wait ?? 90);
    const r = await c.send("Page.captureScreenshot", { format: "jpeg", quality: 88 });
    fs.writeFileSync(`${dir}/${String(f).padStart(4, "0")}.jpg`, Buffer.from(r.data, "base64"));
  }
  c.close(); await sleep(500);
  console.log(name, n, "frames");
}

// Shared tilt curves (also used by the composition: keep in sync with compose.html).
export const tiltA = f => 24 * Math.sin(2 * Math.PI * f / 90) * Math.min(1, f / 15);
export const tiltB = f => 5 * Math.sin(2 * Math.PI * f / 60);
export const tiltC = f => 22 * Math.sin(2 * Math.PI * f / 75);

await session("tilt", 135, { frame: (f, { c }) => c.evaluate(motion(tiltA(f))) });

// Pads: gas, then nitro with gas held, then brake. Gas centre (.86W,.70H), nitro (.86W,.24H), brake (.14W,.70H).
await session("pads", 120, { frame: async (f, { c }) => {
  await c.evaluate(motion(tiltB(f)));
  const ev = { 8: ["touchstart", 1, .86 * W, .72 * H], 40: ["touchstart", 2, .86 * W, .25 * H], 70: ["touchend", 2, .86 * W, .25 * H],
               84: ["touchend", 1, .86 * W, .72 * H], 92: ["touchstart", 3, .14 * W, .72 * H], 112: ["touchend", 3, .14 * W, .72 * H] }[f];
  if (ev) await c.evaluate(touch(...ev));
}});

// Steering screen: Relaxed -> Balanced -> Twitchy, then the sensitivity slider moves.
await session("steer", 150, {
  setup: async ({ click }) => { await click("#gearBtn"); await click('#presets [data-p="relaxed"]'); },
  frame: async (f, { c, click }) => {
    await c.evaluate(motion(tiltC(f)));
    if (f === 45) await click('#presets [data-p="balanced"]');
    if (f === 90) await click('#presets [data-p="twitchy"]');
    if (f >= 110) { const v = 9.2 - 2.4 * ease(Math.min(1, (f - 110) / 30)); await c.evaluate(`(() => { const s = document.getElementById("sens"); s.value = ${v}; s.dispatchEvent(new Event("input")); })()`); }
  }});

// Layout editor: add a button, move it, resize it, recolor, rename, give it a Ctrl+Shift combo.
let p0, h0;
await session("edit", 165, {
  setup: async ({ click }) => { await click("#editBtn"); },
  frame: async (f, { c, click, mouse, center }) => {
    if (f === 10) { await click("#addBtn"); p0 = await center(".cbtn.sel"); }
    if (f === 18) await mouse("mousePressed", p0[0], p0[1]);
    if (f > 18 && f <= 42) { const t = ease((f - 18) / 24); await mouse("mouseMoved", p0[0] + t * 60, p0[1] - t * 40); }
    if (f === 44) await mouse("mouseReleased", p0[0] + 60, p0[1] - 40);
    if (f === 50) { h0 = await center(".cbtn.sel .handle"); await mouse("mousePressed", h0[0], h0[1]); }
    if (f > 50 && f <= 72) { const t = ease((f - 50) / 22); await mouse("mouseMoved", h0[0] + t * 50, h0[1] + t * 45); }
    if (f === 74) await mouse("mouseReleased", h0[0] + 50, h0[1] + 45);
    if (f === 82) await click('#iColors .sw[data-i="4"]');
    if (f === 90) await c.evaluate(`(() => { const i = document.getElementById("iName"); i.value = "Photo"; i.dispatchEvent(new Event("input")); i.blur(); })()`);
    if (f === 100) await click("#iKey");
    if (f === 110) await click('#kpMode [data-v="combo"]');
    if (f === 120) await c.evaluate(`[...document.querySelectorAll("#kpBody .key")].find(k => k.textContent === "Ctrl").click()`);
    if (f === 130) await c.evaluate(`[...document.querySelectorAll("#kpBody .key")].find(k => k.textContent === "Shift").click()`);
    if (f === 148) await click("#kpDone");
  }});
process.exit(0);
