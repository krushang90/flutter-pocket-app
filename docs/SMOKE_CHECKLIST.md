# SMOKE_CHECKLIST

Run after meaningful changes:

- [x] `flutter analyze` clean — 2026-12-14 Member APK phase
- [x] `test/module_registry_test.dart` pass
- [x] Migration map in `docs/flutter-member-apk-migration-map.md`
- [x] Parity matrix in `docs/PARITY_MATRIX.md` (screens / sheets / API)
- [x] `MemberApi` covers auth / member-app OTP+signup / home-gym / home-app aliases
- [x] Generate + verify (non-empty body); first generate loads Final9 prefs
- [x] Demo: Skip to Home / Demo OTP — tabs load fixtures (no 401 HTML dump)
- [ ] Live OTP: request → verify → (signup if needed) → product → onboarding → tabs (needs real phone OTP)
- [x] Scope: edits only under `flutter-pocket-app/` (no apps/gym, apps/mobile, dashboard, backend)
- [x] Emulator run succeeded (debug on emulator-5554)
- [ ] Manual UI pass: Home sheets (check-in / missed / long-break / medical / planReRun) + Plan Setup regenerate
