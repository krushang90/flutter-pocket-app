# Pocket (Flutter)

Scratch Flutter frontend for the Pocket member app.  
**Work only in this folder.** `react-native-pocket-app` is reference-only.

## Brand
- Logo: `assets/images/pocket-logo.png`
- Navy `#212943` · Orange `#F26522` · Teal `#209494`

## Run
```bash
flutter pub get
flutter run -d chrome
# Android when SDK ready:
flutter run -d android
```

API base: none by default (old Vercel host removed).  
Default API: `https://pocketgym-app-beige.vercel.app/api`  
Override: `--dart-define=API_URL=https://pocketgym-app-beige.vercel.app/api`

## Phone APK (release, arm64)
APKs are not committed to git (`dist/` is ignored). Build locally:
```bash
flutter build apk --release --target-platform android-arm64
mkdir dist 2>nul
copy build\app\outputs\flutter-apk\app-release.apk dist\pocket-member-beige-<version>-arm64.apk
```
Current handoff name example: `dist/pocket-member-beige-0.1.10-arm64.apk` (rebuild after Nest `main` deploy + custom-plan fixes)

## Release branch (GitHub)

- **`main`** is the release branch for APK handoff.
- Develop on a feature branch (e.g. `cursor/pocket-new-apk-b275`), open a PR to **`main`**, merge, then build the APK from **`main`**.
- After merging Nest `Pocketgym-app` to `main`, confirm Vercel beige Production SHA matches, run `plan-e2e-custom-app-flow.cjs` and `plan-e2e-custom-upper-5-fat-loss.cjs` on beige, then build the APK from this branch (see `Pocketgym-app/docs/DEPLOY_BEIGE.md`).

## Add / remove a module
1. Create `lib/features/<name>/` with data/domain/presentation + `*_module` wiring
2. Toggle `lib/app/module_flags.dart`
3. Register in `lib/app/module_registry.dart` / router
4. Update `docs/PLAN.md`, `CHANGELOG.md`, `FEATURES.md`, `MINDMAP.md`

## Docs
See `docs/AGENTS.md` before AI or large edits.
