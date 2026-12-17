# Flutter member APK migration map

Updated after GYM-112 folder split (Option A). SoT for a Flutter-only Pocket member APK. Web dashboard, `apps/mobile`, and gym staff apps are **out of scope**.

**Live API base (keep):** `https://gym-management-pink.vercel.app/api`

**Flutter work folder:** `flutter-pocket-app/` only (this repo sibling). RN `GymManagement/apps/member` is reference-only.

---

## Frontend — rebuild in Flutter

Repo: `GymManagement` (Expo RN today)

| What | Path |
|------|------|
| App root | `apps/member/` |
| Screens | `apps/member/src/screens/` (`auth/`, `home/`, `tabs/`, `secondary/`) |
| Navigation | `apps/member/src/navigation/` (`AuthNavigator`, `MemberNavigator`, `HomeGymNavigator`, `RootNavigator`) |
| Sheets / UI pieces | `apps/member/src/components/` |
| Auth + workout state | `apps/member/src/context/` |
| Local data / SecureStore / sync | `apps/member/src/data/` (incl. `pocketBackendSync.ts`, `final9Runtime.ts`, `homeWorkoutProgress.ts`) |
| Auth helpers | `apps/member/src/auth/` |
| Theme | `apps/member/src/theme.ts` |
| App / EAS config | `apps/member/app.json`, `apps/member/eas.json` |
| Shared API client (contract) | `packages/mobile-shared/src/api.ts` |
| Shared package entry | `packages/mobile-shared/src/index.ts` |

Flutter should mirror `apps/member` UI/flows and call the **same routes** listed in `packages/mobile-shared/src/api.ts`.

---

## Backend — keep on Vercel (do not rebuild for Flutter v1)

| What | Path |
|------|------|
| **Ownership home (logic)** | `packages/member-apk-backend/` (`@gymflow/member-apk-backend`) |
| Handlers | `packages/member-apk-backend/src/routes/home-gym/` |
| Compat handlers | `packages/member-apk-backend/src/routes/home-app/` |
| OTP / signup / entitlements | `packages/member-apk-backend/src/routes/member-app/` |
| Pocket libs (Final9, planner, home-gym*) | `packages/member-apk-backend/src/lib/` |
| **Live Next stubs (URLs)** | `app/api/home-gym/`, `app/api/home-app/`, `app/api/member-app/` |
| Shared auth (web + APK) | `app/api/auth/` |
| Compat re-exports | `lib/home-gym*.ts`, `lib/final9/*`, etc. |
| Monorepo map | `member-apk/README.md` |

Handlers live in the package; HTTP paths stay on the thin App Router stubs so the Flutter app keeps the same URLs.

---

## API checklist (from `packages/mobile-shared/src/api.ts`)

Base: `https://gym-management-pink.vercel.app/api`

### Auth
- `POST /auth/login`
- `GET /auth/me`

### Member app
- `POST /member-app/otp/request`
- `POST /member-app/otp/verify`
- `POST /member-app/signup`
- `GET /member-app/entitlements`

### Home-gym (primary Pocket)
- `GET|PATCH /home-gym/profile`
- `GET|PUT /home-gym/runtime`
- `GET /home-gym/content`
- `GET /home-gym/stats`
- `POST /home-gym/avatar`
- `POST /home-gym/push-token`
- `POST /home-gym/subscribe`
- `GET|POST /home-gym/equipment`
- `DELETE /home-gym/equipment/:id`
- `GET /home-gym/plans`
- `POST /home-gym/plans/generate`
- `POST /home-gym/plans/verify`

### Home-app (legacy aliases — same backend)
- `GET /home-app/entitlements`
- `GET /home-app/plans`
- `POST /home-app/subscribe`
- `GET|PUT|PATCH /home-app/profile`
- `GET|POST /home-app/equipment`
- `DELETE /home-app/equipment/:id`
- `POST /home-app/plans/generate` (client helper; prefer `/home-gym/plans/generate`)
- `GET /home-app/workout`
- `GET /home-app/diet`
- `GET /home-app/progress`

---

## One-line map

- **UI to rebuild:** `apps/member/src/`
- **API contract:** `packages/mobile-shared/src/api.ts`
- **Server logic:** `packages/member-apk-backend/src/`
- **Live URLs:** `app/api/home-gym|home-app|member-app|auth` → same Vercel base
- **Do not migrate as the member app:** `apps/mobile/`, `apps/gym/`, dashboard web

## Flutter target

- App: `flutter-pocket-app/`
- Service layer: `lib/core/network/member_api.dart` (mirrors checklist above)
