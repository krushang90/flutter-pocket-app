# PLAN.md — living plan

## Living screen map (source of truth)
Rule: new features add a row here first, then Nest/Supabase, then UI. No new static lists. Images come from Nest `image_url` / `video_url` / `figure_url`. Copy comes from `app_content` or Help Q&A.

Latest inventory is Mobile Screens S00–S18, H01–H04, T09–T12, W01–W13, P01–P15, Settings T01–T08 / T13 / T15–T19. Workout plan rules follow `Workout_Plan_Goal_Wise_Final.pdf` (18-12-2026).

Out this round: partner-gym linking/classes, membership billing/payments, FCM push.

| ID | Flutter route | Nest API | DB / image | Popup / copy |
|----|---------------|----------|------------|--------------|
| S00 | `/splash` | session restore `GET /members/me` | `members` | — |
| S01 | `/login` | — | — | — |
| S02 | `/otp` | `POST /auth/otp/request\|verify` | mock OTP `9999999999`/`123456` | debug OTP only |
| S03–S18 | `/signup` | `PATCH /members/me`, catalogs | injuries/medical/equipment `image_url` | consent from `legal.consent` |
| first plan | `/signup/plan` | `POST /plans/generate`, `GET /plans/active` | `workout_plans` | plan ready days from live plan |
| H01 | `/app/home` | `GET /sessions/today` + `/plans/active` + `/members/me/stats` | today `day_index` 1=Mon | `home.tip`, `rest.*`, `welcome.*` |
| H02 | `/app/muscle-focus` | `GET /members/me/progress` | `muscle_focus_daily` | — |
| H03 | `/app/calendar-focus` | `GET /sessions/week` | week dots | — |
| H04 | `/app/day-detail` | plan day + session history | exercise `image_url` | — |
| T09–T12 | `/app/help`, `/app/help-answer`, `/app/my-voice` | `GET /catalog/help`, `/catalog/voice-topics`, `POST /members/me/voice` | `help_*`, `my_voice_*` | latest Q&A `_3` |
| W01 | `/app/workout` | today payload | rest disables Start unless Rule 9 shift | `rest.body` |
| W02 | `/app/workout-medical` | `GET /members/me/injuries\|medical` | member ticks | `medical.body` |
| W03 | `/app/workout-log` | session log | `video_url` + `image_url` | — |
| W03b | `/app/workout-hold` | hold seconds | figure/video | — |
| W04 | `/app/workout-swap` | swap | candidate thumbs | Rule 14 |
| W05 | `/app/workout-skip` | skip | — | Rule 15 |
| W06 | `/app/workout-paused` | pause | — | Rule 16 |
| W07 | `/app/workout-cardio` | session cardio row | cardio thumb/video | planned minutes |
| W08 | `/app/workout-pro` | session pro rows | stretch media | — |
| W09 | `/app/workout-summary` | complete | live kcal/muscle | — |
| W10 | `/app/workout-weight` | runtime counters | — | — |
| W11 | `/app/workout-welcome` | `welcome_back` on today | — | `welcome.*` |
| W12 | `/app/workout-rating` | runtime | — | Rule 28 |
| W13 | `/app/workout-body` | catalog body-map | `figure_url` | — |
| P01 | `/app/plan-setup` | `GET /plans/active` | — | — |
| P02–P08 | custom / days / health | `GET/PUT /members/me/custom-plans`, injuries, medical | custom designs | `custom.consent` |
| P09–P15 | equipment save sheets | `GET/PUT /members/me/equipment` | equipment `image_url` | `equipment.save.*` |
| T01–T08 | settings profile | `GET/PATCH /members/me` | `display_name`, `address_line`, DOB | — |
| T13 | `/app/dont-show` | `GET/PUT /members/me/dont-show` | thumbs | Rule 14 |
| T15 | `/app/favourites` | `GET/PUT /members/me/favourites` | thumbs | Rule 21 |
| T16 | `/app/reminders` | `GET/PUT /members/me/reminders` | `member_reminders` | times persist |
| T17–T19 | legal / delete / restore | `app_content`, `POST /members/me/delete\|restore` | 30-day pause | `delete.body` |

## Goal
Flutter Pocket **Member APK only** (`flutter-pocket-app`) — **Hybrid App** (Gym + Home dual-mode) on Nest (`pocketgym-app-beige.vercel.app/api`) + Supabase.

## This run (2026-12-22) — PDF plan DB + Custom 45m/4d + Flutter W01 lines
- [x] Nest: `duration_minima` from `plan_rules_config`; Pro place budget (`pro-places.ts` + trim); Heart hold PDF message; migration `202612220001`; **`launch-gap-qa` 22/22** + `catalog-pdf-audit`; git `7ded9c2` on `main`, beige deployed.
- [x] Flutter: Workout `reps_min`/`reps_max` display; Health save refresh before pop; git `02604f8` on `cursor/pocket-new-apk-b275`; emulator against beige API.

## This run (2026-12-22 earlier) — PDF plan generation + beige 21/21
- [x] Nest: fail-closed injury/cardio, real `target_sub_muscle_code`, §6.5 checks + retry, Fat Loss Upper/Lower 400 (even Section 4), signup `runtime` gates, show-again Now, calendar progress fields.
- [x] Flutter: medical hold Start, S18/S02 consent, P15 `[n] exercises changed`, Custom On Day X, delete/restore, rating-after-weight-check, safety warning subtitle when no medical tick.

## This run (2026-12-21) — Final PDF launch-gap close
- [x] Rule 7 Heart condition: hydrate Nest injuries/medical, full Plan Setup list, doctor consent, weekly reminder, recovered, medical hold blocks Start.
- [x] Full `legal.consent` + version `2026-12-21`; S18 re-tick; Settings legal loads Nest copy.
- [x] Catalog options, level thresholds, duration minima, body-map names, Custom Active badge, store listing, delete OTP.
- [x] Beige live: PDF labels (`Muscle Bldg.`, `At a Gym`, `Home with equipment`, `No equipment`), consent `2026-12-21`, Knee empty-day fallback, Plan Setup Stay Fit rebuild, rest-day detail, medical hold Start gate.
- [x] Plan Setup Health row lists injuries and medical problems together. Unticked doctor consent still saves the hold. I've recovered regenerates when removed muscles change.

## This run (2026-12-19) — Final 12 generate / rest-day / dynamic session
- [x] Workout rest copy once; rest days ignore leftover session exercises; plan generate batches Nest inserts and confirms `GET /plans/active`.
- [x] Session log/hold use live kcal and Nest `last_time`; no hardcoded last-set or kcal figures.
- [x] Live generate + emulator check, split APK, git push.

## This run (2026-12-19) — Launch deep-sync
- [x] Plan days parse only from `GET /plans/active`; week payload stays calendar dots; Nest today is calendar `day_index`.
- [x] Nest member APIs: runtime, stats, progress, settings, favourites, dont-show, reminders, custom-plans, content, voice, delete/restore, injuries/medical GET, phone/email OTP.
- [x] Placeholder exercise figure/video URLs, equipment stills, `app_content`, latest help Q&A.
- [x] Shared thumbs prefer Nest `image_url`; log/cardio/pro/body play `video_url`.
- [x] Favourites, don't-show, reminders, custom plans, My Voice, legal copy bind to Nest.
- [x] Beige redeploy, split APK, emulator walkthrough (verify-launch).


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
- [x] Equipment UI: category expandable list + thumbs; Nest `image_url` + `cached_network_image` (no bundled equipment webp)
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
