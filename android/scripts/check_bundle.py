"""Reject unexpected native code or a dangling graphics-path loader before upload."""
from pathlib import Path
import sys
import zipfile


def check_bundle(path):
    with zipfile.ZipFile(path) as bundle:
        dex = [name for name in bundle.namelist() if name.endswith(".dex")]
        if not dex or "base/manifest/AndroidManifest.xml" not in bundle.namelist():
            raise ValueError("Expected an Android app bundle with DEX code")
        libraries = [name for name in bundle.namelist() if name.endswith(".so")]
        if libraries:
            raise ValueError(f"Native libraries require a symbol and packaging review: {libraries}")
        for name in dex:
            code = bundle.read(name)
            if b"androidx.graphics.path\x00" in code or b"Landroidx/graphics/path/" in code:
                raise ValueError(f"graphics-path still referenced by {name}. Restore JNI packaging.")


if __name__ == "__main__":
    check_bundle(Path(sys.argv[1]))
    print("Release bundle has no native libraries or graphics-path JNI references.")
