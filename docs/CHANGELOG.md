# CHANGELOG

## 2027-01-01 — Customise exercise slider
- **What:** Log, hold, cardio, Pro and Floor screens have one Customise exercise button instead of Remove set, Add set, Swap and Skip. Its slider has Discard / Done, Swap, the set count and Skip, each shown only when the Nest row flag allows it; the button hides when nothing is allowed. The count starts at `planned_sets`, never goes below `sets_min` or the sets already done, and is saved on Done. Skip always asks first; the half-skip warning comes only from Nest `HALF_SKIP_WARNING`, and only then is `confirm_half: true` sent. Without the flags (older server) the app uses its own rules.
- **Fixed:** A changed set count was lost when the workout was loaded again. Cardio and Pro did not scroll, so their bottom buttons were out of reach on small phones.
- **Why:** Client request, for the new Nest customise flags (`Pocketgym-app` `36e6dd3`).
- **Risk:** Medium. Touches every exercise screen. Cardio and Pro skips can now show the half-skip warning too. Nest marks an exercise done on its first logged set, so one left halfway can show as done after the app is reopened; this was already so. Checked on the emulator with sample data, not on a real phone or the live backend. Not in a `dist` APK yet.

## 2027-01-01 — Muscle area without the No equipment card
- **What:** Signup's Muscle area never shows the No equipment card (`without_equipment`), even when an old catalog cache still sends it. Members who train without equipment see Full Body only. An unfinished signup saved with the old choice opens as Full Body. The No equipment card on Where do you train? stays.
- **Why:** Client request. Nest `GET /catalog/options` no longer lists it in `plan_types`.
- **Risk:** Low. Generate is unchanged and still sends `plan_type: without_equipment` when the place is none or there is no strength equipment. Checked in tests only, not on a device or the live backend. Not in an APK yet.

## 2027-01-01 — Rule 9 first week and real workout reminders
- **What:** Today's workout comes from Nest `due_plan_day_id` / `plan_day_id` / `due_day_index`, never from `today.day_index`. Home, Workout, the week strip, day detail, week plan, both calendars and Plan Ready follow the same first-week dates as Nest (`plan_calendar.dart`): Day 1 on the start day, no workout on the first Sunday, normal weeks from Monday. Days before `starts_on` show "Before your plan" and are not counted as rest or missed. Without the new fields the app uses the normal weekly calendar.
- **Reminders:** Workout reminders are now real phone notifications, planned 14 days ahead on workout days only and cleared on logout. On / Off and the usual time are saved in Nest member settings. New packages `flutter_local_notifications` and `timezone`; Android now compiles with SDK 37.
- **Fixed:** The miss question could open from an old saved answer; now it opens only when Nest sends `missed_day_index` outside the first week. Opening a day from the plan list showed another date's stats. Sunday showed Off in reminder settings when nothing was saved.
- **Why:** Client request, for the new backend first-week rule.
- **Risk:** Medium. Touches every screen that shows plan days. Needs the first-week Nest code live on beige, which is not confirmed. Android can show a reminder up to about an hour late, because exact alarms need an extra permission. Reminders stop after 14 days if the app is not opened. Checked on the emulator with sample data; not on a real phone, an iPhone or the live backend. Not in a `dist` APK yet.

## 2027-01-01 — Phone Back works like the app's back button
- **What:** The phone's Back (button and swipe) runs the same action as the top-left back button on every screen that has one (`PocketBackScope`, used by `PocketNavHeader`). Signup goes one step back and keeps the answers, its first step and OTP go to Login, and exercise screens go to the workout list. The Email tab on Login goes to the Mobile tab. Workout, Plan Setup and Settings tabs go to Home; Home closes the app. An open sheet closes first.
- **Fixed:** Back closed the app from signup, OTP, the tabs and pages with nothing below them.
- **Why:** Client request.
- **Risk:** Medium. Touches Back on every screen. Screens without a back button (Workout done, Workout paused, weight check, rating, plan building in signup) are unchanged. Tabs, My Body, Name, My Equipment, an exercise screen and the Exit workout sheet were checked with Android's Back on the emulator using sample data; Login was checked in the real app. Signup, OTP and the unsaved My Equipment sheet were checked in tests only. Not in a `dist` APK yet.

## 2027-01-01 — BMI and empty profile data
- **What:** Signup and My Body share one BMI calculation, which shows `–` when weight or height is missing or impossible. My Body, Name, Address, Date of birth, Gender and Email open only after the profile has loaded, with a loader, or an error and Retry. Switching kg / lb converts the typed number. Signup starts with empty weight and height instead of 70 / 170. Live workout kcal uses the member's weight, or 70 kg when there is none; kcal sent by the server still wins.
- **Fixed:** Forms opened before the profile loaded stayed empty. A missing gender was shown as Male; it now shows `—` in Settings and must be chosen before saving.
- **Why:** Client request.
- **Risk:** Medium. Touches signup, six Settings forms and the live kcal number. Signup drafts saved earlier keep their 70 / 170. Signup still starts with Male selected. Not in an APK yet and not tried on a device.

## 2027-01-01 — Field validation on all forms
- **What:** One set of rules (`lib/core/validation/`) for Login, email login, signup, both guardian sheets, Settings (Name, Address, Date of birth, My Body, Email, Change mobile, Delete account), the three body-weight forms, workout sets, My Voice and the offer code. Errors show in red at the field, all together on the first press, and the form scrolls to the first one. Fields block characters they can't use. New mobile numbers must start with 6-9; sign-in still takes any 10 digits. Minimum age 13. Postal codes follow the country.
- **Changed flow:** Change mobile and Email show the OTP boxes only after the code is sent, and a changed number or email needs a new code. Delete account stops with a message if the OTP can't be sent. Name, Date of birth, Gender, My Body and the weight forms stay open with a message when saving fails. Signup checks every step again before it submits and returns to the first bad one.
- **Fixed:** Cleared weight or height in signup silently kept the old value. My Body showed kg with an `lb` label, so each save divided the weight by 2.2 again. Typing `12.5` in a workout set lost the decimal point. An empty or bad weight in the popups closed them without saving. An address over 240 characters was cut silently.
- **Why:** Client request.
- **Risk:** Medium. Touches every form. Members under 13 or with an older address that breaks a rule must correct it the next time they edit that form. Not in an APK yet and not tried on a device. Known, not changed: a planned range such as `10-12` left as it is gets logged as 0 reps.

## 2026-12-31 — APK 0.1.28
- **What:** Release APK `0.1.28+29` with the Nest Rule 14 / 15 swap and skip changes below, pointed at beige `https://pocketgym-app-beige.vercel.app/api`.
- **Why:** The 0.1.27 APKs were built before these changes.
- **Risk:** Medium, from the swap changes: swap has not been tried against the live backend with this APK. Signed with the debug key, so for direct sharing only. The arm64 file has no 32-bit app code; 32-bit phones need the all-ABI file. On the emulator the first launch after install stayed white or loading for about 40 s before Home; this was not compared with 0.1.27.

## 2026-12-31 — Nest Rule 14 / 15 swap API
- **What:** Log, hold and cardio share one Nest swap flow (`workout_swap_flow.dart`): reason, Nest list, swap, reload, then the log, hold or cardio screen for the new exercise. Cardio no longer uses the local machine picker. Swap and Skip close after the first logged set; Pro and Floor show no Swap. Refused and empty swaps show the Nest message. The 3-skip offer opens only when Nest returns `offer_swap: true` for Equipment or Core, and an accepted offer opens the new exercise today. Exercise type comes from Nest `plan_block` and `is_hold` before the name.
- **Fixed:** The hold screen used each value in `hold_set_seconds` as a list position, which fails for values like 45. Its first timer started at 28 s instead of the target. A missing session-exercise id could fall back to another row. `dontShowAgainIds` stored session-exercise ids, was written before the swap succeeded, and loaded whole rows as text.
- **Why:** New backend swap rules (`Pocketgym-app` `30b948c`).
- **Risk:** Medium. Touches the main workout screens. Needs `30b948c` live on beige, which is not confirmed. No APK yet. After a hold to reps swap, `30b948c` can keep the hold form, so the log screen can show 1 rep. The fix is in `Pocketgym-app` `chooseSwapForm` and works once that is deployed; some swapped workouts then get slightly longer.

## 2026-12-31 — Equipment categories and accessories back, APK 0.1.27
- **What:** Signup My Equipment lists all 11 non-cardio categories (90 items) for both Home and Gym. Usual items come first and the rest sit behind "+ N more"; at home, categories without usual home items start closed. Accessories are back in signup and in Plan Setup > My Equipment, are saved at the end of signup, and count in every total. Labels are now HOME EQUIPMENT and ALL EQUIPMENT. Release APK `0.1.27+28`, pointed at beige `https://pocketgym-app-beige.vercel.app/api`.
- **Why:** Client request. Home showed only the 10 `home_list` items, and accessories had been removed earlier the same day.
- **Data:** No accessory is ticked for the member. Olympic Plate stays locked at a gym. Accessories saved earlier are visible again and can be removed.
- **Risk:** Low to medium. Changes which equipment a new signup can save, so plans can use more exercises. Accessories alone still give the without-equipment plan. The APK is signed with the debug key, so for direct sharing only. Nest and Pocketgym-app are unchanged.

## 2026-12-31 — APK 0.1.26
- **What:** Release APK `0.1.26+27` with the Plan Setup, My Equipment, Plan Ready, bell notices, View offer and Membership and Custom flow changes below, pointed at beige `https://pocketgym-app-beige.vercel.app/api`.
- **Why:** The 0.1.25 APKs were built before these changes.
- **Risk:** Low. Signed with the debug key, so for direct sharing only. The arm64 file has no 32-bit app code; 32-bit phones need the all-ABI file. Renew needs backend `daeca64` on the live server, which is not confirmed.

## 2026-12-31 — Membership and Custom flow
- **What:** Membership, Payment, Payment done, Change plan, Trial, Auto-renew and Plan ended can always be left, with Home as the fallback, and have Back to Home. After a Custom payment the member continues where they were: Plan Setup Custom, the chosen 3/4/6/7 days, Use this plan or View offer. An active Custom member is not sent to payment again. Set up Custom Plan shows on Membership, Plan Setup and Your Custom plans while `needs_custom_setup` is true, also after an app restart. Renew shows only when `can_renew` is true. Change plan lists only plans the backend accepts. Backend 400 messages are shown as they are.
- **Changed notice:** The app-made renewal notice now starts at 7 days left instead of 15, and is unread again at 3.
- **Why:** New backend purchase rules (`Pocketgym-app` `daeca64`), and members could get stuck on Membership after paying.
- **Risk:** Medium. Touches every purchase path. Needs a backend that sends `can_renew`; without it the app never offers Renew. Payment is still the existing test checkout. Workout, rest, skip, swap and pause are unchanged. Flutter only.

## 2026-12-31 — View offer button
- **What:** View offer in Notifications opens Upgrade or change plan with Custom selected. Members with an active Custom membership see Open Custom plans instead. Notices show a press effect.
- **Why:** The app waited for the read call before opening a page, so a failed call opened nothing and a slow one looked dead. When it worked, it opened Plan Setup, which shows no offer. Renew had the same wait and is fixed too.
- **Risk:** low. When the read call fails, the notice stays unread and the next tap tries again. Flutter only.

## 2026-12-31 — Plan Setup redesign
- **What:** Plan Setup has a level card, icon rows and session add-ons. Equipment is one sheet: edit the list or pick a place, then Apply selection. Injuries and medical problems use tick sheets with Clear and Done (N). My Equipment shares its group cards with signup and shows the picked count in the header and on Save. Every signup step has the same header; training place, goal, muscle area, session time and health use the same cards and ticks. Every bottom sheet has a grab handle and scrolls when it is taller than the screen. The tab is now called Plan. Health & Safety and My Equipment no longer show the bottom tabs.
- **Fixed:** the equipment count on Plan Setup leaves out hidden accessories, so it matches My Equipment. Choosing another number of days no longer moves the page or adds blank space. The hard-coded exercise bike is gone; the live catalog has it.
- **Why:** match the attached mockups and keep the UI the same wherever the same data shows. Saved values and the rules for building a new plan did not change. Flutter only.
- **Risk:** low to medium. Sheets, option cards and tick rows are shared, so Workout, Home and Settings popups look slightly different too.

## 2026-12-31 - Plan Ready redesign
- **What:** Signup Plan Ready and the new plan screen from Plan Setup share one design from the attached mockup. Goal, level, split, minutes, each day's muscles, rest days and the first workout day come from the saved plan. Building and failed states have their own screens, so "ready" shows only after the plan is loaded. In signup, Try again after a failed load does not generate a second plan. The reminder question opens from Start my plan or Edit preferences instead of on its own, and closing it stays on the screen.
- **Why:** Client design. The old signup screen said "Your plan is ready!" while the plan was still building or had failed.
- **Differences from the mockup:** Rows show the real muscle names. The first tile says "Set & rest timers", because the app has no guided warm-up. FIRST sits beside the weekday so long names fit.
- **Risk:** Medium. Changes the last signup step. Plan generation, Nest and Pocketgym-app are unchanged.

## 2026-12-31 - Home notices only in the bell
- **What:** The membership, phone notifications off and Custom Plan tip cards are gone from Home and show only in the bell's Notifications screen. The app adds the plan ending notice from 15 days left (unread again at 7 and 3), the plan ended notice when the backend row is missing, and the phone notifications notice with **Turn on**. The bell number counts the same list, so it goes down after reading. Auto-renew members see "Your plan renews on" without Renew.
- **Why:** Client wants notifications only inside the bell.
- **Data:** Read status of app-made notices is kept on the phone, so it resets after a reinstall or on another phone.
- **Risk:** Low to medium. Members see plan ending notices only as a bell number; the Home button still says Renew after the plan ends. Nest and Pocketgym-app are unchanged.

## 2026-12-31 - My Equipment redesign
- **What:** Signup My Equipment follows the attached mockup: "N added" pill, progress label, navy card with a picked ring, group cards with counts, photo tiles, Clear all and a fixed Next bar. Home shows the catalog `home_list` items. Gym uses the same design, with machine groups closed until tapped. Accessories are gone from signup, Plan Setup > My Equipment and the Accessories tab on Exercises changed. The Add more equipment screen and route are removed.
- **Why:** Client design, and accessories are no longer wanted.
- **Data:** Accessories a member already saved are hidden but saved again unchanged. New signups save no accessories, except gym-fixed ones (Olympic Plate) at a gym.
- **Risk:** Medium. Changes which equipment a new signup saves. Nest and Pocketgym-app are unchanged. The backend rule id `cardio__bicycle` does not match the catalog, so the bicycle is not pre-ticked at a gym.

## 2026-12-31 - APK 0.1.25
- **What:** Release APK `0.1.25+26` with all 2026-12-31 changes below, pointed at beige `https://pocketgym-app-beige.vercel.app/api`.
- **Why:** The 0.1.24 APKs were built before these changes.
- **Risk:** Low. Signed with the debug key, so for direct sharing only. The arm64 file has no 32-bit app code; 32-bit phones need the all-ABI file.

## 2026-12-31 - Exercise rest back to 120 s
- **What:** Exercise rest default and maximum are 120 s, so `rest_after_sec: 120` is no longer cut to 90. A saved `exercise_rest_seconds` of 90 is read as 120; shorter saved values stay. `0` still skips the Rest screen. Set rest stays 60 s.
- **Why:** The API returns 120 s between main exercises again and the app capped it at 90.
- **Risk:** Low. Constants and one preference read. If the API still sends 90, the app shows 90.

## 2026-12-31 - Settings: long address no longer breaks the row
- **What:** The address shows below its title, up to two lines. In every Settings row the right side takes at most 45% of the width, on one line with "...", and the arrow is always visible.
- **Why:** On narrow phones a long address or name squeezed the row title to one letter per line.
- **Risk:** Low. Layout only. Very long names are cut in the list; tap the row to see the full value.

## 2026-12-31 — Upgrade or change plan UI
- **What:** The screen now follows the attached mockup: Guided / Custom switch in the navy card, duration cards, offer code row and a fixed pay bar. Per-month price, crossed-out price and save % are worked out from live plan prices. Yearly is selected first, except for a running paid plan, which starts on the current plan. The total shows the offer price after Apply. Changing the plan or code drops the offer, and only an applied code goes to payment. A running paid plan that is not renewing is told offers do not apply. A failed load has Retry.
- **Why:** The screen did not match the new reference, and typed codes went to payment without being applied.
- **Risk:** low — Flutter only. Prices, payment routes, Nest and Pocketgym-app are unchanged.

## 2026-12-31 — Signup feedback fixes
- **What:** Height is kept in cm everywhere, so BMI and the saved height are right in ft / in, in signup and Settings My Body. Heights outside 80 to 250 cm are rejected. Add more equipment has one Equipment / Accessories row that filters the list; search covers both. Closing the date of birth picker no longer returns focus to the name field, and Gender scrolls into view. Address in signup and Settings has Country, State and City dropdowns that depend on each other, with search and a typed name when it is not in the list. Settings now requires and saves the state.
- **Why:** Client feedback. Feet mode sent about 5182 cm for a 170 cm member and showed BMI 0.0.
- **Data:** State and city lists for 15 countries come from Countries States Cities Database v3.0 (ODbL), see `assets/places/NOTICE.txt`. Built by `tool/build_places.dart`.
- **Risk:** medium — changes how a saved address line is read back. Heights already saved wrongly are not corrected. Nest and Pocketgym-app are unchanged.

## 2026-12-31 — Remove Skip email
- **What:** Removed the Skip email button from signup step 4 of 15, About you. Name, date of birth, gender, `Email (optional)` and Next stay. Next still works with an empty email.
- **Why:** The user asked for the button to be removed.
- **Risk:** low — Flutter signup UI only. Nest and Pocketgym-app are unchanged.

## 2026-12-30 — APK 0.1.24
- **What:** Release APK `0.1.24+25` with the five screen UI match, pointed at beige `https://pocketgym-app-beige.vercel.app/api`.
- **Why:** The installed 0.1.23 build did not have the new Home, Workout, Active workout, Rest and Exercise Guide look.
- **Risk:** low — version bump and rebuild only.

## 2026-12-30 — Five screen UI match
- **What:** Home, Workout, Active workout, Rest and Exercise Guide now follow the attached mockups more closely. Shared navy hero gradient, orange button gradient, square header buttons, outlined pills, bordered cards and rounded minute rings. Home has the joined range bar, pale calendar cells and centred legend. Workout has bordered week boxes, muscle tags, boxed hearts and a gradient Start bar. Active workout has tinted set boxes with a `kg` suffix and a white footer. Rest and the 60 s popup use the gradient card, larger ring and white Skip rest panel. Exercise Guide keeps the body figure, shows Front / Back only for the built-in figure, and uses a white bottom panel. Live data, actions, 60 s set rest and 90 s exercise rest stay. Mockup sample names, WEEK 1, the 08:15 clock, speaker, list Swap, Rest timer Start card and Plan label are not used.
- **Why:** The five screens still did not match the mockup look after the earlier restyles.
- **Risk:** low — Flutter UI only. Nest and Pocketgym-app are unchanged.

## 2026-12-30 — Exercise Guide mockup UI
- **What:** Exercise Guide now follows the attached mockup. Header has Back, Exercise Guide, the live subtitle, and the favourite heart. The navy hero shows Demo preview, the live demo, live title, and live chips. Muscles Worked has Front / Back, live bars, and the live figure. How to do it, Breathing, Safety, and Avoid Common Mistakes use live text. Back to exercise stays. Bottom tabs are hidden on this screen. Mockup sample names, muscles, Bodyweight, and Beginner are not used.
- **Why:** Exercise Guide still did not match the new reference.
- **Risk:** low — Flutter how-to UI only. Live exercise data and actions stay the same. Nest and Pocketgym-app are unchanged.

## 2026-12-30 — Rest mockup UI
- **What:** The Rest screen now follows the attached mockup. Header Back returns to the Workout list and keeps the session open. The navy card shows the live remaining clock, live total, `-15s`, Pause / Resume with icon, and `+15s`. Skip rest stays the orange bottom button. Exercise rest stays 90 s. Set rest stays the 60 s popup. Mockup `1:25`, `2:00`, and the speaker icon are not used.
- **Why:** The Rest screen still did not match the new reference.
- **Risk:** low — Flutter Rest UI only. Live timer data and rest rules stay the same. Nest and Pocketgym-app are unchanged.

## 2026-12-30 — Workout mockup UI
- **What:** The Workout tab now follows the attached mockup. Header shows the live date, week strip with today, REST, and checks, and a navy hero with live day, level, focus, muscles, minutes ring, exercise count, total sets, and Est. kcal when Nest sent kcal. Filter chips use live group counts and filter the list. Cards show live title, muscle, sets × reps, and rest, plus the favourite heart. Start workout sits at the bottom with live minutes. Swap stays on the log screen. Bottom bar labels stay Home, Workout, Plan Setup, Settings. Mockup sample names, minutes, kcal, equipment, WEEK 1, and Warm-up optional are not used.
- **Why:** The Workout tab still did not match the new reference screen.
- **Risk:** low — Flutter Workout UI only. Live data and actions stay the same. Nest and Pocketgym-app are unchanged.

## 2026-12-30 — Active workout mockup UI
- **What:** The active log screen now follows the attached mockup. Header shows live `Exercise X of Y` and live kcal so far, with the orange progress bar. The navy hero has the live demo, Tap for photo, favourite heart, live title, muscle chip, live sets × reps, Rest 60s, last-time hint, and How to. Log Sets rows use teal for done, orange for the current set, and grey for later sets. Swap/Skip are the mockup pair. Next exercise shows live `Up next` or Finish workout. Set rest stays the 60 s popup. Exercise rest stays 90 s. Mockup sample names, kcal, and the 08:15 clock are not used.
- **Why:** The earlier log restyle still did not match the active workout reference.
- **Risk:** low — Flutter log UI only. Live data and actions stay the same. Nest and Pocketgym-app are unchanged.

## 2026-12-30 — Home mockup UI
- **What:** Home now follows the attached mockup layout. Header shows the logo, live greeting, name, level badge, bell, and Help. The renew banner, today hero with live minutes ring, Muscle focus pills Last/Week/Month/All, and Calendar boxes Done/Partial/Rest/Missed use live Home data. Notification and Custom Plan banners sit below Calendar. Bottom bar labels stay Home, Workout, Plan Setup, Settings.
- **Why:** Home still did not match the reference screen after the earlier restyle.
- **Risk:** low — Flutter Home UI only. Live data and actions stay the same. Nest and Pocketgym-app are unchanged.

## 2026-12-30 — Reference UI layout
- **What:** Home, Workout list, active log, rest, Exercise Guide, and the bottom bar now follow the five reference layouts. Home and Workout heroes show the live minutes ring. Workout rows are separate cards. Log uses the navy hero, set table, and next-exercise button. Rest uses `-15s`, Pause, and `+15s`. How-to shows muscle bars, numbered steps, and Breathing/Safety cards. Bottom bar is a floating rounded bar with a peach selected tab. Labels stay Home, Workout, Plan Setup, Settings. Set rest stays 60 s and exercise rest stays 90 s.
- **Why:** The earlier restyle only changed canvas colour, brand colours, and corner radius, so the reference screens were not visible.
- **Risk:** low — Flutter member UI only. Live data and actions stay the same. Nest and Pocketgym-app are unchanged.

## 2026-12-30 — APK 0.1.23
- **What:** Release APK `0.1.23+24` with the DOB calendar, OTP boxes, rest/skip navigation, session-exercise swap IDs, and UI restyle, pointed at beige `https://pocketgym-app-beige.vercel.app/api`.
- **Why:** Ship the bug-fix and restyle build for emulator and phone.
- **Risk:** low — same Flutter member UI as the 2026-12-30 bug fixes and UI restyle. Pocketgym-app is unchanged.

## 2026-12-30 — Bug fixes and UI restyle
- **What:** Signup and Settings date of birth use a calendar picker and still save ISO `date_of_birth`. OTP uses one numeric field behind six boxes, with typing, paste, and backspace. Skip set rest stays on the current exercise. Skip exercise rest and skip exercise open the next pending exercise, or workout summary if none remain. Swap sends the session-exercise UUID. The member UI uses the light canvas, rounded cards, navy titles, orange primary buttons, and teal accents. Bottom bar labels and routes stay Home, Workout, Plan Setup, Settings. Set rest stays 60 s and exercise rest stays 90 s.
- **Why:** APK bugs blocked DOB entry, OTP backspace, rest/skip navigation, and swap IDs, and the screens needed the new reference look without mockup-only stats.
- **Risk:** medium — Flutter member UI and session navigation. Swap sends the session-exercise UUID. A gym session listed replacements and `POST /sessions/:id/exercises/:sessionExerciseId/swap` replaced the live row. Nest was not changed. Pocketgym-app is unchanged.

## 2026-12-30 — APK 0.1.22
- **What:** Release APK `0.1.22+23` with the list-first workout flow, pointed at beige `https://pocketgym-app-beige.vercel.app/api`.
- **Why:** Rebuild emulator and phone APKs after the workout flow ship and the plan-day timeout backend fix.
- **Risk:** low — same Flutter session UI as `0.1.21`. Plan generate depends on the live `day_id` indexes.

## 2026-12-30 — Plan day load timeout
- **What:** Live `workout_plan_exercises(day_id)` and `workout_plan_day_muscles(day_id)` indexes. Nest `GET /plans/active` loads days, muscles, and exercises in separate queries instead of one nested embed.
- **Why:** Signup `POST /plans/generate` returned 503 `Failed to load plan days: canceling statement due to statement timeout` because plan-day exercise loads seq-scanned about 292k rows.
- **Risk:** medium — plan payload shape stays the same. Beige must run the Nest query change for the split load; the indexes are already on the live database.

## 2026-12-30 — APK 0.1.21
- **What:** Release APK `0.1.21+22` with the workout flow fixes, pointed at beige `https://pocketgym-app-beige.vercel.app/api`.
- **Why:** Ship the list-first workout session on emulator and phone.
- **Risk:** low — same Flutter session UI as the 2026-12-30 workout flow fixes. Pocketgym-app is unchanged.

## 2026-12-30 — Workout flow fixes
- **What:** Start and resume land on the Workout list. Remaining rows open log, hold, cardio, or Pro in any order. Back from an exercise returns to the list. Exit or system back asks Pause or End. Set rest is a 60 s popup. Between exercises, rest is a 90 s screen unless `rest_after_sec` is 0. List cards show Done / Skipped / Remaining / Not done and a favourite heart except cardio. Weighted sets prefill `default_weight_kg` or 5 kg, and edits copy to remaining unfinished sets. Cardio and Pro Skip/log update the session row.
- **Why:** The old flow opened the first exercise, paused on Back, used a 120 s between-exercise rest, left kg empty, and could leave cardio/Pro pending.
- **Risk:** medium — Flutter session UI only. Nest `/sessions/*` and favourites stay the same. Pocketgym-app is unchanged.

## 2026-12-29 — Plan Setup save-revert
- **What:** Saving Home equipment no longer flips back to Gym. Plan-ready generate reads fresh profile and equipment and does not write place or equipment back. Plan Setup asks once before writing. Keep-plan equipment save confirms. Outdoor walk / run persists. Signup saves injuries and medical problems. Missed-day rebuild sends `{}`. Address saves `address_line` and reopens without duplicating the line.
- **Why:** My Equipment wrote `training_place: home`, then generate read a cached gym profile and wrote gym back.
- **Risk:** low for Flutter-only save and generate. Beige must already accept `{}` generate, `outdoor_cardio_on`, and runtime read-only fields. This round does not deploy beige.

## 2026-12-29 — Workout tab UI ease
- **What:** Workout tab rows are numbered and tappable to How to, with a chevron and the helper `Tap an exercise to see how to do it.` Week-strip days open day detail. Finished rows also open How to. How to back from the Workout tab returns to `/app/workout`.
- **Why:** Members could not preview How to from today’s list, and week days looked tappable but did nothing.
- **Risk:** low — Flutter UI only. Placeholder thumbs stay when a live row has no photo URL. Backend, catalog seed, Home, Plan Setup, and the Start/log flow stay unchanged. Emulator walk covered the finished Workout list, How to back, and week-day detail. Start workout was hidden because today’s session was already finished.

## 2026-12-28 — How-to, Goal Wise copy, Workout Tab, Screen Flow
- **What:** Excel v3 how-to texts are on `exercises` (795/795 matched). W13 shows How to do it, Breathing, Common mistakes, Safety, and the 60/30/10 legend. Cardio and Pro have How to ›. Home shows the Rule 24 Custom tip and H07 only when phone notifications are off. Login is Welcome back with Mobile | Email. Membership lists Payment history. Plan Setup keeps the simple YOUR PLAN list; Workout keeps the week strip and finished banner. APK `0.1.20`.
- **Why:** Combined Excel, Goal Wise 7, Workout Tab Screens 7, Screen Flow 7, and Mobile Screens 4 gaps after the simple Plan Setup pass.
- **Risk:** low for copy and how-to UI. Live catalog already returns the 4 how-to fields from the seeded `exercises` rows. Beige Nest still needs a deploy before membership returns invoices and notifications insert the Custom Plan notice. Partner gym, Superadmin, FCM send, and live merchant charge stay out.

## 2026-12-28 — Simple Plan Setup and finished Workout
- **What:** Plan Setup is the short YOUR PLAN list with chips, Fat Loss Full Body helper, and **Save changes**. Workout after finish shows the week strip, finished banner, skipped/done rows, and the next-day Plan Setup note. Nest keeps today’s finished session after generate so the new plan starts on the next workout day. Beige deploy `dpl_EvqB2uuqKmh16grWQFA6yk8vmp8X`. APK `0.1.19`. Demo restored to Stay Fit / gym / Guided / Full Body.
- **Why:** Client screenshots asked for a simpler Plan Setup so members are not confused, and a finished Workout state that keeps today’s list after Plan Setup changes.
- **Risk:** low for the simple list and finished banner. Partner gym, Superadmin, FCM, and live merchant charge stay out.

## 2026-12-28 — PDF `_6` pack
- **What:** Applied Goal-Wise `_6` and Mobile Screens `_3`/`_6` member gaps: Muscle area copy, Rule 24 Choose another area, member-picked swap list with Nest refuse, skip confirm + Redo while the session is open, one finished workout a day, in-app reminders/bell/H07, verified-email sign-in, country on address, and purge after the 30-day deletion wait. Seed retired `Dumbell Bench Press`; live library is 797 `review_ok` rows. Beige deploy `dpl_2knr8PgL2ewKQHZr7PUwt8BSEAkz`. APK `0.1.18`. Demo restored to Stay Fit / gym / Guided / Full Body.
- **Why:** Client PDFs `_6` and today’s notes asked for the swap pick list, skip confirm, one workout a day, bell, email sign-in, country, and deletion purge.
- **Risk:** low for in-app reminders — FCM and local device alarms stay out. Live store/UPI/card charge still waits on merchant keys. Partner gym and Superadmin stay out. No 795-row workbook was in the tree; seed kept the current list after dropping the Dumbell duplicate.

## 2026-12-28 — CTA speed, top notices, consent copy
- **What:** Primary CTAs lock on the first tap and show busy. Home Start runs the real start flow and opens the log. Pause shows **Workout paused** immediately. Errors and notices sit at the top. S02 keeps the 3-day consent line, drops the extra No-tick helper, and keeps Continue disabled until the tick. APK `0.1.17`. Demo restored to Stay Fit / gym / Guided / Full Body.
- **Why:** Start needed more than one tap, Pause felt dead, and notices sat at the bottom of the screen.
- **Risk:** low for CTA/notice/copy — live store/UPI/card charge still waits on merchant keys. Partner gym, Superadmin REBUILD, and FCM stay out.

## 2026-12-28 — Final client delivery `_4` + Rule 32
- **What:** Consent now says app activity is kept 3 days, then deleted, and S18 re-ticks on version `2026-12-28`. Rule 32 membership is live: Guided/Custom × 4 durations, signup trial, T20–T25, sandbox store/UPI/card pay, GST invoice, offer codes, Custom gate, P22 → T21, H05 renew/end copy, W15 Renew pay path. Beige matrix 21/0, parity 9/0, launch-gap 29/29. Emulator walk on APK `0.1.16`. Demo restored to Stay Fit / gym / Guided / Full Body.
- **Why:** The `_4` PDFs match `_3`, and client delivery still needed the consent line plus full Rule 32 membership.
- **Risk:** medium — live store/UPI/card charge waits on merchant keys. Partner gym, Superadmin REBUILD, and FCM stay out.

## 2026-12-28 — Full PDF launch close
- **What:** Closed remaining member-app PDF gaps: hold set index/logging, gym usual equipment pre-tick, Home/return weight persist, 90-day start-lower, W13 muscle-role colours, live log kcal, H05/W15/T20 membership screens, P22 Upgrade to Custom, H02 copy, and the dead Home bell. Beige matrix 21/0, parity 9/0, launch-gap 26/26. Emulator walk on APK `0.1.15`. Demo restored to Stay Fit / gym / Guided / Full Body.
- **Why:** The `_2` PDFs still had launch gaps after the plan-data close, and membership H05/W15/T20 had no member screens.
- **Risk:** medium — store pay, FCM, Superadmin, and partner gym stay out. Jump Rope / Wall Ball still have no photo. Hold 3-set timer, signup gym pre-tick, and the 10+ Welcome back sheet were not fully captured on this emulator walk.

## 2026-12-28 — PDF plan-data close
- **What:** Guided generate now proves Goal-Wise day tables with `plan-pdf-table-parity.cjs` (session kind, listed muscles, rest 6–7, cardio, Pro). Gym generate always includes Pull Up Bar and Olympic Plate. Hold UI/API expose Rule 3A set seconds, including Intermediate 45+45+60. Muscle Focus splits done work from `exercise_muscles` 60/30/10. Home/Workout Day X and PDF focus lines follow the live plan day; Home cardio/Pro copy follows plan toggles. No-equipment signup skips Cardio.
- **Why:** Client PDFs still did not match live Home, Workout, and Plan Setup labels even after the 25 Dec smoke walk.
- **Risk:** low for generate tables — beige parity 9/0 and matrix 21/0. Flutter label changes are in source; no new APK or emulator walk this round. Partner gym, payments, FCM, and equipment photo upload stay out.

## 2026-12-25 — Beige 0.1.13 live emulator QA close
- **What:** Walked installed beige APK `0.1.13+14` on `emulator-5554` through Pass 1–7: Home, Guided Full/Upper/Lower, No equipment, Custom Design/Save/Delete/Edit/Keep old/Use, workout start/log/skip/pause, Settings, Help, and My Voice. Report `docs/qa/emulator-deep-qa-2026-12-25.md` is **94 PASS / 0 FAIL / 0 BLOCKED / 3 SKIP**. Demo was restored to Stay Fit / Guided / Full Body. Client arm64 APK `dist/pocket-member-beige-0.1.13-arm64.apk` was not rebuilt.
- **Why:** Close the 24–25 Dec Custom plans ship with a live emulator proof after earlier skipped walks.
- **Risk:** low for this 0.1.13 walk — Lower Body Delete was SKIP because that card was already empty; Delete account was opened and backed out; signup stayed SKIP on the onboarded Demo account. Partner gym, membership payment, FCM, and placeholder exercise media stay out of this round.

## 2026-12-25 — Keep old restore, Pause label, QA finders
- **What:** Custom Keep old now drops the unsaved draft and reloads the saved picks. Workout Pause is labeled for accessibility. The emulator QA script opens Custom Upper/Lower cards and starts the session before Skip, Swap, set log, and Pause.
- **Why:** The 25 Dec walk reported 9 FAILs from leftover Custom edits and workout finders that treated the day list as a live session.
- **Risk:** medium — beige Nest deploy, APK `0.1.14+15`, and the final Pass 1–7 walk still have to finish this round. Jump Rope and Wall Ball still have no equipment photo in DB.

## 2026-12-25 — Client QA Plan Setup, Rule 18, Section 4, injuries, photos
- **What:** Guided Plan no longer lists Custom. Fat Loss and no-equipment Guided offer Full Body only. Gym ↔ Home ↔ No equipment keeps each place list; Pull Up Bar and Olympic Plate stay locked as Gym fixed. Workout Add/Remove set follows Rule 18. Workout tab order follows Section 4 vs equipped plans. Injury generate checks the rebuilt Full Body plan after the Rule 7 fallback. Equipment rows show catalog photos when `image_url` exists.
- **Why:** Client QA found Plan Setup, Workout, injury generate, and Rule 23 photo-display gaps against the 37-page goal-wise PDF and Screen Flow.
- **Risk:** medium — UI walks were skipped (emulator not run). Nest Rule 18 / injury-check / catalog photo URL edits need a later beige deploy. Jump Rope and Wall Ball still have no equipment photo in DB.

## 2026-12-25 — 0.1.13 fast QA; emulator Pass 1–7 skipped
- **What:** Shipped member APK `0.1.13+14` (`f5d9ebb`) against Nest `dbce69f` on beige. Fast checks passed: `py_compile` on `scripts/emulator_deep_qa.py`, Nest `npm run build`, `plan-generate-matrix.cjs` 21/21, `pro-listed-combos.cjs` 4/4, and `flutter analyze` on the 0.1.13 Dart files. Demo was restored through the backend API to Stay Fit / Guided / Full Body. Report: `docs/qa/emulator-deep-qa-2026-12-25.md`.
- **Why:** Close the remaining checklist with fast automated proof after the live emulator walk was skipped for time.
- **Risk:** medium — Pass 1–7 emulator walk is **SKIPPED (not run)** and is not a live close. The 2026-12-23 leftover report is still 17 PASS / 38 FAIL.

## 2026-12-23 — Member plan/session wiring; live emulator QA still open
- **What:** Flutter now records Rule 17 check-in answers, shows the miss-day prompt on Home and Workout, offers Rule 15 swap after 3 skips, and keeps Custom Design/Save/Delete/Edit helpers plus generate busy states. Nest check-in, ordered due day, stale-session close, 3-skip swap, hold seconds, and Custom cardio gaps are in the backend. `scripts/emulator_deep_qa.py` walks Custom Full/Upper/Lower Design (`blank=1`) through Use. Live Pass 1–7 is still open. The leftover evening report `docs/qa/emulator-deep-qa-2026-12-23.md` is 17 PASS / 38 FAIL, not a close.
- **Why:** Finish the remaining code, script, and docs work without another emulator walk.
- **Risk:** medium — beige is not redeployed this round; PDF session rules stay Partial until a later live walk.

## 2026-12-21 — Final PDF launch-gap close
- **What:** Heart condition and medical hold flow, full platform consent + S18, Nest catalog options/minima/body map, Custom Active badge, weekly medical reminder PDF copy, store listing, delete OTP. Beige now serves the PDF labels. Knee-pain days fall back to safe Core/equipment when bands are missing. Plan Setup lists injuries with medical problems. Unticked consent saves the hold. Saturday day detail shows rest copy. I've recovered rebuilds the plan when abs/back return.
- **Why:** 18-12-2026 PDFs require Rule 7 medical flow and catalog-driven member screens before launch.
- **Risk:** medium — beige generate still depends on Supabase; placeholder exercise media remains.

## 2026-12-19 — Final 12 generate and session copy
- **What:** Workout rest-day text shows once; plan generate batches day inserts and confirms the active plan; session screens use live kcal and Nest last-time logs. Rest days ignore leftover session exercises so Start stays off unless a Rule 9 shift is active.
- **Why:** Screenshots showed duplicated rest copy and a stuck Building your plan screen; Final 12 requires last-time and kcal from real logs.
- **Risk:** medium — generate still depends on beige + Supabase; last-time is empty until the member has logged that exercise before.

## 2026-12-19 — Launch deep-sync (core member)
- **What:** Plan days no longer overwritten by week dots; Nest today payload; member runtime/settings/favourites/custom/help/voice APIs; placeholder exercise media; shared thumbs; living screen map in `docs/PLAN.md`. Member screens no longer show Rule numbers, API routes, or sheet-spec notes.
- **Why:** Ready-to-launch member APK, 100% dynamic from Nest/Supabase, images on every exercise/equipment row.
- **Risk:** medium — placeholder media URLs replace later; partner gym, membership, and FCM stay out of this build.

## 2026-12-18 — Hybrid lite APK + equipment Storage + Nest sync
- **What:** Split-per-abi APKs (~18MB arm64); equipment WebPs on Supabase Storage with `image_url` + Flutter chip thumbs; Nest `PUT/GET /members/me/equipment` + expanded profile PATCH; plan generate DTO-only; live session start no silent local fallback. Logged in `docs/PLAN.md`.
- **Why:** Hybrid Gym/Home client-ready path, smaller APK, images not bundled in app.
- **Risk:** medium — Wall Ball / Jump Rope still lack image files; Settings notifications/avatar still Nest-missing.

## 2026-12-18 — Zero-static catalogs + Nest session/auth
- **What:** CatalogApi/Repo + providers for `/catalog/options` and `/catalog/help`; signup/plan/help screens no longer fall back to static injuries/medical/goals/help trees when API is set (empty/error/retry). Auth restore uses `GET /members/me`. Workout/home call Nest session start/today/week/log/swap/skip/complete on live JWT; removed DemoMemberData billing fill on live 404.
- **Why:** Point Flutter Member APK at Pocket Nest without silent static/demo data.
- **Risk:** medium — empty catalog/help until Nest/DB seeded; Nest start soft-falls to local session if start fails.

## 2026-12-18 — Clear old Vercel API host
- **What:** Default `ApiConfig` base URL is empty. `API_URL` dart-define still sets the live host when a new Pocket backend exists.
- **Why:** Backend SaaS copy was wiped; stop calling `pocketgym-app.vercel.app` while keeping the API client ready to reconnect.
- **Risk:** low — live API calls fail until `API_URL` is set; mock login still works locally.

## 2026-12-17 — Pocket host test APK
- **What:** Default API host was `https://pocketgym-app.vercel.app/api` (`API_URL` still overrides). Sideload Android build is arm64-v8a, release `INTERNET` is set, and Gradle downloads from the public distribution URL. Version `0.1.1+2`. The existing development mock OTP stays visible on Verify.
- **Why:** Point this Flutter frontend at the new Pocket backend for a test APK. Email and WhatsApp are not configured on that host, so testers use the existing mock code.
- **Risk:** medium — mock OTP still opens the local demo session, not a live Pocket JWT. Live OTP verify still needs the code from the backend log.

## 2026-12-14 — Member APK API layer + live OTP/signup
- **What:** In-repo migration map; `MemberApi` mirrors mobile-shared Pocket routes (auth/member-app/home-gym/home-app). Live OTP verify auto-completes `needs_signup` via `/member-app/signup`; entitlements on AuthState; repos use MemberApi; dashboard soft-handles 404 stats/runtime + home-app workout fallback. Demo fixtures remain mock-token only.
- **Why:** Member APK next phase — same URLs as RN shared contract; no staff/web/backend edits.
- **Risk:** medium — live `/home-gym/stats|runtime` may 404 on Vercel; UI shows short ApiFailure / empty stats, not HTML.

## 2026-12-14 — Demo API 401 + HTML dump UI fix
- **What:** Mock/demo token ab local fixtures use karta hai (stats/runtime/plans/equipment/QR/attendance). HTML API responses sanitize; AsyncBody maxLines; Accept: application/json interceptor.
- **Why:** Demo Home pe `/home-gym/stats` HTML dump + overflow; Plan Setup / Check-in QR 401 Unauthorized.
- **Risk:** low — live JWT still hits real API; demo only for `mock-demo-token`.

## 2026-12-14 — Emulator black screen fix
- **What:** Disabled Impeller (`EnableImpeller=false` + `--no-enable-impeller`). Cold-booted `Pocket_API34` with `-gpu host` (SwiftShader/auto was painting solid black). Fixed session `JAVA_HOME` → `D:\Android\Android Studio\jbr`.
- **Why:** Android emulator showed black surface (`Width is zero` + Impeller OpenGLES).
- **Risk:** low — host GPU needed for this PC; Impeller opt-out is temporary Flutter warning.

## 2026-12-14 — Member flow verify + gate fixes
- **What:** Scope-locked to Member Flutter only. Audit vs migration map; added missing API constants (`auth/login`, `member-app/signup`, `home-gym/push-token`). Fixed plan-generate marking gate before API success; OTP/Product Back → `returnToLogin`; Settings Check-in QR row; workout finish sync bool + snackbars. Analyze clean; module_registry tests pass; web hot reload OK.
- **Why:** User asked step-by-step for only this Member screen/flow.
- **Risk:** low — generate still best-effort on runtime PUT after success.

## 2026-12-14 — Member-only scope lock
- **What:** Locked work to Flutter Pocket Member screen/flow only (migration map). Documented out-of-scope: C-drive cleanup, Android Studio moves, gym staff/web/backend rewrite.
- **Why:** User asked to keep only this Member APK screen/flow; remove/stop other change tracks.
- **Risk:** none — docs/process only.

## 2026-12-14 — Screen completion wave (0.6.48)
- **What:** Splash/Product/Home polish; Replace + Customize sheets (sets/reps/kg); ActiveExercise weight logging + WeightCheck; PlanRegenerate notice; MuscleFocus/Calendar from plan days; ExerciseDetail cues/hide; SettingsOffOn units; finish→`final9_last_workout_iso`; FEATURES stack/overlays → Done.
- **Why:** User asked to complete all screens one by one to APK parity.
- **Risk:** low — Final9 schedule engine still lighter than RN; content paths now complete for review.

## 2026-12-14 — Pocket 0.6.48 screens + overlays
- **What:** Locked IA to GymManagement `d9dc32d` (0.6.48 / versionCode 109). Restored 4 tabs (Home|Workout|Plan Setup|Settings); SettingsOffOn; auth MembershipSelect/PathChooser/NoMembership/HomePlans/HomeCheckout; PocketSheet + Final9 Home sheets; swap reason + undo toast; exercise list/customize sheets; CircularRestClock; injuries sheet; equipment remove confirm; exercise media fullscreen; Home reminder banner; AiCheckToast snack.
- **Why:** User required full 30-screen + overlay inventory from live APK path.
- **Risk:** medium — gym-path auth screens are navigable; Pocket happy-path still primary. Overlay triggers are wired; full Final9 schedule engine remains Partial.

## 2026-12-14 — Deep APK content waves (0.6.42)
- **What:** Honest FEATURES/PLAN Partial statuses; My Equipments Final9 (goal/injuries/plan type/medical/switches/session/rest/planDirty + runtime sync); 4-step HomeOnboarding + Profile address/injuries; renewals title Plan & Billing; sign-out clears gates; Home streak/week bars/today status; Workout richer cards + finish→progress API; My Plan day chips; plan generate errors no longer swallowed.
- **Why:** Deep re-check showed shell IA Done but content gaps vs GymManagement `member-apk-v0.6.42`.
- **Modules:** plan_setup, onboarding, settings/profile, home, workout.
- **Risk:** medium — runtime/progress endpoints may 404; UI still works locally. Full HomeWorkoutContext / Final9 sheets remain deferred.

## 2026-12-14 — All local pending closed
- **What:** PLAN marked COMPLETE for local Member MVP; GitHub push left out-of-scope by request; FEATURES HomePlans/Checkout → Done via renewals; smoke already green.
- **Why:** User asked to finish every pending task locally (no git).
- **Risk:** none for local scope.

## 2026-12-14 — Settings secondary polish
- **What:** Attendance QR uses `qr_flutter` + countdown/auto-refresh; Help opens WhatsApp/email/tel via `url_launcher`; Profile edits height/weight/goal/experience/gender + avatar upload (`POST /home-gym/avatar` data_url).
- **Why:** Close half-wired Settings screens for local QA.
- **Modules:** settings, home repository.
- **Risk:** low — support contact numbers are placeholders until `/my-gym` wiring.

## 2026-12-14 — Local-only scope
- **What:** Confirmed no GitHub/git push for now; keep working under local `Mobile Apps` (`flutter-pocket-app` only; RN reference).
- **Why:** User wants local development, not remote push.
- **Risk:** none.

## 2026-12-14 — Prefs rest seconds → workout
- **What:** Preferences screen set-rest (30/45/60) + exercise-rest (60/90/120); loaded into `WorkoutSessionController` on bootstrap/start.
- **Why:** Match RN rest preference feel for timers.
- **Risk:** low — local SharedPreferences only (profile PATCH optional later).

## 2026-12-14 — Smoke checklist closed
- **What:** `flutter analyze` clean; Settings shows `ApiConfig.baseUrl`; module-registry test for disabled tabs; shell handles empty tabs; smoke checklist marked done.
- **Why:** Finish remaining smoke todos one-by-one.
- **Risk:** low.

## 2026-12-14 — Renewals fake checkout preview
- **What:** Membership screen plan picker + fake checkout (Pay ₹… fake) calling `POST /home-gym/subscribe`; fallback `previewHomePlans` when API empty. Documented GitHub push still blocked without `gh auth login`.
- **Why:** Match RN HomePlans/HomeCheckout preview (no Razorpay SDK in RN either).
- **Modules:** settings/renewals, home repository.
- **Risk:** low — real Razorpay keys/SDK still future work.

## 2026-12-14 — Workout rest timers + swap MVP
- **What:** Local `ActiveSession` (SharedPreferences); Did-it → set rest (30–60s) / exercise rest (30–120s) overlay with ±15 + Skip; resume/discard on Workout tab; Swap from today’s plan (lane filter) with Undo snackbar.
- **Why:** Close RN HomeWorkoutContext MVP feel without porting full context.
- **Modules:** workout.
- **Risk:** medium — session is device-local only; substitute list is today’s plan subset (not full catalog engine).

## 2026-12-14 — Equipment catalog multi-select
- **What:** Ported RN `HOME_EQUIPMENT_CATALOG` + also-ticks/gym-fixed helpers; shared accordion picker; onboarding Yes → select → replace-all save via `/home-gym/equipment`; Plan Setup Catalog sheet Apply replaces owned gear.
- **Why:** Close Final9 equipment parity gap (free-text add was breaking name matching).
- **Modules:** equipment, onboarding, plan_setup, auth.
- **Risk:** medium — replace-all is sequential DELETE+POST; large selections are slower on poor networks.

## 2026-12-14 — Stable Android emulator run
- **What:** Installed `system-images;android-34;google_apis;x86_64`; created AVD `Pocket_API34` on `D:\AndroidAVD`; installed/launched `com.pocket.pocket_app` successfully (package service stable).
- **Why:** API 37 Play Store AVD kept killing `system_server` / package manager under SwiftShader.
- **Risk:** low — prefer API 34 AVD for local runs.

## 2026-12-11 — Android toolchain finish
- **What:** Installed Android SDK cmdline-tools; set `ANDROID_HOME` + Flutter SDK path; accepted licenses; `flutter doctor` Android toolchain green. Created compact AVD on `D:\AndroidAVD` (C: disk was too full for default userdata). Built `app-debug.apk` and installed/launched on emulator (`com.pocket.pocket_app`).
- **Why:** Unblock Android emulator/device runs for Pocket.
- **Risk:** low — Windows desktop still needs Visual Studio C++ (out of scope). Enable Windows Developer Mode if plugin symlink warnings appear.

## 2026-12-11 — Member feature parity pass
- **What:** Home/Workout/Plan API screens; active exercise; my plan; regenerate; profile; renewals; notifications; help; attendance QR; muscle/calendar focus; prefs; routes + module flags enabled.
- **Why:** Complete planned Member wired-feature convert.
- **Modules:** home, workout, plan_setup, settings (+ secondary).
- **Risk:** medium — workout engine is functional start/log UI, not full RN timer/swap engine depth yet.

## 2026-12-11 — Onboarding gates
- **What:** Product select → home profile → equipment → plan ready; gate resolve via `/home-gym/profile` + runtime; local onboarding store.
- **Why:** RN AuthPhase parity (home path).
- **Modules:** onboarding, auth.
- **Risk:** medium — detailed equipment picker still simplified; plan generate best-effort.

## 2026-12-11 — Flutter SDK moved to D:
- **What:** Moved SDK from `C:\src\flutter` → `D:\flutter`; User PATH updated.
- **Why:** C: drive space.
- **Risk:** low — reopen terminals/IDE so PATH refreshes.

## 2026-12-11 — Live OTP auth wired
- **What:** AuthRepository + AuthController; Login/OTP/Splash call `/member-app/otp/request|verify` and `/auth/me`; session token store; Settings sign-out; API errors surfaced to UI (no fake bypass).
- **Why:** API-first auth toward RN parity.
- **Modules:** auth, settings.
- **Risk:** medium — verify needs valid OTP from backend (onboarding gates since wired).

## 2026-12-11 — Scaffold + brand shell
- **What:** Scratch Flutter project `pocket_app` with android/ios/web/windows; modular `lib/` tree; ModuleRegistry + ModuleFlags; logo brand theme (navy/orange/teal); splash → login → OTP → 4-tab shell; Dio ApiClient + TokenStore; docs kit.
- **Why:** Start RN → Flutter convert in `flutter-pocket-app` only.
- **Modules:** auth, home, workout, plan_setup, settings (shells).
- **Risk:** low — UI shell; OTP not yet hitting live API.
