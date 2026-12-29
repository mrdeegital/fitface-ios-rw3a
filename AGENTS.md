# AGENTS.md — Simplified Architecture & Safety Contract (FitFace Live)

## Active Architecture
- **Active Project:** **`FitFace Live`** (`FitFaceLive/`, v2.2.0) — rebased directly on `mrdeegital/fitface-ios-rw3a` (v2.1.0).
- **Retired/Archived:** Previous RedmiNav desktop/MapLibre/OSRM/FastAPI implementation is archived at `archive/redminav-v3.0/`. Do NOT re-introduce desktop navigation dashboards, map engines, routing engines, or GPS trackers.
- **Target Hardware:** Xiaomi Redmi Watch 3 Active (`M2235W1`, Actions `ATS3085L`, MiBeacon `0xFE95` PID `0x31EE`) paired with **iPhone 12 (non-jailbroken iOS + official Mi Fitness + SideStore)**.

## Non-Negotiable Honesty & Safety Rules
1. **Only Expose Controls That Genuinely Work:** Non-jailbroken iOS (outside EU DMA entitlements) forbids third-party apps from intercepting Waze or Google Maps notifications/Live Activities. NEVER add fake Waze/Google Maps interception switches.
2. **Preserve 100% of FitFace Watchface Functionality:** Keep all 6 original FitFace XCTest suites + `LiveNavigationTests` passing, keep bundled watchface SHA-256 checksums intact, and keep the SideStore-safe `1 App ID / 0 paid entitlements` configuration.
3. **Watchface Installation Not Mandatory:** `LiveNavigationView` and iOS ANCS testing MUST work without requiring BLE authentication or watchface installation.
4. **Strict BLE Protocol Whitelist (`FitFaceLive/DeviceProtocol/XiaomiProtobuf.swift`):**
   - Allowed ONLY: Auth (`1:26`, `1:27`), System Battery/Info/Wake (`2:1`, `2:2`, `2:15`), Watchface management (`4:0`, `4:1`, `4:2`, `4:4`, `22:0` with `uploadType == 16`), Safe Notifications & Screen Wake (`7:0`, `7:1`, `7:6`, `7:7`).
   - Permanently blocked: Firmware OTA (`17:*`, `2:5`), Factory Reset (`2:10`), RPK (`20:*`), and repeated per-turn watchface uploads.
5. **Healthy Drivers & Mi Fitness Untouched:** Never reinstall healthy Windows Bluetooth drivers, never jailbreak iPhone, never unbind Mi Fitness.

## Verification & Build Commands
- Verify project integrity, safety whitelist, and SHA-256 watchfaces on Windows:
  `.\.venv\Scripts\python.exe FitFaceLive\scripts\verify_fitface_live.py`
- Run single Windows setup launcher:
  `.\SetupFitFaceLive.bat`
- Build & test ARM64 `FitFace-Live.ipa` for SideStore:
  Push `FitFaceLive/` via `FitFaceLive\Publish-FitFaceLive.ps1` to run `.github/workflows/build-fitface-live-ipa.yml` on `macos-15` (Xcode 16).
