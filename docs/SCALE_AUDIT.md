# Scale / speed / UI cross-check

Date: 2026-12-15. Scope: `flutter-pocket-app` only.

## Stack (keep)

| Layer | Choice |
|-------|--------|
| UI | Flutter + `material_ui` + bundled **Outfit** + `AppTheme` / `AppColors` |
| State | Riverpod (`select` on hot tabs) |
| Nav | go_router + StatefulShell + **lazy tab gates** |
| HTTP | Dio → Vercel API → Supabase |
| Local | SecureStorage (JWT) + SharedPreferences (prefs/gates/session) |
| Images | `cached_network_image` + mem cache; equipment/exercise from API only (logo + Outfit bundled) |

No second DB. Media from API URLs + bundled logo only.

## Dependencies

| Package | Verdict |
|---------|---------|
| flutter_riverpod, go_router, dio, secure_storage, shared_preferences | Keep |
| image_picker, url_launcher, qr_flutter, material_ui | Keep |
| cached_network_image | Keep (disk/memory image cache) |
| ~~google_fonts~~ | **Removed** — Outfit bundled in `assets/fonts/` |
| ~~cupertino_icons~~, ~~flutter_svg~~ | **Removed** (unused) |

## Folder layout

Feature-first (`auth`, `home`, `workout`, `plan_setup`, `settings`, `onboarding`, `equipment`) + `core/` + `app/`.

Typed UI helper: `features/workout/domain/exercise_view.dart`.

## Fixes applied

1. **Lazy tabs** — Plan Setup / Workout / Settings mount after first visit.
2. **Faster Home API** — stats/runtime/content/plans in parallel after profile.
3. **Pull-to-refresh** — keeps previous dashboard data.
4. **Debounced prefs** — local + runtime PATCH coalesced; explicit saves flush now.
5. **Debounced workout set edits** — 400ms idle persist.
6. **Image decode + cache** — `cached_network_image` + mem sizes (exercise/avatar).
7. **Dead deps removed** — cupertino_icons, flutter_svg, google_fonts.
8. **Bundled Outfit** — `assets/fonts/Outfit-Variable.ttf` (no runtime font fetch).
9. **`ref.watch(...select)`** — Home/Workout/ExerciseDetail avoid full-provider rebuilds.
10. **Workout list** — `SliverList.builder` + `ExerciseView` typed mapping.

## Still deferred

- Full typed API models (profile/plan) beyond `ExerciseView`
- Re-enable Impeller on physical Android after device QA (emulator stayed off)
- Split god screens (`plan_setup`, `profile`) into smaller widgets when editing next
