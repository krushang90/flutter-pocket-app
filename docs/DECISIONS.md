# DECISIONS.md

## D001 — Scratch Flutter in flutter-pocket-app only
RN is read-only reference. All code/docs live here.

## D002 — Frontend-only + API-first
Canonical data from Pocket Nest: `https://pocketgym-app-beige.vercel.app/api`. No embedded backend in the app.

## D003 — Brand from pocket-logo.png
Colors: navy `#212943`, orange `#F26522`, teal `#209494`. No RN indigo.

## D004 — Modular ModuleRegistry
Add/remove modules via flags + registry so Done features stay intact.

## D005 — State / nav
Riverpod + go_router (Flutter-recommended navigation; DI via Riverpod).

## D006 — API failures escalate to user
Do not fake data; ask user for backend/API help.
