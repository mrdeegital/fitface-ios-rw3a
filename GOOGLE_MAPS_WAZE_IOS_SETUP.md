# Google Maps & Waze on iPhone 12 → Redmi Watch 3 Active (Zero-PC Setup Guide)

**Try this FIRST (takes 60 seconds — zero Windows PC, zero jailbreak, zero extra app required).**

---

## Part 1 — Google Maps (Works in Background & Locked Screen via Mi Fitness `"Other"`)

Because Mi Fitness on iOS only lists predefined apps plus **`Other` (`Lainnya`)**, Google Maps (`com.google.ios.maps`) is routed through **`Other`**.

> **CRITICAL DISCOVERY:** By default, Google Maps uses **iOS Live Activities ("Glanceable directions")** on the Lock Screen — and **standard Bluetooth ANCS does NOT forward iOS Live Activities to non-Apple smartwatches!** Turning **Live Activities / Glanceable directions OFF** for Google Maps makes Google Maps fall back to standard iOS Notification Center turn banners, which ANCS mirrors to your Redmi Watch 3 Active.

### Exact 5-Step iPhone 12 Configuration

1. **Enable System Notification Sharing (iOS ANCS):**
   - Open **iPhone Settings → Bluetooth → tap `(i)` next to Redmi Watch 3 Active → Share System Notifications = ON**.
2. **Enable `"Other"` in Mi Fitness:**
   - Open **Mi Fitness → Device → Notifications and calls → App notifications = ON → toggle `Other` (`Lainnya`) = ON**.
   - Also check **Mi Fitness → Device → Display → Raise to Wake = ON** (if the watch vibrates without lighting up, use **FitFace Live → Live Navigation → Auto Screen Wake ON** to toggle firmware `CMD 7:7` + `CMD 2:15`).
3. **CRITICAL — Turn OFF Google Maps Live Activities (So ANCS Sees Turns):**
   - Open **iPhone Settings → Google Maps → Live Activities = OFF**.
   - Open **Google Maps → Profile icon → Settings → Navigation → Glanceable directions while navigating = OFF**.
4. **Enable Google Maps Turn Banners & Background Tracking:**
   - Open **iPhone Settings → Notifications → Google Maps**:
     - **Allow Notifications = ON**
     - **Lock Screen = ON**, **Notification Center = ON**, **Banners = ON**
     - **Time-Sensitive Notifications = ON**
     - **Show Previews = Always**
   - Open **iPhone Settings → Privacy & Security → Location Services → Google Maps = Always** (**Precise Location = ON**).
   - Open **iPhone Settings → General → Background App Refresh → Google Maps = ON**.
   - Make sure **Low Power Mode** is **OFF**.
5. **Stop Spam From `"Other"` (Clean iOS Focus Trick):**
   - Because Mi Fitness `"Other"` accepts all unlisted apps, create a quick **Driving / Riding Focus** in **iPhone Settings → Focus → `+` → Driving** (or Custom):
     - Under **Apps → Allow Notifications From**, add **ONLY Google Maps** (plus WhatsApp/Phone if desired).
   - Turn that Focus ON while riding/driving — now **ONLY Google Maps** passes through ANCS `"Other"` to your Redmi Watch 3 Active, with zero promotional junk!

---

## Part 2 — Real Hardware Test Protocol (Windows PC Completely Shut Down)

1. Shut down your Windows PC completely (to prove zero PC dependency).
2. On your watch, confirm **Do Not Disturb is OFF**.
3. Open **Google Maps** on your iPhone 12 and start navigation to a real nearby destination (1–2 km away).
4. Test all 3 states:
   - **Foreground (Google Maps open & unlocked):** iOS intentionally suppresses turn banners while you are actively looking at the map screen (normal iOS behavior).
   - **Background (switch to Home Screen while unlocked):** As you approach a turn, Google Maps posts a Notification Center banner → your Redmi Watch 3 Active buzzes with the turn text.
   - **Locked Screen (press iPhone Side Button to lock):** Keep moving along the route; because Live Activities is OFF and Location is Always, Google Maps posts turn-by-turn banners to Notification Center → ANCS mirrors them to your Redmi Watch 3 Active.
   - *(Tip: If Google Maps still stays silent after toggling Live Activities OFF, force-quit or reinstall Google Maps once so iOS re-registers its local notification hook.)*

---

## Part 3 — Honest Status of Waze (and Apple Maps Fallback)

- **Waze on iOS (`com.waze.iphone`):** **Will NOT send individual turn-by-turn banners to your watch**, even with Mi Fitness `"Other"` ON. Waze on iOS relies on foreground display + spoken audio cues in the background and does not emit turn-by-turn Notification Center notifications (only occasional hazard/planned-drive alerts). Because Apple's iOS sandbox blocks any non-jailbroken third-party app from reading Waze's screen or navigation state, **no iOS app can legally extract Waze turn-by-turn alerts on iPhone 12 in Indonesia**.
- **Apple Maps (Bonus Native Alternative):** If you ever want the most reliable locked-screen wrist alerts on iPhone 12 with zero extra apps, **Apple Maps** also emits reliable background/locked-screen turn notifications over ANCS when Mi Fitness `"Other"` is ON.
