"""Invoke entry points for the Android subproject. Run from android/."""
from invoke import task


@task
def core(c, live=False):
    """Run JVM contract tests. --live adds two unauthenticated production GETs."""
    c.run("./gradlew --configure-on-demand :core:test", env={"TURNIERE_LIVE_READ_ONLY": "1" if live else "0"})


@task
def build(c):
    """Build the debug APK, instrumentation APK and unsigned Play bundle."""
    c.run("./gradlew :core:test :app:assembleDebug :app:assembleDebugAndroidTest "
          ":app:bundleRelease :app:lintDebug :app:lintRelease")


@task(pre=[build])
def screenshots(c):
    """Exercise the debug app on a temporary emulator and build the Play archive."""
    c.run("python3 -m unittest discover -s scripts")
    c.run("bash scripts/emulator.sh")
