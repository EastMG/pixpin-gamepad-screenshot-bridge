# PixPin Gamepad Screenshot Bridge

English | [简体中文](README_zh.md)

Bind the **Share** button of an **Xbox Series controller** (Xbox Wireless Controller) to [PixPin](https://pixpin.cn) screenshots.

Windows hands the Share button over to Xbox Game Bar — press it and Game Bar pops its capture UI. PixPin's hotkeys go through `RegisterHotKey`, which cannot see HID buttons at all. This tool reads the controller's **raw HID reports** with RawInput, matches the Share bit, and calls PixPin's scripting API.

## Hardware

| Item | Notes |
|---|---|
| Controller | **Xbox Series controller** (Xbox Wireless Controller; Series X\|S; with a Share button) |
| Connection | Bluetooth (verified: `VID_045E&PID_0B13`) |
| OS | Windows 10 / Windows 11 |
| Screenshot app | PixPin 3.6+ (depends on its scripting API) |

**Not supported / not verified:** Xbox One controller (no Share button), DualSense, third-party controllers, wired mode.

The approach is generic, but report layouts differ between models. For other controllers, capture the packets (see `docs/protocol.md`, currently in Chinese) to find the byte/bit that changes only while Share is held, then update `buttonByte` / `buttonMask` in the config.

## Features

- **Share button → PixPin full-screen capture** (the monitor in focus)
- Switchable capture action: **save to file (QuickSave)** / **clipboard (Copy)**
- **Tray icon**: enable/disable, switch action, open log, open save folder, quit
- Config persists across restarts
- Single-instance guard: a duplicate launch exits by itself, no second tray icon
- Bonus: an AHK helper that translates `Win+Shift+S` into a real `PrintScreen` (for laptops whose physical PrtSc key actually sends `Win+Shift+S` when FnLock is on)

## How it works

**RawInput grabs the HID report, we locate the button byte, and on a match we drive PixPin from the command line.**

An Xbox Series controller over Bluetooth sends a 16-byte input report. Button state lives in byte 13 (`index 12`), and Share is `0x08`. See `docs/protocol.md` for how that was found.

On trigger it runs:

```
PixPin.exe -r "pixpin.directScreenShotSpRect(PixConst.SpRectScreenUnderMouse, ShotAction.QuickSave)"
```

## Versions

**The only difference is how the listener process is started.** A scheduled task running `powershell.exe` pops a console window at logon and is no longer used.

| | **VBS version** | **Headless version** |
|---|---|---|
| Package | `…-vbs.zip` | `…-conhost.zip` |
| Launcher | `wscript.exe` + VBS shell | `conhost.exe --headless` |
| OS requirement | Windows 10 / 11 | **Windows 11 22H2 (build 22621)+** |
| Task state | `0x0` right away (wscript exits) | stays `0x41301` (running, monitorable) |

Root cause, verification steps and rollback are in `docs/launchers.md` (Chinese).

## Install

Requirements: Windows 10/11 and [PixPin](https://pixpin.cn) 3.6+.

Download the package matching your Windows build from Releases, unzip, and double-click `INSTALL-vbs.cmd` or `INSTALL-conhost.cmd` (UAC required).

Or install from the repository:

```powershell
# VBS version (Windows 10/11)
powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Launcher vbs

# Headless version (Windows 11 22H2+ only)
powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Launcher conhost
```

The installer will:

- copy the script to `%LOCALAPPDATA%\ShareBridge\`
- register the logon task `ShareBridge` (highest privileges)
- turn off Xbox Game Bar capture/recording (`AppCaptureEnabled=0`, `GameDVR_Enabled=0`), otherwise Game Bar eats the Share press first
- start the listener immediately; the tray icon appears

If PixPin lives elsewhere:

```powershell
powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -PixPinPath "D:\Apps\PixPin\PixPin.exe"
```

## Usage

Right-click the tray icon:

| Menu item | What it does |
|---|---|
| Enable Share capture | Temporarily pause/resume |
| Capture action | Save to file (QuickSave) / Clipboard (Copy) |
| Open log | `%LOCALAPPDATA%\ShareBridge\share-bridge.log` |
| Open save folder | Where captures land |
| Quit | Stop the listener (comes back next logon) |

Configuration lives at `%LOCALAPPDATA%\ShareBridge\config.json`:

```json
{"enabled":true,"action":"QuickSave","buttonByte":12,"buttonMask":8,"debounceMs":600}
```

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File .\install\uninstall.ps1
# also delete config and logs: add -RemoveData
```

## Known limitations

- Verified only on an **Xbox Series controller over Bluetooth**; other models need `docs/protocol.md` and a config tweak
- The listener must run **elevated**: if PixPin runs as administrator, a non-elevated process cannot drive it from the command line
- Requires PixPin's scripting API (3.6+) and PixPin must be running
- Game Bar capture must stay off (the installer handles it; you can also switch it off in Settings → Gaming → Captures)

## License

MIT
