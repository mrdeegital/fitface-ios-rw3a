# FitFace Live — Simple Installation Guide (iPhone 12 via SideStore)

> **Try Zero-Software Google Maps Setup First:** If you only want Google Maps turn notifications on your watch, follow [`GOOGLE_MAPS_WAZE_IOS_SETUP.md`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/GOOGLE_MAPS_WAZE_IOS_SETUP.md) first (takes 60 seconds, zero app install).  
> Install **FitFace Live** whenever you want your **custom watchfaces + Live Navigation lock-screen ANCS test + firmware Auto Screen Wake (`CMD 7:7` / `CMD 2:15`)** combined in one app.

---

## Install `FitFace Live` on iPhone 12 (Same 3-Step Workflow as FitFace-iOS)

1. **Build `FitFace-Live.ipa` in the Cloud (No Mac Needed):**
   - Double-click **[`SetupFitFaceLive.bat`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/SetupFitFaceLive.bat)** and pick option **`2`** (or run [`FitFaceLive/Publish-FitFaceLive.ps1`](file:///C:/Users/Administrator/.gemini/antigravity/scratch/redmi-watch-3-active-nav/FitFaceLive/Publish-FitFaceLive.ps1)).
   - GitHub Actions (`macos-15`, Xcode 16) automatically verifies bundled watchface SHA-256 checksums, runs all **7 XCTest suites**, and builds **`FitFace-Live.ipa`**.
   - Open your GitHub repository's **Actions** tab on your iPhone 12 and download the **`FitFace-Live-IPA`** artifact.
2. **Sign & Install via SideStore:**
   - Turn **StosVPN** (or SideStore WireGuard VPN) **ON**.
   - Open **SideStore** → tap **`+`** → choose **`FitFace-Live.ipa`**.
   - Uses the exact same **1 App ID** (`dev.fitface.ios.rw3a.standalone`) and **0 paid entitlements** as FitFace-iOS, so it upgrades cleanly in place with zero jailbreak.
3. **Verify on Your Physical Redmi Watch 3 Active:**
   - Open **FitFace Live** → tap the **`Live Nav`** tab (watchface installation is NOT required!).
   - Tap **Enable** for iPhone Notifications → tap **Send Test Notification** → lock your iPhone during the 3-second countdown → confirm **`→ 200 m / Turn right / Jl. Jenderal Sudirman`** buzzes on your watch via iOS ANCS + Mi Fitness `"Other"`.
   - *(Optional — Enable Automatic Screen Wake):* If your watch vibrates without lighting up the screen, connect once on the **`Home`** tab (using your existing FitFace Keychain key) → return to **`Live Nav`** → toggle **Auto Screen Wake on Notifications = ON** (`CMD 7:7` + `CMD 2:15`) → disconnect on **`Home`** so Mi Fitness resumes!
   - **Shut down your Windows PC** — everything runs 100% natively on your iPhone 12 and Redmi Watch 3 Active.
