"""Validate TestFlight archive identity, environment, icon, and tester eligibility."""
import plistlib
import sys
from pathlib import Path


def validate(info, options, version, build):
    if (info.get('CFBundleShortVersionString'), info.get('CFBundleVersion')) != (version, build):
        raise ValueError('Archive version or build number does not match the requested upload')
    if info.get('CFBundleIdentifier') != 're.turnie' or info.get('TurniereEnvironment') != 'production':
        raise ValueError('Expected the production-default turnie.re app')
    actual_icon = info.get('CFBundleIcons', {}).get('CFBundlePrimaryIcon', {}).get('CFBundleIconName')
    if actual_icon != "AppIcon":
        raise ValueError('Archive icon does not match requested environment')
    if options.get('testFlightInternalTestingOnly') is True:
        raise ValueError('The app must remain eligible for external TestFlight groups')


if __name__ == '__main__':
    info_path, options_path, version, build = sys.argv[1:]
    validate(plistlib.loads(Path(info_path).read_bytes()),
             plistlib.loads(Path(options_path).read_bytes()), version, build)
