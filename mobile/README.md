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

Tap the duck to pet it, or drag it to move it around the white screen. Use the speech bubble button at the top to open its watercolor menu. The entry plays on launch and when returning from the background. Half of entries use the bottom, and the other half are split equally between the sides. The duck stays at its entry spot until you drag it.

## Connect the two phones

Deploy the updated server code to the existing instance using the same database, device configuration, and media volume. The existing database gains a phone installation table on startup. Run the enrollment command with the same environment as the service and its existing HTTPS origin:

```sh
python -m sombrero_server.enrollment --mobile-for Micah \
  --base-url 'https://YOUR-EXISTING-SERVER' --output micah-iphone-setup.json
python -m sombrero_server.enrollment --mobile-for Angela \
  --base-url 'https://YOUR-EXISTING-SERVER' --output angela-iphone-setup.json
```

The server's account labels determine the sender names. If an older deployment still uses First Mac and Second Mac, update the corresponding labels to Micah and Angela in the existing device configuration and restart the service. You can also select an account for enrollment by its existing UUID. Open **Message connection** from the gear menu and paste the server address and setup code from that phone's private file. You can also paste the entire JSON into the setup code field. Each code expires after 15 minutes by default and works once. Each account has one iPhone slot. Use `--replace-phone` when setting up a replacement. The existing phone's credential is revoked when the new phone redeems its code.

Messages and read receipts belong to the conversation. Micah's iPhone and Mac share the Micah sender name, and Angela's devices share the Angela sender name. Install the updated Mac client to display these names on outgoing cards as well.

**Send message** starts the camera for a draft without an attachment. Use the arrow controls below the preview to combine a color filter and a distortion filter. Tap **Stop** to send a text-only note. The duck stays in front of both Polaroid cards and can be dragged while either card is open.

## Device validation

- Confirm the side and bottom entrances on separate foreground sessions, followed by standing and sitting in place. Drag the duck between edges, then open and close the speech bubble from the top button.
- Send a text and a filtered camera photo from each phone and a reply from a Mac. Open the same thread on all four devices and check the names, attachments, and read receipts.
- Capture with each available camera and combine a color and a distortion filter. Confirm the saved image matches the preview, including front-camera mirroring.
- Close and reopen with an unsent draft, and confirm an offline send stays in the outbox until acknowledged.
