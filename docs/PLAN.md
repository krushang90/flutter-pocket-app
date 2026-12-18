# PLAN.md — living plan

## Goal
Flutter Pocket **Member APK only** (`flutter-pocket-app`) — **Hybrid App** (Gym + Home dual-mode) on Nest (`pocketgym-app-beige.vercel.app/api`) + Supabase.

## This run (2026-12-18) — Full PDF Final 9 close all rule gaps
- [x] Floor in sessions; Rule 10 real return; Rule 7 Recovery/thin/fallback; Step7 + holds; Rule 23 AND
- [x] Rules 5–6 regroup/coverage; Rule 8 auto regenerate; cardio always-on-plan
- [x] Rule 9 miss/resolve; Rules 14–15 caps/warnings; Rule 24 Custom DTO
- [x] Rules 16–20 pause, check-in, weight_check_due, level MET + rest kcal
- [x] Flutter SessionApi miss/pause/skip confirm; PLAN_GENERATOR.md matrix

### Emulator / live beige situation matrix (2026-12-18)
OTP `9999999999` / `123456`. API script `Pocketgym-app/scripts/pdf-emulator-matrix-api.cjs` → **15/15 PASS**. Flutter hot-restart on `emulator-5554` (beige `API_URL`); no runtime errors after Nest wiring.

| Situation | Result |
|-----------|--------|
| Gym Stay Fit Full Body generate | PASS `equipment>core>cardio>pro` |
| Section 4 / without_equipment | PASS `cardio>core>floor>pro` |
| Fat Loss + Upper | PASS coerced `area=full_body` |
| Upper Body Stay Fit | PASS 7 days |
| Half-skip past half | PASS `HALF_SKIP_WARNING` then confirm |
| Floor swap | PASS blocked (or N/A when no floor on gym day) |
| Return `/sessions/return/start` | PASS route (409 if session open) |
| Miss Yes shift | PASS `shifts_used` synced |
| Pause session | PASS |
| Custom plan generate | PASS `plan_kind=custom` |
| Cardio/Pro OFF generate | PASS |
| Flutter wire | miss/return/pause/skip confirmHalf/swap errors/complete flags/Floor label/custom payload/hide cardio-pro |

## This run (2026-12-18) — Wire Flutter + git push
- [x] Nest leftovers: Rule 18 logSets caps; Rule 8 prior `status=new` only; Rule 26 signup order audit (consent→about→… already aligned)
- [x] Flutter calls Nest miss/return/pause/skip confirm/swap errors/complete flags; Floor always labeled; custom payload; hide cardio/pro when off

## This run (2026-12-18) — Plan Setup sync + equipment list images
- [x] Nest: `PUT /members/me/injuries` + `/medical`; persist generate prefs; empty gym/home gear → 400
- [x] Flutter: `syncPlanPrefsToNest` before every generate; equipment place from UI; `training_place` aliases
- [x] Equipment UI: category expandable list + thumbs; 94 local webp fallbacks (`assets/equipment/`)
- [x] Beige redeployed; matrix **15/15**; live generate duration 60→75 new plan id; Workout shows Nest names
- [x] Git: Pocketgym-app `fb59157` main; flutter-pocket-app `79d5694` on `cursor/pocket-new-apk-b275`

## This run (2026-12-18) — Plan generate fix (live Nest OTP)
- [x] Root cause: OTP used local `mock-demo-token` / Demo Push plan; Nest phone DTO needs digits-only (not `+91…`)
- [x] Auth: live Nest OTP first; `nestOtpPhone()` strips to 10–15 digits
- [x] Plan Setup: always **Save & generate plan**; ready screen shows real errors (no fake success)
- [x] Emulator verified: login `9999999999`/`123456` → Nest JWT → EQUIPMENT/CORE/CARDIO/PRO (not Demo Push-ups)

## Prior run (2026-12-18) — PDF Final 8 plan algorithm compliance
- [x] Rule 3A Advanced Equip 3.5s; `plan_rules_config` loaded into generator
- [x] Upper/Lower guided templates seeded (migration `202603180010`)
- [x] Cardio Rule 13, Pro Rule 12, Floor Rule 11 + session order
- [x] Muscle expand/neighbour leave-outs; injury exclusions + Full Body fallback
- [x] Rule 8 60/40 keep seed; complete returns `needs_new_plan`
- [x] Floor swaps blocked; Flutter `outdoor_cardio_on` + upper/lower plan types
- [x] Local smoke `node scripts/pdf-rules-smoke.cjs` OK; matrix in `Pocketgym-app/docs/PLAN_GENERATOR.md`
- [x] Live beige: Stay Fit full_body day1 `equipment>core>cardio>pro`; Upper Body 7 days; rest 6–7

## Prior run (2026-12-18) — Fix Workout Start disabled
- [x] Coerce plan_type to Nest templates (`full_body` / `without_equipment`); retry generate
- [x] Gate `plan_done` only after `GET /plans/active` has a plan
- [x] Signup equipment rows include Nest UUIDs; profile aliases `train_place`/`experience`
- [x] Workout empty UI: Rest day vs No plan + Generate plan CTA; Nest due-day via `plan_workout_days_done`
- [x] Plan fetch errors no longer swallowed as `{}` (404 still empty)
- [x] Demo plans() returns fixture days (not empty)
- [x] **Verify smoke (live):** OTP `9999999999`/`123456` → `GET /plans/active` plan + 7 days (5 workout × 8 ex) → `POST /sessions/start` → session `in_progress` + 8 exercises
- [x] Emulator `flutter run` (beige API_URL): debug APK installed after version-downgrade uninstall; app launched (no onboarding_repository null-byte crash)

## Prior run (2026-12-18) — Hybrid lite APK + deep sync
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
