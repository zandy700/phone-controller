# Phone Controller: 30-second promo script

Format: vertical 9:16, 1080x1920, 30 fps, about 30 s.
Style: real captures of the app (controller page, Steering screen, layout editor, iPhone app) inside a phone frame, plus simple motion graphics in the app's own night theme (bg #10131a, panels #1a1e27, amber #ffb020).
Audio: captions only on screen, plus a short upbeat music bed synthesized locally (no licensed music, no voiceover).
No game footage, no Steam or other brand logos: the "computer" is a simple drawn laptop with keyboard keys lighting up.

| # | Time | Picture | On-screen text |
|---|------|---------|----------------|
| 1 | 0.0–3.5 | Dark screen. A phone slides in upright, then rotates sideways like a wheel; amber glow. | **Your phone is the wheel.** |
| 2 | 3.5–8.0 | Real controller page in the phone frame. The phone tilts left and right; the steering meter follows. Below it, a drawn laptop keyboard lights up A / D as it tilts. | **Tilt to drive.** small: A small tilt turns a little. |
| 3 | 8.0–12.0 | Same capture, zoom to the pads. Gas, Brake, Nitro light up as "thumbs" tap them; W, S, Shift light on the keyboard. | **Gas, brake, nitro under your thumbs.** |
| 4 | 12.0–17.0 | Steering screen capture: the wheel dial turns, preset switches Relaxed → Balanced → Twitchy, sensitivity slider moves. | **Tune it by feel.** small: Presets, sensitivity, live wheel preview. |
| 5 | 17.0–22.0 | Layout editor capture: a new button is added, moved, resized, recolored, renamed "Photo" and given the combo Ctrl + Shift. | **Make it yours.** small: Add, move, resize. Any key or combo. |
| 6 | 22.0–25.5 | Two phones stacked, labelled iPhone and Android, both showing the controller page (the iPhone app itself was not captured: the simulator was busy with another app). Chips: iPhone · Android · Mac · Windows. | **Works with what you have.** small: Just a web page. Optional iPhone app. |
| 7 | 25.5–28.0 | Phone and laptop joined by pulsing Wi-Fi arcs; chips: Pairing code, No account, No cloud (no code is shown). | **Stays on your Wi-Fi.** small: Pairing code. No account. |
| 8 | 28.0–31.0 | End card: app icon, name, tagline. Fine print at the bottom. | **Phone Controller** / The steering wheel you already own. fine print: Runs a small helper on your Mac or PC, same Wi-Fi. Games see key presses: smooth steering, not true analog. Not for consoles. |

Honest claims kept in: a helper runs on the computer; same Wi-Fi; key presses, not analog; no console support.

## Files
- `phone-controller-promo.mp4`: the video (1080x1920, 30 fps, 31 s, H.264 + AAC).
- `compose.html`: the whole video as one page; `window.seek(t)` draws any moment. Open it with `#t=14` to inspect a frame.
- `captures/`: real frames of the controller page (tilt, pads, steer, edit), captured with the helper in dry-run on a separate port.
- `music.wav`: the music bed, synthesized by `tools/music.py`.
- `tools/`: `serve.py` (dry-run helper), `capture.mjs` (records captures/), `render.mjs` (renders compose.html), `cdp.mjs` (small Chrome client).

Re-render (needs Google Chrome, Node and ffmpeg), from this folder:
    node tools/render.mjs compose.html /tmp/video.mp4 30
    ffmpeg -i /tmp/video.mp4 -i music.wav -map 0:v -map 1:a -c:v copy -c:a aac -b:a 192k -shortest phone-controller-promo.mp4
