#!/usr/bin/env python3
"""Re-sign and verify Rafeeqak APKs with the same stable key as recent releases."""
from __future__ import annotations

import os
import re
import subprocess
import sys
from pathlib import Path
from zipfile import ZipFile

ROOT = Path.cwd()
APK_DIR = ROOT / "build/app/outputs/flutter-apk"
ANDROID_HOME = Path(os.environ["ANDROID_HOME"])
RUNNER_TEMP = Path(os.environ.get("RUNNER_TEMP", "/tmp"))
GITHUB_ENV = os.environ.get("GITHUB_ENV")
KEYSTORE = Path(os.environ["ANDROID_SIDELOAD_KEYSTORE_PATH"])
KEY_ALIAS = os.environ["ANDROID_SIDELOAD_KEY_ALIAS"]
KEYSTORE_PASSWORD = os.environ["ANDROID_SIDELOAD_KEYSTORE_PASSWORD"]
KEY_PASSWORD = os.environ["ANDROID_SIDELOAD_KEY_PASSWORD"]
EXPECTED_RECENT_RELEASE_CERT = (
    "50cb735e3accb79ffdefdb7908b8274d7f94ec9a56cd3d24bf5a08444df4ae54"
)

BUILD_TOOLS_DIRS = sorted(
    (p for p in (ANDROID_HOME / "build-tools").iterdir() if p.is_dir()),
    key=lambda p: tuple(int(x) for x in re.findall(r"\d+", p.name)),
)
if not BUILD_TOOLS_DIRS:
    raise SystemExit("Android Build Tools were not found.")
BUILD_TOOLS = BUILD_TOOLS_DIRS[-1]
APKSIGNER = BUILD_TOOLS / "apksigner"
ZIPALIGN = BUILD_TOOLS / "zipalign"
AAPT = BUILD_TOOLS / "aapt"

APK_FILES = [
    APK_DIR / "app-release.apk",
    APK_DIR / "app-arm64-v8a-release.apk",
    APK_DIR / "app-armeabi-v7a-release.apk",
    APK_DIR / "app-x86_64-release.apk",
]


def run(args: list[object], *, capture: bool = False) -> str:
    result = subprocess.run(
        [str(value) for value in args],
        check=True,
        text=True,
        stdout=subprocess.PIPE if capture else None,
        stderr=subprocess.STDOUT if capture else None,
    )
    return result.stdout or ""


def fingerprint_from_keytool() -> str:
    output = run(
        [
            "keytool", "-list", "-v",
            "-keystore", KEYSTORE,
            "-storepass", KEYSTORE_PASSWORD,
            "-alias", KEY_ALIAS,
        ],
        capture=True,
    )
    match = re.search(r"(?im)^\s*SHA256:\s*([0-9a-f:]+)\s*$", output)
    if not match:
        raise SystemExit("Could not read the current stable signing certificate fingerprint.")
    return re.sub(r"[^0-9a-f]", "", match.group(1).lower())


def write_github_env(name: str, value: str) -> None:
    if GITHUB_ENV:
        with open(GITHUB_ENV, "a", encoding="utf-8") as handle:
            handle.write(f"{name}={value}\n")


def verify_zip(path: Path, required_abis: set[str] | None = None) -> None:
    with ZipFile(path) as archive:
        corrupt = archive.testzip()
        if corrupt:
            raise SystemExit(f"Corrupt APK entry in {path.name}: {corrupt}")
        names = set(archive.namelist())
        required = {"AndroidManifest.xml", "classes.dex", "resources.arsc"}
        missing = sorted(required - names)
        if missing:
            raise SystemExit(f"{path.name} is missing package entries: {missing}")
        if required_abis:
            actual = {
                name.split("/")[1]
                for name in names
                if name.startswith("lib/") and name.endswith(".so")
            }
            absent = sorted(required_abis - actual)
            if absent:
                raise SystemExit(f"{path.name} is missing native ABIs: {absent}")


if not KEYSTORE.is_file():
    raise SystemExit("The stable sideload signing keystore is missing.")

current_cert = fingerprint_from_keytool()
if current_cert != EXPECTED_RECENT_RELEASE_CERT:
    raise SystemExit(
        "The stable signing key no longer matches the most recent public releases. "
        f"Expected {EXPECTED_RECENT_RELEASE_CERT}, found {current_cert}. "
        "Refusing to publish an APK that could not update recent installations."
    )

verification_dir = ROOT / "build/verification"
verification_dir.mkdir(parents=True, exist_ok=True)

for apk in APK_FILES:
    if not apk.is_file() or apk.stat().st_size == 0:
        raise SystemExit(f"Expected release APK is missing: {apk}")

    aligned = RUNNER_TEMP / f"{apk.stem}-aligned.apk"
    signed = RUNNER_TEMP / f"{apk.stem}-signed.apk"
    report = RUNNER_TEMP / f"{apk.stem}-signature.txt"

    run([ZIPALIGN, "-P", "16", "-f", "4", apk, aligned])
    run(
        [
            APKSIGNER, "sign",
            "--ks", KEYSTORE,
            "--ks-key-alias", KEY_ALIAS,
            "--ks-pass", f"pass:{KEYSTORE_PASSWORD}",
            "--key-pass", f"pass:{KEY_PASSWORD}",
            "--min-sdk-version", "23",
            "--v1-signing-enabled", "true",
            "--v2-signing-enabled", "true",
            "--v3-signing-enabled", "true",
            "--out", signed,
            aligned,
        ]
    )
    signed.replace(apk)

    output = run(
        [
            APKSIGNER, "verify",
            "--min-sdk-version", "23",
            "--max-sdk-version", "36",
            "--verbose",
            "--print-certs",
            apk,
        ],
        capture=True,
    )
    report.write_text(output, encoding="utf-8")

    for required_line in (
        "Verified using v1 scheme (JAR signing): true",
        "Verified using v2 scheme (APK Signature Scheme v2): true",
        "Verified using v3 scheme (APK Signature Scheme v3): true",
    ):
        if required_line not in output:
            raise SystemExit(f"{apk.name} failed signature verification: {required_line}")

    fingerprints = {
        re.sub(r"[^0-9a-f]", "", value.lower())
        for value in re.findall(r"(?i)certificate SHA-256 digest:\s*([0-9a-f:]+)", output)
    }
    if current_cert not in fingerprints:
        raise SystemExit(f"{apk.name} is not signed by the stable certificate used in public releases.")

    run([ZIPALIGN, "-c", "-P", "16", "-v", "4", apk])
    badging = run([AAPT, "dump", "badging", apk], capture=True)
    if "package: name='com.saip.awan'" not in badging:
        raise SystemExit(f"{apk.name} has an unexpected package name.")
    if "targetSdkVersion:'36'" not in badging:
        raise SystemExit(f"{apk.name} has an unexpected target SDK.")

    if apk.name == "app-release.apk":
        verify_zip(apk, {"arm64-v8a", "armeabi-v7a", "x86_64"})
    elif apk.name == "app-arm64-v8a-release.apk":
        verify_zip(apk, {"arm64-v8a"})
    elif apk.name == "app-armeabi-v7a-release.apk":
        verify_zip(apk, {"armeabi-v7a"})
    else:
        verify_zip(apk, {"x86_64"})

    print(f"Verified {apk.name}: {apk.stat().st_size} bytes; certificate {current_cert}")

write_github_env("APK_SIGNING_CERT_SHA256", current_cert)
write_github_env("ANDROID_SIDELOAD_CERT_SHA256", current_cert)
write_github_env(
    "ANDROID_SIDELOAD_COMPATIBILITY",
    "Uses the same stable signing certificate as public releases 1.1.1+89 through 1.2.0+96",
)
print("All APKs signed with the current public-release certificate, 16 KB aligned, and verified.")
