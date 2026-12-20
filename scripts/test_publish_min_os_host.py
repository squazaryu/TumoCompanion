"""Exercise the publisher offline with a synthetic IPA and local command doubles."""
import json
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import unittest
import zipfile


PUBLISH = Path(__file__).with_name("publish.sh").resolve()
BUNDLES = ("", "PlugIns/UnleashedWidgets.appex/", "Frameworks/UnleashedShared.framework/")
HISTORY = [{"version": "98.0", "minOSVersion": "17.0", "localizedDescription": "Old"}]


def stub(path, script):
    path.write_text("#!/bin/bash\nset -eu\n" + script)
    path.chmod(0o755)


class PublishMinimumTests(unittest.TestCase):
    def publish(self, target, values, success, *, fail_commit=False):
        with tempfile.TemporaryDirectory(prefix="tumo-min-os-") as directory:
            work = Path(directory)
            for folder in ("scripts", "bin", "build"):
                (work / folder).mkdir()
            shutil.copy2(PUBLISH, work / "scripts/publish.sh")
            stub(work / "scripts/build_ipa.sh", "exit 0")
            stub(work / "bin/codesign", "exit 0")
            stub(work / "bin/git", '''
case "$*" in
  *"branch --show-current"*) echo main;;
  *rev-parse*|ls-remote*) echo aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa;;
  *" commit "*) if test -f fail-commit; then exit 42; fi;;
  push*) touch pushed;;
esac
''')
            stub(work / "bin/gh", '''
asset=TumoCompanion-unsigned.ipa
case "$*" in
  "release view "*"--json assets"*) echo "$asset";;
  "release view "*) exit 1;;
  "release create "*) touch created;;
  "release download "*) mkdir "${!#}"; cp "build/$asset" "${!#}/";;
  api*) shasum -a 256 "build/$asset" | awk '{print "sha256:" $1}';;
  *) exit 2;;
esac
''')
            (work / "project.yml").write_text(
                f'options:\n  deploymentTarget:\n    iOS: "{target}"\n'
                'settings:\n  base:\n    MARKETING_VERSION: "99.0"\n')
            feed = work / "apps.json"
            initial = json.dumps({"apps": [{"minOSVersion": "17.0", "versions": HISTORY}]})
            feed.write_text(initial)
            with zipfile.ZipFile(work / "build/TumoCompanion-unsigned.ipa", "w") as ipa:
                for bundle, value in zip(BUNDLES, values):
                    info = {"CFBundlePackageType": "APPL", "CFBundleShortVersionString": "99.0"}
                    if value is not None:
                        info["MinimumOSVersion"] = value
                    ipa.writestr(f"Payload/UnleashedCompanion.app/{bundle}Info.plist",
                                 plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
            if fail_commit:
                (work / "fail-commit").touch()
            result = subprocess.run(
                ["/bin/bash", "scripts/publish.sh"], cwd=work,
                env={"PATH": f"{work}/bin:/usr/bin:/bin"}, capture_output=True, text=True)
            self.assertEqual(result.returncode == 0, success, result.stderr)
            self.assertEqual((work / "created").exists(), success or fail_commit)
            self.assertEqual((work / "pushed").exists(), success)
            if fail_commit:
                self.assertNotIn("==> Published", result.stdout)
                self.assertIn("Feather", result.stderr)
                return
            if success:
                app = json.loads(feed.read_text())["apps"][0]
                self.assertEqual(app["minOSVersion"], target)
                versions = app["versions"]
                self.assertEqual(versions[0]["minOSVersion"], target)
                self.assertEqual(versions[1:], HISTORY)
            else:
                self.assertEqual(feed.read_text(), initial)
                self.assertIn("error:", result.stderr)

    def test_feed_tracks_built_minimum(self):
        for target in ("27.0", "28.1"):
            with self.subTest(target=target):
                self.publish(target, [target] * 3, True)

    def test_failed_metadata_commit_never_pushes_or_claims_publication(self):
        self.publish("27.0", ["27.0"] * 3, False, fail_commit=True)

    def test_missing_or_stale_minimum_blocks_publication(self):
        for index, bundle in enumerate(BUNDLES):
            for value in (None, "17.0"):
                with self.subTest(bundle=bundle, value=value):
                    values = ["27.0"] * 3
                    values[index] = value
                    self.publish("27.0", values, False)

    def test_malformed_project_minimum(self):
        self.publish("invalid", ["invalid"] * 3, False)
        self.publish('27.0"\n    iOS: "28.0', ["27.0"] * 3, False)


if __name__ == "__main__":
    unittest.main()
