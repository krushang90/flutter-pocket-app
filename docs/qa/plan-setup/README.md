# Plan Setup QA (emulator + API)

**API:** `https://pocketgym-app-beige.vercel.app/api`  
**Login:** `9999999999` / OTP `123456`

## Automated

```bash
cd flutter-pocket-app
flutter test test/plan_setup_duration_test.dart
flutter test integration_test/plan_setup_duration_test.dart
cd ../Pocketgym-app
API_URL=https://pocketgym-app-beige.vercel.app/api node scripts/plan-scenario-custom-7d-60.cjs
API_URL=https://pocketgym-app-beige.vercel.app/api node scripts/plan-e2e-custom-app-flow.cjs
```

## Emulator checklist (screenshots in this folder)

| Step | Action | Screenshot |
|------|--------|------------|
| 1 | Plan Setup → confirm DURATION shows **only** 45, 60, 75, 90, 120 | `duration-chips-five.png` |
| 2 | Tap **Stay Fit** → 60 min → Guided Full Body → Generate | `goal-stay-guided-60.png` |
| 3 | Tap **Fat Loss** → 45 min → Generate | `goal-fat-guided-45.png` |
| 4 | Tap **Muscle Bldg.** → 60 min → Generate | `goal-muscle-guided-60.png` |
| 5 | Custom 7d → Save → consent → W01 Day 1 | `custom-7d-w01-d1.png` |
| 6 | Equipment tick count → Plan Setup | `equipment-plan-setup.png` |

Capture (Android):

```bash
adb exec-out screencap -p > docs/qa/plan-setup/<name>.png
```