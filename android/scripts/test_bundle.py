from io import BytesIO
import unittest
from zipfile import ZipFile

from check_bundle import check_bundle


class BundleTest(unittest.TestCase):
    def bundle(self, extra=None):
        output = BytesIO()
        with ZipFile(output, "w") as archive:
            archive.writestr("base/manifest/AndroidManifest.xml", b"manifest")
            archive.writestr("base/dex/classes.dex", b"classes")
            for name, data in (extra or {}).items():
                archive.writestr(name, data)
        return output

    def test_pure_kotlin_app(self):
        check_bundle(self.bundle())

    def test_unexpected_native_dependency(self):
        with self.assertRaisesRegex(ValueError, "Native libraries"):
            check_bundle(self.bundle({"base/lib/arm64-v8a/libextra.so": b"native"}))

    def test_loader_in_secondary_dex(self):
        for reference in (b"androidx.graphics.path\x00", b"Landroidx/graphics/path/ConicConverter;"):
            with self.subTest(reference=reference), self.assertRaisesRegex(ValueError, "graphics-path"):
                check_bundle(self.bundle({"base/dex/classes2.dex": reference}))
