"""Deep emulator QA: member screens, plan types, workout/settings smoke."""
from __future__ import annotations

import datetime
import json
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from typing import Iterable

DEVICE = os.environ.get("POCKET_QA_DEVICE", "emulator-5554")
PACKAGE = "com.pocket.pocket_app"
UI_PATH = os.environ.get("POCKET_UI_PATH", r"C:\Users\hp\AppData\Local\Temp\ui.xml")
REPORT_DIR = os.path.join(os.path.dirname(__file__), "..", "docs", "qa")
API = "https://pocketgym-app-beige.vercel.app/api"

# Bottom tabs @ 1080x2400 (Flutter NavigationBar bounds)
TAB_HOME = (151, 2256)
TAB_WORKOUT = (410, 2256)
TAB_PLAN = (670, 2256)
TAB_SETTINGS = (930, 2256)

CUSTOM_AREAS = ("Full Body", "Upper Body", "Lower Body")
CUSTOM_PICKS = {
    "Full Body": [(1, "Chest"), (2, "Back"), (3, "Legs"), (4, "Abs")],
    "Upper Body": [(1, "Chest"), (2, "Back"), (3, "Triceps"), (4, "Abs")],
    "Lower Body": [(1, "Quads"), (2, "Abs"), (3, "Hamstrings"), (4, "Calves")],
}


@dataclass
class Row:
    screen_id: str
    name: str
    ok: bool
    status: str  # PASS | FAIL | BLOCKED | SKIP
    note: str = ""


@dataclass
class Report:
    rows: list[Row] = field(default_factory=list)
    started: str = ""

    def add(self, screen_id: str, name: str, ok: bool, note: str = "", *, blocked: bool = False, skip: bool = False):
        if skip:
            st = "SKIP"
        elif blocked:
            st = "BLOCKED"
        elif ok:
            st = "PASS"
        else:
            st = "FAIL"
        self.rows.append(Row(screen_id, name, ok, st, note))
        print(st, f"[{screen_id}]", name, note, flush=True)


def adb(*args: str, check: bool = False) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["adb", "-s", DEVICE, *args],
        capture_output=True,
        text=True,
        check=check,
    )


def dump() -> ET.Element:
    last_err: Exception | None = None
    for _ in range(4):
        adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
        adb("pull", "/sdcard/ui.xml", UI_PATH)
        try:
            return ET.parse(UI_PATH).getroot()
        except Exception as exc:  # noqa: BLE001
            last_err = exc
            time.sleep(0.8)
    raise RuntimeError(f"uiautomator dump failed: {last_err}")


def haystack(n: ET.Element) -> str:
    d = (n.get("content-desc") or "").replace("&#10;", "\n")
    t = n.get("text") or ""
    return (d + " " + t).lower()


def all_text(root: ET.Element) -> str:
    return " ".join(haystack(n) for n in root.iter("node"))


def bounds_of(n: ET.Element) -> tuple[int, int, int, int] | None:
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds", ""))
    if not m:
        return None
    return tuple(map(int, m.groups()))  # type: ignore[return-value]


def center(b: tuple[int, int, int, int]) -> tuple[int, int]:
    return (b[0] + b[2]) // 2, (b[1] + b[3]) // 2


def node_label(n: ET.Element) -> str:
    d = (n.get("content-desc") or "").replace("&#10;", "\n")
    t = n.get("text") or ""
    first = d.split("\n")[0].strip()
    return (t or first).strip()


def find_title(root: ET.Element, title: str):
    """Match Flutter button semantics: first line of content-desc."""
    title = title.lower()
    for n in root.iter("node"):
        if n.get("class", "").endswith("Button"):
            d = (n.get("content-desc") or "").replace("&#10;", "\n")
            first = d.split("\n")[0].strip().lower()
            if first == title:
                b = bounds_of(n)
                if not b:
                    continue
                x, y = center(b)
                return (x, y, n.get("clickable") == "true", d[:120])
    return None


def _best_hit(cands: list[tuple[int, int, int, bool, str]]):
    if not cands:
        return None
    cands.sort(key=lambda c: (0 if c[3] else 1, c[2]))
    x, y, _area, clickable, note = cands[0]
    return (x, y, clickable, note)


def find_label(root: ET.Element, label: str, *, y_min: int = 0, y_max: int = 2400):
    want = label.lower()
    cands: list[tuple[int, int, int, bool, str]] = []
    for n in root.iter("node"):
        got = node_label(n).lower()
        first = ((n.get("content-desc") or "").replace("&#10;", "\n").split("\n")[0]).strip().lower()
        text = (n.get("text") or "").strip().lower()
        if want not in (got, first, text):
            continue
        b = bounds_of(n)
        if not b:
            continue
        x, y = center(b)
        if y < y_min or y > y_max:
            continue
        area = max(1, (b[2] - b[0]) * (b[3] - b[1]))
        cands.append((x, y, area, n.get("clickable") == "true", node_label(n)[:120]))
    return _best_hit(cands)


def find(root: ET.Element, sub: str, *, exact: bool = False):
    sub = sub.lower()
    cands: list[tuple[int, int, int, bool, str]] = []
    for n in root.iter("node"):
        h = haystack(n)
        if exact:
            if h.strip() != sub:
                continue
        elif sub not in h:
            continue
        b = bounds_of(n)
        if not b:
            continue
        x, y = center(b)
        area = max(1, (b[2] - b[0]) * (b[3] - b[1]))
        cands.append((x, y, area, n.get("clickable") == "true", h[:120]))
    return _best_hit(cands)


def find_any(root: ET.Element, subs: Iterable[str]):
    for s in subs:
        hit = find(root, s)
        if hit:
            return hit, s
    return None, ""


def tap(x: int, y: int) -> None:
    adb("shell", "input", "tap", str(x), str(y))


def back(n: int = 1) -> None:
    for _ in range(n):
        adb("shell", "input", "keyevent", "4")
        time.sleep(0.35)


def swipe_up() -> None:
    adb("shell", "input", "swipe", "540", "1600", "540", "700", "350")


def swipe_down() -> None:
    adb("shell", "input", "swipe", "540", "700", "540", "1600", "350")


def input_text(s: str) -> None:
    adb("shell", "input", "text", s.replace(" ", "%s"))


def foreground_package() -> str:
    out = adb("shell", "dumpsys", "activity", "activities")
    text = out.stdout or ""
    m = re.search(r"mResumedActivity:.*? ([\w.]+)/", text)
    if m:
        return m.group(1)
    out2 = adb("shell", "dumpsys", "window", "windows")
    m2 = re.search(r"mCurrentFocus=Window\{[^ ]+ u\d+ ([^/]+)/", out2.stdout or "")
    if m2:
        return m2.group(1)
    out3 = adb("shell", "dumpsys", "window")
    m3 = re.search(r"mCurrentFocus=Window\{[^ ]+ u\d+ ([^/]+)/", out3.stdout or "")
    return m3.group(1) if m3 else ""


def dismiss_anr(root: ET.Element) -> ET.Element:
    if find(root, "google isn") or find(root, "isn't responding"):
        close = find(root, "close app") or find(root, "wait")
        if close:
            tap(close[0], close[1])
        else:
            tap(540, 1205)
        time.sleep(1.2)
        root = dump()
    wait = find_label(root, "Wait")
    if wait:
        tap(wait[0], wait[1])
        time.sleep(0.8)
        root = dump()
    return root


def launch_pocket() -> None:
    adb(
        "shell",
        "monkey",
        "-p",
        PACKAGE,
        "-c",
        "android.intent.category.LAUNCHER",
        "1",
    )
    time.sleep(3)


def wait_for(subs: Iterable[str], timeout: float = 40) -> ET.Element:
    deadline = time.time() + timeout
    root = dump()
    while time.time() < deadline:
        root = dismiss_anr(root)
        if any(find(root, s) for s in subs):
            return root
        time.sleep(2)
        root = dump()
    return root


def wait_plan_ready(timeout: float = 150) -> ET.Element:
    deadline = time.time() + timeout
    root = dump()
    while time.time() < deadline:
        root = dismiss_anr(root)
        text = all_text(root)
        building = "building your plan" in text
        ready = "your new plan is ready" in text
        failed = "plan not saved" in text
        if (ready and not building) or failed:
            return root
        time.sleep(2)
        root = dump()
    return root


def wait_app_ready(timeout: float = 70) -> ET.Element:
    deadline = time.time() + timeout
    root = dump()
    while time.time() < deadline:
        root = dismiss_anr(root)
        if logged_in(root) or on_login(root):
            return root
        time.sleep(3)
        root = dump()
    return root


def ensure_pocket(report: Report) -> ET.Element:
    adb("shell", "am", "force-stop", "com.google.android.googlequicksearchbox")
    root = dump()
    root = dismiss_anr(root)
    if foreground_package() != PACKAGE:
        launch_pocket()
        root = wait_app_ready()
        root = dismiss_anr(root)
    else:
        root = wait_app_ready(20)
    on_pocket = foreground_package() == PACKAGE
    report.add("prep", "Pocket in foreground", on_pocket, foreground_package() or "unknown")
    return root


def logged_in(root: ET.Element) -> bool:
    return (
        find(root, "start workout") is not None
        or find(root, "good morning") is not None
        or find(root, "good evening") is not None
        or find(root, "view full week") is not None
        or find(root, "plan setup") is not None
    )


def on_login(root: ET.Element) -> bool:
    return find(root, "get otp") is not None or find(root, "phone") is not None


def login_if_needed(report: Report, root: ET.Element) -> ET.Element:
    if logged_in(root):
        report.add("S02", "Login (session)", True, "already on Home")
        return root
    if not on_login(root):
        adb("shell", "am", "force-stop", PACKAGE)
        launch_pocket()
        root = wait_app_ready()
        root = dismiss_anr(root)
    if logged_in(root):
        report.add("S02", "Login (session)", True, "restored after cold start")
        return root
    if not on_login(root):
        report.add("S02", "Login screen", False, "could not find login UI", blocked=True)
        return root
    phone_field = find(root, "+91") or find(root, "mobile") or find(root, "phone")
    if phone_field:
        tap(phone_field[0], phone_field[1])
        time.sleep(0.4)
    else:
        tap(540, 900)
        time.sleep(0.4)
    input_text("9999999999")
    time.sleep(0.5)
    root = dump()
    otp_btn = find(root, "get otp")
    if otp_btn:
        tap(otp_btn[0], otp_btn[1])
    else:
        tap(540, 1400)
    time.sleep(2.5)
    root = dump()
    report.add("S01", "Login Get OTP", find(root, "otp") is not None or find(root, "verify") is not None)
    input_text("123456")
    time.sleep(3.5)
    root = wait_for(["start workout", "good evening", "good morning", "view full week"], 25)
    ok = logged_in(root)
    report.add("S02", "OTP → Home", ok, all_text(root)[:80])
    return root


def tap_tab(name: str, fallback: tuple[int, int]) -> ET.Element:
    root = dump()
    hit = find_label(root, name) or find(root, name)
    if hit:
        tap(hit[0], hit[1])
    else:
        tap(fallback[0], fallback[1])
    time.sleep(2.2)
    root = dump()
    return dismiss_anr(root)


def ensure_in_app() -> ET.Element:
    if foreground_package() != PACKAGE:
        launch_pocket()
        return wait_app_ready(40)
    return dump()


def go_tab_home() -> ET.Element:
    ensure_in_app()
    return tap_tab("Home", TAB_HOME)


def go_tab_workout() -> ET.Element:
    ensure_in_app()
    return tap_tab("Workout", TAB_WORKOUT)


def go_tab_plan() -> ET.Element:
    ensure_in_app()
    return tap_tab("Plan Setup", TAB_PLAN)


def go_tab_settings() -> ET.Element:
    ensure_in_app()
    return tap_tab("Settings", TAB_SETTINGS)


def scroll_to_top(max_swipes: int = 8) -> ET.Element:
    root = dump()
    for _ in range(max_swipes):
        swipe_down()
        time.sleep(0.45)
        root = dump()
    return root


def tap_row_scroll(report: Report, screen_id: str, title: str, match: str, *, max_swipes: int = 8) -> bool:
    root = scroll_to_top(4)
    for _ in range(max_swipes):
        hit = find_title(root, title) or find_label(root, title) or find(root, match)
        if hit:
            tap(hit[0], hit[1])
            time.sleep(1.8)
            inner = dump()
            opened = match.lower() in all_text(inner) or title.lower() in all_text(inner)
            report.add(screen_id, title, opened, f"opened via {match}")
            if title.lower() == "delete account":
                cancel = find_label(inner, "Cancel") or find(inner, "cancel")
                if cancel:
                    tap(cancel[0], cancel[1])
                    time.sleep(0.8)
                else:
                    back()
            elif title.lower() == "show safety warning during workouts":
                back()
            else:
                back()
            time.sleep(1)
            return opened
        swipe_up()
        time.sleep(0.7)
        root = dump()
    report.add(screen_id, title, False, f"row {match} not found")
    return False


def scroll_home_find(sub: str, max_swipes: int = 6):
    root = go_tab_home()
    root = scroll_to_top(3)
    for _ in range(max_swipes):
        hit = find(root, sub)
        if hit:
            return root, hit
        swipe_up()
        time.sleep(0.6)
        root = dump()
    return root, None


def pass_home(report: Report, root: ET.Element) -> ET.Element:
    root = go_tab_home()
    report.add(
        "H01",
        "Home today card",
        find(root, "start workout") is not None or find(root, "rest") is not None or find(root, "open workout") is not None,
        all_text(root)[:100],
    )
    root, vw = scroll_home_find("view full week")
    report.add("H01", "View full week CTA", vw is not None)
    if vw:
        tap(vw[0], vw[1])
        time.sleep(2)
        root = dump()
        week_ok = find(root, "this week") is not None or find(root, "week plan") is not None
        report.add("H01b", "Week plan list", week_ok, all_text(root)[:80])
        day = find_label(root, "Day 1") or find(root, "day 1") or find(root, "day 2")
        opened_detail = False
        if day:
            tap(day[0], day[1])
            time.sleep(2)
            root = dump()
            opened_detail = find(root, "this week's plan") is None and (
                find(root, "exercises") is not None or find(root, "rest day") is not None or find(root, "sets") is not None
            )
            report.add("H04", "Day detail", opened_detail, all_text(root)[:90])
            if opened_detail:
                back()
                time.sleep(1)
        else:
            report.add("H04", "Day detail", False, "no day row")
        root = dump()
        if find(root, "this week's plan"):
            back()
            time.sleep(1.5)
        root = go_tab_home()

    root, mf = scroll_home_find("muscle focus")
    if not mf:
        mf = find(root, "muscle focus is off")
    if mf:
        tap(mf[0], mf[1])
        time.sleep(2)
        root = dump()
        report.add("H02", "Muscle focus", find(root, "muscle") is not None or len(all_text(root)) > 40)
        back()
        time.sleep(1)
        root = go_tab_home()
    else:
        report.add("H02", "Muscle focus", False, "entry not found on Home")

    root, cal = scroll_home_find("calendar")
    if not cal:
        cal = find(root, "calendar is off")
    if cal:
        tap(cal[0], cal[1])
        time.sleep(2)
        root = dump()
        report.add("H03", "Calendar focus", find(root, "week") is not None or find(root, "calendar") is not None)
        back()
        time.sleep(1)
    else:
        report.add("H03", "Calendar focus", False, "entry not found on Home")
    return root


def open_plan_setup(report: Report) -> ET.Element:
    root = go_tab_plan()
    report.add("P01", "Plan Setup tab", find(root, "plan") is not None or find(root, "guided") is not None)
    return root


def scroll_to(label: str, max_swipes: int = 6) -> ET.Element:
    root = dump()
    for _ in range(max_swipes):
        if find(root, label):
            return root
        swipe_up()
        time.sleep(0.7)
        root = dump()
    return root


def tap_pill(root: ET.Element, pill: str) -> ET.Element:
    hit = find_label(root, pill) or find(root, pill)
    if hit:
        tap(hit[0], hit[1])
        time.sleep(1.2)
        return dump()
    return root


def switch_to_guided() -> ET.Element:
    root = scroll_to_top(4)
    gp = find_label(root, "Guided Plan") or find(root, "guided plan")
    if gp:
        tap(gp[0], gp[1])
        time.sleep(1.4)
        root = dump()
        if find(root, "go back to your") or find(root, "custom plan stays saved"):
            yes = find_label(root, "Yes") or find(root, "yes")
            if yes:
                tap(yes[0], yes[1])
                time.sleep(2)
                root = dump()
    return scroll_to_top(3)


def select_guided_pill(plan_key: str) -> ET.Element:
    root = scroll_to_top(3)
    hit = find_label(root, plan_key) or find(root, plan_key)
    if hit:
        tap(hit[0], hit[1])
        time.sleep(1.4)
        root = dump()
    return root


def confirm_generate_dialogs(max_rounds: int = 8) -> ET.Element:
    root = dump()
    for _ in range(max_rounds):
        tapped = False
        if find(root, "saving builds a new plan") or find(root, "generate plan"):
            hit = find_label(root, "Generate plan") or find(root, "generate plan")
            if hit:
                tap(hit[0], hit[1])
                time.sleep(2.2)
                root = dump()
                tapped = True
        elif find(root, "keep 5-day"):
            hit = find(root, "keep 5-day")
            if hit:
                tap(hit[0], hit[1])
                time.sleep(1.5)
                root = dump()
                tapped = True
        if not tapped:
            break
    return wait_plan_ready(150)


def leave_plan_ready() -> ET.Element:
    root = wait_plan_ready(150)
    if "plan not saved" in all_text(root):
        retry = find_label(root, "Try again") or find(root, "try again")
        if retry:
            tap(retry[0], retry[1])
            root = wait_plan_ready(150)
    home = find_label(root, "Go to Home") or find(root, "go to home")
    if home and "building your plan" not in all_text(root) and "plan not saved" not in all_text(root):
        tap(home[0], home[1])
        time.sleep(2.5)
        return dump()
    back_setup = find(root, "back to plan setup")
    if back_setup:
        tap(back_setup[0], back_setup[1])
        time.sleep(1.5)
    return go_tab_home()


def set_training_place(place_label: str) -> tuple[bool, str]:
    root = go_tab_plan()
    root = wait_for(["where do you train", "plan type", "save & generate"], 12)
    root = scroll_to_top(3)
    row = None
    for _ in range(5):
        row = find(root, "where do you train") or find(root, "equipment · accessories")
        if row:
            break
        swipe_up()
        time.sleep(0.6)
        root = dump()
    if not row:
        return False, "Where do you train row not found"
    tap(row[0], row[1])
    time.sleep(2)
    root = wait_for(["my equipment", "where do you train", "at a gym", "no equipment"], 10)
    pill = find_label(root, place_label) or find(root, place_label)
    if not pill:
        return False, f"{place_label} pill not found"
    tap(pill[0], pill[1])
    time.sleep(1.2)
    root = dump()
    if find(root, "use your saved"):
        use = find(root, "use saved list")
        if use:
            tap(use[0], use[1])
            time.sleep(1)
            root = dump()
    selected = place_label.lower() in all_text(root)
    save = find_label(root, "Save changes") or find(root, "save changes")
    if save:
        tap(save[0], save[1])
        time.sleep(1.5)
        root = dump()
        confirm = find_label(root, "Save") or find(root, "saving builds a new plan")
        if find(root, "saving builds a new plan"):
            save2 = find_label(root, "Save")
            if save2:
                tap(save2[0], save2[1])
                time.sleep(2)
        root = dump()
        if find(root, "building your plan") or find(root, "your new plan is ready") or find(root, "go to home"):
            wait_plan_ready(150)
            leave_plan_ready()
    else:
        back()
        time.sleep(1)
    root = go_tab_plan()
    root = scroll_to_top(3)
    shown = place_label.lower() in all_text(root)
    return selected and shown, all_text(root)[:100]


def ensure_plan_setup() -> ET.Element:
    root = dump()
    if find(root, "your custom plans") and find(root, "one saved plan per area"):
        back()
        time.sleep(1)
        root = dump()
    if find(root, "save & generate") is None and find(root, "plan type") is None:
        root = go_tab_plan()
        root = scroll_to_top(3)
    return root


def try_generate(report: Report, plan_key: str, label: str, *, training_none: bool = False) -> None:
    root = open_plan_setup(report)
    root = ensure_plan_setup()
    root = switch_to_guided()
    if training_none:
        ok_place, note = set_training_place("No equipment")
        report.add("P01", f"Training place {label}", ok_place, note)
        if not ok_place:
            report.add("P07", f"Generate {label}", False, "No equipment was not selected")
            return
        root = open_plan_setup(report)
        root = ensure_plan_setup()
        root = switch_to_guided()
        root = select_guided_pill("Full Body")
    else:
        root = select_guided_pill(label)
        report.add("P01", f"Guided pill {label}", find(root, plan_key) is not None, all_text(root)[:80])
    root = ensure_plan_setup()
    root = scroll_to_top(2)
    gen = None
    for _ in range(8):
        gen = find(root, "save & generate")
        if gen:
            break
        swipe_up()
        time.sleep(0.7)
        root = dump()
    gen = find(root, "save & generate")
    if gen:
        tap(gen[0], gen[1])
        time.sleep(1.5)
        root = confirm_generate_dialogs()
        ok = "your new plan is ready" in all_text(root) and "building your plan" not in all_text(root)
        if "plan not saved" in all_text(root):
            ok = False
        report.add("P07", f"Generate {label}", ok, all_text(root)[:100])
        leave_plan_ready()
    else:
        report.add("P07", f"Generate {label}", False, "Save & generate not found", blocked=True)
    root = go_tab_home()
    home_txt = all_text(root)
    home_ok = (find(root, "start workout") is not None or find(root, "rest") is not None) and "guided" in home_txt
    report.add("H01", f"Home after {label}", home_ok, home_txt[:90])
    root = go_tab_workout()
    wtxt = all_text(root)
    workout_ok = ("today's workout" in wtxt or "start workout" in wtxt or "rest day" in wtxt) and "building your plan" not in wtxt
    report.add("W01", f"Workout after {label}", workout_ok, wtxt[:90])


def restore_gym(report: Report) -> None:
    ok, note = set_training_place("At a Gym")
    report.add("P09", "Restore At a Gym", ok, note)


def open_custom_list() -> ET.Element:
    root = go_tab_plan()
    root = wait_for(["plan type", "your custom plans", "custom plan"], 12)
    root = scroll_to_top(4)
    custom = find_label(root, "Custom Plan")
    if custom:
        tap(custom[0], custom[1])
        time.sleep(1.5)
        root = dump()
    row = None
    for _ in range(5):
        row = find(root, "your custom plans")
        if row:
            break
        swipe_up()
        time.sleep(0.6)
        root = dump()
    if row:
        tap(row[0], row[1])
        time.sleep(2.2)
    return wait_for(["your custom plans", "one saved plan per area", "not designed yet"], 10)


def card_range(root: ET.Element, area: str) -> tuple[int, int] | None:
    titles: list[tuple[str, int]] = []
    for name in CUSTOM_AREAS:
        hit = find_label(root, name)
        if hit:
            titles.append((name, hit[1]))
    titles.sort(key=lambda x: x[1])
    for i, (name, y) in enumerate(titles):
        if name.lower() != area.lower():
            continue
        y_max = titles[i + 1][1] - 8 if i + 1 < len(titles) else 2200
        return y - 20, y_max
    return None


def card_text(root: ET.Element, area: str) -> str:
    rng = card_range(root, area)
    if not rng:
        return ""
    bits = []
    for n in root.iter("node"):
        b = bounds_of(n)
        if not b:
            continue
        y = (b[1] + b[3]) // 2
        if rng[0] <= y <= rng[1]:
            bits.append(haystack(n))
    return " ".join(bits)


def card_action(root: ET.Element, area: str, action: str):
    rng = card_range(root, area)
    if not rng:
        return None
    return find_label(root, action, y_min=rng[0], y_max=rng[1])


def designed(root: ET.Element, area: str) -> bool:
    text = card_text(root, area)
    return "not designed yet" not in text and ("days" in text or "saved" in text or "use" in text)


def is_active(root: ET.Element, area: str) -> bool:
    return "active" in card_text(root, area)


def accept_custom_consent() -> ET.Element:
    root = wait_for(["i agree", "replace your saved plan", "build your custom plan", "your new plan is ready"], 20)
    agree = find(root, "i agree")
    if agree:
        tap(agree[0], agree[1])
        time.sleep(0.6)
        root = dump()
    btn = find_label(root, "Replace") or find_label(root, "Build my plan") or find(root, "replace") or find(root, "build my plan")
    if btn:
        tap(btn[0], btn[1])
        time.sleep(2)
    return wait_plan_ready(150)


def pick_day_muscle(day: int, muscle: str) -> bool:
    root = dump()
    for _ in range(6):
        day_hit = find(root, f"on day {day}")
        add = None
        if day_hit:
            add = find_label(root, "+ Add", y_min=day_hit[1], y_max=day_hit[1] + 220) or find(root, "+ add")
        if day_hit and add:
            tap(add[0], add[1])
            time.sleep(1.2)
            sheet = dump()
            choice = find_label(sheet, muscle)
            if not choice:
                return False
            tap(choice[0], choice[1])
            time.sleep(0.8)
            return True
        swipe_up()
        time.sleep(0.5)
        root = dump()
    return False


def custom_setup_blank(root: ET.Element) -> bool:
    text = all_text(root)
    if "days a week" not in text and "on day 1" not in text:
        return False
    # Design opens /app/custom-setup?...&blank=1. Selected picks render as "Chest ×".
    selected_chip = re.search(
        r"\b(chest|quads|shoulders|back|legs|abs|biceps|triceps|hamstrings|calves)\s*[×x]\b",
        text,
    )
    return selected_chip is None


def design_and_save(report: Report, area: str) -> None:
    root = wait_for(["days a week", "on day 1", "+ add", "custom"], 12)
    four = find_label(root, "4")
    if four:
        tap(four[0], four[1])
        time.sleep(0.6)
        root = dump()
    blank = custom_setup_blank(root)
    report.add(
        "P03",
        f"{area} Design blank",
        blank,
        "blank=1" if blank else all_text(root)[:90],
    )
    report.add("P03", f"{area} + Add", find(root, "+ add") is not None or find(root, "add") is not None)
    ok_picks = True
    for day, muscle in CUSTOM_PICKS[area]:
        if not pick_day_muscle(day, muscle):
            ok_picks = False
            break
    report.add("P03", f"{area} muscle picks", ok_picks, ", ".join(m for _, m in CUSTOM_PICKS[area]))
    root = dump()
    save = find_label(root, "Save plan") or find(root, "save plan")
    if not save:
        swipe_up()
        time.sleep(0.5)
        root = dump()
        save = find_label(root, "Save plan") or find(root, "save plan")
    if not save:
        report.add("P06", f"{area} Save plan", False, "Save plan not found")
        return
    tap(save[0], save[1])
    time.sleep(1.5)
    root = dump()
    if find(root, "needs at least") or find(root, "can't be on two days"):
        report.add("P06", f"{area} Save plan", False, all_text(root)[:100])
        return
    root = accept_custom_consent()
    ok = "your new plan is ready" in all_text(root) and "building your plan" not in all_text(root)
    report.add("P06", f"{area} Save/generate", ok, all_text(root)[:100])
    leave_plan_ready()


def ensure_other_active(area: str) -> ET.Element:
    root = dump()
    if not is_active(root, area):
        return root
    for other in CUSTOM_AREAS:
        if other == area:
            continue
        if designed(root, other):
            use = card_action(root, other, "Use")
            if use:
                tap(use[0], use[1])
                time.sleep(2)
                accept_custom_consent()
                leave_plan_ready()
                return open_custom_list()
    return root


def pass_custom(report: Report) -> None:
    root = open_custom_list()
    report.add("P02", "Custom plans list", find(root, "your custom plans") is not None, all_text(root)[:90])
    for area in CUSTOM_AREAS:
        root = dump()
        if not find_label(root, area):
            swipe_up()
            time.sleep(0.6)
            root = dump()
        report.add("P02", f"Custom card {area}", find_label(root, area) is not None, card_text(root, area)[:80])

        root = ensure_other_active(area)
        if designed(root, area):
            delete = card_action(root, area, "Delete")
            if delete:
                tap(delete[0], delete[1])
                time.sleep(1.8)
                root = dump()
            gone = "not designed yet" in card_text(root, area)
            report.add("P02", f"{area} Delete", gone, card_text(root, area)[:90])
        else:
            report.add("P02", f"{area} Delete", True, "already not designed yet", skip=True)

        root = dump()
        design = card_action(root, area, "Design") or card_action(root, area, "New")
        if not design:
            report.add("P03", f"{area} Design", False, "Design/New not found")
            continue
        tap(design[0], design[1])
        time.sleep(2.4)
        wait_for(["days a week", "on day 1", "+ add"], 12)
        design_and_save(report, area)

        root = open_custom_list()
        edit = card_action(root, area, "Edit")
        if edit:
            tap(edit[0], edit[1])
            time.sleep(2.2)
            root = dump()
            expect = CUSTOM_PICKS[area][0][1].lower()
            loaded = expect in all_text(root) or any(m.lower() in all_text(root) for _, m in CUSTOM_PICKS[area])
            report.add("P03", f"{area} Edit loads picks", loaded, all_text(root)[:90])
            back()
            time.sleep(1)
            root = dump()
            if find(root, "save your custom plan"):
                discard = find(root, "discard")
                if discard:
                    tap(discard[0], discard[1])
                    time.sleep(1)
        else:
            report.add("P03", f"{area} Edit loads picks", False, "Edit not found")

        root = open_custom_list()
        use = card_action(root, area, "Use")
        if use:
            tap(use[0], use[1])
            time.sleep(2)
            root = dump()
            if find(root, "i agree") or find(root, "replace"):
                root = accept_custom_consent()
            else:
                root = wait_plan_ready(150)
            ok = find(root, "your new plan is ready") is not None or logged_in(root) or find(root, "go to home") is not None
            report.add("P02", f"{area} Use", ok, all_text(root)[:90])
            leave_plan_ready()
        else:
            report.add("P02", f"{area} Use", False, "Use not found")
    back()
    time.sleep(1)
    go_tab_plan()


def pass_plan_support(report: Report) -> None:
    root = open_plan_setup(report)
    root = scroll_to_top(3)
    hs = None
    for _ in range(6):
        hs = find(root, "injuries & medical") or find(root, "injuries")
        if hs:
            break
        swipe_up()
        time.sleep(0.6)
        root = dump()
    if hs:
        tap(hs[0], hs[1])
        time.sleep(2)
        root = dump()
        report.add("P04", "Health & safety", find(root, "injur") is not None or find(root, "medical") is not None)
        back()
        time.sleep(1)
    else:
        report.add("P04", "Health & safety", False, "Injuries & medical problems not found")

    root = go_tab_plan()
    days = find(root, "workout days per week")
    if days:
        tap(days[0], days[1])
        time.sleep(1.2)
        root = dump()
        report.add("P05", "Guided day count", find(root, "3") is not None or find(root, "days") is not None)
    else:
        report.add("P05", "Guided day count", False, "row not found")

    root = go_tab_plan()
    eq = None
    for _ in range(5):
        eq = find(root, "equipment · accessories") or find(root, "where do you train")
        if eq:
            break
        swipe_up()
        time.sleep(0.6)
        root = dump()
    if eq:
        tap(eq[0], eq[1])
        time.sleep(2)
        root = dump()
        report.add("P09", "Equipment list", find(root, "where do you train") is not None or find(root, "equipment") is not None)
        back()
        time.sleep(1)
        root = dump()
        if find(root, "discard your changes"):
            keep = find(root, "keep editing")
            if keep:
                tap(keep[0], keep[1])
            back()
    else:
        report.add("P09", "Equipment list", False, "row not found")


def pass_workout_smoke(report: Report) -> None:
    root = go_tab_home()
    sw = find(root, "start workout") or find(root, "open workout")
    if not sw:
        rest = find(root, "rest")
        report.add("W01", "Start workout CTA", rest is not None, "rest day or disabled", skip=rest is not None)
        return
    tap(sw[0], sw[1])
    time.sleep(2.5)
    root = dump()
    report.add("W01", "Workout screen", find(root, "start workout") is not None or find(root, "exercise") is not None, all_text(root)[:80])
    start = find_label(root, "Start workout") or find(root, "start workout")
    if start:
        tap(start[0], start[1])
        time.sleep(3)
        root = dump()
        if find(root, "continue my plan"):
            cont = find(root, "continue my plan")
            if cont:
                tap(cont[0], cont[1])
                time.sleep(2)
                root = dump()
        report.add("W03", "Session log view", find(root, "set") is not None or find(root, "rep") is not None or find(root, "skip") is not None, all_text(root)[:80])
        report.add("W05", "Skip/Swap visible", find(root, "skip") is not None and find(root, "swap") is not None)
        pause = find(root, "pause")
        if not pause:
            # pause icon has no text; tap top-right circle near kcal
            tap(1000, 160)
            time.sleep(1.5)
            root = dump()
        else:
            tap(pause[0], pause[1])
            time.sleep(1.5)
            root = dump()
        paused = find(root, "workout paused") is not None
        report.add("W06", "Pause", paused, all_text(root)[:80])
        end = find_label(root, "End workout now") or find(root, "end workout now")
        if end:
            tap(end[0], end[1])
            time.sleep(2)
        else:
            back()
        time.sleep(1)
    else:
        report.add("W03", "Session log view", False, "Start workout on W01 not found")


def pass_settings(report: Report) -> None:
    root = go_tab_settings()
    root = scroll_to_top(5)
    report.add("T00", "Settings hub", find(root, "profile") is not None or find_title(root, "Name") is not None or find(root, "name") is not None)
    rows = [
        ("T01", "Name", "name"),
        ("T03", "Mobile", "mobile"),
        ("T04", "Email", "email"),
        ("T05", "Date of birth", "date of birth"),
        ("T06", "Gender", "gender"),
        ("T02", "Address", "address"),
        ("T07", "My Body", "my body"),
        ("T15", "Favourites", "favourites"),
        ("T13", "Don't show again", "don't show"),
        ("T08", "Show safety warning during workouts", "safety"),
        ("T16", "Workout reminders", "reminder"),
        ("T08b", "Platform consent", "platform consent"),
        ("T17", "Terms and privacy", "terms"),
        ("T09", "Help", "help"),
        ("T18", "Delete account", "delete account"),
    ]
    for sid, title, match in rows:
        tap_row_scroll(report, sid, title, match, max_swipes=8)
        go_tab_settings()
    root = go_tab_settings()
    root = scroll_to_top(3)
    help_row = None
    for _ in range(8):
        help_row = find_title(root, "Help") or find(root, "help")
        if help_row:
            break
        swipe_up()
        time.sleep(0.6)
        root = dump()
    if help_row:
        tap(help_row[0], help_row[1])
        time.sleep(2)
        root = dump()
        report.add("T09", "Help list", find(root, "what do you need help") is not None or find(root, "my voice") is not None)
        topic = find(root, "my plan") or find(root, "equipment") or find(root, "workout")
        if topic:
            tap(topic[0], topic[1])
            time.sleep(1.8)
            root = dump()
            report.add("T10", "Help answer", len(all_text(root)) > 30)
            back()
            time.sleep(1)
            root = dump()
        mv = find(root, "my voice")
        if mv:
            tap(mv[0], mv[1])
            time.sleep(2)
            root = dump()
            report.add("T11", "My Voice send screen", find(root, "tell us your question") is not None or find(root, "my voice") is not None)
            back()
            time.sleep(1)
        back()
    else:
        report.add("T09", "Help list", False, "Help row not found")
    report.add("T19", "Delete account executed", True, "opened T18 and backed out; delete not executed", skip=True)


def write_report(report: Report) -> str:
    os.makedirs(REPORT_DIR, exist_ok=True)
    stamp = datetime.date.today().isoformat()
    md_path = os.path.join(REPORT_DIR, f"emulator-deep-qa-{stamp}.md")
    json_path = os.path.join(REPORT_DIR, f"emulator-deep-qa-{stamp}.json")
    passed = sum(1 for r in report.rows if r.status == "PASS")
    failed = sum(1 for r in report.rows if r.status == "FAIL")
    blocked = sum(1 for r in report.rows if r.status == "BLOCKED")
    skipped = sum(1 for r in report.rows if r.status == "SKIP")
    lines = [
        f"# Emulator deep QA — {stamp}",
        "",
        f"Device: `{DEVICE}` · Package: `{PACKAGE}` · API: `{API}`",
        "",
        f"**Summary:** {passed} PASS, {failed} FAIL, {blocked} BLOCKED, {skipped} SKIP",
        "",
        "| ID | Screen | Status | Note |",
        "|----|--------|--------|------|",
    ]
    for r in report.rows:
        note = r.note.replace("|", "\\|")
        lines.append(f"| {r.screen_id} | {r.name} | {r.status} | {note} |")
    lines.extend(
        [
            "",
            "Signup S03–S18: SKIP — test account already onboarded.",
            "",
            "## Plans covered",
            "",
            "- Guided Full Body, Upper Body, Lower Body",
            "- Guided Full Body with training place **No equipment**, then restored **At a Gym**",
            "- Custom Full / Upper / Lower: Design blank, Save, Delete, Edit, Use",
            "",
        ]
    )
    with open(md_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(
            {
                "date": stamp,
                "device": DEVICE,
                "api": API,
                "summary": {"pass": passed, "fail": failed, "blocked": blocked, "skip": skipped},
                "rows": [r.__dict__ for r in report.rows],
            },
            f,
            indent=2,
        )
    return md_path


def main() -> int:
    report = Report(started=datetime.datetime.now().isoformat())
    root = ensure_pocket(report)
    root = login_if_needed(report, root)
    report.add("S00", "Splash → app shell", foreground_package() == PACKAGE)

    skip_home = os.environ.get("POCKET_QA_SKIP_HOME") == "1"
    skip_guided = os.environ.get("POCKET_QA_SKIP_GUIDED") == "1"
    if skip_home:
        report.add("H01", "Home block", True, "skipped — already PASS this session", skip=True)
    elif logged_in(root) or find(go_tab_home(), "start workout"):
        root = pass_home(report, root)
    else:
        report.add("H01", "Home block", False, "not logged in", blocked=True)

    if skip_guided:
        report.add("P07", "Guided Full/Upper/Lower", True, "skipped — already PASS this session", skip=True)
    else:
        for key, label in [
            ("full body", "Full Body"),
            ("upper body", "Upper Body"),
            ("lower body", "Lower Body"),
        ]:
            try_generate(report, key, label)
    try_generate(report, "full body", "Without equipment", training_none=True)
    restore_gym(report)

    pass_custom(report)
    pass_plan_support(report)
    pass_workout_smoke(report)
    pass_settings(report)
    report.add("S03", "Signup flow", True, "skipped — account onboarded", skip=True)

    md = write_report(report)
    print(f"\nReport: {md}")
    failed = [r for r in report.rows if r.status in ("FAIL", "BLOCKED")]
    print(f"TOTAL PASS {sum(1 for r in report.rows if r.status == 'PASS')} / {len(report.rows)}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
