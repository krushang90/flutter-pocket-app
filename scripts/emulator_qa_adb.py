"""Quick adb UIAutomator QA for Pocket app on emulator."""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

DEVICE = "emulator-5554"
PACKAGE = "com.pocket.pocket_app"
UI_PATH = r"C:\Users\hp\AppData\Local\Temp\ui.xml"
TAB_HOME = (151, 2256)
TAB_WORKOUT = (410, 2256)
TAB_PLAN = (670, 2256)
TAB_SETTINGS = (930, 2256)


def adb(*args: str) -> None:
    subprocess.run(["adb", "-s", DEVICE, *args], capture_output=True)


def dump() -> ET.Element:
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    adb("pull", "/sdcard/ui.xml", UI_PATH)
    return ET.parse(UI_PATH).getroot()


def find(root: ET.Element, sub: str):
    sub = sub.lower()
    for n in root.iter("node"):
        d = (n.get("content-desc") or "").replace("&#10;", "\n")
        t = n.get("text") or ""
        hay = (d + " " + t).lower()
        if sub not in hay:
            continue
        b = n.get("bounds", "")
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", b)
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        return (x1 + x2) // 2, (y1 + y2) // 2, n.get("clickable") == "true", hay[:80]
    return None


def tap(x: int, y: int) -> None:
    adb("shell", "input", "tap", str(x), str(y))


def back() -> None:
    adb("shell", "input", "keyevent", "4")


def swipe_up() -> None:
    adb("shell", "input", "swipe", "540", "1600", "540", "700", "350")


def foreground_package() -> str:
    out = subprocess.run(
        ["adb", "-s", DEVICE, "shell", "dumpsys", "activity", "activities"],
        capture_output=True,
        text=True,
    )
    m = re.search(r"mResumedActivity:.*? ([\w.]+)/", out.stdout or "")
    return m.group(1) if m else ""


def dismiss_anr(root: ET.Element) -> ET.Element:
    hay = " ".join(
        ((n.get("content-desc") or "") + " " + (n.get("text") or "")).lower()
        for n in root.iter("node")
    )
    if "isn't responding" in hay or "google isn" in hay:
        wait = find(root, "wait") or find(root, "close app")
        if wait:
            tap(wait[0], wait[1])
        else:
            tap(540, 1205)
        time.sleep(1.2)
        return dump()
    return root


def tap_tab(name: str, fallback: tuple[int, int]) -> None:
    root = dump()
    hit = find(root, name)
    if hit:
        tap(hit[0], hit[1])
    else:
        tap(fallback[0], fallback[1])


def ensure_pocket() -> None:
    adb("shell", "am", "force-stop", "com.google.android.googlequicksearchbox")
    if foreground_package() != PACKAGE:
        adb(
            "shell",
            "monkey",
            "-p",
            PACKAGE,
            "-c",
            "android.intent.category.LAUNCHER",
            "1",
        )
        time.sleep(2.5)
    dismiss_anr(dump())


def main() -> int:
    results: list[tuple[str, bool, str]] = []

    def step(name: str, ok: bool, note: str = "") -> None:
        results.append((name, ok, note))
        print("PASS" if ok else "FAIL", name, note)

    ensure_pocket()
    time.sleep(0.5)
    root = dump()
    if find(root, "google isn"):
        tap(540, 1205)
        time.sleep(1)
        root = dump()

    step("Pocket foreground", foreground_package() == PACKAGE, foreground_package())
    tap_tab("Home", TAB_HOME)
    time.sleep(2)
    root = dump()

    step("Home screen", find(root, "start workout") or find(root, "good evening") is not None)

    vw = find(root, "view full week")
    step("View full week CTA", vw is not None)
    if vw:
        tap(vw[0], vw[1])
        time.sleep(2)
        root = dump()
        step("Week plan list", find(root, "this week") is not None)
        back()
        time.sleep(1.5)

    tap_tab("Plan Setup", TAB_PLAN)
    time.sleep(3)
    root = dump()
    step("Plan Setup tab", find(root, "plan type") or find(root, "guided") is not None)

    for _ in range(3):
        if find(root, "custom plan"):
            break
        swipe_up()
        time.sleep(1)
        root = dump()

    row = find(root, "custom plan")
    if row and row[2]:
        tap(row[0], row[1])
        time.sleep(2.5)
    root = dump()
    step("Custom plans screen", find(root, "your custom plans") is not None)

    buttons = [lbl for lbl in ["Use", "Edit", "New", "Delete", "Design"] if find(root, lbl)]
    step("Custom plan actions", len(buttons) >= 1, str(buttons))

    des = find(root, "design")
    if des and des[2]:
        tap(des[0], des[1])
        time.sleep(2.5)
        root = dump()
        step("Design custom setup", find(root, "days a week") is not None)
        step("No auto Chest chip", find(root, "chest") is None)
        step("Add muscle control", find(root, "add") is not None)
        back()
        time.sleep(1.5)

    back()
    time.sleep(1)
    tap_tab("Plan Setup", TAB_PLAN)
    time.sleep(2)
    root = dump()
    gp = find(root, "guided plan")
    if gp and gp[2]:
        tap(gp[0], gp[1])
        time.sleep(1)
        root = dump()
    step(
        "Guided plan type pills",
        find(root, "full body") is not None or find(root, "upper") is not None,
    )

    tap_tab("Workout", TAB_WORKOUT)
    time.sleep(2)
    root = dump()
    step(
        "Workout tab",
        find(root, "exercise") or find(root, "start workout") or find(root, "workout") is not None,
    )

    failed = [r for r in results if not r[1]]
    print(f"\nTOTAL {len(results) - len(failed)} / {len(results)}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())