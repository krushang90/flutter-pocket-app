# AGENTS.md — rules for AI working on Pocket Flutter

## Work folder (hard)
- **All edits only in** `flutter-pocket-app/`
- Migration map: `docs/flutter-member-apk-migration-map.md`
- RN / GymManagement `apps/member` + `packages/mobile-shared` are **reference only** — do not write there unless the user explicitly asks
- **Never** touch `apps/gym`, `apps/mobile`, web dashboard, or backend rewrite unless the user explicitly asks
- **Never** do C-drive cleanup or Android Studio/SDK moves unless the user explicitly asks
- Product scope = Pocket **Member APK** only (auth → home-gym onboarding → tabs + secondary)

## Product rules
- Frontend only; **live JWT → real API**; demo fixtures only for `MockAuth` / `mock-demo-token`
- API contract: same routes as `packages/mobile-shared/src/api.ts` via `lib/core/network/member_api.dart`
- Brand: `assets/images/pocket-logo.png`, colors navy `#212943`, orange `#F26522`, teal `#209494`
- Modular: add/remove via `ModuleFlags` + `ModuleRegistry` — never silently break Done features

## Before changing code
1. Read `docs/FEATURES.md`, `docs/MINDMAP.md`, this file
2. Log intent in `docs/PLAN.md`
3. Touch only the target module (+ registry/flags if needed)

## After changing code
1. Update `docs/CHANGELOG.md` (newest first)
2. Update `FEATURES.md` / `MINDMAP.md` if structure or status changed
3. Run `flutter analyze` and relevant smoke checks

## API / DB failures
- If API connect, auth, CORS, 401, timeout, or backend/DB issues occur → **stop and tell the user** with endpoint + error
- Do not invent fake production data or silent bypasses
- User will help with credentials / env / backend

## Architecture
- UI + data layers; repositories; ViewModels; dumb widgets
- Riverpod for DI/state; go_router for navigation
- Adaptive layout by window size (`MediaQuery` / `LayoutBuilder`), not phone/tablet device checks
