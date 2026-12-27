#!/usr/bin/env python3
"""Sign every sideload APK with a verified Android v3 lineage from the legacy key."""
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
LEGACY_KEYSTORE = Path.home() / ".android/debug.keystore"
CURRENT_KEYSTORE = Path(os.environ["ANDROID_SIDELOAD_KEYSTORE_PATH"])
CURRENT_ALIAS = os.environ["ANDROID_SIDELOAD_KEY_ALIAS"]
CURRENT_CERT = re.sub(r"[^0-9a-f]", "", os.environ["ANDROID_SIDELOAD_CERT_SHA256"].lower())
LEGACY_CERT_EXPECTED = "4536e337da619ed8925d0f4bd20c212abb82362ed5be4f83ab123c59d9f32f6f"
LEGACY_PASSWORD = "android"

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


def run(args: list[str], *, capture: bool = False) -> str:
    result = subprocess.run(
        [str(x) for x in args],
        check=True,
        text=True,
        stdout=subprocess.PIPE if capture else None,
        stderr=subprocess.STDOUT if capture else None,
    )
    return result.stdout or ""


def fingerprint_from_keytool(keystore: Path, alias: str, password: str) -> str:
    output = run(
        [
            "keytool", "-list", "-v",
            "-keystore", str(keystore),
            "-storepass", password,
            "-alias", alias,
        ],
        capture=True,
    )
    match = re.search(r"(?im)^\s*SHA256:\s*([0-9a-f:]+)\s*$", output)
    if not match:
        raise SystemExit("Could not read SHA-256 fingerprint from the cached legacy signer.")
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


if not LEGACY_KEYSTORE.is_file():
    raise SystemExit(
        "The original sideload signing key cache is missing. Refusing to publish an "
        "APK that would force existing users to uninstall and lose local data."
    )
if not CURRENT_KEYSTORE.is_file():
    raise SystemExit("The current stable sideload signing key is missing.")

legacy_cert = fingerprint_from_keytool(
    LEGACY_KEYSTORE, "androiddebugkey", LEGACY_PASSWORD
)
if legacy_cert != LEGACY_CERT_EXPECTED:
    raise SystemExit(
        "The cached legacy key does not match the previous public APK signer "
        f"(expected {LEGACY_CERT_EXPECTED}, found {legacy_cert}). "
        "The release was stopped to prevent an incompatible update."
    )

if not CURRENT_CERT:
    raise SystemExit("The current stable signing certificate fingerprint is empty.")

LINEAGE = RUNNER_TEMP / "rafeeqak-signing-lineage.bin"
if legacy_cert != CURRENT_CERT:
    run(
        [
            APKSIGNER, "rotate",
            "--out", LINEAGE,
            "--old-signer",
            "--ks", LEGACY_KEYSTORE,
            "--ks-key-alias", "androiddebugkey",
            "--ks-pass", f"pass:{LEGACY_PASSWORD}",
            "--key-pass", f"pass:{LEGACY_PASSWORD}",
            "--set-installed-data", "true",
            "--set-shared-uid", "true",
            "--set-permission", "true",
            "--set-rollback", "false",
            "--set-auth", "true",
            "--new-signer",
            "--ks", CURRENT_KEYSTORE,
            "--ks-key-alias", CURRENT_ALIAS,
            "--ks-pass", f"env:ANDROID_SIDELOAD_KEYSTORE_PASSWORD",
            "--key-pass", f"env:ANDROID_SIDELOAD_KEY_PASSWORD",
        ]
    )
    lineage_report = run(
        [APKSIGNER, "lineage", "--in", LINEAGE, "--print-certs"],
        capture=True,
    )
    lineage_digests = {
        re.sub(r"[^0-9a-f]", "", value.lower())
        for value in re.findall(r"(?im)certificate SHA-256 digest:\s*([0-9a-f:]+)", lineage_report)
    }
    if legacy_cert not in lineage_digests or CURRENT_CERT not in lineage_digests:
        raise SystemExit(
            "The generated signing lineage does not contain both expected certificates."
        )
    print("APK signing lineage verified: previous signer -> current stable signer.")
    compatibility = (
        "V3 certificate lineage preserves updates and app data from the previous "
        "public signer and the current stable signer"
    )
else:
    LINEAGE = None
    print("The current stable key is already the previous public signer.")
    compatibility = "Current stable signer matches the previous public release signer"

verification_dir = ROOT / "build/verification"
verification_dir.mkdir(parents=True, exist_ok=True)
legacy_baseline = verification_dir / "RAFIQAK-legacy-signed-baseline.apk"

for apk in APK_FILES:
    if not apk.is_file() or apk.stat().st_size == 0:
        raise SystemExit(f"Expected release APK is missing: {apk}")

    aligned = RUNNER_TEMP / f"{apk.stem}-aligned.apk"
    signed = RUNNER_TEMP / f"{apk.stem}-signed.apk"
    report = RUNNER_TEMP / f"{apk.stem}-signature.txt"

    run([ZIPALIGN, "-P", "16", "-f", "4", apk, aligned])

    if apk.name == "app-release.apk":
        # A private emulator-only baseline recreates an already-installed APK
        # signed by the previous public certificate. The next emulator step
        # verifies that the new lineage-signed APK updates it without uninstall.
        run(
            [
                APKSIGNER, "sign",
                "--ks", LEGACY_KEYSTORE,
                "--ks-key-alias", "androiddebugkey",
                "--ks-pass", f"pass:{LEGACY_PASSWORD}",
                "--key-pass", f"pass:{LEGACY_PASSWORD}",
                "--min-sdk-version", "23",
                "--v1-signing-enabled", "true",
                "--v2-signing-enabled", "true",
                "--out", legacy_baseline,
                aligned,
            ]
        )
        run([APKSIGNER, "verify", "--min-sdk-version", "23", "--verbose", legacy_baseline])

    sign_args: list[object] = [
        APKSIGNER, "sign",
        "--ks", LEGACY_KEYSTORE,
        "--ks-key-alias", "androiddebugkey",
        "--ks-pass", f"pass:{LEGACY_PASSWORD}",
        "--key-pass", f"pass:{LEGACY_PASSWORD}",
    ]
    if LINEAGE is not None:
        sign_args += [
            "--next-signer",
            "--ks", CURRENT_KEYSTORE,
            "--ks-key-alias", CURRENT_ALIAS,
            "--ks-pass", "env:ANDROID_SIDELOAD_KEYSTORE_PASSWORD",
            "--key-pass", "env:ANDROID_SIDELOAD_KEY_PASSWORD",
            "--lineage", LINEAGE,
            "--rotation-min-sdk-version", "28",
        ]
    sign_args += [
        "--min-sdk-version", "23",
        "--v1-signing-enabled", "true",
        "--v2-signing-enabled", "true",
        "--v3-signing-enabled", "true",
        "--out", signed,
        aligned,
    ]
    run([str(value) for value in sign_args])
    signed.replace(apk)

    verification = run(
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
    report.write_text(verification, encoding="utf-8")
    for required_line in (
        "Verified using v1 scheme (JAR signing): true",
        "Verified using v2 scheme (APK Signature Scheme v2): true",
        "Verified using v3 scheme (APK Signature Scheme v3): true",
    ):
        if required_line not in verification:
            raise SystemExit(f"{apk.name} failed signature verification: {required_line}")

    run([ZIPALIGN, "-c", "-P", "16", "-v", "4", apk])
    badging = run([AAPT, "dump", "badging", apk], capture=True)
    if "package: name='com.saip.awan'" not in badging:
        raise SystemExit(f"{apk.name} has an unexpected package name.")
    if "targetSdkVersion:'36'" not in badging:
        raise SystemExit(f"{apk.name} has an unexpected target SDK.")
    if LINEAGE is not None and (legacy_cert not in lineage_digests or CURRENT_CERT not in lineage_digests):
        raise SystemExit("The APK lineage was lost while signing.")

    if apk.name == "app-release.apk":
        verify_zip(apk, {"arm64-v8a", "armeabi-v7a", "x86_64"})
    elif apk.name == "app-arm64-v8a-release.apk":
        verify_zip(apk, {"arm64-v8a"})
    elif apk.name == "app-armeabi-v7a-release.apk":
        verify_zip(apk, {"armeabi-v7a"})
    else:
        verify_zip(apk, {"x86_64"})

    print(f"Verified {apk.name}: {apk.stat().st_size} bytes")
    print(verification)

write_github_env("ANDROID_SIDELOAD_COMPATIBILITY", compatibility)
write_github_env("ANDROID_SIDELOAD_LINEAGE_PATH", str(LINEAGE) if LINEAGE else "")
print("All APKs signed, zip-aligned, integrity-checked and verified.")
if LINEAGE is not None:
    print(f"Signing lineage: {LINEAGE}")
print(f"Legacy-signed emulator baseline: {legacy_baseline}")
