import importlib.util
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("release_signing", ROOT / "tools/verify-release-signing.py")
signing = importlib.util.module_from_spec(spec)
spec.loader.exec_module(signing)


class ReleaseSigningTests(unittest.TestCase):
    def test_identity_resolution_rejects_development_adhoc_and_wrong_team(self):
        for name in ["Apple Development: Test (98RU8TVC42)", "Developer ID Application: Test (WRONGTEAM1)", "-"]:
            with self.subTest(name=name), patch.dict(signing.os.environ, {}, clear=True), patch.object(signing.subprocess, "check_output", return_value=f'1) {"A" * 40} "{name}"'):
                with self.assertRaises(SystemExit):
                    signing.resolve_identity()

    def test_identity_resolution_requires_unambiguous_installed_private_key(self):
        name = f"Developer ID Application: Test ({signing.TEAM})"
        first, second = "A" * 40, "B" * 40
        listing = f'1) {first} "{name}"\n2) {second} "{name}"'
        with patch.dict(signing.os.environ, {}, clear=True), patch.object(signing.subprocess, "check_output", return_value=listing):
            with self.assertRaises(SystemExit):
                signing.resolve_identity()
            with patch.dict(signing.os.environ, {"SOMBRERO_SIGN_IDENTITY":second.lower()}):
                self.assertEqual(signing.resolve_identity(), second)
            with patch.dict(signing.os.environ, {"SOMBRERO_SIGN_IDENTITY":"-"}):
                with self.assertRaises(SystemExit):
                    signing.resolve_identity()

    def test_actual_artifact_must_pass_signing_before_notarization(self):
        with patch.object(signing.subprocess, "run", side_effect=subprocess.CalledProcessError(3, "codesign")) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                signing.verify_bundle(Path("fixture.app"))
            self.assertEqual(run.call_count, 1)
        with patch.object(signing.subprocess, "run", side_effect=[None, subprocess.CalledProcessError(65, "stapler")]):
            with self.assertRaises(subprocess.CalledProcessError):
                signing.verify_bundle(Path("fixture.app"))

    def test_publish_stops_before_build_with_explicit_adhoc_identity(self):
        result = subprocess.run(["/bin/zsh", str(ROOT / "scripts/release-macos.sh"), "0.3.1", "6", "--publish"],
                                cwd=ROOT, env={**signing.os.environ, "SOMBRERO_SIGN_IDENTITY":"-"},
                                capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Publishing requires one valid Developer ID Application identity", result.stderr)
        self.assertNotIn("Building", result.stdout + result.stderr)

    @unittest.skipUnless((ROOT / "build/releases/v0.3.0-5/sombrero.zip").exists(), "Historical shipped artifact unavailable")
    def test_publish_only_rejects_adhoc_even_with_valid_sparkle_signature(self):
        result = subprocess.run(["/bin/zsh", str(ROOT / "scripts/release-macos.sh"), "0.3.0", "5", "--publish-only"],
                                cwd=ROOT, capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("Verified Sparkle Ed25519 archive signature", result.stdout)
        self.assertIn("code failed to satisfy specified code requirement", result.stderr)

    @unittest.skipUnless((ROOT / "build/releases/v0.3.0-5/sombrero.zip").exists(), "Historical shipped artifact unavailable")
    def test_previously_published_adhoc_archive_is_rejected(self):
        result = subprocess.run(["python3", str(ROOT / "tools/verify-release-signing.py"),
                                 str(ROOT / "build/releases/v0.3.0-5/sombrero.zip")], capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("code failed to satisfy specified code requirement", result.stderr)
