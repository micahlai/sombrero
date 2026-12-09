# Implementation handoff · Mac photo editor

Work in the macOS Swift package at `/Users/micahlai/code/desktop-pet`. The inspected baseline is `main` at `6aa9be2`. Read [the interaction and rendering spec](MAC_PHOTO_EDITOR_SPEC.md) before editing. This handoff is ready for implementation when the owner starts that task.

## Where the changes attach

| Existing path under Sources | Current responsibility and handoff point |
| --- | --- |
| DesktopPet/CameraFilter.swift | `CameraFilters.step` cycles case order. `apply(to:face:)` already runs distortion before color. Extend the Mac selections and keep current built-ins and face behavior. |
| DesktopPet/CameraService.swift | `CameraCaptureWorker.captureOutput` produces preview frames. `filteredJPEG` bakes still filters too early. Give the composer an original still and the shutter-time recipe. |
| DesktopPet/MessageWindows.swift | `updateAvailability` hides selectors outside live capture. `setAttachment` resets drawing. `send` flattens only when ink exists. Distinguish shutter transition, new attachment and restored draft here. |
| DesktopPet/PhotoDrawingView.swift and PhotoStroke.swift | Existing drawing, normalized ink geometry, eraser and flattening. Reuse the stroke representation and share the image-to-view transform with Warp. |
| DesktopPet/MessageCoordinator.swift and MessageDraftStore.swift | Composer/camera wiring and profile-scoped draft storage. The store already accepts optional `photoFilters`. Audit its callers and migrate with explicit source provenance. Keep the ordinary attachment interface at send. |
| DesktopPet/PolaroidView.swift, PetAssets/AppTypography.swift, PetAssets/MessageArtwork.swift | Visual references. Inspect PetAssets/Resources/Polaroid and Controls before creating the picker field or supplementary art. Check the packaged app loads each asset. |

## Suggested implementation sequence

1. **Establish the source contract.** Add an edit-session model and a pure render entry point taking source, recipe and output extent. Keep independent active selections, retained custom settings, ink and warp histories. Capture original pixels in private storage. Wire selectors across the shutter transition. First milestone: capture a visibly colored object in grayscale, return to None and recover its colors with the camera stopped.
2. **Finish the still path before building panels.** Wire draft save/restore, migration and full-resolution send through the same renderer. Verify a filter-only edit reaches the outbox, failure preserves the draft, and retry works after the composer closes. Compare an untouched legacy draft before and after migration.
3. **Build the grade and scopes against fixtures.** Implement identity defaults, tonal ranges, per-channel curves and ramp interpolation. For scopes, use display-referred RGB bins and a documented chroma convention (for example Rec.709-derived Cb/Cr). Use a bounded latest-frame queue and downsample scope input independently of final resolution. Neutrals should center on the scope and a grayscale ramp should extend across the histogram.
4. **Build the watercolor controls and windows.** Generate the picker square using repository artwork as reference. Implement one target-bound picker, then both entry points. Build independent panels, the three-page selector, curve editing and local preset persistence. Check keyboard focus, small displays and display changes. Do a visual review beside the existing composer before accepting the controls.
5. **Add liquify and tool routing.** Replay normalized pushes into a displacement field or equivalent deterministic warp. Cache the field between live frames, invalidate it on undo, and reproduce the field at export resolution. Overlay ink last. Transfer both histories across capture and enforce a single pointer owner. Exercise the combined Custom/Custom case with every color panel open.
6. **Run integrated verification.** Extend the existing desktop smoke coverage where a camera-free fixture can establish behavior, then run the relevant repo commands below and perform the hardware pass. Record commands, outcomes, screenshots of both composer states, and an exported fixture comparison in the implementation handoff.

## Acceptance pass

| Check | Passing observation |
| --- | --- |
| Both filter selectors | Live and still selectors wrap in both directions through all built-ins and Custom. Repeated A → B → A matches the first A within render tolerance. None/None recovers the source with empty ink. |
| Panels and focus | Select Custom color, drag each of the three windows separately, change distortion, capture, and edit the still. Positions and values persist. Select another color with the stop picker open. All grade windows close, then return once each on re-entry. |
| Grade, presets and picker | Adjust all four Basic sliders, each tonal wheel, master/red curves and a three-stop map. Save, relaunch and load on another photo. The same input and preset reproduce the same pixels. Test duplicate name, cancel and corrupt preset. Verify each picker gesture changes only its bound target. |
| Scope measurements | Use neutral patches, a grayscale ramp and saturated primaries. The histogram shifts with curves, neutrals cluster centrally and primaries separate into their labeled directions. Ink and UI do not appear on the scopes. |
| Warp, Draw and undo | Drag a small and a large brush across an asymmetric grid, including an edge. Add ink, capture, switch tools and undo one warp. Only the last warp disappears. Switch distortion away and back. Check borders, mirroring and alignment on a nonsquare still. |
| Draft and transport | Close/reopen an edited draft; compare its preview. Exercise a legacy baked draft and a filter-only send. Force an enqueue/export failure and retry. Inspect the queued image with an ordinary viewer and check the outgoing payload contains only ordinary message fields and baked media. |
| Performance and regressions | Drag controls and Warp on a moving camera feed with scopes visible. Check the UI remains responsive, stale results never replace newer edits, and capture stops the camera. Verify attached-image drawing, video, text-only send, camera disconnect and composer close. |
| Artwork | Inspect all three panels side by side and the fourth picker over the composer at normal and Retina scales. Match existing type, paper and controls. Verify the Draw swatch opens the same textured square and saturation slider. |

Use `swift test`, `bash scripts/test-message-windows.sh`, `bash scripts/test-messaging-client.sh` and `bash scripts/build-macos.sh` from the checkout. Verify live capture, focus, independent window movement, offline send/retry and the bundled artwork in the built Mac app. These are future acceptance checks.

## Product defaults chosen for this plan

“Clicking off Custom” means selecting another color filter. “Midtown” is interpreted as Midtones. Undo belongs to the active tool. Curves include composite and individual RGB channels. Color Map begins at zero amount. Scopes measure the edited photograph before ink, and saved color presets exclude distortion and drawing. The picker applies changes as you drag. These defaults let the implementer exercise the full flow without another design decision.

## Implementation verification · December 9, 2026

The live camera now offers the built-in color and distortion filters. The still adds both Custom entries, the grade windows, Draw, and Warp. Existing attached stills still support drawing with the shared picker. The live frame and the orientation-aware camera original use the same photo renderer. It applies distortion, display-referred sRGB grading, then ink. Scopes read the visible photo area before ink.

The captured-preview queue retains one in-flight render and the latest pending recipe. It publishes completed frames in order throughout a gesture and ignores obsolete attachments. The renderer reuses the prepared still at preview resolution, runs Basic, Wheels, Curves and Color Map in one Core Image kernel, and refreshes the small curve and ramp textures only when their data changes. Each ramp edit changes only the stops, preserving the map amount and settings on the other pages.

- The message-window smoke suite passed with Xcode under zsh. It checked both filter ranges, original-color recovery, independent editor windows, close and reopen, picker rebinding, presets and corrupt entries, scopes, warp replay and bypass, and independent drawing and warp undo. The 1920 × 1080 drag fixture recorded 21–27 distinct photo changes across 27 pointer events before mouse-up for every Basic slider, a wheel and its luminance, Curves, the ramp and amount, plus picker hue, brightness and saturation.
- The messaging-client smoke suite passed under zsh. It checked legacy draft provenance, persisted camera recipes, injected enqueue failure, a full-resolution filter-only JPEG in the ordinary outbox, retry after close, and the outgoing message fields.
- The packaged Mac app built and passed strict code-signing verification. All four panel assets and the pigment texture matched their bundled copies. The scripts use zsh syntax, so the literal Bash invocations fail before the checks start.
- Plain `swift test` ran 55 tests with 13 failures in Bible and sprite resource lookup under XCTest. The repository's `scripts/test-macos.sh` runner passed all 55 with the asset bundle available.
- A signed isolated camera check built from the same composer and camera sources used the MacBook Pro Camera. It verified built-in-only live wraparound, a Black & White shutter, stopped preview, color recovery on None, an upright still, and three independently positioned grade windows after capture. Transport verification used a fixture server. Continuity Camera, a physical disconnect, and a physical second display were not exercised.

Local verification files are in [the photo editor verification folder](../.build/photo-editor-verification). The screenshots show the [live camera](../.build/photo-editor-verification/live-editing.png), the [captured Custom composer](../.build/photo-editor-verification/captured-editing.png), the [Color Map with its picker open](../.build/photo-editor-verification/captured-color-map-picker.png), and the picker at [1×](../.build/photo-editor-verification/watercolor-pigment-picker.png) and [2×](../.build/photo-editor-verification/watercolor-pigment-picker@2x.png). The [render comparison](../.build/photo-editor-verification/photo-render-comparison.png) shows the original, the custom grade, and the grade plus Warp.

The built-in ImageGen tool made the [picker's paper texture](../Sources/PetAssets/Resources/Polaroid/picker-pigment.png). The picker overlays it on a hue–value field while deriving selected values directly from control coordinates.

> Use case: ui-mockup. Asset type: an edge-to-edge monochrome watercolor grain map for an existing Mac pigment-picker control. Create only a square flatbed scan of authentic hand-painted warm ivory cold-pressed cotton watercolor paper, image filled to all edges by the paper. A very pale neutral raw-umber watercolor wash has believable tiny paper tooth and a few irregular soft, branching capillary blooms and subtle pigment granulation, like physical pigment pooling where a damp brush loaded with clean water meets the wash. Balance the surface so every quadrant has faint character but no sweeping diagonal, dominant blotch, repeated pattern, or pronounced light falloff. Use a warm silver-gray ink on ivory, narrow tonal range, extremely clear tactile small-scale granulation. Diffuse even scan with no lighting or perspective, no imagery, no color bands, no spectrum, no red, blue, or green, no text, no borders, no frame, no window chrome, no controls, no marks shaped like an object. The raster is a texture input composited over a separate mathematically accurate hue and brightness field. Sophisticated real watercolor paper, no artificial mottling, no digital noise effect.

## Smoke-test fixes · December 9, 2026

Draw and Warp own pointer gestures over the photo. The paper still handles window dragging. The Warp texture now converts its bottom-up image coordinates to bitmap row order. Native drags produced one warp and one ink stroke without moving the composer, and the asymmetric fixture kept its original top and bottom.

Changing a gradient stop turns on Color Map when its amount is zero. Curves and Color Editor both open the same preset popup and save the full grade. New presets keep a small local thumbnail of the edited photo. Selecting a thumbnail reveals the name and previews the preset on the current photo before loading it. Existing presets remain selectable and use placeholders for the thumbnails they never stored.

[Preset gallery smoke screenshot](../.build/message-windows-smoke/photo-preset-gallery.png)
