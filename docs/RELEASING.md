# sombrero distribution

## Current status

The public source and release repository is `micahlai/sombrero`. On November 30, 2026, [v0.3.1-6](https://github.com/micahlai/sombrero/releases/tag/v0.3.1-6) was published as latest from source commit `7da8490`. All four uploaded asset digests match the validated local files; the unauthenticated latest appcast and installer URLs were verified. During the initial audit, `v0.3.0-5` was latest. The local `v0.2.0-4` and `v0.3.0-5` archives matched GitHub’s published SHA-256 digests. Both were ad-hoc signed, with no Team ID; the newer release failed the older release’s designated requirement. The latest archive’s Sparkle Ed25519 signature verified. Those old builds cannot reliably retain macOS permission identity across updates.

The updater now schedules automatic installation and relaunch as soon as the app is idle. It waits while a message/photo window, connection settings, outbox, kept photo card, Bible reader, bubble, menu, or modal dialog is open, or camera capture/preview is active. A queued update is checked every five seconds and after scheduling. Automatic checks and downloads default on, with the user’s preferences preserved; checks run every 24 hours. Turning automatic installation off defers the queued automatic relaunch. Manual Sparkle updates keep their normal install/relaunch UI. An ordinary app quit still lets Sparkle install a staged update.

Publishing now requires Developer ID Application signing for team `98RU8TVC42`, the existing bundle identifier, and a valid stapled notarization ticket. Both `--publish` and `--publish-only` verify the actual archive. The expected team and default Keychain profile are public settings in `macOS/release-signing.json`. Local development builds may still use ad-hoc signing, but cannot be published through these scripts.

Developer ID Application: Micah Lai (98RU8TVC42) is installed with its matching private key in this Mac’s login Keychain. The downloaded certificate matched the locally generated CSR. The `sombrero-notary` Keychain profile is configured and successfully authenticated with Apple's notary service. Apple accepted the `0.3.1 (6)` migration release; its stapled ticket, Developer ID requirement on all architectures, Sparkle Ed25519 archive signature, and prepared installer/checksums pass validation. The release is now published; its tag points to the committed source. A receiving-Mac upgrade acceptance test remains necessary.

November 30 implementation validation: both offline and Sparkle restart-scheduler checks passed; all 12 release checks passed, including both publication routes rejecting ad-hoc signing; native UI smoke passed, including pending message/camera and kept-card restart blocking. The receipt fixture now waits for its asynchronous result with a two-second bound rather than assuming 50 ms. The local `build/sombrero.app` is a Sparkle-enabled `0.3.1 (6)` test build, verified for arm64/x86_64, macOS 13 minimum, and deep/strict signatures. It has subsequently been rebuilt with the installed Developer ID Application identity, Hardened Runtime, and secure timestamp. Deep/strict verification against the expected Developer ID team passes on all architectures. It is notarized, stapled, and accepted by Gatekeeper. A temporary separately signed `0.3.2 (7)` copy and this build satisfy each other’s designated requirements on all architectures; that copy was not released. Actual permission and Keychain retention on a receiving Mac still needs acceptance testing.

## One-time Developer ID setup

1. In Xcode → Settings → Accounts, select the paid Apple Developer team matching `98RU8TVC42`, then Manage Certificates. Create a **Developer ID Application** certificate, or import an existing certificate and its private key locally. The certificate and private key must appear together in this Mac’s Keychain. Apple Development, Apple Distribution, and Developer ID Installer are different certificate types and cannot substitute. Creating Developer ID certificates requires the appropriate Apple account role; see [Apple’s instructions](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/).
2. Create an app-specific password in your Apple Account if needed. In the developer Mac’s own Terminal, run:

   ```sh
   xcrun notarytool store-credentials "sombrero-notary"
   ```

   Supply your developer Apple Account, paid Team ID, and app-specific password through the interactive prompts. The tool validates and stores the credentials in Keychain. Keep passwords, private keys, and certificate exports out of source control and chat.
3. Verify the available signing identity without accessing or printing private keys:

   ```sh
   python3 tools/verify-release-signing.py --resolve-identity
   ```

   The tool selects the sole valid Developer ID Application certificate for the configured team. If several match, set `SOMBRERO_SIGN_IDENTITY` to the intended fingerprint. To use a different existing notarization Keychain profile, set `SOMBRERO_NOTARY_PROFILE`. Team changes must be deliberate edits to `macOS/release-signing.json`; do not change teams between routine releases.

The existing Sparkle signing key remains in login Keychain under its product-specific account. `scripts/setup-sparkle.sh` creates/reuses it and writes only `macOS/update-public-key.txt`. Do not rotate it for this migration: older installed versions need it to trust the first Developer ID release. The Sparkle archive signature authenticates downloaded updates; Apple signing supplies stable code identity; notarization supplies Apple’s distribution checks.

## Prepare and publish a release

Choose an unused semantic version and a strictly increasing build number. The published migration version is `0.3.1 / 6`; the next available example is `0.3.2 / 7`. Keep `com.desktop-pet.watercolor-duck` unchanged.

After the one-time Apple setup, build, notarize, staple, Sparkle-sign, verify, and publish with:

```sh
./scripts/release-macos.sh 0.3.2 7 --publish
```

Before building, this mode resolves a valid Developer ID identity and validates access to the configured notarization profile. It builds both arm64 and x86_64, embeds pinned Sparkle 2.10.1, signs nested code inside out, submits the archive to Apple, staples the accepted app, regenerates the ZIP, and signs it with the existing Sparkle key. Before any GitHub publication, the final archive must pass deep/strict signing verification on every architecture against the configured Developer ID team and bundle identifier, plus stapled ticket validation.

To prepare a distributable for review without publishing, set these values for the prepare command:

```sh
SOMBRERO_SIGN_IDENTITY="$(python3 tools/verify-release-signing.py --resolve-identity)"
export SOMBRERO_SIGN_IDENTITY
export SOMBRERO_NOTARY_PROFILE=sombrero-notary
./scripts/release-macos.sh 0.3.2 7
```

Check that identity resolution succeeded before proceeding. Preparation without Apple signing settings remains available for local testing only. Inspect the resulting artifacts in `build/releases/v0.3.2-7/`. Then publish that exact prepared archive:

```sh
./scripts/release-macos.sh 0.3.2 7 --publish-only
```

`--publish-only` does not rebuild, access private signing keys, or modify prepared artifacts. It verifies installer/checksums, bundled version/identity/update key/feed, Ed25519 signature, Developer ID identity, and stapled notarization ticket. Old ad-hoc archives are rejected even if their Sparkle signature is valid. Both publishing modes require an already-public target repository, reject build numbers at or below the published feed, upload a draft, and publish it as latest. They never change repository visibility. Recover failed uploads explicitly rather than overwriting existing tags.

The feed remains `https://github.com/micahlai/sombrero/releases/latest/download/appcast.xml`. GitHub Pages is unnecessary. If the environment blocks dSYM generation, `SOMBRERO_DEBUG_INFO_FORMAT=none` is an optional local workaround; debug symbols remain the default.

## Migration from the existing ad-hoc releases

The first Developer ID release can be authenticated by the existing Sparkle key. Existing `0.3.0 (5)` clients still contain the old wait-until-quit updater, so that transition may need one final manual quit/relaunch. The new automatic relaunch behavior takes effect once the updated client is running.

macOS may ask once more for Camera, Screen Recording, or access to the existing Keychain item when the signing identity changes. Approve those on the receiving Mac; choose Always Allow for its existing messaging Keychain item if offered. If access was denied, enable the relevant grant in System Settings → Privacy & Security and reopen the same installed app. Do not delete app data, reset TCC, remove Keychain credentials, change the bundle identifier, or re-enroll devices just to suppress the prompt. Connection settings, drafts, outbox, history, and Bible state continue to use their existing storage.

Later releases signed under the same Developer ID team and identifier should retain their permissions. This does not override independent macOS consent policies or user revocation. Verify two consecutive properly signed releases on a receiving Mac before declaring permission continuity complete.

## Other Mac: first installation

```sh
curl -fsSL --proto '=https' --proto-redir '=https' https://github.com/micahlai/sombrero/releases/latest/download/install.sh | /bin/sh
```

This installs whichever release is currently latest; at this writing that is the signed and notarized `0.3.1 (6)` migration release. The command needs macOS 13+, Internet and Terminal, with no developer tools or sudo. It verifies the immutable archive checksum and bundle signature, installs to `~/Applications/sombrero.app`, preserves quarantine/Gatekeeper handling, launches the app, and opens setup after Camera permission. It refuses to replace an existing installation; installed users update through Sparkle. Camera approval is always the user’s decision.

## Update verification

```sh
./scripts/test-updates.sh
python3 tools/verify-release-signing.py build/releases/v0.3.1-6/sombrero.zip
```

The first command exercises deferred restart, user opt-out, cancellation, callback replacement, and asynchronous scheduling without quitting a real app. It compiles against both the offline configuration and pinned Sparkle SDK, and runs release-tool checks, including rejection of the historical ad-hoc artifact when available. Native UI smoke checks also cover restart blocking during message/photo interaction and kept cards. The second command requires a real Developer ID-signed, stapled release.

For hardware acceptance: install the migration release, approve any final permissions, connect messaging, save a draft and a kept card, then offer a second properly signed release. Verify it waits while composing/capturing/reading or displaying a kept card, automatically installs/relaunches after those interactions close, and retains Camera/Screen Recording grants, Keychain connection, drafts/outbox and Bible state. Compare designated requirements with `codesign -d -r-` and verify the newer app against the older requirement using `codesign --verify -R '=REQUIREMENT' NEW.app`. Old ad-hoc → Developer ID requirement matching is expected to fail; Developer ID → Developer ID must succeed. Do not reset permissions or log out between those acceptance steps.

## Private message enrollment

The new `POST /v1/enrollments/redeem` endpoint and native secure setup-code field are implemented locally, **not yet deployed to the existing Pi**. The deployment archive's explicit allowlist includes this code and its tests. Upgrade existing server source and restart `sombrero.service`; do not run first-run provisioning or replace its private data/config directories. Existing two-device tokens, pairing, media and history must remain intact.

On the Pi, with the service's existing `SOMBRERO_DATA_DIR` and `SOMBRERO_MEDIA_DIR` environment set, create a one-use code from the **second device's existing private export**:

```sh
cd /home/admin/sombrero/server
.venv/bin/python -m sombrero_server.enrollment \
  --device-file /home/admin/.config/sombrero/device-credentials/device-2.json \
  --base-url https://home-lab.tail4869fe.ts.net \
  --output /home/admin/.config/sombrero/device-credentials/device-2-setup.json
```

The output is a mode-0600 private JSON file, never printed by the tool. Open it privately on the Pi and transfer its `setupCode` directly to the secure connection field on the other Mac. Codes contain 256 random bits, expire after 15 minutes, and can be redeemed once. Issuing a newer code invalidates the older code for that device. No third device is provisioned; this authorizes the existing second identity. The setup code travels in an Authorization header over the configured HTTPS origin, never a URL/command argument or public script. The returned normal device token is verified with `/v1/me` and stored using the existing Keychain path.

Pending enrollment temporarily stores the existing device credential in the private SQLite database so it can be returned once; the code itself is stored only as a SHA-256 hash. Expired rows are removed during subsequent enrollment creation/redemption. Protect this database and existing device exports as credentials. If redemption consumes a code but the response is lost or local Keychain saving fails, issue a new code; the client does not automatically replay the one-use request. Do not share a first-device code with the second Mac.

## Validation

Local checks cover all-day verses and saved-schedule migration, menu visibility, acknowledged-send animation gating, single-use enrollment, expiry/replacement, concurrent redemption, credential and pair validation, and existing message persistence. Web transport tests require `server/requirements-test.txt`; they are skipped on this host because FastAPI/httpx are unavailable. Live Funnel access and cross-Mac camera/message/update acceptance remain pending.

Before shipping, test two successive real releases on a clean Mac: first-launch approval, Camera approval, setup redemption, sending/receiving, keeping/resizing a card, automatic/manual update, relaunch, and retention of permissions, Keychain connection, drafts/outbox and daily Bible state. The transition from the old ad-hoc identity may require one final permission/Keychain approval. A later Developer ID → Developer ID update must preserve those grants.

Official references: [Sparkle setup](https://sparkle-project.org/documentation/), [programmatic API](https://sparkle-project.org/documentation/programmatic-setup/), [publishing](https://sparkle-project.org/documentation/publishing/), and [pinned publisher manifest](https://github.com/sparkle-project/Sparkle/blob/2.10.1/Package.swift).
