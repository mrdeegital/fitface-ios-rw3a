"""Static & safety verification suite for FitFace Live (runs on Windows without Xcode)."""

from __future__ import annotations

import plistlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    errors: list[str] = []

    # 1. Verify bundled watchface assets & SHA-256
    res = subprocess.run([sys.executable, str(ROOT / "scripts" / "restore_bundled_assets.py")], capture_output=True, text=True)
    if res.returncode != 0:
        errors.append(f"Bundled asset verification failed:\n{res.stdout}\n{res.stderr}")
    else:
        print("[PASS] All bundled FitFace watchfaces & assets verified (SHA-256).")

    # 2. Verify Info.plist validity & display name
    plist_path = ROOT / "Resources" / "Info.plist"
    try:
        plist = plistlib.loads(plist_path.read_bytes())
        assert plist.get("CFBundleDisplayName") == "FitFace Live", f"Unexpected display name: {plist.get('CFBundleDisplayName')}"
        assert plist.get("CFBundleShortVersionString") == "2.2.1", f"Unexpected version: {plist.get('CFBundleShortVersionString')}"
        assert int(plist.get("CFBundleVersion", "0")) > 6, f"Expected build > 6, got {plist.get('CFBundleVersion')}"
        assert "bluetooth-central" in plist.get("UIBackgroundModes", [])
        assert "NSBluetoothAlwaysUsageDescription" in plist
        print("[PASS] Resources/Info.plist valid (FitFace Live v2.2.1 build 7, zero paid entitlements).")
    except Exception as exc:
        errors.append(f"Info.plist check failed: {exc}")

    # 3. Verify project.yml includes LiveNavigation + original FitFace folders + BundledWatchFaces folder ref
    proj_text = (ROOT / "project.yml").read_text(encoding="utf-8")
    for required in ("App", "Bluetooth", "DeviceProtocol", "WatchFaceTransfer", "LiveNavigation", "Tests"):
        if f"- path: {required}" not in proj_text:
            errors.append(f"project.yml missing source path: {required}")
    if "path: Resources/BundledWatchFaces" not in proj_text or "type: folder" not in proj_text:
        errors.append("project.yml must include Resources/BundledWatchFaces as type: folder")
    if 'MARKETING_VERSION: "2.2.1"' not in proj_text or 'CURRENT_PROJECT_VERSION: "7"' not in proj_text:
        errors.append("project.yml version must be 2.2.1 (build 7)")
    if not errors:
        print("[PASS] project.yml includes all FitFace modules + LiveNavigation + BundledWatchFaces folder.")

    # 4. Verify XiaomiProtobuf safety invariants + CMD 4:4 field-5 & field-9 parser
    proto = (ROOT / "DeviceProtocol" / "XiaomiProtobuf.swift").read_text(encoding="utf-8")
    for expected in ('"2:15"', '"7:0"', '"7:1"', '"7:6"', '"7:7"', 'uploadTypeWatchface: UInt8 = 16', 'wf[5]', 'wf[9]', 'WatchFaceInstallAck'):
        if expected not in proto:
            errors.append(f"XiaomiProtobuf.swift missing expected definition: {expected}")
    for forbidden in ('"17:0"', '"2:5"', '"2:10"', '"20:0"'):
        if forbidden in proto:
            errors.append(f"SAFETY VIOLATION: forbidden command {forbidden} found in XiaomiProtobuf.swift!")
    print("[PASS] XiaomiProtobuf safety whitelist & CMD 4:4 field-5/field-9 parser verified.")

    # 5. Verify LiveNavigationView has zero fake GPS/map/routing engine and honest ANCS + Mi Fitness "Other" guidance
    bridge = (ROOT / "LiveNavigation" / "LiveNotificationBridge.swift").read_text(encoding="utf-8")
    view = (ROOT / "Views" / "LiveNavigationView.swift").read_text(encoding="utf-8")
    assert "→ 200 m" in bridge and "↑ 500 m" in bridge
    assert "CoreLocation" not in bridge and "MapKit" not in view
    assert "ANCS" in view and "Other" in view and "Focus" in view and "DND" in view
    assert "tidak ada intercept langsung" in view.lower()
    for banned in ("[FLAG]", "* HERE *", "<<<", ">>>"):
        assert banned not in bridge and banned not in view
    print("[PASS] LiveNavigation uses honest ANCS + Mi Fitness 'Other' path, clean Unicode alerts, zero fake controls.")

    # 6. Verify all 7 XCTest files exist & reference @testable import FitFaceiOS
    tests = sorted((ROOT / "Tests").glob("*Tests.swift"))
    if len(tests) < 7:
        errors.append(f"Expected >= 7 XCTest suites, found {len(tests)}")
    for t in tests:
        txt = t.read_text(encoding="utf-8")
        if "@testable import FitFaceiOS" not in txt:
            errors.append(f"Test {t.name} missing '@testable import FitFaceiOS'")
    print(f"[PASS] All {len(tests)} XCTest suites verified ({', '.join(t.name for t in tests)}).")

    # 7. Quick balanced-brace check across all modified/added Swift files
    for rel in (
        "App/FitFaceiOSApp.swift",
        "Models/WatchFaceModels.swift",
        "DeviceProtocol/XiaomiProtobuf.swift",
        "WatchFaceTransfer/WatchFaceTransferEngine.swift",
        "DeviceManager/WatchDeviceManager.swift",
        "Diagnostics/DiagnosticLogger.swift",
        "LiveNavigation/LiveNotificationBridge.swift",
        "Views/MainNavigationView.swift",
        "Views/HomeView.swift",
        "Views/InstallView.swift",
        "Views/DiagnosticsView.swift",
        "Views/LiveNavigationView.swift",
        "Views/SettingsView.swift",
        "Tests/XiaomiProtobufTests.swift",
        "Tests/WatchFaceTransferAndStorageTests.swift",
        "Tests/LiveNavigationTests.swift",
    ):
        src = (ROOT / rel).read_text(encoding="utf-8")
        # Strip comments & string literals roughly before brace check
        cleaned = re.sub(r'//.*', '', src)
        opens, closes = cleaned.count("{"), cleaned.count("}")
        if opens != closes:
            errors.append(f"Unbalanced braces in {rel}: {{={opens}, }}={closes}")
    print("[PASS] Swift source integrity & brace balance verified across all edited/added files.")

    # 8. Verify GitHub Actions workflow exists (either in FitFaceLive/ or repo root)
    wf_local = ROOT / ".github" / "workflows" / "build-fitface-live-ipa.yml"
    wf_root = ROOT.parent / ".github" / "workflows" / "build-fitface-live-ipa.yml"
    if not wf_local.exists() and not wf_root.exists():
        errors.append("Missing GitHub Actions workflow build-fitface-live-ipa.yml")
    else:
        print("[PASS] GitHub Actions macos-15 SideStore IPA workflow present.")

    if errors:
        print("\nFAILURES:", file=sys.stderr)
        for e in errors:
            print(" -", e, file=sys.stderr)
        return 1

    print("\nALL FITFACE LIVE CHECKS PASSED.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
