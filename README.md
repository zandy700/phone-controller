# Phone Controller

English | [中文](README.zh-CN.md)

**The steering wheel you already own.** Tilt your phone to steer racing games on your Mac or Windows PC, with gas, brake and nitro buttons under your thumbs.

<p align="center">
  <a href="promo/phone-controller-promo.mp4"><img src="promo/preview.gif" width="270" alt="30-second promo: tilt the phone to steer, tap pads for gas and brake, tune the steering, customize the layout"></a>
  <br>
  <sub><a href="promo/phone-controller-promo.mp4">▶ Watch the 30-second promo with sound</a></sub>
</p>

## Download

| Your computer | Download | Start it |
|---|---|---|
| **Mac** | [PhoneController-Mac.zip](../../releases/latest/download/PhoneController-Mac.zip) | Unzip, then double-click **start-mac.command** |
| **Windows** | [PhoneController-Windows.zip](../../releases/latest/download/PhoneController-Windows.zip) | Unzip, then double-click **start-windows.bat** |
| **iPhone / Android** | Nothing to install | Open the address the helper shows, in Safari or Chrome |

- **Mac:** if macOS says it can't check the file for malware, open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. You only do this once.
- **Windows:** if a blue "Windows protected your PC" box appears, click **More info → Run anyway**. You also need Python, which the starter helps you install.
- **iPhone app (optional):** build it from the `ios/` folder with Xcode (see [iPhone app](#iphone-app-recommended)).

Every pairing works:

| Phone ↓ / Computer → | Mac | Windows PC |
|---|---|---|
| **iPhone** | Browser page or the iPhone app | Browser page or the iPhone app |
| **Android** | Browser page (Chrome) | Browser page (Chrome) |

1. **Start the helper on the computer.** Mac: double-click `start-mac.command` (or run `python3 server.py` in Terminal). Windows: double-click `start-windows.bat` (see [On a Windows PC](#on-a-windows-pc)).
2. **Connect the phone** on the same Wi-Fi:
   - **iPhone, browser:** one-time certificate, then open the address the helper shows ([First-time setup](#first-time-setup-about-2-minutes), step 3).
   - **iPhone, app:** pick the computer from the list and type the pairing code.
   - **Android:** open the address in Chrome and tap **Advanced → Proceed** ([With an Android phone](#with-an-android-phone)).

The browser page and the app do the same things: custom buttons and key combos, tilt steering with adjustable sensitivity.

## iPhone app (recommended)

The `ios/` folder has a real iPhone app. You can add, remove, move and resize buttons, and pick which Mac key each one presses. It also does tilt steering. It connects straight to `server.py`, so no certificate is needed.

**Install it once:**
1. Open Xcode. If it asks to install more components, click **Install** (it asks for your Mac password).
2. In **Xcode → Settings → Accounts**, click **+** and sign in with your Apple ID. A free one works.
3. Open `ios/PhoneController.xcodeproj`. Click **PhoneController** in the left sidebar, then **Signing & Capabilities**, and set **Team** to your name (Personal Team).
4. Plug your iPhone into the Mac and tap **Trust** on the phone. On the iPhone, go to **Settings → Privacy & Security → Developer Mode**, turn it on, and let the phone restart.
5. In Xcode, choose your iPhone at the top of the window and press **▶ Run**.
6. The first time, the iPhone shows "Untrusted Developer". Go to **Settings → General → VPN & Device Management**, tap your Apple ID, and tap **Trust**.

With a free Apple ID, the app stops opening after 7 days. Plug the phone in and press ▶ Run again to renew it.

**Using it:** run `python3 server.py` on the Mac. In the app, pick your Mac and type the pairing code from Terminal. Tap ✏️ to edit the layout:
- **Drag** a button to move it.
- Drag the **corner handle** to resize it.
- **Tap** a button to rename it, pick its key, or change its color, shape and size.
- **Key combos** like Ctrl+Shift: tap a button, tap **Change** next to its key, switch to **Combo**, tap each key (up to 4), then **Done**. The button holds all of them together.
- Use **+** to add a button.

## Browser version (no install, no cable)

Open the address `server.py` prints in Safari, then tap **Share → Add to Home Screen**. You get a Controller icon that opens full screen. It needs the one-time certificate described below.

- Tap ✎ to edit the layout: drag to move, drag the corner handle to resize, and tap a button to change its name, key, color, shape or size. Use **+** to add buttons.
- For a key combo such as Ctrl+Shift, open the button's key picker, switch to **Combo**, tap each key, then **Done**.
- Tap ⚙ for steering settings and the pairing code.

Your layout is saved on the phone. Note that the Home Screen icon keeps its own copy of the layout, separate from Safari's, so design your layout from the icon.

Your phone becomes a racing controller for Steam games on your computer. Tilt the phone like a steering wheel to steer, and use on-screen buttons for gas, brake, handbrake, nitro and so on. Nothing to install on the phone: it's a web page in Safari (iPhone) or Chrome (Android). The computer can be a Mac or a Windows PC.

## How it works

`server.py` runs on the Mac or Windows PC. It hosts the controller page and turns what the phone sends into real key presses. To the game it looks exactly like you're using the keyboard, so any game with keyboard controls works.

## First-time setup (about 2 minutes)

1. **Start the server** in Terminal, from this folder:
   ```
   python3 server.py
   ```
   It prints an address like `https://192.168.1.20:8443/?k=a1b2c3`.

2. **Allow key presses.** The first time, macOS asks to let Terminal control your computer. Approve it, or go to **System Settings → Privacy & Security → Accessibility** and turn on **Terminal** (or whichever app you ran it from). Then stop the server (Ctrl+C) and start it again.
   If macOS asks whether Python may accept incoming network connections, click **Allow**.

3. **Once only: make the iPhone trust the controller.** In Safari on the iPhone, open `http://<the Mac's address>:8443/ca` (the server prints the exact link). Tap **Allow**. Then go to **Settings → Profile Downloaded → Install**, and then **Settings → General → About → Certificate Trust Settings** and turn on **Phone Controller**.
   This certificate only works for addresses on home networks, so it can't vouch for real websites. To remove it later: **Settings → General → VPN & Device Management**.
   Then open the address the server printed (on the same Wi-Fi as the Mac).

4. Tap **Start driving**, then **Allow** motion access.

5. On the Mac, **click into the game window** so it has focus. Hold the phone sideways like a wheel and drive.

## On a Windows PC

1. **Install Python** (once) from [python.org/downloads](https://www.python.org/downloads/). In the installer, tick **Add python.exe to PATH**, then click **Install Now**.
2. Copy this folder to the PC and **double-click `start-windows.bat`**. The first time, it installs one small Python package it needs for the certificate.
   Moving it from your Mac? Right-click the folder → **Compress**, and unzip that on the PC. The zip includes the hidden `.certs` folder, so the PC keeps the same pairing code and an iPhone that already trusts your Mac's certificate works with the PC right away.
3. When **Windows Defender Firewall** asks about Python, tick **Private networks** and click **Allow access**. If your Wi-Fi is set to *Public* in Windows, either tick that box too or switch the network to *Private* (Settings → Network & internet → Wi-Fi → your network).
4. The window shows the address and pairing code. Set up the phone as below (iPhone or Android), then **click into the game window** on the PC and drive.

Good to know on Windows:
- Keys are sent like a real keyboard (scan codes), so games that ignore ordinary key presses still respond.
- If a game runs **as administrator**, Windows won't let normal programs press keys in it. Right-click `start-windows.bat` → **Run as administrator**.
- On Windows, **Option** is the **Alt** key and **Cmd** is the **Windows** key. The phone labels them Alt and Win automatically.
- The iPhone app finds the PC by itself, like a Mac. If it doesn't show up, type the address the window shows.
- Only one helper can run at a time. If the window says the port is in use, close the other helper window.

## With an Android phone

Use Chrome, on the same Wi-Fi as the computer.

1. Open the address the helper prints (`https://…:8443/?k=…`).
2. Chrome warns that the connection isn't private, because the certificate is made by your own computer. Tap **Advanced → Proceed to … (unsafe)**. That's all: no certificate to install.
3. Tap **Start driving**. The controller goes full screen and locks sideways. If you leave full screen, tap the ⛶ button at the top to return.
4. Optional: Chrome menu ⋮ → **Add to Home screen** gives you a Controller icon.

Android extras: buttons give a short vibration when pressed (turn it off in ⚙ → More).

If you'd rather not see the warning each time, you can install the certificate instead: open `http://<computer's address>:8443/ca` to download it, then **Settings → Security & privacy → More security settings → Encryption & credentials → Install a certificate → CA certificate** and pick the downloaded file. The exact menu names vary a little by phone maker.

## Playing

- **Steering:** rotate the phone like a steering wheel. The angle you're holding it at when you tap Start counts as straight ahead. Tap **Center** any time to reset straight ahead.
- **Gas / Brake:** the big pads under your thumbs. Multi-touch works, so you can steer, hold gas and hit nitro together.
- **Steering screen:** tap the steering bar at the top (or ⚙). A wheel on the left turns with your phone and shows how hard the game would steer, so you can tune it by feel. The game ignores tilting while this screen is open.
  - *Relaxed / Balanced / Twitchy:* quick starting points.
  - *Sensitivity:* how far you tilt for a full turn (shown as "Full turn at N° tilt"). Higher is twitchier.
  - *Response near center:* **Gentle** makes small tilts barely steer (easy straight lines), **Even** is linear, **Quick** turns hard even on a small tilt.
  - *Ignore small wobbles:* how much tilt is ignored around center.
  - *Smoothing:* evens out shaky hands, at the cost of a little delay.
  - *Key presses, Smooth vs Simple:* games only understand "left key on/off". **Smooth** taps the key faster the further you tilt, which gives gradual steering. If a game makes the car wobble, switch to **Simple**.
  - *Reverse direction:* flip it if left and right come out backwards.
- **Keys:** tap ✎, then a button, to change which key it presses, to match the game's keyboard controls (default: W/A/S/D, Space for handbrake, Shift for nitro, C for camera, R for reset, Esc for pause).

Settings are saved on the phone.

## Good to know

- If the phone locks, goes to another app, or loses Wi-Fi, every key is released within about half a second, so the car won't drive off by itself.
- The `?k=…` code in the address works like a password, so other people on your Wi-Fi can't control your Mac. It stays the same between runs, so you can bookmark the page. If you join a different network the Mac's address changes: just open the new one it prints.
- `python3 server.py --dry-run` prints key presses instead of pressing them. Handy for checking that the phone is connected.
- A few games read the keyboard in an unusual low-level way and ignore pressed keys that come from software. If one game doesn't respond but others do, that's probably why.
