# PLAN.md — living plan

## Goal
Flutter Pocket **Member APK only** (`flutter-pocket-app`) — UI from `GymManagement/apps/member`, API from `packages/mobile-shared/src/api.ts`. This test APK calls `https://pocketgym-app.vercel.app/api`.

## This run (2026-12-17) — Pocket host test APK
- Point the sideload build at the new Pocket backend via the existing `API_URL` dart-define and the same default host.
- Build arm64-v8a only. Keep the existing development mock OTP `123456` visible so testers can log in without email or WhatsApp.
- Do not add a new OTP flow. Do not change GymManagement, Pocketgym-app, or the live gym host.

Map: [`docs/flutter-member-apk-migration-map.md`](flutter-member-apk-migration-map.md)

## This run (2026-12-14) — Member APK next phase
- [x] Docs + migration map in-repo
- [x] `MemberApi` service = mobile-shared Pocket endpoints (incl. signup)
- [x] Live OTP verify + signup + entitlements gates
- [x] Live JWT home/equipment/QR harden; demo fixtures mock-only
- [x] Analyze + smoke + CHANGELOG

## Scope lock (hard)
**In:** `flutter-pocket-app/` only

**Out:**
- `apps/gym`, `apps/mobile`, web dashboard
- Backend rewrite / `member-apk-backend` edits (unless user asks after confirmed 404)
- FaceId / MPIN / Diet / git push / C-drive ops

## Explicitly skipped
- FaceId / MPIN / Diet / staff apps / git push
