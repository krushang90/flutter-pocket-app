# PLAN.md — living plan

## Goal
Flutter Pocket **Member APK only** (`flutter-pocket-app`) — **Hybrid App** (Gym + Home dual-mode) on Nest (`pocketgym-app-beige.vercel.app/api`) + Supabase.

## This run (2026-12-18) — Hybrid lite APK + deep sync
- [x] Equipment images: 94 WebP → Supabase Storage `equipment` + `image_url` (97/99; Wall Ball + Jump Rope still no file)
- [x] Flutter thumbs via `CatalogItem.imageUrl` + `PocketChip.imageUrl`
- [x] P0: plan generate Nest-only fields; expand `PATCH /members/me`; `PUT/GET /members/me/equipment`
- [x] Live JWT: session start fails loud (no silent local)
- [x] Lite APK split: arm64 **18.3MB**, armeabi-v7a **15.9MB**, x86_64 **19.5MB** (was fat ~54MB)
- [x] Nest redeployed beige; Hybrid = Gym|Home dual-mode
- [ ] Soft Nest-missing Settings routes (notifications/avatar) — still soft-404
- [ ] Full 65-screen client walkthrough checklist (continue next)

### Hybrid audit matrix (live Nest)
| Point | Gym | Home | Notes |
|-------|-----|------|-------|
| Signup train place → `training_place` | PATCH fields OK | PATCH fields OK | Nest DTO expanded |
| Catalog + thumbs | API `at_gym` | API `home_list` | 97/99 image_url |
| Save owned gear | PUT `/members/me/equipment` | same | place param |
| Plan generate | DTO whitelist | DTO whitelist | no experience/favourites |
| Session start | Nest required | Nest required | error if no plan |
| APK size | arm64 18.3MB phone | — | emulator use x86_64 APK |

### APK paths (latest only — fat/debug removed 2026-12-18)
Folder `build/app/outputs/flutter-apk/` keeps **only** the split release trio (+ sha1). Deleted: `app-release.apk` (~54MB), `app-debug.apk`.
- Phone / client: `app-arm64-v8a-release.apk` (~18.3 MB)
- Older ARM: `app-armeabi-v7a-release.apk` (~15.9 MB)
- Emulator: `app-x86_64-release.apk` (~19.5 MB)
- Always work from newest split build after `--split-per-abi`; do not keep a fat universal APK here.

### Cache / always-latest (2026-12-18)
- Ran `flutter clean` + removed project `build/`, `.dart_tool/`, `android/app/build`, `android/.gradle`.
- Rule: after every change, rebuild split APKs from **current source**; never install older fat/debug APKs.

## Prior run (2026-12-18) — zero-static catalogs + Nest session/auth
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
