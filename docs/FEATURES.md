# FEATURES.md — inventory (Done = protected)

Status: `Done` | `Partial` | `WIP` | `Planned` | `Skip`

**IA source of truth:** GymManagement commit **`d9dc32d`** — Pocket **0.6.48** / versionCode **109** (`git show d9dc32d:apps/member/...`). Navigators: AuthNavigator + MemberNavigator (30 screens) + overlay inventory.

**Parity detail:** [`PARITY_MATRIX.md`](PARITY_MATRIX.md)

## Shell / platform
| Feature | Status | Module |
|---------|--------|--------|
| Tabs: Home / Workout / Plan Setup / Settings | Done | app |
| Profile / Off-On / Renewals / Notifications / Help stack | Done | settings |
| Dio + token store | Done | core |

## Auth (14 screens)
| Feature | Status |
|---------|--------|
| Splash, Login, OTP | Done |
| ProductSelect | Done |
| MembershipSelect, PathChooser, NoMembership | Done |
| HomePlans, HomeCheckout | Done |
| HomeOnboarding, EquipmentPrompt, EquipmentSelect | Done |
| PlanReady, PlanGenerating (+ prefs seed + verify) | Done |

## Core tabs + stack
| Feature | Status |
|---------|--------|
| Home, Workout, Plan Setup, Settings | Done |
| Profile, Renewals, AttendanceQr, Notifications, Help | Done |
| SettingsOffOn | Done |
| ExerciseDetail, ActiveExercise, PlanRegenerate, MyPlan | Done |
| MuscleFocus, CalendarFocus | Done |

## Overlays (0.6.48)
| Feature | Status |
|---------|--------|
| PocketSheet / PocketNoticeSheet | Done |
| Final9 Home sheets (Medical, Missed, ReRun, LongBreak, SwapReason, Weight, CheckIn, CustomPlan) | Done |
| Swap exercise sheet (wired from ActiveExercise) | Done |
| Replace / Customize / ExerciseList sheets | Done |
| SwapUndoToast, AiCheckToast, CircularRestClock | Done |
| Injuries / equipment catalog / thumb preview / media fullscreen | Done |
| Home reminder banner + content tip + native confirms | Done |

## API surface (home-gym primary)
| Endpoint | Status |
|----------|--------|
| OTP request/verify/signup, entitlements, GET `/members/me` (Nest) | Done |
| Profile GET\|PATCH, runtime GET\|PUT, stats, avatar, subscribe | Done |
| Equipment CRUD, plans GET, plans/generate, plans/verify | Done |
| Content GET (optional tip; 404 OK) | Done |
| home-app plans/workout/progress fallbacks | Done |
| POST `/auth/login` (password) | Skip — OTP-only |
| POST `/home-gym/push-token` | Skip — no FCM yet |
| Unused home-app aliases / diet / my-gym | Skip |
| Catalog options/help/injuries/medical (Nest) | Done |
| Nest sessions start/today/week/log/swap/skip/complete | Done |

## Skip
| Feature | Note |
|---------|------|
| FaceId / MPIN / Diet / MyGym / Progress | Unwired in APK root |
| Legacy HomeGym tabs | Unwired |
| Git push | Local-only |
