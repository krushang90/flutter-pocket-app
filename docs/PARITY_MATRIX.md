# Pocket Flutter ↔ RN parity matrix

SoT: live `AuthNavigator` + `MemberNavigator` + migration map. Orphans (MPIN, FaceId, Diet, Progress, HomeGymNavigator) are out of scope.

Legend: **Wired** = live JWT path hits API (or intentional demo short-circuit) · **Gap** = being closed this pass · **Deferred** = documented skip

## Screens

| Flutter route / screen | RN SoT | Status |
|------------------------|--------|--------|
| `/splash` SplashScreen | Splash | Wired |
| `/login` LoginScreen | Login | Wired |
| `/otp` OtpScreen | Otp | Wired |
| `/onboarding/product` | ProductSelect | Wired |
| `/onboarding/membership` | MembershipSelect | Wired |
| `/onboarding/path` | PathChooser | Wired |
| `/onboarding/no-membership` | NoMembership | Wired |
| `/onboarding/home-plans` | HomePlans | Wired |
| `/onboarding/home-checkout` | HomeCheckout | Wired |
| `/onboarding/profile` | HomeOnboarding | Wired |
| `/onboarding/equipment` | EquipmentPrompt | Wired |
| `/onboarding/equipment-select` | EquipmentSelect | Wired |
| `/onboarding/plan` PlanReady | (Flutter step) | Wired |
| `/onboarding/plan-generating` | PlanGenerating | Wired |
| `/app/home` | Home tab | Wired |
| `/app/workout` | Workout tab | Wired |
| `/app/plan-setup` | My Equipments tab | Wired |
| `/app/settings` | Profile stack hub | Wired |
| Profile / Renewals / QR / Notifications / Help | Member stack | Wired |
| SettingsOffOn | Off/On prefs | Wired |
| ExerciseDetail / ActiveExercise / MyPlan / PlanRegenerate | Stack | Wired |
| MuscleFocus / CalendarFocus | Flutter extras | Wired |
| FaceId / MPIN / Diet / Progress / HomeGym tabs | Orphans | Deferred |

## Sheets / popups

| Sheet | Status |
|-------|--------|
| PocketSheet / PocketNotice | Wired |
| medicalReminder / missedDay / longBreak / checkIn | Wired |
| planReRun | Wired (Home when prefs dirty) |
| swapReason + swap picker | Wired |
| weightCheck | Wired (session local) |
| customPlanBuilder | Wired (preview + regenerate CTA) |
| Injuries / equipment catalog | Wired |
| Customize exercise | Wired |

## API (migration checklist)

| Endpoint | Status |
|----------|--------|
| POST `/member-app/otp/request\|verify` / signup / entitlements | Wired |
| GET `/auth/me` | Wired |
| POST `/auth/login` | Deferred (OTP-only) |
| GET\|PATCH `/home-gym/profile` | Wired |
| GET\|PUT `/home-gym/runtime` | Wired |
| GET `/home-gym/stats` | Wired (404 OK) |
| GET `/home-gym/content` | Wired (optional tip; 404 OK) |
| POST `/home-gym/avatar` | Wired |
| POST `/home-gym/push-token` | Deferred (no FCM) |
| POST `/home-gym/subscribe` | Wired |
| Equipment CRUD | Wired |
| GET `/home-gym/plans` | Wired |
| POST `/home-gym/plans/generate` | Wired |
| POST `/home-gym/plans/verify` | Wired (after generate; 404 soft-OK) |
| home-app plans/workout/progress | Wired as fallbacks |
| Other home-app aliases / diet / my-gym / members/me | Deferred |
