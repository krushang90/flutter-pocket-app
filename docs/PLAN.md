# PLAN.md — living plan

## Goal
Flutter Pocket **Member APK only** (`flutter-pocket-app`) — UI from `GymManagement/apps/member`, API from Pocket Nest (`pocketgym-app-beige.vercel.app/api`).

## This run (2026-12-18) — zero-static catalogs + Nest session/auth
- Wire `GET /catalog/options` + `/catalog/help` (+ injuries/medical/goals); remove UI static fallbacks for help / injuries / medical / goals / plan-type / minutes chips when API configured (empty/error/retry).
- Auth restore via `GET /members/me` (Nest; soft-fall legacy `/auth/me`).
- Workout/home: Nest `SessionApi` start/today/week/log/swap/skip/complete on live JWT; no `DemoMemberData` fills on live JWT.
- Default API host: `https://pocketgym-app-beige.vercel.app/api` (`API_URL` overrides).

## Prior run (2026-12-18) — clear old Vercel host
- Removed `https://pocketgym-app.vercel.app/api` as the default. Keep `MemberApi` and `--dart-define=API_URL=...` for the next Pocket-only backend.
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
