# Emulator deep QA — 2026-12-23

Device: `emulator-5554` · Package: `com.pocket.pocket_app` · API: `https://pocketgym-app-beige.vercel.app/api`

**Summary:** 17 PASS, 38 FAIL, 2 BLOCKED, 5 SKIP

| ID | Screen | Status | Note |
|----|--------|--------|------|
| prep | Pocket in foreground | PASS | com.pocket.pocket_app |
| S02 | Login (session) | PASS | already on Home |
| S00 | Splash → app shell | PASS |  |
| H01 | Home today card | PASS |                               good evening  demo
beginner · guided
?    today
day 3 · glutes · abs
6 |
| H01 | View full week CTA | PASS |  |
| H01b | Week plan list | PASS |                   this week's plan      day 1
glutes · legs
15 exercises  day 2
 |
| H04 | Day detail | PASS |                   day 1      day 1 · glutes · legs  15 exercises  done 0 · skipped 0 · 0 m |
| H02 | Muscle focus | PASS |  |
| H03 | Calendar focus | PASS |  |
| P01 | Plan Setup tab | PASS |  |
| P01 | Guided pill Full Body | FAIL |                       plan setup  changes here build you a new plan (small equip |
| P07 | Generate Full Body | FAIL |                   building your plan…  built from your latest plan setup. at least 60% of exercises  |
| H01 | Home after Full Body | FAIL |                   building your plan…  built from your latest plan setup. at least 60% of  |
| W01 | Workout after Full Body | PASS |                   building your plan…  built from your latest plan setup. at least 60% of  |
| P01 | Plan Setup tab | PASS |  |
| P01 | Guided pill Upper Body | FAIL |                   building your plan…  built from your latest plan setup. at lea |
| P07 | Generate Upper Body | BLOCKED | Save & generate not found |
| H01 | Home after Upper Body | FAIL |                   building your plan…  built from your latest plan setup. at least 60% of  |
| W01 | Workout after Upper Body | PASS |                   building your plan…  built from your latest plan setup. at least 60% of  |
| P01 | Plan Setup tab | PASS |  |
| P01 | Guided pill Lower Body | FAIL |                   building your plan…  built from your latest plan setup. at lea |
| P07 | Generate Lower Body | BLOCKED | Save & generate not found |
| H01 | Home after Lower Body | FAIL |                   building your plan…  built from your latest plan setup. at least 60% of  |
| W01 | Workout after Lower Body | PASS |                   building your plan…  built from your latest plan setup. at least 60% of  |
| P01 | Plan Setup tab | PASS |  |
| P01 | Training place Without equipment | FAIL | Where do you train row not found |
| P07 | Generate Without equipment | FAIL | No equipment was not selected |
| P09 | Restore At a Gym | FAIL | Where do you train row not found |
| P02 | Custom plans list | FAIL |                   building your plan…  built from your latest plan setup. at least 60% of  |
| P02 | Custom card Full Body | FAIL |  |
| P02 | Full Body Delete | SKIP | already not designed yet |
| P03 | Full Body Design | FAIL | Design/New not found |
| P02 | Custom card Upper Body | FAIL |  |
| P02 | Upper Body Delete | SKIP | already not designed yet |
| P03 | Upper Body Design | FAIL | Design/New not found |
| P02 | Custom card Lower Body | FAIL |  |
| P02 | Lower Body Delete | SKIP | already not designed yet |
| P03 | Lower Body Design | FAIL | Design/New not found |
| P01 | Plan Setup tab | PASS |  |
| P04 | Health & safety | FAIL | Injuries & medical problems not found |
| P05 | Guided day count | FAIL | row not found |
| P09 | Equipment list | FAIL | row not found |
| W01 | Start workout CTA | FAIL | rest day or disabled |
| T00 | Settings hub | FAIL |  |
| T01 | Name | FAIL | row name not found |
| T03 | Mobile | FAIL | row mobile not found |
| T04 | Email | FAIL | row email not found |
| T05 | Date of birth | FAIL | row date of birth not found |
| T06 | Gender | FAIL | row gender not found |
| T02 | Address | FAIL | row address not found |
| T07 | My Body | FAIL | row my body not found |
| T15 | Favourites | FAIL | row favourites not found |
| T13 | Don't show again | FAIL | row don't show not found |
| T08 | Show safety warning during workouts | FAIL | row safety not found |
| T16 | Workout reminders | FAIL | row reminder not found |
| T08b | Platform consent | FAIL | row platform consent not found |
| T17 | Terms and privacy | FAIL | row terms not found |
| T09 | Help | FAIL | row help not found |
| T18 | Delete account | FAIL | row delete account not found |
| T09 | Help list | FAIL | Help row not found |
| T19 | Delete account executed | SKIP | opened T18 and backed out; delete not executed |
| S03 | Signup flow | SKIP | skipped — account onboarded |

Signup S03–S18: SKIP — test account already onboarded.

## Plans covered

- Guided Full Body, Upper Body, Lower Body
- Guided Full Body with training place **No equipment**, then restored **At a Gym**
- Custom Full / Upper / Lower: Design blank, Save, Delete, Edit, Use
