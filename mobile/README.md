# Sombrero for iPhone

Generate and open the Xcode project from the repository root:

```sh
xcodegen generate --spec mobile/project.yml
open mobile/Sombrero.xcodeproj
```

The app targets iOS 17 and later. In Xcode, choose your signing team and an iPhone to test the camera. An unsigned device build is available with:

```sh
xcodebuild -project mobile/Sombrero.xcodeproj -scheme Sombrero \
  -destination 'generic/platform=iOS' -derivedDataPath mobile/build/ios \
  CODE_SIGNING_ALLOWED=NO build
```

Tap the duck to pet it, drag it to move it, or double-tap it to open the watercolor menu. The speech bubble button also opens the menu. The entry plays on launch and when returning from the background. Half of the entrances use the bottom, and the other half are split equally between the sides.

## Connect the two phones

Deploy the updated server code to the existing instance using the same database, device configuration, and media volume. The existing database gains a phone installation table on startup. Run the enrollment command with the same environment as the service and its existing HTTPS origin:

```sh
python -m sombrero_server.enrollment --mobile-for Micah \
  --base-url 'https://YOUR-EXISTING-SERVER' --output micah-iphone-setup.json
python -m sombrero_server.enrollment --mobile-for Angela \
  --base-url 'https://YOUR-EXISTING-SERVER' --output angela-iphone-setup.json
```

The server's account labels determine the sender names. If an older deployment still uses First Mac and Second Mac, update the corresponding labels to Micah and Angela in the existing device configuration and restart the service. You can also select an account for enrollment by its existing UUID. Open **Settings → Apps → sombrero.**, enter the server address and setup code from that phone's private file, then return to sombrero to connect. You can also paste the entire JSON into the setup code field. Each code expires after 15 minutes by default and works once. Each account has one iPhone slot. Use `--replace-phone` when setting up a replacement. The existing phone's credential is revoked when the new phone redeems its code.

Messages and read receipts belong to the conversation. Micah's iPhone and Mac share the Micah sender name, and Angela's devices share the Angela sender name. Install the updated Mac client to display these names on outgoing cards as well.

**Send message** starts the camera for a draft without an attachment. The lens, Flip, and capture controls sit over the preview. Use the centered arrows below the preview to combine a color and distortion filter. Tap **Stop** to send a text-only note.

Open **Show message → Gallery** for photos and video thumbnails, with twelve items per page. Tap a thumbnail to view the message while keeping the gallery open. On iPhone, message photos and videos are copied to the **sombrero** album after you grant full Photos access. You can turn off **Save Message Media** in the Settings app. To restore missing message photos, turn on **Resave All Photos** there and return to Sombrero. Deleting an exported item from Photos leaves the message in the gallery and the deleted copy stays deleted.

## Home Screen widget

Add **Sombrero** as a small (2×2) or large (4×4) widget. Double-tap a gallery photo to add or remove its gold star. The widget rotates through starred photos from local storage, with the original drawings and filters. With no stars it shows the duck’s standing, waving, and sitting idle poses at WidgetKit timeline updates.

When signing for a physical device, enable App Groups for both targets and assign them to `group.com.micahlai.sombrero.mobile`. The widget uses that shared container to access the selected photos.

## Device validation

- Confirm the side and bottom entrances on separate foreground sessions, followed by the fixed standing and sitting loops.
- Send a text and a filtered camera photo from each phone and a reply from a Mac. Open the same thread on all four devices and check the names, attachments, and read receipts.
- Capture with each available camera and combine a color and a distortion filter. Confirm the saved image matches the preview, including front-camera mirroring.
- Close and reopen with an unsent draft, and confirm an offline send stays in the outbox until acknowledged.
