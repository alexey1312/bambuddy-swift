"""Tests of scripts/website.py. Run: python3 -B scripts/test_website.py"""

import json
import pathlib
import shutil
import tempfile
import unittest

import website

FILES = ["Skip.env", "Apps/Project.swift", "docs/design/tokens.json", "docs/design/icon.svg", "docs/images/cover.png"]


class WebsiteTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = pathlib.Path(folder.name)
        shutil.copytree(website.ROOT / "site", self.root / "site")
        for name in FILES:
            (self.root / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(website.ROOT / name, self.root / name)
        self.version = json.loads((self.root / "site/site.json").read_text())["version"]

    def change(self, name, old, new):
        path = self.root / name
        text = path.read_text()
        self.assertIn(old, text)
        path.write_text(text.replace(old, new))

    def values(self, **new):
        path = self.root / "site/site.json"
        path.write_text(json.dumps(json.loads(path.read_text()) | new))

    def problems(self):
        return "\n".join(website.problems(self.root))

    def page(self):
        website.build(self.root / "out", self.root)
        return (self.root / "out/index.html").read_text()

    def test_no_problems(self):
        self.assertEqual(self.problems(), "")

    def test_new_version_of_the_app(self):
        self.change("Skip.env", self.version, "99.0.0")
        self.assertIn(f"the site describes {self.version}, but Skip.env has 99.0.0", self.problems())

    def test_unknown_version_of_the_app(self):
        self.change("Apps/Project.swift", '"MARKETING_VERSION"', '"OTHER"')
        self.assertIn("Apps/Project.swift has None", self.problems())

    def test_store_button(self):
        self.values(appStore=None)
        self.assertIn("Apple reviews the app now", self.page())
        self.assertNotIn("App Store</a>", self.page())
        self.values(appStore="https://apps.apple.com/app/id1")
        self.assertEqual(self.problems(), "")
        self.assertEqual(self.page().count('href="https://apps.apple.com/app/id1"'), 2)
        self.assertNotIn("Apple reviews the app now", self.page())

    def test_wrong_store_address(self):
        self.values(appStore="https://example.com")
        self.assertIn("appStore must be", self.problems())

    def test_function_before_its_release(self):
        self.values(notReleased=["Teleport"])
        self.change("site/index.html", "</main>", "<p>With teleport</p></main>")
        self.assertIn('"Teleport" is in notReleased', self.problems())

    def test_files_of_other_companies(self):
        self.change("site/index.html", "</head>", '<script src="https://example.com/a.js"></script></head>')
        self.change("site/site.css", "body {", "@font-face { src: url(//example.com/a.woff2) }\nbody {")
        self.assertIn("loads https://example.com/a.js", self.problems())
        self.assertIn("loads //example.com/a.woff2", self.problems())

    def test_missing_picture(self):
        (self.root / "site/images/watch.webp").unlink()
        self.assertIn("images/watch.webp is missing", self.problems())

    def test_filament_is_readable(self):
        tokens = json.loads((self.root / "docs/design/tokens.json").read_text())
        light = tokens["color"]["light"]
        surfaces = [light["base"], light["group"]]
        result = website.readable(tokens["color"]["filament"]["lemon"], surfaces, "#000000", 4.5, 0.02)
        self.assertTrue(all(website.ratio(result, s) >= 4.5 for s in surfaces))


if __name__ == "__main__":
    unittest.main()
