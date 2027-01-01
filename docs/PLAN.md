# PLAN.md — living plan

## Living screen map (source of truth)
Rule: new features add a row here first, then Nest/Supabase, then UI. No new static lists. Images come from Nest `image_url` / `video_url` / `figure_url`. Copy comes from `app_content` or Help Q&A.

Latest inventory is Mobile Screens S00–S20, H01–H07, T09–T12, W01–W13, P01–P15, Settings T01–T08 / T13 / T15–T25. Workout plan rules follow `Workout_Plan_Goal_Wise_Final_7.pdf`. How-to texts come from `Exercise_How_To_Do_List_v3.xlsx`.

Out this round: partner-gym linking/classes, Superadmin panel, FCM. Workout reminders are local phone notifications. Live store/UPI/card charge waits on merchant keys; beige QA uses sandbox pay.

| ID | Flutter route | Nest API | DB / image | Popup / copy |
|----|---------------|----------|------------|--------------|
| S00 | `/splash` then `/login` | session restore `GET /members/me` | `members` | footer `Already have an account? Sign in with your mobile or email` |
| S01 / S19 | `/login` | `POST /auth/otp/request` | mobile | Welcome back · Mobile number \| Email · Can't use either → Help |
| S19b | `/login-email` | `POST /auth/otp/request` with verified email | `members.email` | verified email + OTP |
| S02 / S20 | `/otp` | `POST /auth/otp/request\|verify` | mock OTP `9999999999`/`123456` | **Verify and sign in**. Six boxes share one numeric field so typing, paste, and backspace work. |
| S03–S18 | `/signup` (steps in `SignupStepId`) | `PATCH /members/me`, catalogs | equipment `image_url` only on equipment step | `legal.consent`; see signup step table below |
| first plan | `/signup/plan` | `POST /plans/generate`, `GET /plans/active` | `workout_plans` | Plan Ready shows goal, level, split, minutes and the week from the saved plan. **Start my plan** and **Edit preferences** ask the reminder question first. A failed load is retried without a second generate |
| H01 | `/app/home` | `GET /sessions/today` + `/plans/active` + `/members/me/stats` | today `day_index` 1=Mon | `home.tip`, `rest.*`, `welcome.*` |
| H01b | `/app/week-plan` | `GET /plans/active` (via dashboard) | all `planDays` | CTA **View full week ›** on H01 |
| H02 | `/app/muscle-focus` | `GET /members/me/progress` | `muscle_focus_daily` | — |
| H03 | `/app/calendar-focus` | `GET /sessions/week` | week dots | — |
| H04 | `/app/day-detail` | plan day + session history | exercise `figure_url` / `image_url` (not equipment stills) | `rest.body` on rest days |
| H06 | `/app/notifications` | `GET /notifications`, `POST /notifications/:id/read` | `member_notifications` kept 30 days | unread bold; Renew → Membership, only with `can_renew`; View offer checks the membership, then opens T21 with Custom or the Custom pages; active Custom members get Open Custom plans; the page opens before the read call |
| H05 / H07 | `/app/notifications` | dashboard `membership_*`, OS notification permission | read keys on the phone | no Home cards. Plan ending in 7 days or less, plan ended, and phone notifications off are added by the app and count on the bell. **Turn on** asks permission, then opens phone settings; refused = read for 7 days |
| T09–T12 | `/app/help`, `/app/help-answer`, `/app/my-voice` | `GET /catalog/help`, `/catalog/voice-topics`, `POST /members/me/voice` | `help_*`, `my_voice_*` | latest Q&A `_3` |
| W01 | `/app/workout` | today payload + `POST /sessions/start` | rest disables Start unless Rule 9 shift | Header shows live date, week strip, day, level, focus, muscles, minutes, sets, and kcal when present. Filter chips filter the live groups. Start workout sits at the bottom with live minutes. Start/resume lands here. Before start, rows tap to How to. During a session, Remaining rows open log/hold/cardio/Pro in any order. Cards show Done / Skipped / Remaining / Not done and a favourite heart except cardio. **Exit workout** or system back asks Pause or End. Finished rows tap to How to. Swap stays on the log screen. |
| W02 | `/app/workout-medical` | `GET /members/me/injuries\|medical` | member ticks | **I'm ready** / **Update my health info** |
| W03 | `/app/workout-log` | session log | `video_url` + `image_url` + how-to fields | Header shows live Exercise X of Y and kcal so far. Navy hero has demo, Tap for photo, favourite, live title, muscle, sets × reps, Rest 60s, last-time hint, How to. Log Sets rows are done teal, current orange, later grey. Back returns to the list. 60 s set-rest popup. Skip set rest stays on this exercise. Skip exercise opens the next pending exercise, or summary if none remain. Weighted sets prefill 5 kg or `default_weight_kg`. Editing reps/weight copies to remaining unfinished sets. |
| W03b | `/app/workout-hold` | hold seconds | figure/video | Back returns to the list. 60 s set-rest popup. Skip set rest stays on this exercise. How to › |
| W03c | `/app/workout-rest` | `rest_after_sec` | — | Rest header Back returns to the Workout list and keeps the session open. Navy card shows live remaining / total, `-15s`, Pause / Resume, `+15s`. 120 s between exercises; Skip rest; skip the screen when `rest_after_sec` is 0; then open the next pending exercise, or summary if none remain |
| W04 | `/app/workout-swap` | `GET .../swap-options`, `POST .../swap` | candidate thumbs from Nest `image_url` | Rule 14; algorithm pick first; refuse if not on list. Client sends the session-exercise UUID. |
| W05 | `/app/workout-skip` | skip + redo | — | Rule 15 confirm, then half-skip + helper; Redo while session open |
| W06 | `/app/workout-paused` | pause | — | Rule 16. Resume returns to the list with the same exercise and unfinished sets. |
| W07 | `/app/workout-cardio` | session cardio row | cardio thumb/video | Back returns to the list. Skip and Log cardio update the session row. How to ›; Beginner tip; change machine before log |
| W08 | `/app/workout-pro` | session pro rows | stretch media | Back returns to the list. Skip and complete update that stretch row. How to › |
| W09 | `/app/workout-summary` | complete | live kcal/muscle | — |
| W10 | `/app/workout-weight` | runtime counters | — | — |
| W11 | `/app/workout-welcome` | `welcome_back` on today | — | return / continue starts the real return flow |
| W12 | `/app/workout-rating` | runtime | — | Rule 28 |
| W13 | `/app/workout-body` | catalog body-map + how-to | `figure_url` | Exercise Guide shows live demo, title, chips, favourite heart, Muscles Worked with Front / Back, How to do it, Breathing, Safety, Common mistakes. Back to exercise stays. Bottom tabs are hidden on this screen. |
| W15 | `/app/plan-ended` | `GET /sessions/today` membership flags | — | kept plan/history line; Settings, Help and My Voice still work; Renew opens T21 |
| P01 | `/app/plan-setup` | `GET /plans/active` | — | level card and YOUR PLAN icon rows; Equipment is one sheet with places and **Apply selection**; the item count includes accessories; Fat Loss helper; cardio/Pro off messages; **Save changes**; saved place comes from the latest profile; one confirm before any write |
| P02 | `/app/custom-plans` | `GET/PUT /members/me/custom-plans` | saved designs | — |
| P03 | `/app/custom-setup` | custom days payload | muscle picks | — |
| P04 | `/app/health-safety` | injuries + medical | — | `medical.consent`; tick sheets with Clear and Done (N); no bottom tabs |
| P05 | `/app/days-week` | guided day count | — | — |
| P06 | `/app/replace-consent` | custom generate | — | `custom.consent` |
| P07 | `/app/plan-ready-new` | `POST /plans/generate` | — | Nest message via `memberFacingError`; generate reads fresh profile and equipment and does not write place or equipment back. Same Plan Ready design as `/signup/plan` |
| P08 | `/app/exercises-changed` | equipment removed | — | — |
| P09–P15 | `/app/equipment` | `GET/PUT /members/me/equipment` | equipment `image_url` only | `equipment.save.keep` / `equipment.save.new`; keep-plan save confirms and returns to Plan Setup; outdoor walk / run saves as `outdoor_cardio_on`; group cards shared with signup; no bottom tabs |
| T01 | `/app/name` | `PATCH /members/me` | display name | — |
| T02 | `/app/address` | `address_line` + `address_country` | — | country India default; reopen parses `city` so the full line is not saved twice |
| T03 | `/app/change-mobile` | phone OTP | — | — |
| T04 | `/app/email` | email | — | — |
| T05 | `/app/dob` | DOB | — | Calendar picker; saves ISO `date_of_birth`. Under-18 still needs guardian consent. |
| T06 | `/app/gender` | gender | — | — |
| T07 | `/app/my-body` | height/weight | — | — |
| T08 | `/app/safety-off` | safety toggle | — | — |
| T08b | `/app/new-consent` | platform consent bump | — | `legal.consent` |
| T08c | `/deletion-requested` | post-delete | — | `delete.body` (catalog + date fallback) |
| T13 | `/app/dont-show` | `GET/PUT /members/me/dont-show` | thumbs | Rule 14 |
| T15 | `/app/favourites` | `GET/PUT /members/me/favourites` | thumbs | Rule 21 |
| T16 | `/app/reminders` | `GET/PUT /members/me/reminders` | `member_reminders` | times persist |
| T17–T19 | legal / delete / restore | `app_content`, `POST /members/me/delete\|restore` | 30-day pause | `delete.body` |
| T20 | `/app/membership` | `GET /members/me/membership` + invoices | `member_memberships`, `membership_invoices` | Guided/Custom, start, expiry, Auto-renew, Payment history. Renew needs `can_renew`; Set up Custom Plan for Custom members; T20–T25 Back falls back to Home |
| T21 | `/app/membership-change` | `POST /members/me/membership/checkout\|offer` | 8 priced plans | Upgrade or change plan; only plans the backend accepts now. `resume=1` returns to the Custom flow after payment |
| T22 | `/app/membership-pay` | `POST /members/me/membership/pay` | `membership_payments` | Store, UPI, or card |
| T23 | `/app/membership-done` | pay response invoice | `membership_invoices` | GST invoice |
| T24 | `/app/membership-autorenew` | `PATCH /members/me/membership` | `auto_renew` | Turn off auto-renew? |
| T25 | `/app/membership-trial` | `GET /members/me/membership` | trial row | Membership free trial |

### Signup steps (S03–S18 on `/signup`)

| Step ID | Screen title | Notes |
|---------|----------------|-------|
| `platform` | Before you start | `legal.consent` |
| `about` | About you | calendar DOB picker; ISO `date_of_birth`; minor → `guardian` |
| `address` | Address | country India default, others from catalog list |
| `experience` | Experience | level bands |
| `trainPlace` | Training place | Gym / Home / No equipment |
| `equipment` | My Equipment | skipped when Training place is No equipment; equipment thumbs from Nest |
| `cardio` | Cardio | skipped when Training place is No equipment, then Goal |
| `goal` | Goal | catalog labels |
| `planType` | Muscle area | Full / Upper / Lower Body |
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

## This run (2027-01-01) — Customise exercise slider
- [x] Log, hold, cardio, Pro and Floor screens get one Customise exercise button in place of Remove set, Add set, Swap and Skip. Its slider follows the Nest row flags (`can_adjust_sets`, `can_swap`, `can_skip`, `skip_needs_confirm`, `sets_min`, `planned_sets`). Skip always asks first, and `confirm_half` is sent only after `HALF_SKIP_WARNING`. Swap reasons, swap list, 3-skip offer and redo stay. Flutter only; no APK in this round. Cardio and Pro now scroll on small phones. Analyze: 6 infos, 0 errors. Tests: 352 passed, 4 skipped. All five screens, the slider, 3 to 4 sets and the Skip pop-up were checked on the emulator with sample data; the half-skip warning in tests only.
- [ ] Check against the live backend once `Pocketgym-app` `36e6dd3` is confirmed on beige.

## This run (2027-01-01) — Muscle area without the No equipment card
- [x] Signup's Muscle area never shows `without_equipment`, even from an old catalog cache. A saved draft with that value opens as Full Body. The No equipment training place and the forced `plan_type: without_equipment` on generate stay. Flutter only; no APK in this round. Analyze: 6 infos, 0 errors. Tests: 327 passed, 4 skipped. Not tried on a device or the live backend.

## This run (2027-01-01) — Rule 9 first week
- [x] Today's plan day comes from Nest `due_plan_day_id` / `plan_day_id` / `due_day_index`, never from `today.day_index`. Other dates follow the same first-week rules as Nest (`lib/features/home/domain/plan_calendar.dart`). Days before `starts_on` show "Before your plan" and are not missed. The miss question opens only when Nest asks for it. Workout reminders become real phone notifications on workout days. Flutter only; no APK in this round. Analyze: 6 infos, 0 errors. Tests: 320 passed, 4 skipped. Thursday start, Monday start with the miss question, first Saturday and one real reminder with the app closed were checked on the emulator with sample data.
- [ ] Check against the live backend once the first-week Nest code is deployed, and check reminders on an iPhone.

## This run (2027-01-01) — Phone Back works like the app's back button
- [x] The phone's Back (button and swipe) does what the top-left back button does on every screen that has one, through `PocketBackScope` in `PocketNavHeader`. Signup goes one step back, OTP and email login go to Login, exercise screens go to the workout list. Workout, Plan Setup and Settings tabs go to Home; Home closes the app. Open sheets close first. Flutter only; no release APK in this round. Analyze: 6 infos, 0 errors. Tests: 293 passed, 4 skipped. Checked with Android's Back on the emulator with sample data; signup and OTP in tests only.

## This run (2027-01-01) — BMI and empty profile data
- [x] One BMI calculation that shows `–` when weight or height is missing. Profile forms open only after the profile has loaded. kg / lb converts the number. Signup starts with empty weight and height. A missing gender is not shown as Male. Live workout kcal uses the member's weight. Flutter only; no APK in this round. Analyze: 6 infos, 0 errors. Tests: 278 passed, 4 skipped.

## This run (2027-01-01) — Field validation on all forms
- [x] One set of rules in `lib/core/validation/`, used by Login, signup, Settings, the weight popups, workout sets, My Voice and the offer code. Errors show under the field. New mobile numbers start with 6-9; sign-in takes any 10 digits. Minimum age 13. Flutter only; no APK in this round. Analyze: 6 infos, 0 errors. Tests: 268 passed, 4 skipped.
- [ ] Try the forms on a device once the next APK is built.

## This run (2026-12-31) — APK 0.1.28
- [x] Bump to `0.1.28+29`, build the all-ABI and arm64 release APKs for the beige API, check them, install on the emulator, then move the 0.1.27 APKs to the Recycle Bin.
- [x] Built `dist/pocket-member-beige-0.1.28.apk` (all ABIs, emulator and 32-bit phones) and `dist/pocket-member-beige-0.1.28-arm64.apk` (64-bit phones only). Same signing certificate as 0.1.27, beige API URL found in both. The all-ABI file is installed and launched (`versionCode` 29) on `emulator-5554`; login was kept, Home loaded, no crash in the log. No phone was in `adb devices`, so the arm64 file was not run on a device. Analyze and tests were not re-run for this version bump.
- [ ] Live swap check once backend `960062c` is live on beige.

## This run (2026-12-31) — Nest Rule 14 / 15 swap API
- [x] Log, hold and cardio use one Nest swap flow: reason, `GET swap-options`, list, `POST swap`, reload `GET /sessions/today`, then the screen for the new exercise. The row is found by its session-exercise id. Nest messages show as they are.
- [x] Swap and Skip close after the first logged set. Pro and Floor have no Swap. The 3-skip offer follows Nest `offer_swap` only; after it the app calls `redo` and opens the new exercise today.
- [x] Exercise type comes from Nest `plan_block` and `is_hold` before the name. `dontShowAgainIds` stores catalog ids.
- [ ] After backend `30b948c` is confirmed live on beige: APK `0.1.28+29` and live check. Nest is not changed.

## This run (2026-12-31) — Equipment categories and accessories back
- [x] Signup My Equipment lists every catalog category for Home and Gym, usual items first. Accessories are back in signup and Plan Setup, are saved, and count in the totals. Flutter only.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 208 passed, 4 skipped (image renders). Home and Gym were checked in test renders with sample items, not walked on the emulator. Built `dist/pocket-member-beige-0.1.27.apk` (all ABIs) and `dist/pocket-member-beige-0.1.27-arm64.apk` (64-bit phones only), same signing certificate as 0.1.26. The all-ABI file is installed and launched (`versionCode` 28) on `emulator-5554`. The arm64 file was not run on a phone.
- [x] Live check on `emulator-5554` with 0.1.27 (home member): Plan Setup > My Equipment shows ACCESSORIES (24 items) between LEGS and CARDIO, total 99. Photos load; Jump Rope and Wall Ball show the icon because the catalog has no image. Ticking one item gives 1 of 24 and 1 / 99; Discard left the saved list at 0 items. Saving was not tried live. No code change needed.

## This run (2026-12-31) — APK 0.1.26
- [x] Bump to `0.1.26+27`, check that the backend builds, and build the all-ABI and arm64 release APKs for the beige API with the Membership and Custom flow changes.
- [x] Backend `daeca64`: `npm run build` passes, no source changes. `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 206 passed, 4 skipped (image renders). Built `dist/pocket-member-beige-0.1.26.apk` (all ABIs, emulator and 32-bit phones) and `dist/pocket-member-beige-0.1.26-arm64.apk` (64-bit phones only). Same signing certificate as 0.1.25. The all-ABI file is installed and launched (`versionCode` 27) on `emulator-5554`. The arm64 file was not run on a phone. Which backend commit is live on Vercel is not confirmed.

## This run (2026-12-31) — Membership and Custom flow
- [x] Follow the new backend membership rules (`Pocketgym-app` `daeca64`): read `can_renew`, `can_upgrade_to_custom` and `needs_custom_setup`; offer only plans the backend accepts; show Renew only when `can_renew` is true. Every membership page can be left, with Home as the fallback. Plan Setup Custom, the day switch, Custom Use and View offer check the membership first and continue after payment. A Custom setup card shows until a plan is designed. Flutter only.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 206 passed, 4 skipped (image renders). x64 release build (still `0.1.25+26`) installed and launched on `emulator-5554`. The flows were checked in widget tests with a fake API, not with a live member; that the live API sends `can_renew` is not checked.

## This run (2026-12-31) — View offer button
- [x] View offer in Notifications opens the Custom offer page at once, even when the read call is slow or fails. Active Custom members go to Custom plans. Flutter only.

## This run (2026-12-31) — Plan Setup redesign
- [x] Plan Setup, its popups, Health & Safety and My Equipment follow the attached mockups with live data. Signup steps with the same data use the same cards, ticks and header. What is saved and when a new plan is built stay the same. Flutter only.

## This run (2026-12-31) — Plan Ready redesign
- [x] Signup Plan Ready and the new plan screen follow the attached mockup with live plan data. Building and failed states never say ready. The reminder sheet opens from Start my plan. Flutter only.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 126 passed, 3 skipped (image renders). x64 release build (still `0.1.25+26`) installed and launched on `emulator-5554`. The screen was compared with the mockup in a test render with sample plan data, not walked on the emulator; user checks manually.

## This run (2026-12-31) — Home notices only in the bell
- [x] Membership, phone notifications off and Custom Plan tip cards leave Home and show only in the bell's Notifications screen. The bell number and the list use the same data. Popups that need an answer stay. Flutter only.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 108 passed, 2 skipped (image renders). x64 release build (still `0.1.25+26`) installed and launched on `emulator-5554`. Home and the bell were checked in widget tests, not walked on the emulator; user checks manually.

## This run (2026-12-31) — My Equipment redesign
- [x] Signup My Equipment follows the attached mockup with live data. Home list comes from the catalog `home_list` flag. Accessories leave signup and Plan Setup; accessories a member already saved are kept. The Add more equipment screen and route are removed. Flutter only.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 96 passed, 2 skipped (image renders, run only with `--update-goldens`). x64 release build (still `0.1.25+26`) installed on `emulator-5554`. The home screen was compared with the mockup in a test render without live photos, not walked on the emulator; user checks manually.

## This run (2026-12-31) — APK 0.1.25
- [x] Bumped to `0.1.25+26`. Built `dist/pocket-member-beige-0.1.25.apk` (all ABIs, emulator and 32-bit phones) and `dist/pocket-member-beige-0.1.25-arm64.apk` (64-bit phones only). Same signing certificate as 0.1.24. Installed and launched `0.1.25` (`versionCode` 26) on `emulator-5554`. No phone was in `adb devices`, so the arm64 APK was not run on a device. Screens were not walked; user checks manually.

## This run (2026-12-31) — Exercise rest 120 s
- [x] Exercise rest default and maximum go from 90 s to 120 s to match the API. A saved 90 is read as 120; shorter saved values stay. Set rest stays 60 s. Flutter only.

## This run (2026-12-31) — Settings address row
- [x] A long address or name must not squeeze the row title in Settings. Address goes below its title; the right side gets a width limit. Flutter only.

## This run (2026-12-31) — Upgrade or change plan UI
- [x] Match Upgrade or change plan to the mockup: Guided / Custom switch, duration cards with live savings, offer code row, fixed pay bar. Flutter only.
- [x] Offer code: the price always matches the selected plan, and only an applied code goes to payment.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 72 passed, 1 skipped (image render, runs only with `--update-goldens`). x64 release build (still `0.1.24+25`) installed and launched on `emulator-5554`. The screen was compared with the mockup in a test render, not walked on the emulator; user checks manually.

## This run (2026-12-31) — Signup feedback fixes
- [x] Height in ft / in: keep height in cm everywhere, fix BMI and the saved height in signup and Settings My Body.
- [x] Add more equipment: one Equipment / Accessories filter row that works. No Cardio tab here.
- [x] Date of birth: focus must not return to the name field. Bring Gender into view.
- [x] Address: dependent Country, State, City dropdowns in signup and Settings, from bundled data. Flutter only.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 61 passed. x64 release build (still `0.1.24+25`) installed and launched on `emulator-5554`. Screens were not walked on the emulator; user checks manually.

## This run (2026-12-31) — Remove Skip email
- [x] Remove the Skip email button from signup step 4 of 15, About you. Keep the email field and the rest of the screen. Flutter only.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 47 passed. Built an x64 release APK (version kept at `0.1.24+25`), installed and launched it on `emulator-5554`. The About you screen was not walked; user checks manually. The `dist/` 0.1.24 APKs were built before this change and still show Skip email. Build needs `GRADLE_USER_HOME=D:\gradle-home`.

## This run (2026-12-30) — APK 0.1.24
- [x] Bumped to `0.1.24+25`. Built `dist/pocket-member-beige-0.1.24.apk` (fat, emulator) and `dist/pocket-member-beige-0.1.24-arm64.apk` (phone). Installed and launched `0.1.24` (`versionCode` 25) on `emulator-5554`. Phone was not in `adb devices`, so the arm64 APK was not installed on mobile. Screens were not walked; user checks manually.

## This run (2026-12-30) — Five screen UI match
- [x] Match Home, Workout, Active workout, Rest and Exercise Guide to the mockups: gradients, shadows, square header buttons, chips, calendar cells, set rows and bottom panels. Live data, actions and rest rules stay. No Swap on the list, no Rest timer Start card, bottom bar keeps Plan Setup.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 47 passed. Emulator walk skipped; user will check the five screens manually.

## This run (2026-12-30) — Exercise Guide mockup UI
- [x] Restyle Exercise Guide to the attached mockup using live how-to and muscle data. Add the favourite heart. Hide bottom tabs. Keep Back and Back to exercise. Do not copy mockup sample names, muscles, Bodyweight, or Beginner.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 45 passed. Emulator walk skipped; user will check Exercise Guide manually.

## This run (2026-12-30) — Rest mockup UI
- [x] Restyle the Rest screen to the attached mockup using live remaining and total seconds. Back returns to the Workout list. Keep -15s, Pause / Resume, +15s, Skip rest, 90 s exercise rest, and the 60 s set-rest popup. Do not copy mockup 1:25 or 2:00. Do not add a speaker icon.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 45 passed. Emulator walk skipped; user will check the Rest screen manually.

## This run (2026-12-30) — Workout mockup UI
- [x] Restyle the Workout tab to the attached mockup using live Workout data only. Filter chips filter the list. Keep Start, How to, session open, favourite, Exit, Renew, and Generate plan. Swap stays on the log screen. Bottom bar stays Home, Workout, Plan Setup, Settings. Do not copy mockup sample names, minutes, kcal, or equipment.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 45 passed. Emulator walk skipped; user will check the Workout tab manually.

## This run (2026-12-30) — Active workout mockup UI
- [x] Restyle the active log screen to the attached mockup using live exercise and session data only. Keep Done, Swap, Skip, Next exercise, How to, add/remove set, 60 s set-rest popup, and 90 s exercise rest. Do not copy mockup sample names, kcal, or the 08:15 clock.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 45 passed. Emulator walk skipped; user will check the log screen manually.

## This run (2026-12-30) — Home mockup UI
- [x] Restyle Home to the attached mockup using live Home data only. Keep Start workout, View full week, Renew, notifications, Help, Muscle focus, Calendar, and day detail. Bottom bar stays Home, Workout, Plan Setup, Settings. Do not copy mockup sample names, minutes, or kcal.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 45 passed. Emulator walk skipped; user will check Home manually.

## This run (2026-12-30) — Reference UI layout
- [x] Match Home, Workout list, log, rest, how-to, and bottom bar to the five reference screens. Keep live data, current actions, 60 s set rest, 90 s exercise rest, and bottom-bar labels Home, Workout, Plan Setup, Settings. Do not add mockup-only kcal extras, 2:00 rest, or extra filters.
- [x] `flutter analyze --no-pub`: 7 pre-existing infos, 0 errors. `flutter test --no-pub`: 45 passed. Debug run on `emulator-5554` showed Home hero with minutes ring, Workout cards, log sets, rest `-15s` / Pause / `+15s`, how-to muscle bars, and the floating bottom bar.

## This run (2026-12-30) — APK 0.1.23
- [x] Bumped to `0.1.23+24`. Built `dist/pocket-member-beige-0.1.23.apk` (fat, emulator) and `dist/pocket-member-beige-0.1.23-arm64.apk` (phone). Installed and launched `0.1.23` (`versionCode` 24) on `emulator-5554`. Phone was not in `adb devices`, so the arm64 APK was not installed on mobile.

## This run (2026-12-30) — Bug fixes and UI restyle
- [x] Living map: DOB uses a calendar picker on signup and Settings. OTP boxes accept typing, paste, and backspace. Skip set rest stays on the same exercise. Skip exercise rest and skip exercise open the next pending exercise, or summary if none remain. Swap uses the session-exercise UUID. Restyle the whole app to the reference visual language. Keep current data and the existing bottom bar.
- [x] `flutter analyze --no-pub`: 7 infos, 0 errors. `flutter test --no-pub`: 45 passed. Emulator `emulator-5554` debug build: OTP typed `12`, backspace left `1`, then `123456` enabled Verify. Settings DOB opened the January 1995 calendar. Skip set rest stayed on Smith Machine Hip Thrust. Skip exercise rest opened Air Squat - Hand behind the head. Skip exercise opened Split Squat Front Foot Elevated. Bottom bar stayed Home, Workout, Plan Setup, Settings.
- Live swap: session rows carry session-exercise UUIDs distinct from catalog ids. `GET /api/sessions/:id/exercises/:sessionExerciseId/swap-options` without a token returns 401 `Missing Bearer token`. Home member `4561237891` with only Flat Bench got an empty replacement list. Gym member `4561237892` listed replacements. `POST .../swap` with `reason: busy` replaced Back Leg Swing On the Crossover Machine & Flat Bench with Dumbbell Curtsy Lunge, and emulator Swap replaced Power Squat Machine with Dumbbell Box Step Up. Nest was not changed.
- Out of this round: bottom-bar redesign, mockup-only stats, Partner gym, Superadmin, FCM.

## This run (2026-12-30) — APK 0.1.22
- [x] Bumped to `0.1.22+23`. Built `dist/pocket-member-beige-0.1.22.apk` (fat, emulator) and `dist/pocket-member-beige-0.1.22-arm64.apk` (phone). Installed and launched `0.1.22` on `emulator-5554`. Phone was not in `adb devices`, so the arm64 APK was not installed on mobile. Removed `0.1.21` APKs from `dist/`.
- Out of this round: Pocketgym-app, beige deploy, Partner gym, Superadmin, FCM.

## This run (2026-12-30) — Plan save errors
- [x] Debug signup `Plan was not saved` and Plan Setup `Failed to load plan days: statement timeout` with runtime logs. No speculative fix until logs confirm the failing endpoint.
- [x] Logs confirmed `POST /plans/generate` 503 `Failed to load plan days: canceling statement due to statement timeout`. Live DB has 291750 `workout_plan_exercises` rows and no `day_id` index, so plan-day loads seq-scan. Added `day_id` indexes on the live database. Nest `GET /plans/active` now loads days, muscles, and exercises separately. Vercel production deploy was blocked because the commit author is not matched to the Vercel account. Live beige `POST /plans/generate` returned 201 after the indexes.
- Out of this round: Flutter workout flow, Partner gym, Superadmin, FCM.

## This run (2026-12-30) — APK 0.1.21
- [x] Bumped to `0.1.21+22`. Built `dist/pocket-member-beige-0.1.21.apk` (fat, emulator) and `dist/pocket-member-beige-0.1.21-arm64.apk` (phone). Installed and launched `0.1.21` on `emulator-5554`. Phone was not in `adb devices`, so the arm64 APK was not installed on mobile.
- Out of this round: Pocketgym-app, beige deploy, Partner gym, Superadmin, FCM.

## This run (2026-12-30) — Workout flow fixes
- [x] Living map: W01 Start/resume lands on the list. Remaining rows open log/hold/cardio/Pro in any order. Back returns to the list. Exit or system back asks Pause or End. W03/W03b use a 60 s set-rest popup. After an exercise, `/app/workout-rest` is 90 s unless `rest_after_sec` is 0. List cards show Done / Skipped / Remaining / Not done and a favourite heart except cardio. Weighted sets prefill `default_weight_kg` or 5 kg. Cardio and Pro Skip/log update the session row.
- [x] Parse Nest `outcome`, `rest_set_sec`, `rest_after_sec`, `default_weight_kg`, and `set_logs`. Hydrate start, resume, and restart from `GET /sessions/today`.
- [x] `flutter analyze --no-pub`: 7 infos, 0 errors. `flutter test --no-pub`: 41 passed. Emulator `emulator-5554` launched the debug build. Today’s session was already finished, so Start was hidden and checks 1–8 and 10–11 could not be walked live. Finished list showed Not done, hearts on strength/stretch rows, and no heart on Bicycle Machine. Day focus Back + Triceps + Forearms; stretch names Cat Cow Pose, Against Wall Chest Stretch, Chest Muscles Stretch, Chest & Back Muscles Stretch.
- Out of this round: Pocketgym-app, new endpoints, client stretch picking, Partner gym, Superadmin, FCM.

## This run (2026-12-29) — Plan Setup save-revert
- [x] Living map: P07 generate reads fresh profile and equipment. P01 derives saved place from the latest profile and asks once before writing. P09 keep-plan save confirms. T02 saves `address_line`.
- [x] Plan-ready generate no longer writes cached gym place or equipment back. My Equipment refreshes the dashboard after save. Prefs load failure stops generate. Signup saves injuries and medical problems. Missed-day rebuild sends `{}`. Sign-out clears member caches.
- [x] `flutter analyze --no-pub`: 7 infos, 0 errors. `flutter test --no-pub`: 36 passed. Emulator walk: gym→home save stayed Home with equipment after restart; home→gym Plan Setup save restored At a Gym; saved lists stayed place-specific; Keep my plan returned to Plan Setup; Plan Setup cancel left Home; offline save showed a connection error and kept the Pro edit; outdoor walk / run stayed off after reopen; Address reopened without duplicating the line. Signup, missed-day rebuild, and second-member sign-in were not walked on this emulator.
- Out of this round: Pocketgym-app, beige deploy, Workout tab UI, Partner gym, Superadmin, FCM.

## This run (2026-12-29) — Workout tab UI ease
- [x] Living map: W01 rows are numbered and tappable to How to. Helper under Start. Week days open day detail. Finished rows also open How to. How to back from W01 returns to Workout.
- [x] `flutter analyze --no-pub` on the touched Dart files: no issues. Emulator walk on `emulator-5554`: Workout finished list with skipped labels and chevrons, finished row → How to → back to Workout, week day We 30 → Day 3 detail. Start workout stayed hidden because today’s session is already finished.
- Out of this round: backend, catalog seed, image upload, Home, Plan Setup, log/set UI, Start flow sheets, Partner gym, Superadmin, FCM.

## This run (2026-12-28) — How-to, Goal Wise copy, Workout Tab, Screen Flow
- [x] Living map: W13 lists How to do it, Breathing, Common mistakes, Safety. Cardio and Pro get How to ›. Rule 24 tip, H06 Custom notice, Intermediate/Advanced signup link. Simple P01 and finished W01 stay.
- [x] Seed Excel v3 how-to onto `exercises.how_to` / `breathing` / `common_mistakes` / `safety`. Nest returns the 4 texts. 795/795 Excel rows matched. Four live rows have no Excel text: Incline Dumbbell Lateral Raise, Hanging Knee Raise, Machine Supported Pull Ups Overhead Grip, Seated Cable Crunch.
- [x] Goal Wise 7 copy: Rule 19 weight suggestion, Beginner cardio tip, Fat Loss cardio-off, Pro-off, Also works, outdoor locked copy.
- [x] Workout Tab Screens 7: Day chip, stretch seconds, W02 buttons, muscle list, photo row, W05 helper, W07 machine picker, W11 return flow, W13 60/30/10 legend, W15 kept-plan lines.
- [x] Screen Flow / Mobile Screens: H07 permission, H06 Renew / View offer, Log out confirm, S19 Welcome back, S20 Verify and sign in, T20 Payment history, H05 Renew banner.
- [x] Nest `npm run build` PASS. `flutter analyze --no-pub`: 7 infos, 0 errors. APK `0.1.20+21` `dist/pocket-member-beige-0.1.20.apk` (emulator fat) and `dist/pocket-member-beige-0.1.20-arm64.apk`. Emulator walk: simple YOUR PLAN, Workout Day chip + week strip + finished banner, Home Custom tip, Log out confirm, Welcome back Mobile | Email, public Help, Membership Payment history (`No payments yet.` — beige membership still has no `invoices` until deploy). Live catalog already returns 795 how-to rows. Custom Plan notice waits on beige Nest deploy. Simple Plan Setup and finished Workout stay.
- Out of this round: Partner gym, Superadmin panel, FCM send, live merchant charge.

## This run (2026-12-28) — Simple Plan Setup and finished Workout
- [x] Living map: P01 is the simple YOUR PLAN list + chips, Fat Loss helper, **Save changes**. W01 has the week strip, finished banner, skipped/done labels, and the next-day Plan Setup note.
- [x] Plan Setup matches the 28 Dec screenshots: level strip, chips, YOUR PLAN rows, Cardio/Pro toggles, **Save changes**. Fat Loss locks Muscle to Full Body. Custom stays reachable from Plan type.
- [x] Workout after finish hides Start, shows `Today's workout finished ✓`, skipped/done rows, and `Plan Setup changes made now start from your next workout day.`
- [x] Nest keeps today’s finished session after Plan Setup generate. `can_start` stays false. The new plan starts on the next workout day.
- [x] Nest `npm run build` PASS. `flutter analyze --no-pub` on touched Dart files: no issues. Beige deploy `dpl_EvqB2uuqKmh16grWQFA6yk8vmp8X`. APK `0.1.19+20` `dist/pocket-member-beige-0.1.19.apk` (emulator fat `dist/pocket-member-beige-0.1.19-emulator.apk`).
- [x] Emulator walk on APK `0.1.19`: simple Plan Setup, Fat Loss Full Body lock, Save changes, finished Workout banner, skipped rows, next-day footer. Fat Loss / gym / Guided / Full Body / 30 min: Day 2 has equipment + stretches. Save changes kept today’s finished list.
- [x] Demo restored to Stay Fit / gym / Guided / Full Body.
- Out of this round: Partner gym, Superadmin panel, FCM / local device alarms, live merchant charge.

## This run (2026-12-28) — PDF `_6` pack
- [x] Living map follows `_6`. S11 / Plan Setup copy is **Muscle area**. Rule 24 sheet is `Go back to your [area] plan?` with **Yes** / **Choose another area**; follow-up title **Muscle area**.
- [x] Swap is a member pick list. Nest `GET .../swap-options` returns Rule 22 order with the algorithm pick first. `POST .../swap` refuses an id that is not on the list: `That exercise is not in the allowed list for this swap.`
- [x] Seed dropped `Dumbell Bench Press`. Live `review_ok` library is **797** rows (no 795-row workbook was in the repo). Demo Stay Fit / gym / Guided / Full Body rebuilt after seed.
- [x] Skip asks `Are you sure you want to skip this exercise?` then the half-skip sheet. Redo is available while the session is open. A finished workout is not repeated that day.
- [x] Reminders On/Off writes Nest `reminders_on`. Home bell opens H06. H07 shows `Phone notifications are off · Turn on`. No FCM this round.
- [x] S19b verified-email OTP, S05/T02 country (India default), and purge after the 30-day deletion wait. Login after purge: `Your account has been deleted.`
- [x] Nest `npm run build` PASS. `test:swap-options` 3/3. `flutter analyze --no-pub` on touched Dart files: 4 infos. Beige deploy `dpl_2knr8PgL2ewKQHZr7PUwt8BSEAkz`. APK `0.1.18+19` `dist/pocket-member-beige-0.1.18.apk` (emulator fat `dist/pocket-member-beige-0.1.18-emulator.apk`).
- [x] Emulator walk on APK `0.1.18`: H07 banner, H06 list, Start blocked after a finished workout, Muscle area picker, Rule 24 Choose another area, T02 Country India, skip confirm, Redo on pause, W04 swap list with Plan pick first, S19b email OTP `demo.pocket@example.com`. Nest refuse path returned the allowed-list message.
- [x] Demo restored to Stay Fit / gym / Guided / Full Body. Temporary walk email cleared.
- Out of this round: Partner gym, Superadmin panel, FCM / local device alarms, live merchant charge.

## This run (2026-12-28) — CTA speed, top notices, consent copy
- [x] Primary and ghost CTAs lock on the first tap and show busy. Home **Start workout** runs the same start path as Workout and opens the log after Nest start.
- [x] Start skips a full dashboard refresh when today/plan are already in memory. Nest `POST /sessions/start` returns the inserted session rows without extra catalog reloads. Pause opens **Workout paused** on the first tap; Nest pause runs after the screen is visible.
- [x] Member errors and notices use a top banner. S02 keeps the 3-day activity line, drops the extra No-tick helper, and keeps Continue disabled until the tick.
- [x] `flutter analyze --no-pub` on touched Dart files: no issues. Nest `npm run build` PASS. Beige deploy `dpl_6XDHijAVxh2j4crtnuskwURYTXmp`. APK `0.1.17+18` `dist/pocket-member-beige-0.1.17.apk`.
- [x] Emulator walk on APK `0.1.17`: Home Start one tap to log, Pause one tap to **Workout paused**, empty Name Save shows top `Enter your name.`, S02 3-day line with Continue disabled until tick, Legal 3-day line.
- [x] Demo restored to Stay Fit / gym / Guided / Full Body.
- Out of this round: live merchant charge, Partner gym, Superadmin REBUILD, FCM.

## This run (2026-12-28) — Final client delivery `_4` + Rule 32
- [x] Consent copy now includes the 3-day activity line. `legal.consent.version` is `2026-12-28`, so S18 re-ticks.
- [x] Rule 32: 8 Guided/Custom plans, trial at signup, T20–T25, sandbox store/UPI/card pay, GST invoice, offer code `POCKET10`. Custom generate and P03 Use need Custom membership. P22 Upgrade opens T21. H05 uses `Your plan renews / ends on [date]`. W15 Renew opens T21.
- [x] Beige deploy `dpl_HSPb6V2fufbK4wkns954MeQmqaRD`. Matrix **21 / 0**. Parity **9 / 0**. `launch-gap-qa.cjs` **29 / 29**. APK `0.1.16+17` `dist/pocket-member-beige-0.1.16.apk`.
- [x] Emulator walk on APK `0.1.16`: S18 3-day consent, H05 `Your plan ends on 2027-01-04.`, T25 trial, T20, T21 eight prices, T22 UPI ₹299, T23 GST invoice `PG-20261228-67BAD6D8`, T24 auto-renew off, P22 → T21 Custom Monthly, Custom Use → T21, W15 Renew → T21.
- [x] Demo restored to Stay Fit / gym / Guided / Full Body. Guided trial left on so Start still works.
- Out of this round: live merchant charge, Partner gym, Superadmin REBUILD, FCM.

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
