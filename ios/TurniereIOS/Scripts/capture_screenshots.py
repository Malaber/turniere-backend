"""Capture actual native UI; validate and package Apple-sized, opaque PNGs."""

import argparse
import hashlib
import json
import plistlib
import re
import shutil
from pathlib import Path
import subprocess
import tempfile
import sys
import zipfile

from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
IOS = ROOT / "ios/TurniereIOS"
PRODUCTS = IOS / "DerivedDataScreenshots/Build/Products"
XCODE = "27.1"
XCODE_BUILD = "27A9275"
RUNTIME = "27.2"
RUNTIME_BUILD = "24B8117"
DEVICES = {
    "iphone-6.3": ("iPhone 17 Pro", (1206, 2622)),
    "ipad-13": ("iPad Pro 13-inch (M5)", (2064, 2752)),
}
SCENES = {"favorite-team": "de-DE/01-team", "de-standings-online": "de-DE/02-standings",
          "en-team-light": "en-US/01-team", "en-standings-dark": "en-US/02-standings-dark"}


def run(*args):
    result = subprocess.run(args, text=True, capture_output=True, timeout=600)
    if result.returncode:
        print(result.stdout + result.stderr, file=sys.stderr, flush=True)
        result.check_returncode()
    return result.stdout.strip()


def matching_runtime(runtimes):
    identifier = "com.apple.CoreSimulator.SimRuntime.iOS-" + RUNTIME.replace(".", "-")
    return next(
        (r["bundlePath"] for r in runtimes if r["identifier"] == identifier
         and r["buildversion"] == RUNTIME_BUILD and r["isAvailable"]),
        None,
    )


def runtime_bundle(install):
    def installed():
        return matching_runtime(json.loads(run("xcrun", "simctl", "list", "runtimes", "--json"))["runtimes"])

    bundle = installed()
    if not bundle and install:
        # A cached platform download can return a nonzero exit. Verify the
        # actual simulator bundle before allowing any captures.
        subprocess.run(
            ["xcodebuild", "-downloadPlatform", "iOS", "-buildVersion", RUNTIME_BUILD,
             "-architectureVariant", "arm64"],
            timeout=600,
        )
        bundle = installed()
    if not bundle:
        raise SystemExit(f"Screenshot captures require iOS {RUNTIME} build {RUNTIME_BUILD}")
    return bundle


def xcodebuild(log_path, *arguments, test_run=None):
    """Keep full build logs and surface the failure context in the Actions log."""
    # Resolve the package and project once. Launch the same prebuilt test
    # bundle on both simulators without reloading the project during boot.
    target = ["-xctestrun", str(test_run)] if test_run else [
        "-project", str(IOS / "TurniereApp.xcodeproj"),
        "-scheme", "Turniere",
        "-derivedDataPath", str(IOS / "DerivedDataScreenshots"),
        "ARCHS=arm64",
        "CODE_SIGNING_ALLOWED=NO",
    ]
    with log_path.open("w") as log:
        result = subprocess.run(
            [
                "xcodebuild",
                *target,
                "-parallel-testing-enabled",
                "NO",
                *arguments,
            ],
            stdout=log,
            stderr=subprocess.STDOUT,
            timeout=1800 if test_run else 1200,
        )
    if result.returncode:
        print("\n".join(log_path.read_text().splitlines()[-80:]), file=sys.stderr, flush=True)
        result.check_returncode()


def package_device(export, destination, dimensions):
    """Accept exactly one successful capture of every expected scene, at native resolution."""
    destination.mkdir(parents=True)
    found = {}
    for test in json.loads((export / "manifest.json").read_text()):
        for attachment in test["attachments"]:
            name = attachment["suggestedHumanReadableName"]
            scene = next((s for s in SCENES if name.startswith(f"{s}_") or name == s), None)
            if scene is None:
                continue
            if scene in found or attachment["isAssociatedWithFailure"]:
                raise ValueError(f"Duplicate or failed screenshot: {scene}")
            locale, filename = SCENES[scene].split("/")
            target = destination / locale / f"{filename}.png"
            target.parent.mkdir(parents=True, exist_ok=True)
            with Image.open(export / attachment["exportedFileName"]) as image:
                if image.size != dimensions:
                    raise ValueError(f"{scene}: expected {dimensions}, got {image.size}")
                image.convert("RGB").save(target)
            found[scene] = {
                "file": str(target.relative_to(destination)),
                "width": dimensions[0],
                "height": dimensions[1],
                "sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
            }
    if set(found) != set(SCENES):
        raise ValueError(f"Missing screenshots: {set(SCENES) - set(found)}")
    return [found[scene] for scene in SCENES]


def capture_metadata(version):
    return {
        "version": version,
        "commit": run("git", "rev-parse", "HEAD"),
        "working_tree_dirty": bool(run("git", "diff", "--name-only", "HEAD")),
        "locales": ["de-DE", "en-US"],
        "xcode": f"{XCODE} ({XCODE_BUILD})",
        "runtime": f"iOS {RUNTIME} ({RUNTIME_BUILD})",
        "content": "Synthetic local UI-test data; real app screens, no live account",
    }


def package_captures(captures, output, version):
    """Only combine matching device captures from this checkout."""
    manifest = capture_metadata(version)
    images = []
    devices = {}
    for family, (_, dimensions) in DEVICES.items():
        directory = captures / family
        metadata = json.loads((directory / "manifest.json").read_text())
        entries = metadata.pop("images")
        if metadata != dict(manifest, device=family):
            raise ValueError(f"{family}: capture metadata differs from this checkout")
        expected = [f"{name}.png" for name in SCENES.values()]
        if [entry["file"] for entry in entries] != expected:
            raise ValueError(f"{family}: incomplete or unexpected screenshots")
        for entry in entries:
            path = directory / entry["file"]
            if hashlib.sha256(path.read_bytes()).hexdigest() != entry["sha256"]:
                raise ValueError(f"{path}: screenshot checksum mismatch")
            with Image.open(path) as image:
                if (image.format != "PNG" or image.mode != "RGB" or image.size != dimensions
                        or (entry["width"], entry["height"]) != dimensions):
                    raise ValueError(f"{path}: invalid screenshot")
                image.verify()
            images.append(path)
        devices[family] = entries

    archive = output / f"turniere-app-store-{version}.zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as bundle:
        bundle.writestr("manifest.json", json.dumps(dict(manifest, devices=devices), indent=2) + "\n")
        for path in images:
            bundle.write(path, path.relative_to(captures))
    with zipfile.ZipFile(archive) as bundle:
        bundle.extractall(output / version)
    print(f"App Store screenshots: {archive}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", required=True)
    parser.add_argument("--install-runtime", action="store_true")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--device", choices=DEVICES)
    mode.add_argument("--package-only", action="store_true")
    args = parser.parse_args()
    if not re.fullmatch(r"[0-9]+\.[0-9]+(?:\.[0-9]+)?", args.version):
        raise SystemExit("Invalid version")
    output = ROOT / "e2e-artifacts/app-store"
    output.mkdir(parents=True, exist_ok=True)
    if args.package_only:
        package_captures(output / "captures", output, args.version)
        return
    if run("xcodebuild", "-version") != f"Xcode {XCODE}\nBuild version {XCODE_BUILD}":
        raise SystemExit(f"Screenshot captures require Xcode {XCODE} build {XCODE_BUILD}")
    bundle = runtime_bundle(args.install_runtime)
    # Compile before booting CoreSimulator, as in the regular native CI job.
    # This avoids concurrent compiler and simulator startup on the smaller CI host.
    print("Building screenshot runner", flush=True)
    xcodebuild(
        output / "build-for-testing.log",
        "-destination",
        "generic/platform=iOS Simulator",
        "build-for-testing",
    )
    sdk = run("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version")
    test_run = PRODUCTS / f"Turniere_iphonesimulator{sdk}-arm64.xctestrun"
    if not test_run.is_file():
        raise SystemExit(f"Missing test bundle: {test_run}")
    with tempfile.TemporaryDirectory(dir=output) as temporary:
        stage = Path(temporary)
        package = stage / "screenshots"
        for family in [args.device] if args.device else DEVICES:
            device, dimensions = DEVICES[family]
            print(f"Capturing {family}: {device}", flush=True)
            identifier = run("xcrun", "simctl", "create", "Turniere marketing", device, bundle)
            result = stage / f"{family}.xcresult"
            try:
                devices = json.loads(run("xcrun", "simctl", "list", "devices", "--json"))
                simulator = next(
                    d
                    for group in devices["devices"].values()
                    for d in group
                    if d["udid"] == identifier
                )
                preferences = (
                    Path(simulator["dataPath"]) / "Library/Preferences/.GlobalPreferences.plist"
                )
                preferences.parent.mkdir(parents=True, exist_ok=True)
                values = plistlib.loads(preferences.read_bytes()) if preferences.exists() else {}
                values.update(AppleLanguages=["en"], AppleLocale="en_US")
                preferences.write_bytes(plistlib.dumps(values))
                run("xcrun", "simctl", "bootstatus", identifier, "-b")
                run("xcrun", "simctl", "install", identifier,
                    str(PRODUCTS / "Debug-iphonesimulator/Turniere.app"))
                run("xcrun", "simctl", "get_app_container", identifier, "re.turnie", "app")
                run("xcrun", "simctl", "ui", identifier, "appearance", "light")
                run(
                    "xcrun",
                    "simctl",
                    "status_bar",
                    identifier,
                    "override",
                    "--time",
                    # simctl rejects ISO timestamps without fractional seconds.
                    "2026-09-30T09:41:00.000+00:00",
                    "--dataNetwork",
                    "wifi",
                    "--wifiMode",
                    "active",
                    "--wifiBars",
                    "3",
                    "--batteryState",
                    "charged",
                    "--batteryLevel",
                    "100",
                )
                xcodebuild(
                    output / f"{family}-build.log",
                    "-destination",
                    f"platform=iOS Simulator,id={identifier}",
                    "-resultBundlePath",
                    str(result),
                    "test-without-building",
                    test_run=test_run,
                )
            finally:
                run("xcrun", "simctl", "delete", identifier)
            export = stage / f"{family}-attachments"
            run("xcrun", "xcresulttool", "export", "attachments",
                "--path", str(result), "--output-path", str(export))
            directory = package / family
            entries = package_device(export, directory, dimensions)
            metadata = dict(capture_metadata(args.version), device=family, images=entries)
            (directory / "manifest.json").write_text(json.dumps(metadata, indent=2) + "\n")
        if args.device:
            shutil.copytree(package / args.device, output / "captures" / args.device, dirs_exist_ok=True)
        else:
            package_captures(package, output, args.version)


if __name__ == "__main__":
    main()
