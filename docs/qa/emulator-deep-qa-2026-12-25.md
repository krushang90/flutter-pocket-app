# Emulator deep QA — 2026-12-25

Device: `emulator-5554` · Package: `com.pocket.pocket_app` · App: `0.1.13` · API: `https://pocketgym-app-beige.vercel.app/api`

**Summary:** 94 PASS, 0 FAIL, 0 BLOCKED, 3 SKIP

Live Pass 1–7 close on beige `0.1.13` / versionCode 14. Required rows have no FAIL or BLOCKED. SKIP: Lower Body Delete (already not designed), Delete account executed (opened and backed out), Signup S03–S18 (account onboarded).

| ID | Screen | Status | Note |
|----|--------|--------|------|
| prep | App version 0.1.13 | PASS | 0.1.13 |
| prep | Pocket in foreground | PASS | com.pocket.pocket_app |
| S01 | Login Get OTP | PASS | verify step 2 of 15 13% 13 enter the otp sent to +91 9999 |
| S02 | OTP → Home | PASS | good afternoon demo beginner · guided ? today |
| S00 | Splash → app shell | PASS |  |
| H01 | Home today card | PASS | refresh good afternoon demo beginner · guided ? today day 5 · leg |
| H01 | View full week CTA | PASS |  |
| H01b | Week plan list | PASS | this week's plan day 1 glutes · legs 15 exercises day 2 |
| H04 | Day detail | PASS | day 1 day 1 · glutes · legs 15 exercises done 0 · skipped 0 · 0 m |
| H02 | Muscle focus | PASS |  |
| H03 | Calendar focus | PASS |  |
| P01 | Plan Setup tab | PASS | plan setup changes here build you a new plan (small equip |
| P01 | Goal Stay Fit | PASS | plan setup changes here build you a new plan (small equip |
| P01 | Guided pill Full Body | PASS | plan setup changes here build you a new plan (small equip |
| P07 | Generate Full Body | PASS | your new plan is ready built from your latest plan setup. at least 60% of exercises |
| H01 | Home after Full Body | PASS | refresh good afternoon demo beginner · guided ? today d |
| W01 | Workout after Full Body | PASS | today's workout day 5 legs · abs 60 min · 15 exercises · + |
| P01 | Plan Setup tab | PASS | plan setup changes here build you a new plan (small equip |
| P01 | Goal Stay Fit | PASS | plan setup changes here build you a new plan (small equip |
| P01 | Guided pill Upper Body | PASS | plan setup changes here build you a new plan (small equip |
| P07 | Generate Upper Body | PASS | your new plan is ready built from your latest plan setup. at least 60% of exercises |
| H01 | Home after Upper Body | PASS | refresh good afternoon demo beginner · guided ? today d |
| W01 | Workout after Upper Body | PASS | today's workout day 5 abs · arms 60 min · 15 exercises · + |
| P01 | Plan Setup tab | PASS | plan setup changes here build you a new plan (small equip |
| P01 | Goal Stay Fit | PASS | plan setup changes here build you a new plan (small equip |
| P01 | Guided pill Lower Body | PASS | plan setup changes here build you a new plan (small equip |
| P07 | Generate Lower Body | PASS | your new plan is ready built from your latest plan setup. at least 60% of exercises |
| H01 | Home after Lower Body | PASS | refresh good afternoon demo beginner · guided ? today d |
| W01 | Workout after Lower Body | PASS | today's workout day 5 legs · abs 60 min · 15 exercises · + |
| P01 | Plan Setup tab | PASS | plan setup changes here build you a new plan (small equip |
| P01 | Goal Stay Fit | PASS | plan setup changes here build you a new plan (small equip |
| P01 | Training place Without equipment | PASS | plan setup changes here build you a new plan (small equipment fixes can keep |
| P01 | Plan Setup tab | PASS | plan setup changes here build you a new plan (small equip |
| P07 | Generate Without equipment | PASS | your new plan is ready built from your latest plan setup. at least 60% of exercises |
| H01 | Home after Without equipment | PASS | refresh good afternoon demo beginner · guided ? today d |
| W01 | Workout after Without equipment | PASS | today's workout day 5 legs · abs 60 min · 15 exercises · + |
| P01 | Plan Setup tab | PASS | plan setup changes here build you a new plan (small equip |
| P09 | Restore At a Gym | PASS | your new plan is ready built from your latest plan setup. at least 60% of exercises |
| P02 | Custom plans list | PASS | your custom plans one saved plan per area. use starts it as it is; |
| P02 | Custom card Full Body | PASS | full body 7 days · saved 2026-12-25 use edit new delete |
| P02 | Full Body Delete | PASS | full body not designed yet design |
| P03 | Full Body Design blank | PASS | blank=1 |
| P03 | Full Body + Add | PASS |  |
| P03 | Full Body muscle picks | PASS | Chest, Back, Legs, Abs |
| P06 | Full Body Save/generate | PASS | your new plan is ready built from your latest plan setup. at least 60% of exercises |
| P03 | Full Body Edit loads picks | PASS | full body · custom days a week 3 4 5 6 7 on day 1 1 of |
| P06 | Full Body Keep old | PASS | full body · custom days a week 3 4 5 6 7 on day 1 1 of 3 picks chest × + add on day 2 1 of 3 picks back × + add on day 3 1 of 3 picks legs |
| P02 | Full Body Use | PASS | your new plan is ready built from your latest plan setup. at least 60% of |
| P02 | Custom card Upper Body | PASS | upper body 5 days · saved 2026-12-25 use edit new delete |
| P02 | Upper Body Delete | PASS | upper body not designed yet design |
| P03 | Upper Body Design blank | PASS | blank=1 |
| P03 | Upper Body + Add | PASS |  |
| P03 | Upper Body muscle picks | PASS | Chest, Back, Triceps, Abs |
| P06 | Upper Body Save/generate | PASS | your new plan is ready built from your latest plan setup. at least 60% of exercises |
| P03 | Upper Body Edit loads picks | PASS | upper body · custom days a week 3 4 5 6 7 on day 1 1 of |
| P06 | Upper Body Keep old | PASS | upper body · custom days a week 3 4 5 6 7 on day 1 1 of 3 picks chest × + add on day 2 1 of 3 picks back × + add on day 3 1 of 3 picks tri |
| P02 | Upper Body Use | PASS | your new plan is ready built from your latest plan setup. at least 60% of |
| P02 | Custom card Lower Body | PASS | lower body not designed yet design the plan you're using can't be deleted. |
| P02 | Lower Body Delete | SKIP | already not designed yet |
| P03 | Lower Body Design blank | PASS | blank=1 |
| P03 | Lower Body + Add | PASS |  |
| P03 | Lower Body muscle picks | PASS | Quads, Abs, Hamstrings, Calves |
| P06 | Lower Body Save/generate | PASS | your new plan is ready built from your latest plan setup. at least 60% of exercises |
| P03 | Lower Body Edit loads picks | PASS | lower body · custom days a week 3 4 5 6 7 on day 1 1 of |
| P06 | Lower Body Keep old | PASS | lower body · custom days a week 3 4 5 6 7 on day 1 1 of 3 picks quads × + add on day 2 1 of 3 picks abs × + add on day 3 1 of 3 picks hams |
| P02 | Lower Body Use | PASS | your new plan is ready built from your latest plan setup. at least 60% of |
| P01 | Plan Setup tab | PASS | plan setup changes here build you a new plan (small equip |
| P04 | Health & safety | PASS |  |
| P05 | Guided day count | PASS |  |
| P09 | Equipment list | PASS |  |
| W01 | Workout screen | PASS | today's workout day 5 day 5 60 min · 15 exercise |
| W03 | Session log view | PASS | equipment 1 of 4 ≈ 0 kcal so far 25 power squat machine 3 sets × 12 reps · 60 s rest |
| W05 | Skip/Swap visible | PASS | equipment 1 of 4 ≈ 0 kcal so far 25 power squat machine 3 sets × 12 reps · 60 s rest |
| W03 | Log set | PASS | equipment 1 of 4 ≈ 0 kcal so far 25 power squat machine 3 sets × 12 reps · 60 s rest |
| W05 | Skip exercise | PASS | equipment 2 of 4 ≈ 0 kcal so far 50 smith machine reverse lunges 3 sets × 12 reps · 60 |
| W06 | Pause | PASS | workout paused come back today and you continue from the next unfinished exercise. at the end of the da |
| T00 | Settings hub | PASS |  |
| T01 | Name | PASS | opened via name |
| T03 | Mobile | PASS | opened via mobile |
| T04 | Email | PASS | opened via email |
| T05 | Date of birth | PASS | opened via date of birth |
| T06 | Gender | PASS | opened via gender |
| T02 | Address | PASS | opened via address |
| T07 | My Body | PASS | opened via my body |
| T15 | Favourites | PASS | opened via favourites |
| T13 | Don't show again | PASS | opened via don't show |
| T08 | Show safety warning during workouts | PASS | opened via safety |
| T16 | Workout reminders | PASS | opened via reminder |
| T08b | Platform consent | PASS | opened via platform consent |
| T17 | Terms and privacy | PASS | opened via terms |
| T09 | Help | PASS | opened via help |
| T18 | Delete account | PASS | opened via delete account |
| T09 | Help list | PASS |  |
| T10 | Help answer | PASS |  |
| T11 | My Voice send screen | PASS |  |
| T19 | Delete account executed | SKIP | opened T18 and backed out; delete not executed |
| S03 | Signup flow | SKIP | skipped — account onboarded |

Signup S03–S18: SKIP — test account already onboarded.

## Plans covered

- Guided Full Body, Upper Body, Lower Body
- Guided Full Body with training place **No equipment**, then restored **At a Gym**
- Custom Full / Upper / Lower: Design blank, Save, Delete, Edit, Keep old, Use
