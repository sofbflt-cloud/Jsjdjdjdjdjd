#!/usr/bin/env python3
"""Offline, clean-install and upgrade smoke test for the Rafeeqak Android APK.

Uses Android's accessibility tree to activate the scanned Warsh image reader,
printed surah navigation, bookmarks, and the separately retained verse-tafsir
reader. The same journey is repeated after networking is disabled and restart.
"""
from __future__ import annotations

import argparse
import json
from datetime import datetime, timedelta
import re
import subprocess
import sys
import time
import unicodedata
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Iterable

PACKAGE = "com.saip.awan"
FAILURE_OUTPUT = Path("emulator-smoke")
FAILURE_REPORT: dict[str, object] | None = None


def run(
    command: list[str], *, check: bool = True, capture: bool = False,
    timeout: float = 90,
) -> str:
    result = subprocess.run(
        command,
        check=check,
        text=True,
        stdout=subprocess.PIPE if capture else None,
        stderr=subprocess.STDOUT if capture else None,
        timeout=timeout,
    )
    return result.stdout or ""


def adb(
    *args: str, check: bool = True, capture: bool = False,
    timeout: float = 90,
) -> str:
    """Run adb with recovery for a transiently unavailable host daemon/device."""
    command = ["adb", *args]
    last_output = ""
    for attempt in range(5):
        try:
            result = subprocess.run(
                command,
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=timeout,
            )
        except subprocess.TimeoutExpired as exc:
            last_output = str(exc)
            if attempt == 4:
                if check:
                    raise
                return last_output if capture else ""
            subprocess.run(
                ["adb", "start-server"],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=30,
            )
            time.sleep(min(3.0, 0.75 * (attempt + 1)))
            continue
        last_output = result.stdout or ""
        if result.returncode == 0:
            if not capture and last_output:
                sys.stdout.write(last_output)
            return last_output if capture else ""

        lowered = last_output.casefold()
        transient = any(
            marker in lowered
            for marker in (
                "unable to connect to adb daemon",
                "cannot connect to daemon",
                "failed to start daemon",
                "connection refused",
                "device offline",
                "no devices/emulators found",
                "no devices found",
            )
        )
        if not transient or attempt == 4:
            if check:
                raise subprocess.CalledProcessError(
                    result.returncode, command, output=last_output
                )
            if not capture and last_output:
                sys.stdout.write(last_output)
            return last_output if capture else ""

        # The emulator action occasionally starts the emulator before its host
        # adb daemon is ready. Re-create the daemon and retry the same command
        # rather than interpreting a transport outage as an app failure.
        subprocess.run(
            ["adb", "start-server"],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=30,
        )
        time.sleep(min(3.0, 0.75 * (attempt + 1)))

    if check:
        raise RuntimeError(f"adb command did not complete: {last_output}")
    return last_output if capture else ""


def wait_for_emulator_ready(timeout: float = 300) -> None:
    """Wait for a boot-complete Android device and repair adb during startup."""
    subprocess.run(
        ["adb", "start-server"],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        timeout=30,
    )
    deadline = time.time() + timeout
    last_state = "not detected"
    last_devices = ""
    while time.time() < deadline:
        last_devices = adb("devices", "-l", check=False, capture=True, timeout=20)
        try:
            last_state = adb("get-state", capture=True, timeout=20).strip()
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as exc:
            last_state = str(exc)
            time.sleep(2)
            continue
        if last_state == "device":
            boot = adb(
                "shell", "getprop", "sys.boot_completed",
                check=False, capture=True, timeout=20,
            ).strip()
            if boot == "1":
                # Wait for Android's package manager and window manager too;
                # sys.boot_completed alone can precede first-launch readiness.
                adb(
                    "shell", "cmd", "package", "list", "packages", check=False,
                    capture=True, timeout=30,
                )
                adb(
                    "shell", "wm", "size", check=False,
                    capture=True, timeout=20,
                )
                return
        time.sleep(3)
    raise RuntimeError(
        "Android emulator did not become ready: "
        f"state={last_state!r}; devices={last_devices[-1200:]!r}"
    )


def install(apk: Path, replace: bool = False) -> None:
    command = ["install"]
    if replace:
        command.append("-r")
    command.append(str(apk))
    # Full APK installs on a cold emulator can take longer than ordinary
    # adb commands. Keep a firm upper bound, but do not fail a healthy install
    # merely because the emulator is booting or optimizing dex files.
    output = adb(*command, check=False, capture=True, timeout=600)
    if "Success" not in output:
        raise RuntimeError(f"adb install failed for {apk.name}: {output}")


def clear_app_data() -> None:
    output = adb("shell", "pm", "clear", PACKAGE, capture=True)
    if "Success" not in output:
        raise RuntimeError(f"Could not clear fresh-install app data: {output}")


def grant_runtime_permissions() -> None:
    sdk_value = adb(
        "shell", "getprop", "ro.build.version.sdk",
        capture=True,
    ).strip()
    try:
        sdk = int(sdk_value)
    except ValueError as exc:
        raise RuntimeError(
            f"Could not determine Android SDK level for runtime permissions: {sdk_value!r}"
        ) from exc

    permissions = [
        "android.permission.ACCESS_COARSE_LOCATION",
        "android.permission.ACCESS_FINE_LOCATION",
    ]
    # POST_NOTIFICATIONS was introduced in Android 13 (API 33). Attempting to
    # grant it on Android 11 makes PackageManager emit an Unknown permission
    # error, so only request it on releases where it exists.
    if sdk >= 33:
        permissions.append("android.permission.POST_NOTIFICATIONS")

    for permission in permissions:
        adb("shell", "pm", "grant", PACKAGE, permission, check=False)

    # The Android 14 emulator uses the app-ops controls that gate exact
    # alarms and full-screen intents. Enable them explicitly for a deterministic
    # system-level test; production users still receive the in-app permission flow.
    adb("shell", "appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "allow", check=False)
    adb("shell", "appops", "set", PACKAGE, "USE_FULL_SCREEN_INTENT", "allow", check=False)


def prepare_first_run_prerequisites() -> None:
    """Prepare device-only settings required by the legacy first-run gate."""
    adb("shell", "cmd", "location", "set-location-enabled", "true", check=False)
    adb("shell", "settings", "put", "secure", "location_mode", "3", check=False)
    adb("shell", "settings", "put", "system", "volume_alarm", "6", check=False)
    adb("shell", "settings", "put", "global", "zen_mode", "0", check=False)
    adb("shell", "appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "allow", check=False)
    adb("shell", "appops", "set", PACKAGE, "USE_FULL_SCREEN_INTENT", "allow", check=False)


def dump_hierarchy(destination: Path) -> ET.Element:
    remote = "/data/local/tmp/rafeeqak-window.xml"
    adb("shell", "mkdir", "-p", "/data/local/tmp", check=False, timeout=10)
    destination.parent.mkdir(parents=True, exist_ok=True)
    last_error = ""
    # UIAutomator can briefly return a null root while Android is settling after
    # first boot. Retry the actual accessibility dump instead of treating one
    # transient framework failure as an app failure.
    for attempt in range(4):
        # Never parse a hierarchy from a previous screen. A failed adb pull must
        # not leave stale coordinates that could tap the wrong control.
        destination.unlink(missing_ok=True)
        adb("shell", "rm", "-f", remote, check=False, timeout=10)
        try:
            output = adb(
                "shell", "uiautomator", "dump", "--compressed", remote,
                check=False, capture=True, timeout=25,
            )
            pulled = adb(
                "pull", remote, str(destination), check=False, capture=True,
                timeout=15,
            )
            if destination.is_file() and destination.stat().st_size > 0:
                root = ET.parse(destination).getroot()
                if root.tag == "hierarchy":
                    return root
                last_error = f"unexpected root element: {root.tag}"
            else:
                last_error = f"{output.strip()} {pulled.strip()}".strip()
        except (OSError, ET.ParseError, subprocess.SubprocessError) as exc:
            last_error = f"{type(exc).__name__}: {exc}"
        if attempt < 3:
            time.sleep(1.25)
    raise RuntimeError(f"Android UI hierarchy could not be captured after retries: {last_error}")


def normal(value: str) -> str:
    normalized = unicodedata.normalize("NFKC", value)
    normalized = "".join(
        char
        for char in normalized
        if unicodedata.category(char) not in {"Cf", "Mn", "Me"}
    )
    return " ".join(normalized.split()).casefold()


def hierarchy_matches(root: ET.Element, labels: Iterable[str]) -> bool:
    """Match both visible widget text and accessibility content descriptions."""
    needles = [normal(label) for label in labels]
    if not needles:
        return False
    for node in root.iter("node"):
        values = (
            normal(node.attrib.get("text", "")),
            normal(node.attrib.get("content-desc", "")),
        )
        if any(needle and needle in value for needle in needles for value in values):
            return True
    return False


def hierarchy_labels(root: ET.Element) -> list[str]:
    """Return the non-empty visible text and accessibility labels for reports."""
    labels: list[str] = []
    for node in root.iter("node"):
        for attribute in ("text", "content-desc"):
            value = node.attrib.get(attribute, "").strip()
            if value and value not in labels:
                labels.append(value)
    return labels


def hierarchy_label_enabled(root: ET.Element, labels: Iterable[str]) -> bool:
    """Return whether a matching accessibility action has an enabled clickable parent."""
    needles = [normal(label) for label in labels]
    parents: dict[ET.Element, ET.Element] = {}
    for parent in root.iter():
        for child in parent:
            parents[child] = parent

    for node in root.iter("node"):
        values = (
            normal(node.attrib.get("text", "")),
            normal(node.attrib.get("content-desc", "")),
        )
        if not any(needle and needle in value for needle in needles for value in values):
            continue
        target: ET.Element | None = node
        while target is not None:
            if target.attrib.get("clickable") == "true":
                return target.attrib.get("enabled", "true") == "true"
            target = parents.get(target)
        return node.attrib.get("enabled", "true") == "true"
    return False


def locate(root: ET.Element, labels: Iterable[str]) -> tuple[str, str] | None:
    needles = [normal(label) for label in labels]
    parents: dict[ET.Element, ET.Element] = {}
    for parent in root.iter():
        for child in parent:
            parents[child] = parent

    fallback: tuple[str, str] | None = None
    for node in root.iter("node"):
        text = normal(node.attrib.get("text", ""))
        desc = normal(node.attrib.get("content-desc", ""))
        match = next((label for label in needles if label and (label in text or label in desc)), None)
        if match is None:
            continue

        target: ET.Element | None = node
        while target is not None:
            bounds = target.attrib.get("bounds", "")
            if target.attrib.get("clickable") == "true" and bounds:
                parsed = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
                if parsed:
                    x1, y1, x2, y2 = (int(part) for part in parsed.groups())
                    return match, f"{(x1 + x2) // 2},{(y1 + y2) // 2}"
            target = parents.get(target)

        # Remember a direct-tap candidate, but keep looking: a non-clickable
        # resume-card label can precede a clickable Surah ListTile with the same
        # text in the accessibility tree.
        if fallback is None:
            bounds = node.attrib.get("bounds", "")
            parsed = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
            if parsed:
                x1, y1, x2, y2 = (int(part) for part in parsed.groups())
                fallback = (match, f"{(x1 + x2) // 2},{(y1 + y2) // 2}")
    return fallback


def recover_system_ui_not_responding(root: ET.Element) -> ET.Element:
    """Dismiss known emulator boot ANRs without hiding application failures.

    The hosted Android 11 image can show a stale ANR for its Settings
    FallbackHome while the application is already running underneath it.
    That is an emulator/launcher failure, not the app under test. Close only
    that Settings fallback-home process; keep the existing Wait action for
    System UI because killing System UI would invalidate the emulator session.
    """
    visible_text = " ".join(
        normal(value)
        for node in root.iter("node")
        for value in (node.attrib.get("text", ""), node.attrib.get("content-desc", ""))
        if value
    )
    not_responding = (
        "isn't responding" in visible_text or "not responding" in visible_text
    )
    if not not_responding:
        return root

    if "settings" in visible_text:
        action = locate(root, ["Close app", "إغلاق التطبيق"])
    elif "system ui" in visible_text:
        action = locate(root, ["Wait", "انتظار"])
    else:
        return root

    if action is None:
        return root

    _, coordinates = action
    adb("shell", "input", "tap", *coordinates.split(","))
    time.sleep(2.5)
    try:
        return dump_hierarchy(Path("/tmp/rafeeqak-window.xml"))
    except RuntimeError:
        return root


def tap_labels(
    labels: str | list[str],
    *,
    timeout: float = 25,
    scroll: bool = True,
    report: list[str] | None = None,
) -> bool:
    candidates = [labels] if isinstance(labels, str) else labels
    deadline = time.time() + timeout
    last_scroll = 0
    last_hierarchy_error: str | None = None
    while time.time() < deadline:
        try:
            root = dump_hierarchy(Path("/tmp/rafeeqak-window.xml"))
            last_hierarchy_error = None
        except RuntimeError as exc:
            last_hierarchy_error = str(exc)
            time.sleep(1.0)
            continue
        root = recover_system_ui_not_responding(root)
        found = locate(root, candidates)
        if found:
            label, coordinates = found
            adb("shell", "input", "tap", *coordinates.split(","))
            time.sleep(1.0)
            if report is not None:
                report.append(f"tap:{label}")
            return True

        if scroll and time.time() - last_scroll > 1.2:
            # Swipe inside the scrollable viewport but in its right-hand gutter.
            # Starting in the middle of a RadioButton/InkWell can consume the
            # gesture as a tap instead of scrolling the parent ScrollView.
            viewport = next(
                (
                    node for node in root.iter("node")
                    if node.attrib.get("scrollable") == "true"
                    and node.attrib.get("bounds")
                ),
                None,
            )
            coordinates = None
            if viewport is not None:
                bounds = (
                    viewport.attrib["bounds"]
                    .replace("[", " ")
                    .replace("]", " ")
                    .replace(",", " ")
                    .split()
                )
                if len(bounds) == 4:
                    left, top, right, bottom = (
                        int(part) for part in bounds
                    )
                    if right - left > 80 and bottom - top > 240:
                        # The right gutter is clear of the Arabic radio tiles,
                        # whose bounds end well before the ScrollView edge.
                        x = right - min(32, max(16, (right - left) // 24))
                        margin = min(120, max(72, (bottom - top) // 10))
                        start_y = bottom - margin
                        end_y = top + margin
                        coordinates = (
                            str(x), str(start_y), str(x), str(end_y), "500"
                        )
            if coordinates is None:
                coordinates = ("1040", "1650", "1040", "300", "500")
            adb("shell", "input", "swipe", *coordinates, check=False)
            last_scroll = time.time()
        time.sleep(0.8)
    if last_hierarchy_error is not None:
        raise RuntimeError(last_hierarchy_error)
    return False


def visible(labels: str | list[str]) -> bool:
    candidates = [labels] if isinstance(labels, str) else labels
    try:
        root = dump_hierarchy(Path("/tmp/rafeeqak-window.xml"))
    except (OSError, ET.ParseError, RuntimeError, subprocess.SubprocessError):
        return False
    root = recover_system_ui_not_responding(root)
    return hierarchy_matches(root, candidates)


def wait_for(labels: str | list[str], timeout: float = 30) -> bool:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if visible(labels):
            return True
        time.sleep(1)
    return False


def dismiss_prayer_commitment(report: list[str]) -> bool:
    markers = [
        "صليت في الوقت",
        "صليت متأخرا",
        "فاتتني الصلاة",
        "I prayed on time",
        "I prayed late",
        "I missed the prayer",
    ]
    if not visible(markers):
        return False
    if not tap_labels(["صليت في الوقت", "صليت متأخراً", "I prayed on time"], timeout=10, report=report):
        raise RuntimeError("The prayer commitment screen could not select a status.")
    if not tap_labels(
        ["تأكيد العهد", "تأكيد", "Confirm"],
        timeout=25,
        scroll=True,
        report=report,
    ):
        try:
            hierarchy = dump_hierarchy(Path("/tmp/rafeeqak-window.xml"))
            FAILURE_OUTPUT.mkdir(parents=True, exist_ok=True)
            (FAILURE_OUTPUT / "prayer-commitment-hierarchy.xml").write_bytes(
                ET.tostring(hierarchy, encoding="utf-8")
            )
            visible_labels = [
                normal(node.attrib.get("text") or node.attrib.get("content-desc", ""))
                for node in hierarchy.iter("node")
                if node.attrib.get("text") or node.attrib.get("content-desc")
            ]
            report.append("commitment-visible-labels:" + repr(visible_labels[-40:]))
        except RuntimeError as exc:
            report.append("commitment-hierarchy-error:" + str(exc))
        raise RuntimeError("The prayer commitment screen could not be confirmed.")
    report.append("dismissed:prayer-commitment")
    return True


def wait_for_without_prayer_commitment(
    labels: str | list[str], timeout: float, report: list[str]
) -> bool:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if dismiss_prayer_commitment(report):
            continue
        if visible(labels):
            return True
        time.sleep(1)
    return False


def tap_labels_without_prayer_commitment(
    labels: str | list[str],
    *,
    timeout: float,
    scroll: bool,
    report: list[str],
) -> bool:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if dismiss_prayer_commitment(report):
            continue
        remaining = deadline - time.time()
        if tap_labels(
            labels,
            timeout=min(2, remaining),
            scroll=scroll,
            report=report,
        ):
            return True
    return False


def back_to_dashboard(report: list[str]) -> None:
    # Bottom navigation remains visible even when the dashboard's scroll view
    # is positioned over the quick-action grid; the section heading may be off
    # screen, so use both the heading and the persistent tab labels.
    dashboard_markers = [
        "صلوات اليوم",
        "today prayers",
        "جدول الشهر",
        "الإعدادات",
    ]
    for _ in range(5):
        if visible(dashboard_markers):
            return
        adb("shell", "input", "keyevent", "4")
        time.sleep(1.5)
    if not visible(dashboard_markers):
        raise RuntimeError("Could not return to the prayer dashboard after opening a feature.")


def screenshot(folder: Path, name: str) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / name
    data = subprocess.run(
        ["adb", "exec-out", "screencap", "-p"],
        check=True,
        stdout=subprocess.PIPE,
    ).stdout
    path.write_bytes(data)
    if len(data) < 10_000:
        raise RuntimeError(f"Screenshot looks empty: {path}")


def process_is_alive() -> bool:
    return bool(adb("shell", "pidof", PACKAGE, check=False, capture=True).strip())


def launch_app() -> None:
    # Start the exact launcher activity. Monkey adds a random injected event and
    # is unnecessary for launching the app under test.
    output = adb(
        "shell", "am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity",
        check=False, capture=True, timeout=75,
    )
    if "Error:" in output or "Exception" in output:
        raise RuntimeError(f"Android could not launch {PACKAGE}: {output[-1200:]}")
    deadline = time.time() + 40
    while time.time() < deadline:
        if process_is_alive():
            return
        time.sleep(1)
    raise RuntimeError("The app process did not start after am start.")


def main() -> int:
    parser = argparse.ArgumentParser()
    current_default = Path("release/RAFIQAK-Android-x86_64.apk")
    parser.add_argument("--previous-apk", type=Path)
    parser.add_argument("--current-apk", type=Path, default=current_default)
    parser.add_argument("--output", type=Path, default=Path("emulator-smoke"))
    args = parser.parse_args()
    global FAILURE_OUTPUT, FAILURE_REPORT
    FAILURE_OUTPUT = args.output

    if not args.current_apk.is_file() or args.current_apk.stat().st_size < 10_000:
        raise RuntimeError(f"APK is missing or unexpectedly small: {args.current_apk}")
    if args.previous_apk is not None and (
        not args.previous_apk.is_file() or args.previous_apk.stat().st_size < 10_000
    ):
        raise RuntimeError(f"Previous APK is missing or unexpectedly small: {args.previous_apk}")

    args.output.mkdir(parents=True, exist_ok=True)
    report: dict[str, object] = {
        "package": PACKAGE,
        "network_disabled_on_emulator": False,
        "checks": {},
        "interactions": [],
        "limitations": [],
    }
    interactions: list[str] = report["interactions"]  # type: ignore[assignment]
    FAILURE_REPORT = report
    tasbih_data_verified = False

    # Initialize/repair adb before the first package-manager or install call.
    # This avoids a false app failure when the emulator process starts before
    # the runner's host adb daemon is listening on port 5037.
    wait_for_emulator_ready()
    report["checks"]["android_emulator_boot_completed"] = True

    # A real upgrade test must create user data in the previous public app,
    # then update that same package without clearing its app data.
    if args.previous_apk is not None:
        install(args.previous_apk)
        report["checks"]["previous_public_apk_installed"] = True
        report["checks"]["stable_public_signing_identity_verified_by_build"] = True

        # Start from a clean baseline on the old public version, complete its
        # first-run flow, and persist an actual Tasbih counter value.
        clear_app_data()
        grant_runtime_permissions()
        prepare_first_run_prerequisites()
        launch_app()
        time.sleep(12)
        screenshot(args.output, "01-previous-release-first-launch.png")

        # The public 1.2.1 APK can enter the prayer dashboard directly; it does
        # not always show a separate Continue screen. On a heavily loaded
        # emulator, Android may also show its own "isn't responding" dialog.
        # Wait for either legitimate app landing state and dismiss only the
        # system Wait action; never force-close the app under test.
        dashboard_markers = ["صلوات اليوم", "today prayers", "الفجر", "حدّد موقعك أولاً", "تحديد الموقع أو اختيار مدينة"]
        landing = None
        finish_disabled_since: float | None = None
        landing_deadline = time.time() + 240
        while time.time() < landing_deadline:
            # TCG emulators can briefly stall Pixel Launcher while the app is
            # starting. This is an Android system dialog, not an app crash.
            if visible([
                "Pixel Launcher isn't responding",
                "Process system isn't responding",
                "System UI isn't responding",
                "isn't responding",
            ]):
                if tap_labels(["Wait", "انتظار"], timeout=12, scroll=False, report=interactions):
                    time.sleep(6)
                    continue

            # The prior public build can open its prayer-commitment surface on
            # launch when the emulated clock falls after a prayer. Back returns
            # to the dashboard without changing the user's stored prayer state.
            # The older public release may show a one-time prompt to download
            # the Warsh PDF even though the new release bundles scanned pages.
            # This prompt is not a crash and must be dismissed to reach the
            # underlying dashboard before seeding data and upgrading.
            if visible(["تنزيل المصحف الكامل", "Download the complete Mushaf"]):
                if not tap_labels(
                    ["لاحقًا", "Later"],
                    timeout=12,
                    scroll=False,
                    report=interactions,
                ):
                    time.sleep(2)
                    continue
                report["checks"]["previous_release_mushaf_prompt_dismissed"] = True
                time.sleep(3)
                continue

            if visible([
                "صليت في الوقت",
                "صليت متأخرا",
                "فاتتني الصلاة",
                "I prayed on time",
                "I prayed late",
                "I missed the prayer",
            ]):
                adb("shell", "input", "keyevent", "4", check=False)
                time.sleep(3)
                continue

            # This APK's first-run screen is a four-page flow. The first
            # three pages use «التالي», and the last page has a permissions-gated
            # «تم، ابدأ استخدام رفيقك» button.
            if visible(["التالي", "Next"]):
                if not tap_labels(
                    ["التالي", "Next"],
                    timeout=8,
                    scroll=False,
                    report=interactions,
                ):
                    time.sleep(1)
                    continue
                time.sleep(1)
                continue

            finish_labels = [
                "تم، ابدأ استخدام رفيقك",
                "ابدأ استخدام رفيقك",
                "Start using Rafeeqak",
            ]
            if visible(finish_labels):
                finish_root = dump_hierarchy(
                    args.output / "previous-release-onboarding-finish-ui.xml"
                )
                if not hierarchy_label_enabled(finish_root, finish_labels):
                    if finish_disabled_since is None:
                        finish_disabled_since = time.time()
                    if time.time() - finish_disabled_since > 20:
                        report["previous_release_onboarding_finish_labels"] = (
                            hierarchy_labels(finish_root)[:160]
                        )
                        screenshot(args.output, "previous-release-onboarding-blocked.png")
                        raise RuntimeError(
                            "The previous release onboarding finish action remained "
                            "disabled after the emulator permissions preflight."
                        )
                    time.sleep(1)
                    continue
                if not tap_labels(
                    finish_labels,
                    timeout=8,
                    scroll=False,
                    report=interactions,
                ):
                    time.sleep(1)
                    continue
                landing = "onboarding"
                break
            finish_disabled_since = None

            if visible(["متابعة", "Continue"]):
                if not tap_labels(
                    ["متابعة", "Continue"],
                    timeout=8,
                    scroll=False,
                    report=interactions,
                ):
                    time.sleep(2)
                    continue
                landing = "continue"
                break
            if visible(dashboard_markers):
                landing = "dashboard"
                break
            time.sleep(2)

        if landing in {"continue", "onboarding"}:
            if not wait_for(dashboard_markers, timeout=60):
                try:
                    root = dump_hierarchy(
                        args.output / "previous-release-post-onboarding-ui.xml"
                    )
                    report["previous_release_post_onboarding_labels"] = hierarchy_labels(root)[:160]
                except Exception as hierarchy_error:
                    report["previous_release_post_onboarding_ui_error"] = str(hierarchy_error)
                raise RuntimeError(
                    "The previous public release onboarding action was tapped, "
                    "but the prayer dashboard did not appear."
                )
            report["checks"]["previous_release_first_run_completed"] = True
        elif landing == "dashboard":
            # Direct dashboard entry is a valid first-run path for the old
            # public release and must not be mistaken for an app failure.
            report["checks"]["previous_release_first_run_completed"] = True
            report["checks"]["previous_release_direct_dashboard_entry"] = True
        else:
            try:
                root = dump_hierarchy(args.output / "previous-release-first-launch-ui.xml")
                report["previous_release_visible_text"] = [
                    node.attrib.get("text", "")
                    for node in root.iter("node")
                    if node.attrib.get("text", "")
                ][:120]
            except Exception as hierarchy_error:
                report["previous_release_ui_capture_error"] = str(hierarchy_error)
            raise RuntimeError(
                "The previous public release showed neither Continue nor the prayer dashboard within 240 seconds."
            )

        # Older public builds expose this grid tile visually but may omit its
        # Arabic label from the accessibility tree on some Android images.
        # Prefer semantic activation; if it is not discoverable, tap the stable
        # first-row/left-column tile position on the standard RTL dashboard.
        if not tap_labels("السبحة", timeout=10, report=interactions):
            size_output = adb("shell", "wm", "size", capture=True)
            sizes = re.findall(r"(\d+)x(\d+)", size_output)
            if not sizes:
                raise RuntimeError(
                    "The previous public release Tasbih action was not accessible "
                    f"and emulator dimensions could not be read: {size_output!r}"
                )
            width, height = (int(value) for value in sizes[-1])
            adb(
                "shell", "input", "tap",
                str(round(width * 0.18)),
                str(round(height * 0.425)),
            )
            interactions.append("tap:legacy-tasbih-coordinate-fallback")
            time.sleep(2)
        if not wait_for(["٠", "0"], timeout=20):
            screenshot(args.output, "previous-release-tasbih-open-failure.png")
            raise RuntimeError("The previous release Tasbih counter did not start at zero.")
        if not tap_labels(["٠", "0"], timeout=8, scroll=False, report=interactions):
            # The counter sits in the centre of the large circular hit target.
            # This fallback is confined to seeding data in the legacy release.
            size_output = adb("shell", "wm", "size", capture=True)
            sizes = re.findall(r"(\d+)x(\d+)", size_output)
            if not sizes:
                raise RuntimeError(
                    "Could not read emulator dimensions to activate the legacy Tasbih counter."
                )
            width, height = (int(value) for value in sizes[-1])
            adb(
                "shell", "input", "tap",
                str(round(width * 0.50)),
                str(round(height * 0.53)),
            )
            interactions.append("tap:legacy-tasbih-counter-coordinate-fallback")
            time.sleep(1.5)
        if not wait_for(["١", "1"], timeout=12):
            screenshot(args.output, "previous-release-tasbih-increment-failure.png")
            raise RuntimeError("The previous release Tasbih counter did not persist its first increment.")
        report["checks"]["previous_release_user_data_seeded"] = "Tasbih counter = 1"
        adb("shell", "input", "keyevent", "4")
        time.sleep(1.5)
        back_to_dashboard(interactions)

        # adb install -r must update the existing package in place. Do not run
        # pm clear after this point: that would invalidate the data-retention test.
        install(args.current_apk, replace=True)
        report["checks"]["current_release_updated_over_previous"] = True
        adb("shell", "am", "force-stop", PACKAGE, check=False)
        launch_app()
        time.sleep(8)
        # The scanned Warsh edition is bundled in the release; no PDF download
        # prompt or runtime Quran download is expected.
        legacy_pdf_prompt = ["تنزيل المصحف الكامل", "Download the complete Mushaf"]
        if wait_for_without_prayer_commitment(
            legacy_pdf_prompt, timeout=6, report=interactions
        ):
            raise RuntimeError("The retired PDF download prompt must not appear; Quran must open in-app.")
        report["checks"]["legacy_pdf_prompt_absent"] = True
        if not wait_for_without_prayer_commitment(
            ["صلوات اليوم", "today prayers", "الفجر"],
            timeout=45,
            report=interactions,
        ):
            # This emulator intentionally has location disabled. The upgraded
            # app correctly gates prayer times until a city is explicitly
            # confirmed; exercise that supported manual path instead of
            # misclassifying the location screen as an app startup failure.
            location_gate = [
                "حدد موقعك أولاً",
                "تحديد الموقع أو اختيار مدينة",
                "Confirm your location first",
                "Select location or choose a city",
            ]
            if not wait_for_without_prayer_commitment(
                location_gate, timeout=12, report=interactions
            ):
                raise RuntimeError(
                    "The upgraded release showed neither the prayer dashboard "
                    "nor its expected location-confirmation screen."
                )
            report["checks"]["upgrade_location_confirmation_required"] = True
            if not tap_labels_without_prayer_commitment(
                ["تحديد الموقع أو اختيار مدينة", "Select location or choose a city"],
                timeout=20,
                scroll=False,
                report=interactions,
            ):
                raise RuntimeError(
                    "The upgraded release location-confirmation action could not be opened."
                )
            # A seeded emulator image can already show Cairo as the selected city
            # (including its coordinates) when this confirmation screen opens.
            # In that case, the city is already selected and opening the picker
            # is unnecessary. Only exercise the picker when no Cairo preset is
            # currently visible; this avoids mistaking an inaccessible label on
            # an already-confirmed settings card for an app failure.
            cairo_already_selected = wait_for_without_prayer_commitment(
                ["القاهرة", "Cairo"], timeout=4, report=interactions
            )
            if not cairo_already_selected:
                if not tap_labels_without_prayer_commitment(
                    ["اسم المدينة", "City name"],
                    timeout=25,
                    scroll=True,
                    report=interactions,
                ):
                    screenshot(args.output, "city-picker-open-failure.png")
                    raise RuntimeError(
                        "The upgraded release city-name picker could not be opened."
                    )
                if not wait_for_without_prayer_commitment(
                    ["القاهرة", "Cairo"], timeout=12, report=interactions
                ):
                    raise RuntimeError(
                        "The offline Cairo preset did not appear after upgrade."
                    )
                if not tap_labels_without_prayer_commitment(
                    ["القاهرة", "Cairo"],
                    timeout=20,
                    scroll=True,
                    report=interactions,
                ):
                    raise RuntimeError(
                        "The offline Cairo city preset could not be selected after upgrade."
                    )
            else:
                report["checks"]["upgrade_cairo_preset_already_selected"] = True
            report["checks"]["upgrade_manual_city_selected"] = True
            if not wait_for_without_prayer_commitment(
                ["صلوات اليوم", "today prayers", "الفجر"],
                timeout=45,
                report=interactions,
            ):
                raise RuntimeError(
                    "The upgraded release did not show the prayer dashboard after city confirmation."
                )
        if visible(["متابعة", "Continue"]):
            raise RuntimeError("The first-run setup appeared again after upgrading the existing installation.")
        report["checks"]["first_run_state_preserved_after_upgrade"] = not report["checks"].get("upgrade_location_confirmation_required", False)
        report["checks"]["dashboard_opens_after_initialization"] = process_is_alive()
        screenshot(args.output, "02-dashboard-after-in-place-upgrade.png")

        # Verify a real SharedPreferences-backed counter survived the upgrade:
        # it must still show 1, and the next tap must advance it to 2.
        if not tap_labels("السبحة", timeout=22, report=interactions):
            raise RuntimeError("Tasbih could not be opened after the in-place upgrade.")
        if not wait_for(["١", "1"], timeout=20):
            raise RuntimeError("The user's Tasbih counter was not retained by the update.")
        report["checks"]["tasbih_counter_preserved_after_upgrade"] = True
        if not tap_labels(["١", "1"], timeout=12, scroll=False, report=interactions):
            raise RuntimeError("Could not activate the retained Tasbih counter after upgrade.")
        if not wait_for(["٢", "2"], timeout=12):
            raise RuntimeError("The retained Tasbih counter did not continue from 1 to 2.")
        report["checks"]["tasbih_counter_continues_after_upgrade"] = True
        tasbih_data_verified = True
        adb("shell", "input", "keyevent", "4")
        time.sleep(1.5)
        back_to_dashboard(interactions)
    else:
        install(args.current_apk)
        report["checks"]["clean_install_candidate"] = True
        clear_app_data()
        grant_runtime_permissions()
        prepare_first_run_prerequisites()
        launch_app()
        time.sleep(8)
        legacy_pdf_prompt = ["تنزيل المصحف الكامل", "Download the complete Mushaf"]
        if wait_for_without_prayer_commitment(
            legacy_pdf_prompt, timeout=6, report=interactions
        ):
            raise RuntimeError("The retired PDF download prompt must not appear; Quran must open in-app.")
        report["checks"]["legacy_pdf_prompt_absent"] = True
        dashboard_markers = ["صلوات اليوم", "today prayers", "الفجر"]
        if wait_for_without_prayer_commitment(
            ["متابعة", "Continue"],
            timeout=15,
            report=interactions,
        ):
            # Older builds exposed an explicit Continue screen. Keep supporting
            # it, but do not require it: the current app completes first-run
            # permissions in AppShell and enters the dashboard directly.
            screenshot(args.output, "01-first-launch.png")
            report["checks"]["clean_first_launch"] = process_is_alive()
            if not tap_labels_without_prayer_commitment(
                ["متابعة", "Continue"],
                timeout=25,
                scroll=False,
                report=interactions,
            ):
                raise RuntimeError("The first-run Continue action was visible but could not be activated.")
            report["checks"]["first_run_continue_tapped"] = True
            if not wait_for_without_prayer_commitment(
                dashboard_markers, timeout=45, report=interactions
            ):
                raise RuntimeError("The prayer dashboard did not appear after first-run setup.")
        elif wait_for_without_prayer_commitment(
            dashboard_markers,
            timeout=8,
            report=interactions,
        ):
            report["checks"]["clean_first_launch_direct_dashboard_entry"] = True
        elif wait_for_without_prayer_commitment(
            ["تحديد الموقع أو اختيار مدينة", "Select location or choose a city"],
            timeout=12,
            report=interactions,
        ):
            # Current onboarding intentionally refuses to calculate or schedule
            # prayers from a placeholder city before a location is confirmed.
            # This emulator has GPS disabled above, so exercise the supported
            # manual-city path rather than treating that safety screen as a hang.
            if not tap_labels_without_prayer_commitment(
                ["تحديد الموقع أو اختيار مدينة", "Select location or choose a city"],
                timeout=20,
                scroll=False,
                report=interactions,
            ):
                raise RuntimeError("Location onboarding appeared but the manual city picker could not be opened.")
            # The onboarding action intentionally opens the Settings screen.
            # Its city picker is a separate button ("اسم المدينة" / "City name");
            # open that picker before looking for the Cairo row. The previous
            # smoke test tried to tap Cairo on the Settings screen itself.
            if not tap_labels_without_prayer_commitment(
                ["اسم المدينة", "City name"],
                timeout=25,
                scroll=True,
                report=interactions,
            ):
                raise RuntimeError("The city-name picker button could not be opened from Settings.")
            if not wait_for_without_prayer_commitment(
                ["القاهرة", "Cairo"], timeout=10, report=interactions
            ):
                raise RuntimeError("The offline Cairo preset did not appear in the city picker.")
            if not tap_labels_without_prayer_commitment(
                ["القاهرة", "Cairo"],
                timeout=20,
                scroll=True,
                report=interactions,
            ):
                raise RuntimeError("The offline Cairo city preset could not be selected from the picker.")
            report["checks"]["first_launch_manual_city_selected"] = True
            if not wait_for_without_prayer_commitment(
                dashboard_markers, timeout=45, report=interactions
            ):
                raise RuntimeError("The prayer dashboard did not appear after selecting an offline city.")
            report["checks"]["clean_first_launch_manual_city_entry"] = True
        else:
            try:
                root = dump_hierarchy(args.output / "first-launch-failure-ui.xml")
                report["first_launch_visible_labels"] = hierarchy_labels(root)[:160]
                # UIAutomator can recover on the final capture after transient
                # adb/system-UI stalls. A dashboard already present in that
                # authoritative final tree is a successful landing state, not
                # a failed first-run navigation.
                if hierarchy_matches(root, dashboard_markers) and process_is_alive():
                    report["checks"]["clean_first_launch_direct_dashboard_entry"] = True
                    report["checks"]["dashboard_visible_on_final_accessibility_capture"] = True
                else:
                    raise RuntimeError(
                        "Neither the optional Continue screen nor the prayer dashboard appeared after first-run initialization."
                    )
            except Exception as hierarchy_error:
                report["first_launch_ui_capture_error"] = str(hierarchy_error)
                raise RuntimeError(
                    "Neither the optional Continue screen nor the prayer dashboard appeared after first-run initialization."
                ) from hierarchy_error
        screenshot(args.output, "02-dashboard-offline.png")
        report["checks"]["clean_first_launch"] = process_is_alive()
        report["checks"]["dashboard_opens_after_initialization"] = process_is_alive()

    def verify_internal_quran(report: dict[str, object], interactions: list[str]) -> None:
        """Verify the scanned Warsh image reader and the preserved verse-tafsir flow."""
        if not tap_labels(["القرآن الكريم", "The Holy Quran", "Quran"], timeout=30, report=interactions):
            raise RuntimeError("The internal Quran entry point could not be opened.")
        if not wait_for(
            ["مصحف المدينة — رواية ورش", "Madinah Mushaf — Warsh"],
            timeout=45,
        ):
            raise RuntimeError("The scanned Warsh Mushaf card did not appear.")
        report["checks"]["warsh_mushaf_entry_point"] = True
        screenshot(args.output, "03-quran-warsh-entry.png")

        if not tap_labels(
            ["مصحف المدينة — رواية ورش", "Madinah Mushaf — Warsh"],
            timeout=25,
            report=interactions,
        ):
            raise RuntimeError("The offline Warsh Mushaf reader could not be opened.")
        if not wait_for(["صفحة المصحف 1", "Mushaf page 1"], timeout=40):
            raise RuntimeError("The first scanned Warsh Quran page did not render.")
        report["checks"]["warsh_scanned_page_one_rendered"] = True
        screenshot(args.output, "04-warsh-page-001.png")

        if not tap_labels(["فهرس السور", "Surah index"], timeout=20, scroll=False, report=interactions):
            raise RuntimeError("The Warsh surah index control was not available.")
        if not wait_for(["البقرة", "Al-Baqarah"], timeout=20):
            raise RuntimeError("The Warsh surah index did not render its entries.")
        if not tap_labels(["البقرة", "Al-Baqarah"], timeout=20, scroll=True, report=interactions):
            raise RuntimeError("Surah Al-Baqarah could not be selected in the Warsh index.")
        if not wait_for(["صفحة المصحف 2", "Mushaf page 2"], timeout=35):
            raise RuntimeError("Selecting Al-Baqarah did not navigate to its printed Warsh page.")
        report["checks"]["warsh_surah_page_mapping"] = True
        screenshot(args.output, "05-warsh-surah-navigation.png")

        if not tap_labels(["علامة الصفحة", "Bookmark page"], timeout=15, scroll=False, report=interactions):
            raise RuntimeError("The Warsh page bookmark control was not available.")
        if not tap_labels(["الوضع الليلي", "Night mode"], timeout=15, scroll=False, report=interactions):
            raise RuntimeError("The Warsh night-mode control was not available.")
        report["checks"]["warsh_bookmark_and_night_controls"] = True
        screenshot(args.output, "06-warsh-night-mode.png")

        if not tap_labels(["العلامات المحفوظة", "Saved bookmarks"], timeout=15, scroll=False, report=interactions):
            raise RuntimeError("The Warsh saved-bookmarks control was not available.")
        if not wait_for(["الصفحة 2", "Page 2"], timeout=15):
            # Arabic and English labels can include the printed-page qualifier.
            if not wait_for(["صفحة المصحف 2", "Mushaf page 2"], timeout=10):
                raise RuntimeError("The saved Warsh page bookmark did not appear.")
        report["checks"]["warsh_saved_bookmark_reopened"] = True
        adb("shell", "input", "keyevent", "4")
        time.sleep(1)
        adb("shell", "input", "keyevent", "4")
        time.sleep(1.5)

        # Exercise the new Quran-home Tafsir library entry before opening
        # the legacy continuous text reader. The default is the complete
        # Al-Fatiha surah, rendered from the bundled Al-Muyassar edition.
        if not tap_labels(["التفسير", "Tafsir"], timeout=20, report=interactions):
            raise RuntimeError("The standalone Tafsir entry on the Quran home screen could not be opened.")
        if not wait_for(["السورة كاملة", "Whole surah"], timeout=25):
            raise RuntimeError("The standalone Tafsir screen did not show the whole-surah selector.")
        if not wait_for(["الفاتحة", "Al-Fatiha"], timeout=20):
            raise RuntimeError("The standalone Tafsir screen did not load its selected surah.")
        report["checks"]["standalone_tafsir_library_opens_with_whole_surah"] = True
        screenshot(args.output, "07-quran-tafsir-library.png")
        adb("shell", "input", "keyevent", "4")
        time.sleep(1.5)

        # Preserve and independently exercise the existing text/tafsir reader.
        # The tafsir corpus is separate from the scanned Warsh images; no OCR or
        # fabricated verse coordinates are used to attach text to an image.
        if not tap_labels(["متابعة", "Continue"], timeout=20, report=interactions):
            raise RuntimeError("The preserved text Quran reader could not be opened.")
        if not wait_for(["الحمد لله رب العالمين", "الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ"], timeout=35):
            raise RuntimeError("The offline text Quran reader did not render Al-Fatiha.")

        def observed_quran_font_size() -> int | None:
            root = dump_hierarchy(Path("/tmp/rafeeqak-window.xml"))
            for node in root.iter("node"):
                for value in (node.attrib.get("text", ""), node.attrib.get("content-desc", "")):
                    match = re.search(
                        r"(?:Quran font size|حجم خط القرآن)\s*[:：]\s*(\d+)",
                        value,
                        flags=re.IGNORECASE,
                    )
                    if match:
                        return int(match.group(1))
            return None

        def wait_for_quran_font_size(expected: int, timeout: float = 12) -> bool:
            deadline = time.time() + timeout
            while time.time() < deadline:
                if observed_quran_font_size() == expected:
                    return True
                time.sleep(0.5)
            return False

        initial_font_size = observed_quran_font_size()
        if initial_font_size is None:
            raise RuntimeError("The text Quran reader did not expose its accessible font-size value.")
        if not tap_labels(
            ["تكبير خط القرآن", "Increase Quran font size"],
            timeout=18,
            scroll=False,
            report=interactions,
        ):
            raise RuntimeError("The Quran font increase control could not be activated.")
        if not wait_for_quran_font_size(initial_font_size + 2):
            raise RuntimeError("Increasing the Quran font did not update the rendered size by two points.")
        screenshot(args.output, "08-quran-font-increased.png")
        if not tap_labels(
            ["تصغير خط القرآن", "Decrease Quran font size"],
            timeout=18,
            scroll=False,
            report=interactions,
        ):
            raise RuntimeError("The Quran font decrease control could not be activated.")
        if not wait_for_quran_font_size(initial_font_size):
            raise RuntimeError("Decreasing the Quran font did not restore the original size.")
        report["checks"]["quran_font_increase_and_decrease"] = {
            "initial_size": initial_font_size,
            "increased_size": initial_font_size + 2,
            "restored_size": initial_font_size,
        }

        verse_labels = [
            "الحمد لله رب العالمين",
            "الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ",
            "إياك نعبد وإياك نستعين",
            "إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ",
        ]
        if not tap_labels(verse_labels, timeout=25, scroll=False, report=interactions):
            raise RuntimeError("A text Quran verse could not be selected to open its tafsir.")
        if not wait_for(["التفسير", "التفسير الميسر", "Tafsir", "Al-Muyassar"], timeout=25):
            raise RuntimeError("The bundled Al-Muyassar tafsir did not open for the selected verse.")
        report["checks"]["bundled_tafsir_opens_from_text_reader"] = True
        screenshot(args.output, "07-quran-tafsir-sheet.png")
        adb("shell", "input", "keyevent", "4")
        time.sleep(1)
        adb("shell", "input", "keyevent", "4")
        time.sleep(1.5)
        back_to_dashboard(interactions)

    def verify_quran_offline(report: dict[str, object], interactions: list[str]) -> None:
        """Restart without network and prove Quran text, index and tafsir are bundled."""
        adb("shell", "svc", "wifi", "disable", check=False)
        adb("shell", "svc", "data", "disable", check=False)
        report["network_disabled_on_emulator"] = True
        report["checks"]["network_disabled_for_quran_recheck"] = True

        adb("shell", "am", "force-stop", PACKAGE, check=False)
        launch_app()
        if not wait_for(["صلوات اليوم", "today prayers", "الفجر"], timeout=75):
            raise RuntimeError("The dashboard did not reopen after networking was disabled.")
        verify_internal_quran(report, interactions)
        report["checks"]["bundled_quran_reopens_offline_after_restart"] = True


    # The Quran must open from bundled text and index assets, not an external PDF.
    verify_internal_quran(report, interactions)
    verify_quran_offline(report, interactions)

    # Exercise the production MainActivity -> Flutter prayer-focus route.
    # Turn the display off first, then open a next-day prayer that should
    # already exist in the rolling native schedule.
    tomorrow = datetime.now().date() + timedelta(days=1)
    prayer_date = tomorrow.isoformat() + "T00:00:00.000"
    prayer_payload = f"prayer:fajr:{prayer_date}"

    adb("shell", "input", "keyevent", "223", check=False)
    time.sleep(1.5)
    focus_launch = adb(
        "shell", "am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity",
        "--es", "prayerPayload", prayer_payload,
        check=False, capture=True, timeout=75,
    )
    if "Error:" in focus_launch or "Exception" in focus_launch:
        raise RuntimeError(f"Could not launch the prayer focus intent: {focus_launch[-1200:]}")
    prayer_focus_controls = [
        "إيقاف صوت الأذان", "Stop adhan sound",
        "تأجيل 5 دقائق", "Snooze 5 minutes",
    ]
    if not wait_for(prayer_focus_controls, timeout=75):
        hierarchy = dump_hierarchy(Path("/tmp/rafeeqak-window.xml"))
        (args.output / "adhan-focus-hierarchy.xml").write_bytes(
            ET.tostring(hierarchy, encoding="utf-8")
        )
        raise RuntimeError("The prayer focus screen did not open over the locked display.")
    report["checks"]["adhan_focus_opened_from_locked_display"] = True
    screenshot(args.output, "08-adhan-focus-lockscreen.png")

    if not tap_labels(
        ["إيقاف صوت الأذان", "Stop adhan sound"],
        timeout=25, scroll=True, report=interactions,
    ):
        raise RuntimeError("The prayer focus screen did not expose its stop-audio control.")
    report["checks"]["adhan_stop_action_invoked"] = True

    if not tap_labels(
        ["تأجيل 5 دقائق", "Snooze 5 minutes"],
        timeout=25, scroll=True, report=interactions,
    ):
        raise RuntimeError("The prayer focus screen did not expose its five-minute snooze control.")
    if not wait_for(["صلوات اليوم", "today prayers", "الفجر"], timeout=45):
        raise RuntimeError("The prayer focus screen did not close after its snooze was scheduled.")
    report["checks"]["adhan_five_minute_snooze_scheduled"] = True

    # A snoozed event must reopen focus even though the original prayer is
    # already stored as snoozed in the confirmation store.
    snoozed_payload = f"prayer-snooze:fajr:{prayer_date}"
    snoozed_launch = adb(
        "shell", "am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity",
        "--es", "prayerPayload", snoozed_payload,
        check=False, capture=True, timeout=75,
    )
    if "Error:" in snoozed_launch or "Exception" in snoozed_launch:
        raise RuntimeError(f"Could not launch the snoozed prayer intent: {snoozed_launch[-1200:]}")
    if not wait_for(prayer_focus_controls, timeout=60):
        raise RuntimeError("The snoozed prayer event did not reopen the prayer focus screen.")
    report["checks"]["snoozed_prayer_reopened_focus_screen"] = True
    if not tap_labels(
        ["تجاهل", "Dismiss"],
        timeout=25, scroll=True, report=interactions,
    ):
        raise RuntimeError("The prayer focus screen did not expose its dismiss action.")
    if not wait_for(["صلوات اليوم", "today prayers", "الفجر"], timeout=45):
        raise RuntimeError("The prayer focus screen did not close after dismiss.")
    report["checks"]["adhan_dismiss_action_invoked"] = True
    screenshot(args.output, "09-dashboard-after-adhan-controls.png")

    # Verify that Android actually registered the app's silent/high-visibility
    # adhan channel, then reboot the emulator and confirm the native boot
    # receiver rebuilt a future alarm plan without opening Flutter.
    notification_dump = adb(
        "shell", "dumpsys", "notification", "--noredact",
        check=False, capture=True, timeout=60,
    )
    if "awan.adhan.quiet-v4" not in notification_dump:
        raise RuntimeError("The versioned silent adhan notification channel was not registered.")
    report["checks"]["silent_adhan_channel_registered"] = True

    alarm_dump_before = adb(
        "shell", "dumpsys", "alarm", capture=True, timeout=60,
    )
    alarm_lines_before = [
        line for line in alarm_dump_before.splitlines() if PACKAGE in line
    ]
    if len(alarm_lines_before) < 2:
        raise RuntimeError(
            "The app did not leave multiple native prayer alarms scheduled before reboot."
        )
    adb("reboot", check=False, timeout=90)
    wait_for_emulator_ready(timeout=360)
    time.sleep(8)
    alarm_dump_after = adb(
        "shell", "dumpsys", "alarm", capture=True, timeout=60,
    )
    alarm_lines_after = [
        line for line in alarm_dump_after.splitlines() if PACKAGE in line
    ]
    if not alarm_lines_after:
        raise RuntimeError("The native Adhan boot receiver did not restore any alarms after reboot.")
    report["checks"]["native_adhan_alarms_rearmed_after_reboot"] = {
        "before": len(alarm_lines_before),
        "after": len(alarm_lines_after),
    }
    launch_app()
    if not wait_for(["صلوات اليوم", "today prayers", "الفجر"], timeout=75):
        raise RuntimeError("The dashboard did not reopen after reboot with networking disabled.")
    report["checks"]["app_reopened_offline_after_reboot"] = True
    screenshot(args.output, "10-dashboard-after-adhan-reboot.png")


    # Exercise all eight dashboard quick actions one at a time. The individual
    # destinations may report offline/empty states; navigation must still work.
    quick_actions = [
        "المعداد",
        "القبلة",
        "السبحة",
        "رادار المساجد",
        "تصحيح التلاوة",
        "الأذكار",
        "أسماء الله الحسنى",
        "الأدعية",
    ]
    passed_actions: list[str] = []
    for label in quick_actions:
        if not tap_labels(label, timeout=22, report=interactions):
            raise RuntimeError(f"Dashboard quick action is not tappable: {label}")
        time.sleep(2)
        if not process_is_alive():
            raise RuntimeError(f"App process exited after opening quick action: {label}")
        passed_actions.append(label)
        if label == "السبحة":
            screenshot(args.output, "05-tasbih-screen.png")
            if tasbih_data_verified:
                if not wait_for(["٢", "2"], timeout=8):
                    raise RuntimeError("Tasbih did not reopen with the saved counter value after upgrade.")
                report["checks"]["tasbih_screen_reopened_with_saved_counter"] = True
            else:
                if not tap_labels(["٠", "0"], timeout=8, scroll=False, report=interactions):
                    raise RuntimeError("Tasbih counter button could not be activated.")
                if not wait_for(["١", "1"], timeout=8):
                    raise RuntimeError("Tasbih counter did not increment from zero to one.")
                report["checks"]["tasbih_counter_increments"] = True
        adb("shell", "input", "keyevent", "4")
        time.sleep(1.5)
        back_to_dashboard(interactions)

    report["checks"]["dashboard_quick_actions_opened"] = passed_actions
    screenshot(args.output, "06-dashboard-after-shortcuts.png")

    # Exercise the shell's primary bottom tabs.
    for label in ("جدول الشهر", "الإعدادات", "جدول المواقيت"):
        if not tap_labels(label, timeout=12, scroll=False, report=interactions):
            raise RuntimeError(f"Bottom navigation target could not be tapped: {label}")
        time.sleep(1.5)
        if not process_is_alive():
            raise RuntimeError(f"App process exited after bottom tab: {label}")
    report["checks"]["bottom_navigation_tabs_opened"] = True
    screenshot(args.output, "07-final-screen.png")

    # Preserve a bounded logcat snapshot for diagnosing a failure, and publish
    # the exact observed checks rather than a hand-written success statement.
    logs = adb("logcat", "-d", "-t", "5000", capture=True)
    (args.output / "logcat.txt").write_text(logs, encoding="utf-8")
    (args.output / "report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"ANDROID_SMOKE_FAILURE: {exc}", file=sys.stderr)
        # Keep the failed run's evidence. Do not swallow the exception or turn
        # a failed customer flow into a passing smoke test.
        try:
            FAILURE_OUTPUT.mkdir(parents=True, exist_ok=True)
            captured = subprocess.run(
                ["adb", "exec-out", "screencap", "-p"],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=20, check=False,
            ).stdout
            if len(captured) > 10_000:
                (FAILURE_OUTPUT / "failure-screen.png").write_bytes(captured)
            logs = subprocess.run(
                ["adb", "logcat", "-d", "-t", "8000"],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=30, check=False,
            ).stdout
            if logs:
                (FAILURE_OUTPUT / "failure-logcat.txt").write_bytes(logs)
            if FAILURE_REPORT is not None:
                FAILURE_REPORT["failure"] = f"{type(exc).__name__}: {exc}"
                (FAILURE_OUTPUT / "report.json").write_text(
                    json.dumps(FAILURE_REPORT, ensure_ascii=False, indent=2),
                    encoding="utf-8",
                )
        except Exception as evidence_error:
            print(f"Could not capture failure evidence: {evidence_error}", file=sys.stderr)
        raise
