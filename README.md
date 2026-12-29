# FitFace Live — Simplified FitFace + Live Navigation for Redmi Watch 3 Active

**No desktop map dashboard. No duplicate GPS app. No Windows PC needed outdoors.**

This project was radically simplified and rebased directly on your proven working **[`mrdeegital/fitface-ios-rw3a`](https://github.com/mrdeegital/fitface-ios-rw3a)** codebase. The previous overengineered RedmiNav desktop routing application has been safely archived in [`archive/redminav-v3.0/`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/archive/redminav-v3.0/).

---

## Start Here (2 Clear Paths)

1. **60-Second Zero-Software Google Maps Setup (Try First!):**
   - Read **[`GOOGLE_MAPS_WAZE_IOS_SETUP.md`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/GOOGLE_MAPS_WAZE_IOS_SETUP.md)**.
   - Key breakthrough: enabling Mi Fitness **`Other` (`Lainnya`)** + turning **Google Maps Live Activities / Glanceable directions OFF** forces Google Maps to emit standard Notification Center turn banners that iOS ANCS mirrors straight to your Redmi Watch 3 Active while locked/backgrounded (Windows PC completely shut down!).
2. **One Combined Native iOS App — `FitFace Live` ([`FitFaceLive/`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/FitFaceLive/)):**
   - Preserves **100% of your working FitFace custom watchface app** (`Home`, `Library`, `Import`, `Install`, `Settings`, bundled watchfaces, SideStore 1-App-ID profile).
   - Adds ONE clean **`Live Nav`** (`Live Navigation`) section:
     - Live Watch Connection Status (BLE V1 + iOS ANCS — watchface installation is NOT mandatory).
     - Real **Auto Screen Wake on Notifications** toggle (`CMD 7:7` + `CMD 2:15` from Xiaomi `wear_notification.proto` / `wear_system.proto`) so alerts actually light up your watch screen.
     - Real **Send Test Notification** (`→ 200 m / Turn right / Jl. Jenderal Sudirman` and `↑ 500 m / Continue straight`) with a **3-second lock-screen countdown** to test iOS ANCS + Mi Fitness `"Other"` (or direct BLE V1 `CMD 7:0`).
     - Honest Google Maps setup steps + exact Waze iOS platform blocker explanation (zero fake switches!).
   - All technical Bluetooth diagnostics, MAC fields, Auth Key inputs, and logs are hidden under **Settings → Advanced Settings & Diagnostics**.

## Files in This Simplified Workspace

| Path | Purpose |
|---|---|
| [`GOOGLE_MAPS_WAZE_IOS_SETUP.md`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/GOOGLE_MAPS_WAZE_IOS_SETUP.md) | Immediate 60-second Google Maps + Mi Fitness `"Other"` setup & hardware test steps |
| [`FEASIBILITY_AND_BLOCKERS_REPORT.md`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/FEASIBILITY_AND_BLOCKERS_REPORT.md) | Honest analysis of iOS ANCS, Live Activities, Mi Fitness `"Other"`, Waze blocker & EU DMA limits |
| [`INSTALL_GUIDE.md`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/INSTALL_GUIDE.md) | 3-step SideStore install guide for `FitFace-Live.ipa` |
| [`SetupFitFaceLive.bat`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/SetupFitFaceLive.bat) | Single lightweight verification & GitHub Actions publisher launcher |
| [`FitFaceLive/`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/FitFaceLive/) | Complete combined iOS SwiftUI app (rebased on `fitface-ios-rw3a` + `LiveNavigation` + 7 XCTest suites) |
| [`archive/redminav-v3.0/`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/archive/redminav-v3.0/) | Complete archive of the retired RedmiNav desktop/routing implementation |
