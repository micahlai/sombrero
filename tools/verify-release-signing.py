"""Enforce the public release identity on actual code, not environment labels."""
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
POLICY = json.loads((ROOT / "macOS/release-signing.json").read_text())
TEAM = POLICY["teamID"]
IDENTIFIER = "com.desktop-pet.watercolor-duck"


def resolve_identity():
    listing = subprocess.check_output(["/usr/bin/security", "find-identity", "-v", "-p", "codesigning"], text=True)
    identities = re.findall(r'\b([0-9A-Fa-f]{40}) "(Developer ID Application: [^"\n]+)"', listing)
    identities = [(digest, name) for digest, name in identities if name.endswith(f"({TEAM})")]
    requested = os.environ.get("SOMBRERO_SIGN_IDENTITY")
    if requested:
        identities = [(digest, name) for digest, name in identities if requested.lower() == digest.lower() or requested == name]
    if len(identities) != 1:
        raise SystemExit(f"Publishing requires one valid Developer ID Application identity for team {TEAM}. "
                         "Install its certificate and private key in this Mac's Keychain; "
                         "set SOMBRERO_SIGN_IDENTITY to its fingerprint if more than one matches. "
                         "Apple Development and ad-hoc signing are not accepted.")
    return identities[0][0]


def verify_bundle(app):
    requirement = (f'anchor apple generic and identifier "{IDENTIFIER}" '
                   'and certificate 1[field.1.2.840.113635.100.6.2.6] exists '
                   'and certificate leaf[field.1.2.840.113635.100.6.1.13] exists '
                   f'and certificate leaf[subject.OU] = "{TEAM}"')
    subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", "--all-architectures",
                    "-R", "=" + requirement, str(app)], check=True)
    # Verify the ticket on the artifact itself, including publish-only archives.
    subprocess.run(["/usr/bin/xcrun", "stapler", "validate", str(app)], check=True)


def main():
    if sys.argv[1:] == ["--resolve-identity"]:
        print(resolve_identity())
    elif sys.argv[1:] == ["--notary-profile"]:
        print(os.environ.get("SOMBRERO_NOTARY_PROFILE") or POLICY["notaryProfile"])
    elif len(sys.argv) == 2:
        artifact = Path(sys.argv[1]).resolve()
        if artifact.suffix == ".app":
            verify_bundle(artifact)
        elif artifact.suffix == ".zip":
            with tempfile.TemporaryDirectory(prefix="sombrero-release-verification-") as temporary:
                subprocess.run(["/usr/bin/ditto", "-x", "-k", str(artifact), temporary], check=True)
                verify_bundle(Path(temporary) / "sombrero.app")
        else:
            raise SystemExit("Expected a release .app or .zip")
        print(f"Verified Developer ID team {TEAM}, bundle identity, and stapled notarization ticket.")
    else:
        raise SystemExit("Usage: verify-release-signing.py APP_OR_ZIP | --resolve-identity | --notary-profile")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        raise SystemExit(f"Release signing verification failed (exit {error.returncode}); publication stopped.")
