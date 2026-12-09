# Mac photo composer · editing specification

## The shutter freezes the subject

On the live camera, pick a color filter and a distortion filter independently. Take the photo. The preview becomes a still, the camera stops, and both selectors stay in the composer with their selections intact. Cycle either selector in either direction, including back to None. Each change recomputes from the same original. A person who captures in Black & White can recover the scene's colors without retaking it. Keep the existing ordering and wraparound. Append **Custom** as the last entry in each list.

The following behaviors apply to live camera frames and the captured still. Editing either filter works with the other filter in any position, including Custom/Custom. Changing the color filter leaves the distortion selection alone and vice versa. Before capture, marks and distortions stay at their positions in the camera frame as the subject moves. Capture transfers those edits to the still exactly once. After capture, editing works with the camera off.

## Custom color and its windows

Selecting Color → Custom opens three nonmodal, independently draggable watercolor windows belonging to this composer.

| Window | Interaction |
| --- | --- |
| Curves | Show an input-to-output graph, black to white left to right and bottom to top. Start with an identity diagonal. Offer composite RGB and individual R, G and B curves. Click to add a point, drag to shape the curve, remove a selected interior point, and reset the selected curve. Lock endpoint input positions, preserve point order, and use bounded interpolation without overshoot. |
| Color editor | Put previous and next painted arrows around the mode title at the top. Cycle Basic → Wheels → Color Map → Basic in either direction. Changing pages only changes which controls are visible. Keep Save Preset and Load Preset reachable in every mode. |
| Histogram + Vectorscope | One movable window, with the RGB histogram on the left and chroma vectorscope on the right. Show both at once. Use readable channel traces, a neutral center and labeled hue reference directions. Compute from the same edited photo pixels shown in preview, before ink and UI. Refresh during live capture and after still edits. Drop stale analysis work when input changes. |

Clicking between these windows, adjusting a stop, dragging a title area or returning to the composer keeps the editors open. Selecting any other **color** filter closes all three and their gradient-stop picker immediately. Changing distortion or pressing the shutter keeps them open. Returning to Custom restores the current session's settings. Open each window once per composer. Place the three around the composer on first use, keep their drag areas reachable on small screens, and retain their independent positions when reopened, clamped to available displays. Close all owned windows when their composer closes or editing ends.

### Color editor pages

- **Basic** has four centered, labeled watercolor sliders with neutral detents. Temperature moves cool to warm, Tint moves green to magenta, Saturation changes overall color intensity, and Vibrance preferentially affects muted colors. Show the current value and provide a route back to neutral.
- **Wheels** shows three independently adjustable color wheels labeled Shadows, Midtones and Highlights. Angle selects hue, distance from center selects chroma, and center is neutral. Give each range a centered luminance slider and reset. Blend tonal ranges smoothly so an edit to shadows has its strongest effect in dark areas.
- **Color Map** maps image luminance onto a user-editable gradient. Show a continuous ramp with selectable stops. Click empty ramp space to add a stop sampled from the existing ramp. Drag an interior stop horizontally to change position. Click its swatch to open the shared picker. Allow removal of interior stops, keep endpoints at 0 and 1, and preserve a stable order at the ends. Interpolate continuously between neighboring stop colors. Provide an amount control from 0 to 100%, initially 0, so a fresh Custom filter preserves the scene. Preview a nonzero map amount immediately.

Use a fixed custom color order for preview, scopes and export. Apply Basic, then Wheels, then composite and per-channel Curves, then the gradient map. Defaults across all pages together produce an identity transform. Suggested working convention is a color-managed sRGB output with documented transfer functions for luminance and scopes. Use the same color math for still and live previews.

### Shared watercolor picker

Clicking a gradient-stop swatch opens a **fourth** window above the editors. Clicking the existing Draw ink swatch opens the same picker design, even when Color is set to None. The picker contains just the hue–value square and a separate saturation slider with selection indicators. Hue runs left to right through a complete turn, value runs black at the bottom to full brightness at the top, and the slider controls saturation from gray to full color. The selected swatch updates during dragging. Saturation changes update the square; moving in the square preserves saturation. Keep the last hue when saturation or value is zero.

Generate a watercolor-textured hue–value square for this feature. Use the existing painted paper, pigment edges and ink treatment as references. A generated full-saturation field can provide the pigment texture while a calibrated HSV field provides the gradient at the current saturation. Calculate selected colors from normalized control coordinates. Grain, shadows and the cursor never change the selected numeric color. Test red at full value/saturation, black at minimum value and gray at zero saturation. Use the same control, asset and color conversion for both entry points.

Use one picker per composer, bound explicitly to a stop or to the brush. Opening another swatch rebinds it and initializes from that swatch. Dismiss with Escape or an outside click once the gesture completes, retaining the last visible choice. Close it if its stop disappears, its page or tool is hidden, or its owner closes. Updating Draw ink affects future pen strokes only. Leaving Custom color dismisses its child picker; Draw remains usable independently.

### Local color presets

Save captures the whole custom color configuration across all three pages and all curve channels. Use an inline watercolor naming field and an in-editor list for Load. Reject blank names; on a duplicate, offer explicit replacement or a different name. Loading applies all settings in one preview update. Canceling leaves the current settings intact. A preset excludes the original photo, distortion, ink, undo history and window placement. Keep named presets on this Mac across relaunches and draft deletion. Use a versioned, atomically written local preset file. An unreadable preset must leave the current grade and other presets usable.

## Custom distortion and tool ownership

Distortion → Custom selects **Warp**, a push-style liquify brush. Show its size control, Undo button and Draw/Warp switch inline in the composer. There is no distortion window. A drag pushes nearby photo pixels in the direction of travel, strongest near the cursor and smoothly falling to zero at the brush boundary. Show a circular footprint at the actual brush size. A stationary click causes no displacement. Accumulate successive drags, limit work to the image bounds, and sample edges without exposing black or transparent borders.

The size slider sets the diameter for subsequent strokes. Store size relative to displayed image width and stroke positions in normalized image space. Bind input to the actual photo rectangle including crop, aspect fit/fill, orientation and mirroring. Ignore letterbox input. Interpolate long drag segments so normal event-rate differences do not leave gaps. The same gesture should affect the same subject area on the full-resolution still.

Only one tool owns a pointer gesture. Draw uses the existing pen, eraser, width, ink and drawing Undo; Warp uses its own size and Undo. Switching to Draw keeps the warp visible and prevents further deformation until Warp is active. Each Warp undo removes one completed drag, including pre-shutter drags after capture, and never consumes ink history. Disable Undo when its tool history is empty. Switching distortion away from Custom bypasses the stored warp and removes its controls. Returning within the same editing session restores the field and history. Draw works before and after capture, including with a built-in distortion selected.

## Source, rendering and delivery

1. Keep an orientation-aware, original still in the private draft and a separate edit recipe. The live frame and the original still enter the same render stages. Preserve current face-aware built-in behavior for both sources and evaluate face geometry on the unedited input.
2. Render in order: oriented/mirrored source → selected distortion (including custom displacement) → selected color → ink/eraser compositing. Scopes tap the result immediately before ink. Drawing stays in displayed image coordinates and keeps its selected color. The preview crop and captured composition must agree.
3. Snapshot source identity and recipe at shutter and at Send. Reject late frames, stale media loads and analysis from another attachment. A failed capture returns to usable live editing with its edits. Starting a fresh photo starts fresh stroke histories. A failed replacement must preserve the recoverable prior draft.
4. Save a versioned recipe containing both filter selections, custom color parameters, ordered warp gestures with radii and ink strokes. Preserve edits when closing and restoring an unsent captured-photo draft. Existing drafts may already contain baked pixels. Treat those pixels as their available original and preserve legacy ink separately. Apply legacy filter metadata only if the saved format proves the source is unfiltered. Recovering pre-filter pixels from an old baked JPEG is impossible.
5. At Send, render one full-resolution image with the current recipe, encode using the existing supported attachment path and size limits, and give the outbox its own durable copy. Include edits even if there is zero ink. Retain the editable original and recipe on export or enqueue failure. After durable acceptance clear the sent draft. Retries reuse the same flattened attachment. The recipient sees the baked image with the ordinary existing image viewer; original pixels, presets, curves, warp data and edit state stay local.
6. Scope is the Mac photo composer. Preserve existing drawing on attached stills and use the shared picker there. Preserve existing text, video, animated media, mobile, gallery and messaging behavior. Newly requested before/after editing targets the camera photo. No protocol change is needed.

## Visual and input contract

Use the existing Polaroid artwork, app typography, paper tones, hand-inked arrows and painted controls. Use custom-drawn surfaces for window chrome, sliders, wheel handles, scope grids, tabs/mode arrows, preset interactions, brush tools and picker. AppKit may host the windows, focus and events. Every visible new control must match the watercolor UI; replace the Draw color well with the shared picker. Reuse existing art where it fits. Generate the required picker square and any missing paper or pigment assets during implementation, package them in the existing resource bundle, and inspect them at 1× and Retina scale. Keep dynamic data traces and hit targets independent of decorative pixels. Give controls accessible labels, values, visible focus and keyboard increments. Escape dismisses the innermost transient interaction first.
