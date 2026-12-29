"""One release sequence for Android and iOS, including single-platform changes."""
import argparse
from pathlib import Path
import re

CONFIG = Path(__file__).resolve().parents[1] / "mobile-version.xcconfig"


def read_config(path=CONFIG):
    settings = dict(line.split(" = ") for line in path.read_text().splitlines() if line)
    if set(settings) != {"MARKETING_VERSION", "IOS_BUILD", "ANDROID_BUILD"}:
        raise ValueError("Invalid mobile version configuration")
    if not re.fullmatch(r"[0-9]+\.[0-9]+(?:\.[0-9]+)?", settings["MARKETING_VERSION"]):
        raise ValueError("Invalid marketing version")
    for key in ("ANDROID_BUILD", "IOS_BUILD"):
        if not re.fullmatch("[1-9][0-9]*", settings[key]) or int(settings[key]) > 2100000000:
            raise ValueError(f"Invalid {key}")
    return settings


def bump(platforms, path=CONFIG):
    settings = read_config(path)
    number = 1 + max(int(settings["ANDROID_BUILD"]), int(settings["IOS_BUILD"]))
    if number > 2100000000:
        raise ValueError("Mobile build number exhausted")
    for platform in platforms:
        if platform not in ("android", "ios"):
            raise ValueError(f"Unknown platform {platform}")
        settings[f"{platform.upper()}_BUILD"] = str(number)
    path.write_text("".join(f"{key} = {value}\n" for key, value in settings.items()))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bump", choices=["android", "ios"], nargs="+")
    parser.add_argument("--get", choices=["MARKETING_VERSION", "ANDROID_BUILD", "IOS_BUILD"])
    args = parser.parse_args()
    if args.bump:
        bump(args.bump)
    if args.get:
        print(read_config()[args.get])
    else:
        print(CONFIG.read_text(), end="")
