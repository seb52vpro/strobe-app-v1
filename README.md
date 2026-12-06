# Strobe 120 — ProMotion 120 Hz Hardware Stroboscope for iOS 27

A precision, customizable screen stroboscope built specifically for 120 Hz ProMotion OLED iPhones (tested/targeted for **iPhone 15 Pro Max** on **iOS 27**).

Instead of standard SwiftUI animations (which iOS ProMotion throttles down to 60 Hz or 30 Hz for color changes), **Strobe 120** drives the screen directly through **Metal (`CAMetalLayer` + `CAMetalDisplayLink`)** with `CADisableMinimumFrameDurationOnPhone = true` in `Info.plist`, locking to hardware vsync at **120.0 FPS (8.33 ms/frame)**.

## Strobe Modes

| Mode | Frame Pattern | Display Clock | Strobe Rate | Duty Cycle | Pulse Width (Shutter Eq.) | Hardware Req |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **60 Hz Max Strobe** | `1W / 1B` | 120 Hz | **60.0 Hz** | 50% | 8.33 ms (`1/120s`) | 120 Hz ProMotion |
| **30 Hz Standard** | `2W / 2B` (or `1W / 1B` @ 60 Hz) | 120 Hz / 60 Hz | **30.0 Hz** | 50% | 16.67 ms (`1/60s`) | Any iPhone |
| **30 Hz High-Shutter** | `1W / 3B` | 120 Hz | **30.0 Hz** | 25% | 8.33 ms (`1/120s`) | 120 Hz ProMotion |
| **Custom Pattern** | `1–12W / 1–24B` | 120 Hz or 60 Hz | Custom | Custom | Custom | Any (120 Hz optional) |

### Additional Features
- **Live Hardware Telemetry Overlay**: Shows real measured display refresh rate (Hz), effective strobe rate, and dropped frame counter. Tap once to hide/show the HUD for pure edge-to-edge OLED flashing; double-tap anywhere to stop instantly.
- **Customizable Flash**: Adjustable flash intensity (10%–100%), color presets (Pure White, Warm White, Red, Green, Blue), phase inversion, and automatic max-brightness boost (restores your original brightness when stopped).
- **ProMotion Guardrails**: Automatically detects 120 Hz hardware and warns if **Low Power Mode** is enabled (since iOS clamps ProMotion to 60 Hz in Low Power Mode).
- **Safety Warning**: Built-in photosensitive seizure warning before starting.

---

## Push to GitHub & Build the `.ipa` Automatically (No Mac Needed)

This repository includes a pre-configured **GitHub Actions** workflow (`.github/workflows/build-ipa.yml`) running on GitHub's `xcode-27` macOS runner (Xcode 27 + iOS 27 SDK) that generates the Xcode project via XcodeGen and compiles an unsigned `StrobePro120.ipa`.

### 1. Push the project to a new GitHub repository
Unzip this archive, open a terminal inside the `StrobePro120` folder, and run:

```bash
git init -b main
git add .
git commit -m "Initial commit: Strobe 120 iOS 27 ProMotion stroboscope"
git remote add origin https://github.com/<YOUR-USERNAME>/<YOUR-REPO-NAME>.git
git push -u origin main
```

### 2. Download your `.ipa`
1. Open your repository on GitHub and click the **Actions** tab.
2. Click the **Build Unsigned iOS IPA (iOS 27 / Xcode 27)** workflow run (it starts automatically on push, or click **Run workflow** manually).
3. Wait ~2–4 minutes for it to finish.
4. Scroll down to **Artifacts** and download **`StrobePro120-iOS27-IPA`** (unzip it to get `StrobePro120.ipa`).

*(Tip: Pushing a version tag like `git tag v1.0.0 && git push origin v1.0.0` also creates a GitHub Release with `StrobePro120.ipa` attached.)*

### 3. Install on your iPhone 15 Pro Max (iOS 27)
Sign and sideload `StrobePro120.ipa` using any standard method:
- **SideStore / AltStore** (free Apple ID, refreshes over Wi-Fi)
- **Sideloadly** (Windows/Mac via USB or Wi-Fi)
- **Xcode 27** on a Mac: run `brew install xcodegen && xcodegen generate`, open `StrobePro120.xcodeproj`, pick your Personal Team under *Signing & Capabilities*, and press **Run** (`⌘R`).

---

## Important iPhone 15 Pro Max Settings for True 120 Hz
To ensure iOS allows full 120 Hz Metal presentation:
1. Turn **Low Power Mode OFF** (Settings → Battery).
2. Turn **Limit Frame Rate OFF** (Settings → Accessibility → Motion).
