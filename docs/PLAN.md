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
| S03–S18 | `/signup` (steps in `SignupStepId`) | `PATCH /members/me`, catalogs | equipment `image_url` only on equipment step | `legal.consent`; see signup step table below |
| first plan | `/signup/plan` | `POST /plans/generate`, `GET /plans/active` | `workout_plans` | plan ready days from live plan |
| H01 | `/app/home` | `GET /sessions/today` + `/plans/active` + `/members/me/stats` | today `day_index` 1=Mon | `home.tip`, `rest.*`, `welcome.*` |
| H01b | `/app/week-plan` | `GET /plans/active` (via dashboard) | all `planDays` | CTA **View full week ›** on H01 |
| H02 | `/app/muscle-focus` | `GET /members/me/progress` | `muscle_focus_daily` | — |
| H03 | `/app/calendar-focus` | `GET /sessions/week` | week dots | — |
| H04 | `/app/day-detail` | plan day + session history | exercise `figure_url` / `image_url` (not equipment stills) | `rest.body` on rest days |
| T09–T12 | `/app/help`, `/app/help-answer`, `/app/my-voice` | `GET /catalog/help`, `/catalog/voice-topics`, `POST /members/me/voice` | `help_*`, `my_voice_*` | latest Q&A `_3` |
| W01 | `/app/workout` | today payload | rest disables Start unless Rule 9 shift | `no_plan.*`, `rest.title` / `rest.body`, `medical.*` |
| W02 | `/app/workout-medical` | `GET /members/me/injuries\|medical` | member ticks | `medical.body` / `medical.consent` |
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
| W15 | `/app/plan-ended` | `GET /sessions/today` membership flags | — | Renew opens `/app/membership` |
| P01 | `/app/plan-setup` | `GET /plans/active` | — | — |
| P02 | `/app/custom-plans` | `GET/PUT /members/me/custom-plans` | saved designs | — |
| P03 | `/app/custom-setup` | custom days payload | muscle picks | — |
| P04 | `/app/health-safety` | injuries + medical | — | `medical.consent` |
| P05 | `/app/days-week` | guided day count | — | — |
| P06 | `/app/replace-consent` | custom generate | — | `custom.consent` |
| P07 | `/app/plan-ready-new` | `POST /plans/generate` | — | Nest message via `memberFacingError` |
| P08 | `/app/exercises-changed` | equipment removed | — | — |
| P09–P15 | `/app/equipment`, `/app/add-equipment` | `GET/PUT /members/me/equipment` | equipment `image_url` only | `equipment.save.keep` / `equipment.save.new` |
| T01 | `/app/name` | `PATCH /members/me` | display name | — |
| T02 | `/app/address` | address fields | — | — |
| T03 | `/app/change-mobile` | phone OTP | — | — |
| T04 | `/app/email` | email | — | — |
| T05 | `/app/dob` | DOB | — | — |
| T06 | `/app/gender` | gender | — | — |
| T07 | `/app/my-body` | height/weight | — | — |
| T08 | `/app/safety-off` | safety toggle | — | — |
| T08b | `/app/new-consent` | platform consent bump | — | `legal.consent` |
| T08c | `/deletion-requested` | post-delete | — | `delete.body` (catalog + date fallback) |
| T13 | `/app/dont-show` | `GET/PUT /members/me/dont-show` | thumbs | Rule 14 |
| T15 | `/app/favourites` | `GET/PUT /members/me/favourites` | thumbs | Rule 21 |
| T16 | `/app/reminders` | `GET/PUT /members/me/reminders` | `member_reminders` | times persist |
| T17–T19 | legal / delete / restore | `app_content`, `POST /members/me/delete\|restore` | 30-day pause | `delete.body` |
| T20 | `/app/membership` | `GET /members/me/membership` | `member_memberships` | Renew keeps “needs completed payment” |

### Signup steps (S03–S18 on `/signup`)

| Step ID | Screen title | Notes |
|---------|----------------|-------|
| `platform` | Before you start | `legal.consent` |
| `about` | About you | minor → `guardian` |
| `address` | Address | — |
| `experience` | Experience | level bands |
| `trainPlace` | Training place | Gym / Home / No equipment |
| `equipment` | My Equipment | skipped when Training place is No equipment; equipment thumbs from Nest |
| `cardio` | Cardio | skipped when Training place is No equipment, then Goal |
| `goal` | Goal | catalog labels |
| `planType` | Plan type | guided vs custom later |
| `injuries` / `doctor` | Health | medical hold path |
| `body` | Your body | height/weight |
| `duration` | Session time | `duration_minima` from API |
| `safety` | Safety | final signup PATCH |

### Screen walk checklist (2026-12-22) — routes exist; PDF Final_19 session rules still need live proof

Automated route audit (run after router changes):

```bash
cd flutter-pocket-app
node scripts/screen-map-audit.cjs
```

Routes in [`lib/app/router.dart`](../lib/app/router.dart) + signup steps in `SignupStepId` cross-checked against live beige `GET /catalog/content`.

| Block | IDs | Result |
|-------|-----|--------|
| Signup | S00–S02, S03–S18 (`/signup`), first plan (`/signup/plan`) | ✓ routes; S03 platform uses `legal.consent` via `catalogContentProvider` |
| Home | H01–H04 | ✓ tab `/app/home` + push routes; `rest.body` / `welcome.*` from dashboard content |
| Help | T09–T12 | ✓ `/app/help`, `/app/help-answer`, `/app/my-voice`, `/app/my-voice-sent` |
| Workout | W01–W13, W03b | ✓ tab `/app/workout` + flow routes; weekly medical = sheet on W01 (W02 route kept for deep link) |
| Plan | P01–P15 | ✓ `/app/plan-setup`, `/app/custom-plans`, `/app/custom-setup`, `/app/replace-consent`, `/app/health-safety`, `/app/equipment`, `/app/plan-ready-new`, `/app/exercises-changed` |
| Settings | T01–T08, T13, T15–T19 | ✓ `/app/settings` + profile edits, `/app/dont-show`, `/app/favourites`, `/app/reminders`, `/app/legal`, delete → `/deletion-requested` |

**Walk fixes (this run):** Wire Nest `app_content` for `delete.body` (settings delete sheet + **T08c** `/deletion-requested` via `catalogContentProvider`), `custom.consent`, `equipment.save.*`, `medical.title`/`medical.body`, `medical.consent`, `welcome.title`/`welcome.body`, `no_plan.*` / `rest.title` on W01 empty states, and medical-hold copy (`plan.error.heart_consent`).

**P2 (later):** `/app/workout-medical` unused (sheet on W01 is canonical). Soft Nest-missing settings routes (notifications/avatar). Map `plan.error.*` from API failure codes when Nest returns structured `code`.

## Goal
Flutter Pocket **Member APK only** (`flutter-pocket-app`) — **Hybrid App** (Gym + Home dual-mode) on Nest (`pocketgym-app-beige.vercel.app/api`) + Supabase.

## This run (2026-12-28) — Full PDF launch close
- [x] Hold logging starts at set 0 / Left, logs every hold set, and uses Nest `hold_set_seconds`. Gym signup and Plan Setup seed `gymUsualEquipmentIds()`. Home and 30+ return weight Update PATCH `weight_kg`. 30+ equipment Same re-saves the current list.
- [x] Nest `POST /sessions/return/start` accepts `start_lower`. After 90+ days, Yes rebuilds one level lower. `GET /members/me` and `/sessions/today` expose membership expiry / ended. Start is blocked when ended.
- [x] W13 colours Primary / Secondary 1 / Secondary 2 from `exercise_muscles`. Log shows live `≈ kcal` on the current exercise and a running session total. Rule 17 check-in still routes too long / tiring → shorter duration, pain → Health, machines busy → swap hint.
- [x] H05 Home card at 7 days left. W15 `/app/plan-ended` copy + Renew → T20. P22 Upgrade to Custom opens membership. H02 copy is `Show on this page and on Home`. Dead Home bell is hidden.
- [x] Beige deploy `dpl_FeqE7C5PCgYa62QKFrNETZy3GZqb`. Matrix **21 / 0**. Parity **9 / 0**. `launch-gap-qa.cjs` **26 / 26**. APK `0.1.15+16` `dist/pocket-member-beige-0.1.15.apk`.
- [x] Emulator `emulator-5554` walk on APK `0.1.15`: Home Day 1 `Core + Equip. (Glutes + Legs)`, W13 `quads Primary / glutes Secondary 1 / hamstrings Secondary 2`, log `≈ 10 kcal this exercise` then `≈ 10 kcal so far`, H05 `Your membership ends in 7 days.`, W15 ended copy, T20 Guided + payment-needed Renew, P22 Upgrade sheet, Custom 7-day `No rest day` screen, H02 member copy.
- [x] Jump Rope and Wall Ball still have no `image_url` in DB and no local source file, so the icon fallback stays.
- [x] Demo restored to Stay Fit / gym / Guided / Full Body Beginner. Membership row cleared. `last_session_at` reset.
- Out of this round: store UPI/card pay, FCM, Superadmin, partner gym. Signup gym pre-tick and hold 3-set timer were not walked on the already-onboarded Demo account / Day 1 with no hold. Return 10+ opened Health & Safety (`days_away=18`, `welcome_back=true`); the Welcome back sheet was not captured. Custom 7-day was opened and partly filled; the saved Custom Full Body stayed 4 days after Keep old.

## This run (2026-12-28) — PDF plan-data close
- [x] `scripts/plan-pdf-table-parity.cjs` asserts guided `session_kind`, listed muscles, rest days 6–7, 15 min cardio, and Pro against the Goal-Wise tables. Beige: **9 pass / 0 fail**.
- [x] Nest gym generate unions Pull Up Bar + Olympic Plate. Hold rows persist Rule 3A set lengths (`hold_set_seconds`: Beginner 45×3, Intermediate 45/45/60, Advanced 60×3). Session complete Muscle Focus uses `exercise_muscles` Primary 60 / Secondary 30 / Third 10, then falls back to the catalog main muscle.
- [x] Home, Workout, week, and day-detail **Day X** come from Nest `day_index`. `planDayFocus` uses PDF copy such as `Core + Equip. (Glutes + Legs)`. Home subtitle adds cardio / Pro only when the live plan and member toggles include them.
- [x] Signup skips Cardio when Training place is No equipment, then Goal.
- [x] Fast checks: Nest `npm run build` PASS; `plan-generate-matrix.cjs` **21 pass / 0 fail**; parity **9 / 0**; `flutter analyze --no-pub` on touched Dart files — no issues. Demo restored via API to Stay Fit / gym / Guided / Full Body.
- Out of this round: partner gym, membership pay / W15 / H05, FCM, W13 body-map art, Custom 7-day live walk, Jump Rope / Wall Ball photos. Emulator walk was not run. The 25 Dec 94 PASS smoke walk is not PDF table proof.

## This run (2026-12-25) — Beige 0.1.13 emulator QA close
- [x] Live Pass 1–7 walk on `emulator-5554` against installed beige APK `0.1.13` / versionCode 14 and `https://pocketgym-app-beige.vercel.app/api`. Demo login `9999999999` / `123456`.
- [x] Report [`docs/qa/emulator-deep-qa-2026-12-25.md`](qa/emulator-deep-qa-2026-12-25.md): **94 PASS, 0 FAIL, 0 BLOCKED, 3 SKIP**.
- [x] Guided Full / Upper / Lower generate, No equipment, restore At a Gym. Custom Full / Upper / Lower Design (blank), Save, Delete, Edit, Keep old, Use. Lower Delete SKIP — card was already not designed.
- [x] Workout start, log set, Skip, Pause. Settings T01–T19, Help, My Voice. Delete account opened and backed out.
- [x] Demo restored after the walk to Stay Fit / Guided / Full Body (`goal=stay_fit`, gym, `plan_kind=guided`, `area=full_body`, plan `3606`).
- [x] Client arm64 APK [`dist/pocket-member-beige-0.1.13-arm64.apk`](../dist/pocket-member-beige-0.1.13-arm64.apk) was already built; not rebuilt this round.
- Out of this round: partner gym linking, membership payment, FCM, placeholder exercise media.

## This run (2026-12-25 evening) — Close 9 QA FAILs, ship, final walk
- [x] Custom Keep old clears the area draft and reloads the saved muscle picks.
- [x] Workout Pause control exposes the semantics label `Pause`.
- [x] QA script opens the Custom list, reveals Upper/Lower cards, starts the session before Skip/Swap/Log, and finds Pause by label.
- [x] Fast checks: `py_compile`, Nest `npm run build`, matrix 21/0, pro combos 4/0, `flutter analyze` on modified Dart files.
- [ ] Commit, beige deploy, APK `0.1.14+15`, and Pass 1–7 walk are in progress this round.

## This run (2026-12-25 afternoon) — Client QA: 6 bugs + Rule 23 photos
- [x] Guided dropdown: Full / Upper / Lower only; Fat Loss or no equipment = Full Body. Custom stays a separate plan.
- [x] Place switch keeps each place's saved list. Gym Start fresh seeds Pull Up Bar + Olympic Plate. Plan Setup equipment locks those two as `Gym fixed`.
- [x] No equipment / no strength ticks route generate to Section 4 (`without_equipment`).
- [x] Rule 18: Pro and Floor Work sets cannot change; Equipment/Core keep min 1 and the 50% daily cap with UI feedback.
- [x] Workout tab order follows the active plan: Section 4 = Cardio → Core → Floor → Pro; equipped = Equipment → Core → Cardio → Pro.
- [x] Injury generate checks use the rebuilt Full Body type after the Rule 7 Upper/Lower fallback. Recovery fallback stays in place.
- [x] Plan Setup equipment rows show `image_url` thumbs with a clean empty fallback. Jump Rope and Wall Ball still have no `image_url` / `image_path` in DB.
- [x] Fast checks: `npm run build` PASS; `plan-generate-matrix.cjs` 21/0; `pro-listed-combos.cjs` 4/0; `flutter analyze` on modified Dart files — no issues.
- [ ] UI walks: **SKIPPED (emulator not run)**. Nest edits are local until a later beige deploy.

## This run (2026-12-25) — 0.1.13 ship; fast QA only; emulator walk skipped
- [x] Ship status: Flutter `0.1.13+14` (`f5d9ebb`), Nest `dbce69f`, beige API `https://pocketgym-app-beige.vercel.app/api`. Client arm64 APK already built earlier; not rebuilt this round.
- [x] `scripts/emulator_deep_qa.py` updated for 0.1.13 select sheets, Delete confirm, Keep old, and workout smoke; later run on the live emulator walk.
- [x] Fast backend checks: `npm run build` PASS; `plan-generate-matrix.cjs` **21 pass / 0 fail**; `pro-listed-combos.cjs` **4 pass / 0 fail**.
- [x] Fast frontend check: `flutter analyze` on `f5d9ebb` Dart files — no issues.
- [x] Demo restored via backend API to Stay Fit / Guided / Full Body (`goal=stay_fit`, gym, `plan_kind=guided`, `area=full_body`).
- [x] Report: [`docs/qa/emulator-deep-qa-2026-12-25.md`](qa/emulator-deep-qa-2026-12-25.md).
- [x] Pass 1–7 emulator walk on beige 0.1.13 APK: **94 PASS, 0 FAIL, 0 BLOCKED, 3 SKIP**. Live close recorded 25 Dec.

## This run (2026-12-23 evening) — Code/script/docs close; live emulator proof still open
- [x] Code review of uncommitted Flutter/Nest work; duplicate week-plan import, check-in DTO validators, and Home check-in quiet-period gate fixed.
- [x] `scripts/emulator_deep_qa.py` Pass 4 walks Full/Upper/Lower Design (`blank=1`), Save, Delete, Edit, Use. Script syntax-checked only; not run this round.
- [x] Pass 1–2: splash/session, Home, week plan, day detail, muscle focus, calendar. Live proof in the 25 Dec 0.1.13 walk.
- [x] Pass 3: Guided Full / Upper / Lower generate + No equipment, restore At a Gym; Home/Workout after generate. Live proof in the 25 Dec 0.1.13 walk.
- [x] Pass 4: Custom Full / Upper / Lower Design (blank), Save, Delete, Edit, Keep old, Use. Live proof in the 25 Dec 0.1.13 walk.
- [x] Pass 5–6: Workout start/log/skip/pause smoke; Settings T01–T19, Help, My Voice; delete opened and backed out. Live proof in the 25 Dec 0.1.13 walk.
- [x] Pass 7: Signup S03–S18 SKIP — account already onboarded.

## This run (2026-12-23) — Deep emulator QA Pass 1–7
- A leftover evening script wrote `docs/qa/emulator-deep-qa-2026-12-23.md`: **17 PASS, 38 FAIL, 2 BLOCKED, 5 SKIP**. Most FAILs happened after generate stayed on “Building your plan…”. This is not a close.
- Earlier notes claimed 59 PASS. That claim is withdrawn. Pass 1–7 closed on the 25 Dec beige 0.1.13 walk: 94 PASS, 0 FAIL, 0 BLOCKED, 3 SKIP.

## This run (2026-12-22) — PLAN.md screen walk S/H/W/P/T (routes checked; not a PDF close)
- [x] Cross-checked ~58 screen IDs (signup/home/help/workout/plan/settings) vs `router.dart` and Nest `app_content` keys on beige.
- [x] Flutter: bind `delete.body`, `custom.consent`, `equipment.save.*`, `medical.*`, `welcome.*`, hold copy to live content maps (see walk checklist).
- [x] Post-walk cross-check: `flutter test test/today_plan_parse_test.dart`, `launch-gap-qa` 26/26, beige prod deploy (Nest) + media separation audits.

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

## This run (2026-12-22) — Launch QA notes (PDF Final_19 still has PARTIAL rows)
- [x] QA: Custom Stay Fit **45m / 4d** — Pro place budget + no save error (`launch-gap-qa` + `pdf-rules-smoke`)
- [x] Flutter: `HealthSafetyScreen` — `mounted` guards, dashboard refresh + `hydrateHealthFromNest` before pop
- [x] [`Pocketgym-app/docs/PDF_RULE_AUDIT.md`](../Pocketgym-app/docs/PDF_RULE_AUDIT.md) Rules 1–30 + script commands
- [x] Beige **22/22** QA; backend-only equipment thumbs; split APK size analyzed
- [x] Home **H01b** `/app/week-plan`; custom plan local draft + dirty back sheet; QA shot [`docs/qa/plan-setup/emulator-launch-0.1.8.png`](qa/plan-setup/emulator-launch-0.1.8.png)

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
- [x] Full member screen walk (S/H/W/P/T) — see **Screen walk checklist (2026-12-22)** above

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
