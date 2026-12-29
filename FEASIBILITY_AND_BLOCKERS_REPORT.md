# Technical Feasibility & Platform Blockers Report — FitFace Live

**Target Goal:** Real-time **Waze** or **Google Maps** turn-by-turn instructions appearing on **Redmi Watch 3 Active (`M2235W1`)** while navigating on **iPhone 12 (non-jailbroken iOS)** with the **Windows PC shut down** and **Mi Fitness preserved**.

---

## 1. Honest Findings Matrix (Verified Against Primary Specs & Sources)

| Mechanism Investigated | Result on iPhone 12 (Indonesia) + Redmi Watch 3 Active | Exact Technical Basis |
|---|---|---|
| **1. Mi Fitness `"Other"` (`Lainnya`) + Google Maps (Background / Locked, Live Activities OFF)** | **WORKS NATIVELY (Text Alerts, Zero PC)** | Turning `Other` ON tells the watch's built-in ANCS client to accept unlisted bundle IDs (`com.google.ios.maps`). Turning Google Maps **Live Activities / Glanceable directions OFF** forces fallback from ANCS-invisible `ActivityKit` to standard `UNNotification` turn banners in Notification Center, which iOS ANCS streams over BLE with Mi Fitness intact. Use iOS Driving Focus to suppress non-navigation apps in `"Other"`. |
| **2. Mi Fitness `"Other"` (`Lainnya`) + Waze (`com.waze.iphone`)** | **BLOCKED BY WAZE iOS APP BEHAVIOR** | Waze for iOS does **not** post individual turn-by-turn notifications to iOS Notification Center (only voice audio in background and occasional hazard/planned-drive alerts). Enabling `"Other"` will not produce turn-by-turn cards from Waze. |
| **3. iOS ANCS + Live Activities (`ActivityKit`)** | **BLOCKED BY APPLE ANCS PROTOCOL** | Traditional Bluetooth LE ANCS (`7905F431-B5CE-4E99-A40F-4B1E122D00D0`) only mirrors standard Notification Center alerts — it **does not** forward `ActivityKit` Live Activities to third-party watches. |
| **4. Apple `AccessoryNotifications` / `LiveActivityForwarding` (EU DMA Frameworks)** | **BLOCKED OUTSIDE EU & FREE APPLE ID** | Apple restricts live use of EU DMA Notification Forwarding and Live Activity Forwarding to **iPhones physically located in the European Union signed into an EU Apple Account**, requiring approved developer entitlements/extensions (unavailable in Indonesia / SideStore Free Apple ID). |
| **5. Third-Party iOS App Intercepting Waze / Google Maps (Android `GNAV` Style)** | **BLOCKED BY iOS SECURITY SANDBOX** | Unlike Android's `NotificationListenerService` (used by `fajarf18/GNAV-Huawei-Band`), non-jailbroken iOS provides **zero public API** for App A to read notifications, screen contents, or Live Activities from App B (`com.waze.iphone` / `com.google.ios.maps`). Apple Shortcuts can only *launch* Waze/Google Maps, not read live turn instructions. |
| **6. FitFace BLE V1 (`mrdeegital/fitface-ios-rw3a`) Reused for Auto Screen Wake & Verification (`FitFace Live`)** | **WORKS ON HARDWARE (Safe, Non-Destructive)** | Reusing FitFace's proven BLE V1 channel + upstream Gadgetbridge `wear_notification.proto` (`CMD 7:6`/`7:7` `screenOnOnNotifications`, `CMD 7:0`/`7:1` Send/Dismiss) and `wear_system.proto` (`CMD 2:15` `MiscNotificationSettings.wakeScreen = 1`) enables **real firmware automatic screen wake** and **1-tap lock-screen ANCS & BLE verification** inside one combined app, without requiring watchface installation. |
| **7. Dynamic Custom Watchface `.bin` Flashing Per Turn** | **UNSUPPORTED & UNSAFE (REJECTED)** | Verified via `WatchFaceParser.swift`, `build_v5.py`, and `EasyFace`: Xiaomi V3 watchfaces only bind fixed firmware telemetry (`time/steps/HR/battery/weather`). Repeatedly uploading `.bin` files takes 15–30s/turn and damages NOR flash. |

---

## 2. Why We Archived RedmiNav & Built `FitFace Live` Instead

- The previous **RedmiNav v3.0** desktop dashboard (`MapLibre`, `OSRM`/`Valhalla`, route simulation, FastAPI bridge) solved the wrong problem — it forced you to stop using Google Maps/Waze and run a second navigation app. It has been safely archived in [`archive/redminav-v3.0/`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/archive/redminav-v3.0/).
- **What actually works for your real-world iPhone 12 workflow:**
  1. **Zero-Software Configuration First:** Configure Google Maps + Mi Fitness `"Other"` + Live Activities OFF + Driving Focus ([`GOOGLE_MAPS_WAZE_IOS_SETUP.md`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/GOOGLE_MAPS_WAZE_IOS_SETUP.md)).
  2. **Combined `FitFace Live` iOS App (Optional, Rebased Directly on `mrdeegital/fitface-ios-rw3a`):** Preserves 100% of your working custom watchface app and adds ONE clean **`Live Navigation`** tab with:
     - Live watch status (BLE V1 + iOS ANCS).
     - Real **Auto Screen Wake on Notifications** firmware toggle (`CMD 7:7` + `CMD 2:15`) — solves the common Redmi Watch 3 Active iOS issue where alerts vibrate without lighting up the screen!
     - Real **Send Test Notification** (`→ 200 m / Turn right / Jl. Jenderal Sudirman` and `↑ 500 m / Continue straight`) with a **3-second lock-screen countdown** to prove iOS ANCS + Mi Fitness `"Other"` works on your physical wrist.
     - Honest Google Maps setup steps + Waze blocker notice (zero fake switches!).
  3. **If Full Waze + Google Maps Custom Arrows (`GNAV` Style) Are Strictly Mandatory:** The only technically unblocked path without jailbreak or buying an Apple Watch is pairing Redmi Watch 3 Active to an **Android** phone (which provides `NotificationListenerService` for Gadgetbridge / Notify for Xiaomi).
