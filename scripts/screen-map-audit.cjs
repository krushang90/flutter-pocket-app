/**
 * Verify PLAN.md living map routes exist in lib/app/router.dart (+ tabs).
 * Run: node scripts/screen-map-audit.cjs
 */
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..');
const PLAN = path.join(ROOT, 'docs', 'PLAN.md');
const ROUTER = path.join(ROOT, 'lib', 'app', 'router.dart');
const REGISTRY = path.join(ROOT, 'lib', 'app', 'module_registry.dart');

const REQUIRED = [
  '/splash',
  '/login',
  '/otp',
  '/signup',
  '/signup/plan',
  '/app/home',
  '/app/workout',
  '/app/plan-setup',
  '/app/settings',
  '/app/help',
  '/app/help-answer',
  '/app/my-voice',
  '/app/my-voice-sent',
  '/app/muscle-focus',
  '/app/calendar-focus',
  '/app/week-plan',
  '/app/day-detail',
  '/app/workout-medical',
  '/app/workout-log',
  '/app/workout-hold',
  '/app/workout-swap',
  '/app/workout-skip',
  '/app/workout-paused',
  '/app/workout-cardio',
  '/app/workout-pro',
  '/app/workout-summary',
  '/app/workout-weight',
  '/app/workout-welcome',
  '/app/workout-rating',
  '/app/workout-body',
  '/app/plan-ended',
  '/app/membership',
  '/app/membership-trial',
  '/app/membership-change',
  '/app/membership-pay',
  '/app/membership-done',
  '/app/membership-autorenew',
  '/app/custom-plans',
  '/app/custom-setup',
  '/app/replace-consent',
  '/app/days-week',
  '/app/health-safety',
  '/app/plan-ready-new',
  '/app/equipment',
  '/app/add-equipment',
  '/app/exercises-changed',
  '/app/name',
  '/app/address',
  '/app/change-mobile',
  '/app/email',
  '/app/dob',
  '/app/gender',
  '/app/my-body',
  '/app/dont-show',
  '/app/favourites',
  '/app/reminders',
  '/app/safety-off',
  '/app/legal',
  '/app/new-consent',
  '/deletion-requested',
];

function extractRouterPaths(fileText) {
  const found = new Set();
  const re = /path:\s*'([^']+)'/g;
  let m;
  while ((m = re.exec(fileText))) {
    found.add(m[1]);
  }
  return found;
}

function main() {
  const routerText = fs.readFileSync(ROUTER, 'utf8');
  const registryText = fs.readFileSync(REGISTRY, 'utf8');
  const paths = new Set([
    ...extractRouterPaths(routerText),
    ...extractRouterPaths(registryText),
  ]);

  const missing = REQUIRED.filter((p) => !paths.has(p));
  const ok = missing.length === 0;

  console.log(
    JSON.stringify({
      ok,
      required: REQUIRED.length,
      routerPaths: paths.size,
      missing,
    }),
  );
  if (!ok) process.exit(1);
}

main();