import AppKit
import AVKit
import CoreImage
import PetCore
import PetAssets
import SwiftUI
let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
func descendants(_ view:NSView)->[NSView] { view.subviews.flatMap { [$0]+descendants($0) } }
func snapshot(_ view:NSView, name:String) throws {
    view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
    let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
    view.cacheDisplay(in:view.bounds,to:bitmap)
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/message-windows-smoke/\(name).png"))
}
precondition(MessageArtwork.polaroid != nil && AppTypography.postScriptName != nil,"Bundle the actual frame and project font")
let body=RichMessageBody(runs:[RichTextRun(text:"Hello",bold:true),RichTextRun(text:" 🌿\n",italic:true,underline:true)])
let converted=MessageRichText.body(from:MessageRichText.attributed(from:body))
precondition(converted==body)
let composer=MessageComposerWindow()
var sends=0,closes=0,stops=0
composer.onSend={ text,url in precondition(MessageRichText.body(from:text)==body && url==nil); sends+=1 }
composer.onClose={ closes+=1 }; composer.onStopCamera={ stops+=1 }
composer.setDraft(text:MessageRichText.attributed(from:body),attachmentURL:nil)
composer.show(); composer.window.contentView!.layoutSubtreeIfNeeded()
precondition(composer.window.styleMask.contains(.resizable) && composer.window.parent == nil && composer.window.canBecomeKey)
let paper=composer.window.contentView as! PolaroidCanvas
let writing=descendants(paper).compactMap { $0 as? NSScrollView }.first!
precondition(writing.frame==paper.writingRect && writing.frame.minY>paper.mediaRect.maxY,"Writing belongs on the lower paper lip")
for width:CGFloat in [420,500,650] {
    composer.window.setContentSize(NSSize(width:width,height:width*1384/1140))
    paper.layoutSubtreeIfNeeded()
    precondition(paper.bounds.contains(writing.frame) && writing.frame==paper.writingRect)
    precondition(descendants(paper).compactMap { $0 as? NSButton }.allSatisfy { paper.bounds.contains(paper.convert($0.bounds,from:$0)) })
}
composer.window.setContentSize(PolaroidStyle.size); paper.layoutSubtreeIfNeeded()
composer.setCameraDevices([("built-in","FaceTime camera"),("continuity","iPhone camera")],selectedID:"built-in")
composer.setCameraPreviewActive(true,ready:true)
let pickers = descendants(paper).compactMap { $0 as? NSPopUpButton }
precondition(pickers.count == 1)
let devicePicker = pickers[0]
precondition(devicePicker.accessibilityLabel() == "Choose camera" && devicePicker.titleOfSelectedItem == "FaceTime camera")
let filterSelectors = descendants(paper).compactMap { $0 as? PolaroidFilterSelector }
precondition(filterSelectors.count == 2)
let colorSelector = filterSelectors[0], distortionSelector = filterSelectors[1]
let thermalGroup: [CameraColorFilter] = [.thermal, .ember, .glacier, .ultraviolet, .aurora, .magma, .xRay]
for width: CGFloat in [420, 500, 650] {
    composer.window.setContentSize(NSSize(width: width, height: width * 1384 / 1140))
    paper.layoutSubtreeIfNeeded()
    let camera = paper.convert(devicePicker.bounds, from: devicePicker)
    precondition(paper.controlsRect.contains(camera) && camera.width > paper.controlsRect.width / 2)
    precondition(colorSelector.frame.width == distortionSelector.frame.width)
    precondition(colorSelector.frame.maxX == distortionSelector.frame.minX)
    precondition(colorSelector.frame.union(distortionSelector.frame) ==
        NSRect(x: paper.mediaRect.minX, y: paper.mediaRect.maxY, width: paper.mediaRect.width,
               height: paper.writingRect.minY - paper.mediaRect.maxY))
}
composer.window.setContentSize(PolaroidStyle.size); paper.layoutSubtreeIfNeeded()
func filterLabel(_ selector: PolaroidFilterSelector) -> NSTextField {
    selector.subviews.compactMap { $0 as? NSTextField }.first!
}
let colorLabel = filterLabel(colorSelector), distortionLabel = filterLabel(distortionSelector)
let filterButtons = filterSelectors.flatMap { $0.subviews.compactMap { $0 as? NSButton } }
let previousColor = filterButtons.first { $0.title == "Previous color filter" }!
let nextColor = filterButtons.first { $0.title == "Next color filter" }!
let previousDistortion = filterButtons.first { $0.title == "Previous distortion filter" }!
let nextDistortion = filterButtons.first { $0.title == "Next distortion filter" }!
precondition(colorLabel.stringValue == "None" && distortionLabel.stringValue == "None")
var selectedFilters: [CameraFilters] = []
composer.onCameraFiltersChanged = { selectedFilters.append($0) }
previousColor.performClick(nil)
previousDistortion.performClick(nil)
precondition(colorLabel.stringValue == "X-Ray" && distortionLabel.stringValue == "Squashed Face")
precondition(distortionLabel.frame.width >= distortionLabel.intrinsicContentSize.width, "\(distortionLabel.frame.width) available, \(distortionLabel.intrinsicContentSize.width) required")
try snapshot(paper,name:"polaroid-camera")
nextColor.performClick(nil)
nextDistortion.performClick(nil)
for _ in CameraColorFilter.allCases.dropLast() {
    nextColor.performClick(nil)
    precondition(colorLabel.frame.width >= colorLabel.intrinsicContentSize.width + 6)
}
for _ in CameraDistortionFilter.allCases.dropLast() {
    nextDistortion.performClick(nil)
    precondition(distortionLabel.frame.width >= distortionLabel.intrinsicContentSize.width + 6)
}
precondition(Array(selectedFilters.prefix(4)) == [
    CameraFilters(color: .xRay),
    CameraFilters(color: .xRay, distortion: .squashedFace),
    CameraFilters(distortion: .squashedFace),
    CameraFilters()
])
let colorSteps = selectedFilters.dropFirst(4).prefix(CameraColorFilter.allCases.count - 1)
let distortionSteps = selectedFilters.suffix(CameraDistortionFilter.allCases.count - 1)
precondition(colorSteps.map(\.color) == Array(CameraColorFilter.allCases.dropFirst().dropLast()) + [.none])
precondition(colorSteps.allSatisfy { $0.distortion == .none })
precondition(distortionSteps.map(\.distortion) == Array(CameraDistortionFilter.allCases.dropFirst().dropLast()) + [.none])
precondition(distortionSteps.allSatisfy { $0.color == .none })
precondition(Array(colorSteps.dropLast().suffix(thermalGroup.count).map(\.color)) == thermalGroup)
composer.setCameraPreviewActive(true, ready: false)
precondition(filterButtons.allSatisfy { !$0.isEnabled })
composer.setCameraPreviewActive(false)
precondition(filterSelectors.allSatisfy { $0.isHidden })
print("PASS camera controls: wide device picker and independent arrow selectors in the strip below the preview")
let buttons=descendants(composer.window.contentView!).compactMap { $0 as? NSButton }
let send=buttons.first { $0.title=="Send" }!, capture=buttons.first { $0.title=="Capture" }!
precondition(sends==0 && composer.hasDraft && send.isEnabled)
composer.setStatus("Saving…",isBusy:true); precondition(!send.isEnabled)
composer.setStatus("Ready"); send.performClick(nil); precondition(sends==1)
composer.setCameraPreviewActive(true,ready:true); precondition(capture.isEnabled && !send.isEnabled && !composer.cameraPreviewHost.isHidden)
composer.setStatus("Saving…",isBusy:true); precondition(!capture.isEnabled)
composer.setStatus("Ready"); composer.setAttachment(nil); precondition(stops==1 && send.isEnabled)
let editor=descendants(paper).compactMap { $0 as? NSTextView }.first!
editor.setSelectedRange(NSRange(location:0,length:5))
let bold=buttons.first { $0.title=="B" }!
bold.performClick(nil)
precondition(!MessageRichText.body(from:composer.draftText).runs.first!.bold)
bold.performClick(nil)
precondition(MessageRichText.body(from:composer.draftText)==body,"Project lettering must retain bold, italic and underline")
precondition((editor.attributedString().attribute(.font,at:0,effectiveRange:nil) as? NSFont)?.fontName == AppTypography.font(size:18).fontName)
func checkClipboardShortcuts() {
    let clipboard = NSPasteboard.general
    let previousItems = (clipboard.pasteboardItems ?? []).map { item in
        let saved = NSPasteboardItem()
        for type in item.types {
            if let data = item.data(forType: type) { saved.setData(data, forType: type) }
        }
        return saved
    }
    defer {
        clipboard.clearContents()
        if !previousItems.isEmpty { clipboard.writeObjects(previousItems) }
    }
    func shortcut(_ character: String, keyCode: UInt16) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                         windowNumber: composer.window.windowNumber, context: nil,
                         characters: character, charactersIgnoringModifiers: character,
                         isARepeat: false, keyCode: keyCode)!
    }
    precondition(composer.window.makeFirstResponder(editor))
    editor.setSelectedRange(NSRange(location: 0, length: 5))
    precondition(composer.window.performKeyEquivalent(with: shortcut("c", keyCode: 8)))
    precondition(clipboard.string(forType: .string) == "Hello")
    editor.setSelectedRange(NSRange(location: 0, length: editor.string.utf16.count))
    precondition(composer.window.performKeyEquivalent(with: shortcut("v", keyCode: 9)))
    precondition(editor.string == "Hello")
    clipboard.clearContents()
    clipboard.setString("Pasted 🌿", forType: .string)
    editor.setSelectedRange(NSRange(location: 0, length: editor.string.utf16.count))
    precondition(composer.window.performKeyEquivalent(with: shortcut("v", keyCode: 9)))
    precondition(editor.string == "Pasted 🌿")
    composer.setStatus("Saving…", isBusy: true)
    _ = composer.window.performKeyEquivalent(with: shortcut("v", keyCode: 9))
    precondition(editor.string == "Pasted 🌿")
    composer.setStatus("Ready")
}
checkClipboardShortcuts()
print("PASS composer clipboard: Command-C copies the selection and Command-V accepts rich and plain text")
composer.window.close(); precondition(closes==1 && sends==1)
let now=Date()
let message=ChatMessage(id:"one",pairID:"pair",senderID:"peer",recipientID:"self",clientRequestID:"request",body:body,attachment:nil,createdAt:now,senderName:"Micah")
let inbox=MessageInboxWindow(currentDeviceID:"self")
var presented:[String]=[]
inbox.onPresented={ presented.append($0.id) }
inbox.show(messages:[message]); inbox.window.contentView!.layoutSubtreeIfNeeded()
let inboxLabels = descendants(inbox.window.contentView!).compactMap { $0 as? NSTextField }
precondition(inboxLabels.contains { $0.stringValue == "Micah" }, "Show the server-provided sender")
let expectedTimestamp = DateFormatter.localizedString(from: now, dateStyle: .medium, timeStyle: .short)
precondition(inboxLabels.contains { $0.stringValue == expectedTimestamp && $0.frame.width >= $0.intrinsicContentSize.width },
             "Show the localized message date and time without clipping")
try snapshot(inbox.window.contentView!, name: "polaroid-timestamp")
RunLoop.main.run(until:Date().addingTimeInterval(0.05))
precondition(presented==["one"])
let galleryButton = descendants(inbox.window.contentView!).compactMap { $0 as? NSButton }.first { $0.title == "Gallery" }!
galleryButton.performClick(nil)
guard let galleryPopup = inbox.galleryWindow else { fatalError("Gallery should open its own window") }
precondition(inbox.window.attachedSheet == nil && galleryPopup.parent == nil && galleryPopup.isVisible)
RunLoop.main.run(until: Date().addingTimeInterval(0.05))
precondition(presented == ["one"], "Browsing the gallery must not send another read receipt")
inbox.window.close()
precondition(!galleryPopup.isVisible && inbox.galleryWindow == nil,
             "The gallery should close with the message viewer")
print("PASS message windows: rich text roundtrip, explicit Send, busy controls, camera capture controls, preserved draft on close, and shown text read callback")
let attachment=ChatAttachment(id:UUID().uuidString,mediaType:"image/png",byteCount:68,sha256:String(repeating:"a",count:64),createdAt:now)
let photo=ChatMessage(id:"photo",pairID:"pair",senderID:"peer",recipientID:"self",clientRequestID:"photo-request",body:RichMessageBody(text:"Photo"),attachment:attachment,createdAt:now)
var needs=0
inbox.onAttachmentNeeded={ message in precondition(message.id=="photo"); needs+=1 }
inbox.show(messages:[photo]); RunLoop.main.run(until:Date().addingTimeInterval(0.02))
let keep=descendants(inbox.window.contentView!).compactMap { $0 as? NSButton }.first { $0.title=="Keep" }!
precondition(!keep.isEnabled,"Do not keep a card before its attachment has loaded")
precondition(presented==["one"] && needs==1,"Metadata must not count as reading a photo")
inbox.setAttachment(URL(fileURLWithPath:"/missing-photo-file"),for:"photo")
RunLoop.main.run(until:Date().addingTimeInterval(0.02)); precondition(presented==["one"],"Failed photos stay unread")
let imageURL=URL(fileURLWithPath:".build/message-windows-smoke/photo.png")
let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:2,pixelsHigh:2,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
try image.representation(using:.png,properties:[:])!.write(to:imageURL)
inbox.setAttachment(imageURL,for:"photo"); inbox.window.close()
RunLoop.main.run(until:Date().addingTimeInterval(0.02)); precondition(presented==["one"],"Closing invalidates queued receipt")
inbox.show(messages:[photo]); inbox.setAttachment(imageURL,for:"photo")
RunLoop.main.run(until:Date().addingTimeInterval(0.02)); precondition(presented==["one","photo"])
let galleryMessages = (0..<14).map { index in
    ChatMessage(id: "gallery-\(index)", pairID: "pair", senderID: "self", recipientID: "peer",
                clientRequestID: "gallery-request-\(index)", body: RichMessageBody(text: ""),
                attachment: attachment, createdAt: now.addingTimeInterval(Double(index) * 86_400))
}
let galleryViewer = MessageInboxWindow(currentDeviceID: "self")
galleryViewer.galleryAttachmentURL = { _ in MessageArtwork.testPhotoURL }
var openedFromGallery: String?
galleryViewer.onAttachmentNeeded = { openedFromGallery = $0.id }
galleryViewer.show(messages: galleryMessages)
let openGallery = descendants(galleryViewer.window.contentView!).compactMap { $0 as? NSButton }.first { $0.title == "Gallery" }!
openGallery.performClick(nil)
let photoGallery = galleryViewer.galleryWindow!
let mainCanvas = galleryViewer.window.contentView as! PolaroidCanvas
mainCanvas.layoutSubtreeIfNeeded()
let mainButtons = descendants(mainCanvas).compactMap { $0 as? NSButton }
let previousArrow = mainButtons.first { $0.title == "Previous" }!
let nextArrow = mainButtons.first { $0.title == "Next" }!
precondition(abs((previousArrow.frame.midX + nextArrow.frame.midX) / 2 - mainCanvas.controlsRect.midX) < 0.01,
             "Message navigation arrows should be centered")
let originalGallery = photoGallery.frame
let mainOrigin = galleryViewer.window.frame.origin
galleryViewer.window.setFrameOrigin(NSPoint(x: mainOrigin.x + 20, y: mainOrigin.y))
precondition(photoGallery.frame == originalGallery, "Moving the viewer should leave the gallery in place")
let hostedGallery = photoGallery.contentView as! NSHostingView<MessageGallery>
RunLoop.main.run(until: Date().addingTimeInterval(0.12))
try snapshot(hostedGallery, name: "polaroid-gallery")
hostedGallery.rootView.select(galleryMessages[0])
precondition(openedFromGallery == galleryMessages[0].id && photoGallery.isVisible,
             "Selecting a thumbnail should update the viewer and leave the gallery open")
hostedGallery.rootView.close()
precondition(!photoGallery.isVisible && galleryViewer.window.isVisible,
             "Closing the gallery should leave the viewer open")
galleryViewer.window.close()
print("PASS gallery: selecting a photo keeps the popup open and closing it leaves the viewer open")
var kept=0
inbox.onKeep={ kept+=1 }
precondition(keep.isEnabled && inbox.window.parent==nil)
keep.performClick(nil)
precondition(kept==1 && inbox.isKept && inbox.window.isVisible && keep.isHidden,"Keep retains an independent visible Polaroid")
precondition(inbox.window.level == .floating && !inbox.window.hidesOnDeactivate,"Pinned photos stay above ordinary windows when the app loses focus")
precondition(inbox.window.contentMinSize.width == 120)
for width:CGFloat in [120,160,240,500] {
    inbox.window.setContentSize(NSSize(width:width,height:width*1384/1140))
    let canvas=inbox.window.contentView as! PolaroidCanvas
    canvas.layoutSubtreeIfNeeded()
    precondition(abs(canvas.convert(NSSize(width:18,height:18),to:nil).width-18*width/500)<0.01,"Font and all artwork scale with the miniature card")
    let writer=descendants(canvas).compactMap { $0 as? NSTextView }.first!
    precondition(canvas.bounds.contains(writer.frame) && writer.frame.minY>canvas.mediaRect.maxY)
    if width==120 { try snapshot(canvas,name:"polaroid-miniature") }
}
let other=MessageInboxWindow(currentDeviceID:"self")
let longBody = RichMessageBody(runs: [RichTextRun(text: String(repeating: "A long handwritten line with several words.\n", count: 48),
                                                bold: true, italic: true, underline: true)])
let sent = ChatMessage(id:"sent", pairID:"pair", senderID:"self", recipientID:"peer", clientRequestID:"sent",
                       body:longBody, attachment:nil, createdAt:now)
other.show(messages:[sent])
other.window.contentView!.layoutSubtreeIfNeeded()
let fitted = descendants(other.window.contentView!).compactMap { $0 as? NSTextView }.first!
precondition(fitted.enclosingScrollView == nil && fitted.bounds.height > fitted.frame.height)
let fittedLayout = fitted.layoutManager!
fittedLayout.ensureLayout(for: fitted.textContainer!)
precondition(max(fittedLayout.usedRect(for: fitted.textContainer!).maxY, fittedLayout.extraLineFragmentRect.maxY)
             + 2 * fitted.textContainerInset.height <= fitted.bounds.height)
precondition(MessageRichText.body(from: fitted.attributedString()) == longBody)
other.setMessages([message])
precondition(fitted.bounds.size == fitted.frame.size, "Short captions return to full size")
print("PASS long sent caption fits the card with rich formatting and no scrolling")
other.show(messages:[message]); other.window.close()
precondition(inbox.window.isVisible,"Opening/closing another viewer must not dismiss a kept card")
inbox.window.setContentSize(NSSize(width:600,height:600*1384/1140))
inbox.window.contentView!.layoutSubtreeIfNeeded()
try snapshot(inbox.window.contentView!,name:"polaroid-kept")
inbox.window.close()
print("PASS viewer: failed media stays unread, displayed photo marks read, Keep retains an independent resizable Polaroid, and Close dismisses it")
let drawingComposer = MessageComposerWindow()
drawingComposer.setAttachment(imageURL)
drawingComposer.show()
drawingComposer.window.contentView!.layoutSubtreeIfNeeded()
let drawingViews = descendants(drawingComposer.window.contentView!)
let drawing = drawingViews.compactMap { $0 as? PhotoDrawingView }.first!
let drawingButtons = drawingViews.compactMap { $0 as? NSButton }
drawingButtons.first { $0.title == "Draw" }!.performClick(nil)
precondition(drawing.isDrawingEnabled)
let undoDrawing = drawingButtons.first { $0.title == "Undo" }!
precondition(!undoDrawing.isHidden && !undoDrawing.isEnabled)
var savedStrokeCounts: [Int] = []
drawingComposer.onDraftChanged = { _, _, strokes, _ in savedStrokeCounts.append(strokes.count) }
let center = drawing.convert(NSPoint(x: drawing.bounds.midX, y: drawing.bounds.midY), to: nil)
func drawingEvent(_ type: NSEvent.EventType, at point: NSPoint) -> NSEvent {
    NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0,
                       windowNumber: drawingComposer.window.windowNumber, context: nil,
                       eventNumber: 0, clickCount: 1, pressure: 1)!
}
drawing.mouseDown(with: drawingEvent(.leftMouseDown, at: center))
drawing.mouseDragged(with: drawingEvent(.leftMouseDragged, at: NSPoint(x: center.x + 10, y: center.y)))
drawing.mouseUp(with: drawingEvent(.leftMouseUp, at: center))
precondition(drawing.strokes.first?.points.count == 2 && undoDrawing.isEnabled)
undoDrawing.performClick(nil)
precondition(drawing.strokes.isEmpty && !undoDrawing.isEnabled && savedStrokeCounts.suffix(2) == [1, 0],
             "Undo should remove the last stroke and save the edited draft")
let fixture = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { rect in
    NSColor.white.setFill()
    rect.fill()
    return true
}
let fixtureURL = imageURL.deletingLastPathComponent().appendingPathComponent("drawing-source.png")
try NSBitmapImageRep(data: fixture.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: fixtureURL)
drawingComposer.setDraft(text: NSAttributedString(string: ""), attachmentURL: fixtureURL, strokes: [
    PhotoStroke(points: [CGPoint(x: 0.25, y: 0.5), CGPoint(x: 0.75, y: 0.5)], width: 0.1, color: [1, 0, 0, 1]),
    PhotoStroke(points: [CGPoint(x: 0.5, y: 0.5)], width: 0.1, color: nil)
])
var flattenedURL: URL?
drawingComposer.onSend = { _, url in
    precondition(url != fixtureURL)
    flattenedURL = url
    let result = NSBitmapImageRep(data: try! Data(contentsOf: url!))!
    let ink = result.colorAt(x: result.pixelsWide * 3 / 10, y: result.pixelsHigh / 2)!.usingColorSpace(.sRGB)!
    let erased = result.colorAt(x: result.pixelsWide / 2, y: result.pixelsHigh / 2)!.usingColorSpace(.sRGB)!
    precondition(ink.redComponent > 0.9 && ink.greenComponent < 0.4 && ink.blueComponent < 0.4)
    precondition(erased.redComponent > 0.9 && erased.greenComponent > 0.9 && erased.alphaComponent > 0.9)
}
drawingButtons.first { $0.title == "Send" }!.performClick(nil)
precondition(flattenedURL != nil && !FileManager.default.fileExists(atPath: flattenedURL!.path))
precondition(drawing.strokes.count == 2, "Keep the editable drawing until Send succeeds")
drawingComposer.window.close()
print("PASS photo drawings bake into the sent image, and the eraser reveals the original photo")

let videoURL=URL(fileURLWithPath:"Tests/Fixtures/message-video.mp4")
let videoAttachment=ChatAttachment(id:UUID().uuidString,mediaType:"video/mp4",byteCount:100,sha256:String(repeating:"0",count:64),createdAt:now)
let videoMessage=ChatMessage(id:"video",pairID:"pair",senderID:"peer",recipientID:"self",clientRequestID:"video-request",body:body,attachment:videoAttachment,createdAt:now)
inbox.onAttachmentNeeded={ message in precondition(message.id == "video") }
inbox.show(messages:[videoMessage]); inbox.setAttachment(videoURL,for:"video")
let deadline=Date().addingTimeInterval(5)
while !presented.contains("video") && Date()<deadline { RunLoop.main.run(until:Date().addingTimeInterval(0.05)) }
if !presented.contains("video") {
    let error=inbox.lastMediaError as NSError?
    let underlying=error?.userInfo[NSUnderlyingErrorKey] as? NSError
    precondition(underlying?.domain == NSOSStatusErrorDomain && underlying?.code == -12911,
                 "Unexpected video load failure: \(String(describing:error))")
    print("SKIP positive video playback: native VideoToolbox decoder returned -12911 in this environment; failed video correctly stays unread. Verify playback from the desktop app.")
} else { print("PASS viewer: cached MP4 prepares successfully and emits read only after media is ready") }
inbox.window.close()


let extent = CGRect(x: 0, y: 0, width: 160, height: 120)
let checker = CIFilter(name: "CICheckerboardGenerator", parameters: [
    kCIInputColor0Key: CIColor(red: 0.95, green: 0.22, blue: 0.40),
    kCIInputColor1Key: CIColor(red: 0.15, green: 0.80, blue: 0.60),
    kCIInputWidthKey: 13
])!.outputImage!.cropped(to: extent)
let context = CIContext(options: [.cacheIntermediates: false])
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let originalJPEG = context.jpegRepresentation(of: checker, colorSpace: colorSpace)!
let colorFilters = CameraColorFilter.allCases.filter { $0 != .none && $0 != .custom }
let distortionFilters = CameraDistortionFilter.allCases.filter { $0 != .none && $0 != .custom }
precondition(CameraFilters().isEmpty && CameraFilters().apply(to: checker) === checker)
var thermalRenders = Set<Data>()
for color in colorFilters {
    let filtered = CameraFilters(color: color).apply(to: checker)
    precondition(filtered.extent == extent, "\(color.rawValue) changed the photo's dimensions")
    guard let jpeg = context.jpegRepresentation(of: filtered, colorSpace: colorSpace), jpeg != originalJPEG else {
        preconditionFailure("\(color.rawValue) must render as a distinct, encodable image")
    }
    if thermalGroup.contains(color) {
        precondition(thermalRenders.insert(jpeg).inserted, "\(color.rawValue) must have a distinct palette")
    }
}
let face = CGRect(x: 0.43, y: 0.27, width: 0.39, height: 0.51)
var distortionRenders = Set<Data>()
for distortion in distortionFilters {
    let filtered = CameraFilters(distortion: distortion).apply(to: checker, face: face)
    precondition(filtered.extent == extent, "\(distortion.rawValue) changed the photo's dimensions")
    guard let jpeg = context.jpegRepresentation(of: filtered, colorSpace: colorSpace), jpeg != originalJPEG else {
        preconditionFailure("\(distortion.rawValue) must render as a distinct, encodable image")
    }
    precondition(distortionRenders.insert(jpeg).inserted, "\(distortion.rawValue) must have a distinct warp")
}
let combined = CameraFilters(color: .ember, distortion: .longFace)
let both = context.jpegRepresentation(of: combined.apply(to: checker, face: face), colorSpace: colorSpace)!
let colorOnly = context.jpegRepresentation(of: CameraFilters(color: combined.color).apply(to: checker), colorSpace: colorSpace)!
let warpOnly = context.jpegRepresentation(of: CameraFilters(distortion: combined.distortion).apply(to: checker, face: face), colorSpace: colorSpace)!
let fallback = context.jpegRepresentation(of: combined.apply(to: checker), colorSpace: colorSpace)!
precondition(both != originalJPEG && both != colorOnly && both != warpOnly && both != fallback)
print("PASS camera filters: \(colorFilters.count) color effects and \(distortionFilters.count) distortions render to JPEG, independently or together")

let shutterFixtureURL = imageURL.deletingLastPathComponent().appendingPathComponent("shutter-original.jpg")
try originalJPEG.write(to: shutterFixtureURL)
let shutter = MessageComposerWindow()
let shutterViews = descendants(shutter.window.contentView!)
let shutterColor = shutterViews.compactMap { $0 as? PolaroidFilterSelector }.first!
let shutterArrows = shutterColor.subviews.compactMap { $0 as? NSButton }
shutter.setCameraPreviewActive(true, ready: true)
shutterArrows.first { $0.title == "Next color filter" }!.performClick(nil)
shutterArrows.first { $0.title == "Next color filter" }!.performClick(nil)
precondition(shutter.setCapturedPhoto(shutterFixtureURL))
let stillWait = Date().addingTimeInterval(1)
while shutterDrawingPlaceholder(shutterViews) == nil && Date() < stillWait { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
func shutterDrawingPlaceholder(_ views: [NSView]) -> NSImage? {
    views.compactMap { $0 as? PhotoDrawingView }.first?.photo
}
let shutterDrawing = shutterViews.compactMap { $0 as? PhotoDrawingView }.first!
func shutterPixel() -> NSColor {
    NSBitmapImageRep(data: shutterDrawing.photo!.tiffRepresentation!)!
        .colorAt(x: 10, y: 10)!.usingColorSpace(.sRGB)!
}
let gray = shutterPixel()
precondition(abs(gray.redComponent - gray.greenComponent) < 0.02)
precondition(shutter.cameraPreviewHost.isHidden && !shutterColor.isHidden)
shutterArrows.first { $0.title == "Previous color filter" }!.performClick(nil)
shutterArrows.first { $0.title == "Previous color filter" }!.performClick(nil)
let colorWait = Date().addingTimeInterval(1)
while abs(shutterPixel().redComponent - shutterPixel().greenComponent) < 0.2 && Date() < colorWait {
    RunLoop.main.run(until: Date().addingTimeInterval(0.01))
}
let restored = shutterPixel()
precondition(abs(restored.redComponent - restored.greenComponent) > 0.2)
let retainedJPEG = try Data(contentsOf: shutterFixtureURL)
precondition(retainedJPEG == originalJPEG)
print("PASS shutter transition: Black & White to None recovers source colors with live preview stopped")

func png(_ frame: CGImage) -> Data {
    NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:])!
}

precondition(MessageArtwork.galleryImage(named: "picker-pigment") != nil)
precondition(PhotoColor(hue: 0, saturation: 1, value: 1) == PhotoColor(red: 1, green: 0, blue: 0))
precondition(PhotoColor(hue: 0.8, saturation: 1, value: 0) == .black)
precondition(PhotoColor(hue: 0.3, saturation: 0, value: 0.45) == PhotoColor(red: 0.45, green: 0.45, blue: 0.45))
let renderer = PhotoRenderer()
let unedited = renderer.render(checker, recipe: PhotoRecipe(), face: nil)!
var custom = PhotoRecipe(filters: CameraFilters(color: .custom, distortion: .custom))
precondition(png(renderer.render(checker, recipe: custom, face: nil)!) == png(unedited))
custom.grade.basic = [0.17, -0.11, 0.13, 0.21]
custom.grade.wheels = [
    GradeWheel(offset: CGPoint(x: 0.15, y: 0.32), luminance: 0.10),
    GradeWheel(offset: CGPoint(x: -0.42, y: 0.19), luminance: -0.08),
    GradeWheel(offset: CGPoint(x: 0.34, y: -0.28), luminance: 0.13)
]
custom.grade.curves[0].points.insert(CGPoint(x: 0.47, y: 0.68), at: 1)
custom.grade.curves[1].points.insert(CGPoint(x: 0.57, y: 0.43), at: 1)
custom.grade.stops.insert(GradeStop(position: 0.51, color: PhotoColor(red: 0.84, green: 0.48, blue: 0.14)), at: 1)
custom.grade.mapAmount = 0.39
precondition(custom.grade.isValid)
let graded = renderer.render(checker, recipe: custom, face: nil)!
precondition(png(graded) != png(unedited))
let push = PhotoPush(points: [CGPoint(x: 0.10, y: 0.38), CGPoint(x: 0.35, y: 0.51),
                             CGPoint(x: 0.60, y: 0.64)], radius: 0.08)
let pushed = renderer.render(checker, recipe: custom, face: nil, activePush: push)!
custom.warp.append(push)
let committed = renderer.render(checker, recipe: custom, face: nil)!
precondition(png(pushed) == png(committed) && png(committed) != png(graded))
let rgba = NSBitmapImageRep(cgImage: committed)
for point in [CGPoint(x: 0, y: 0), CGPoint(x: 159, y: 119), CGPoint(x: 0, y: 119)] {
    precondition(rgba.colorAt(x: Int(point.x), y: Int(point.y))!.alphaComponent == 1)
}
custom.filters.distortion = .none
precondition(png(renderer.render(checker, recipe: custom, face: nil)!) == png(graded))
custom.filters.distortion = .custom
precondition(png(renderer.render(checker, recipe: custom, face: nil)!) == png(committed))
custom.warp.removeLast()
precondition(png(renderer.render(checker, recipe: custom, face: nil)!) == png(graded))

// Bidirectional checkerboards can look plausible when reflected. Use an
// asymmetric source with a distinctive top, a different bottom and detail under the brush.
let top = CIImage(color: CIColor(red: 0.93, green: 0.03, blue: 0.04))
    .cropped(to: CGRect(x: 0, y: 90, width: 160, height: 30))
let bottom = CIImage(color: CIColor(red: 0.01, green: 0.07, blue: 0.92))
    .cropped(to: CGRect(x: 0, y: 0, width: 160, height: 30))
let asymmetric = top.composited(over: bottom.composited(over: checker))
let boundsPush = PhotoPush(points: [CGPoint(x: 0.23, y: 0.58), CGPoint(x: 0.57, y: 0.67)], radius: 0.075)
let pushedOnly = PhotoRecipe(filters: CameraFilters(distortion: .custom), warp: [boundsPush])
let asymmetricOriginal = renderer.render(asymmetric, recipe: PhotoRecipe(), face: nil)!
let asymmetricEdited = renderer.render(asymmetric, recipe: pushedOnly, face: nil)!
let bands = NSBitmapImageRep(cgImage: asymmetricEdited)
let upper = bands.colorAt(x: 80, y: 9)!.usingColorSpace(.sRGB)!
let lower = bands.colorAt(x: 80, y: 111)!.usingColorSpace(.sRGB)!
precondition(upper.redComponent > 0.8 && lower.blueComponent > 0.8, "A local Warp must preserve the top and bottom")
precondition(png(asymmetricOriginal) != png(asymmetricEdited))
print("PASS Warp preserves orientation on an asymmetric photo")

let grayscale = CIFilter(name: "CILinearGradient", parameters: [
    "inputPoint0": CIVector(x: 12, y: 0), "inputPoint1": CIVector(x: extent.width - 12, y: 0),
    "inputColor0": CIColor.black, "inputColor1": CIColor.white
])!.outputImage!.cropped(to: extent)
let measuredGray = PhotoScopes(image: renderer.render(grayscale, recipe: PhotoRecipe(), face: nil)!)!
precondition(measuredGray.histogram[0] == measuredGray.histogram[1] && measuredGray.histogram[1] == measuredGray.histogram[2])
precondition(measuredGray.histogram[0].first! > 0 && measuredGray.histogram[0].last! > 0)
let neutralIndex = (PhotoScopes.diameter / 2 - 1) * (PhotoScopes.diameter + 1)
precondition(measuredGray.vectors.enumerated().allSatisfy { $0.offset == neutralIndex || $0.element == 0 })
precondition(PhotoScopes.chroma(PhotoColor(hue: 0, saturation: 1, value: 1)).y > 0.49)
precondition(PhotoScopes.chroma(PhotoColor(hue: 2.0 / 3, saturation: 1, value: 1)).x > 0.49)
precondition(PhotoScopes.chroma(PhotoColor(hue: 1.0 / 3, saturation: 1, value: 1)).y < -0.4)

let temporaryPresets = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: temporaryPresets) }
let presets = PhotoPresetStore(directory: temporaryPresets)
try presets.save(custom.grade, name: " Amber ")
do {
    try presets.save(PhotoGrade(), name: "Amber")
    preconditionFailure("A duplicate must ask before replacement")
} catch PhotoPresetStore.Failure.duplicate {}
do {
    try presets.save(PhotoGrade(), name: " ")
    preconditionFailure("Blank presets must be rejected")
} catch PhotoPresetStore.Failure.blank {}
try presets.save(PhotoGrade(), name: "Broken")
let presetFile = temporaryPresets.appendingPathComponent("PhotoPresets.json")
var document = try JSONSerialization.jsonObject(with: Data(contentsOf: presetFile)) as! [String: Any]
var entries = document["grades"] as! [String: Any]
entries["Broken"] = ["unexpected": true]
entries["Legacy"] = try JSONEncoder().encode(custom.grade).base64EncodedString()
document["grades"] = entries
try JSONSerialization.data(withJSONObject: document).write(to: presetFile, options: .atomic)
let reopenedPresets = PhotoPresetStore(directory: temporaryPresets)
let reloadedGrade = try reopenedPresets.load("Amber")
precondition(reloadedGrade == custom.grade)
let legacyGrade = try reopenedPresets.load("Legacy")
precondition(legacyGrade == custom.grade)
do {
    _ = try reopenedPresets.load("Broken")
    preconditionFailure("A corrupt grade must be rejected")
} catch PhotoPresetStore.Failure.unreadable {}

let photoComparison = NSImage(size: NSSize(width: extent.width * 3, height: extent.height), flipped: false) { _ in
    for (index, photo) in [unedited, graded, committed].enumerated() {
        NSImage(cgImage: photo, size: .zero).draw(in: CGRect(x: CGFloat(index) * extent.width, y: 0,
                                                            width: extent.width, height: extent.height))
    }
    return true
}
try NSBitmapImageRep(data: photoComparison.tiffRepresentation!)!.representation(using: .png, properties: [:])!
    .write(to: imageURL.deletingLastPathComponent().appendingPathComponent("photo-render-comparison.png"))
print("PASS Custom grade, identity and repeatability, warp bypass and undo, scopes, HSV endpoints, and independent preset validation")

let combinedEditor = MessageComposerWindow()
combinedEditor.show()
let combinedPaper = combinedEditor.window.contentView!
let selectors = descendants(combinedPaper).compactMap { $0 as? PolaroidFilterSelector }
func arrow(_ selector: PolaroidFilterSelector, _ direction: String) -> NSButton {
    selector.subviews.compactMap { $0 as? NSButton }.first { $0.title.hasPrefix(direction) }!
}
let controls = descendants(combinedPaper).compactMap { $0 as? NSButton }
combinedEditor.setCameraPreviewActive(true, ready: true)
let drawingTool = descendants(combinedPaper).compactMap { $0 as? PhotoDrawingView }.first!
arrow(selectors[0], "Previous").performClick(nil)
arrow(selectors[1], "Previous").performClick(nil)
let editorTitles = ["Curves", "Color Editor", "Histogram + Vectorscope"]
func visibleGradeWindows() -> [NSWindow] {
    NSApp.windows.filter { $0.isVisible && editorTitles.contains($0.title) }
}
precondition(visibleGradeWindows().isEmpty && drawingTool.isHidden && !drawingTool.isDrawingEnabled)
precondition(filterLabel(selectors[0]).stringValue == "X-Ray")
precondition(filterLabel(selectors[1]).stringValue == "Squashed Face")
arrow(selectors[0], "Next").performClick(nil)
arrow(selectors[1], "Next").performClick(nil)
combinedEditor.onCapture = {}
controls.first { $0.title == "Capture" }!.performClick(nil)
precondition(combinedEditor.setCapturedPhoto(shutterFixtureURL, aspect: extent.width / extent.height))
let capturedWait = Date().addingTimeInterval(1)
while drawingTool.photo == nil && Date() < capturedWait { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
precondition(drawingTool.photo != nil && combinedEditor.cameraPreviewHost.isHidden)
for (selector, builtIns) in [(selectors[0], CameraColorFilter.allCases.dropLast().map(\.rawValue)),
                            (selectors[1], CameraDistortionFilter.allCases.dropLast().map(\.rawValue))] {
    for expected in Array(builtIns.dropFirst()) + ["Custom", "None"] {
        arrow(selector, "Next").performClick(nil)
        precondition(filterLabel(selector).stringValue == expected)
    }
}
arrow(selectors[0], "Previous").performClick(nil)
arrow(selectors[1], "Previous").performClick(nil)
precondition(visibleGradeWindows().count == 3)
let colorWindow = visibleGradeWindows().first { $0.title == "Color Editor" }!
let shifted = colorWindow.frame.origin
colorWindow.setFrameOrigin(CGPoint(x: shifted.x - 11, y: shifted.y - 7))
let moved = colorWindow.frame
let gradeArrows = descendants(colorWindow.contentView!).compactMap { $0 as? NSButton }
let previousPage = gradeArrows.first { $0.title == "Previous color editing page" }!
let nextPage = gradeArrows.first { $0.title == "Next color editing page" }!
func editorHasPage(_ name: String) -> Bool {
    descendants(colorWindow.contentView!).compactMap { $0 as? NSTextField }.contains { $0.stringValue == name }
}
precondition(editorHasPage("Basic"))
previousPage.performClick(nil)
precondition(editorHasPage("Color Map"))
let gradientSwatch = descendants(colorWindow.contentView!).compactMap { $0 as? PhotoEditorSwatch }.first!
gradientSwatch.performClick(nil)
let sharedPicker = NSApp.windows.first { $0.title == "Pigment picker" && $0.isVisible }!
precondition(visibleGradeWindows().count == 3)
nextPage.performClick(nil)
precondition(editorHasPage("Basic") && !sharedPicker.isVisible)
nextPage.performClick(nil)
precondition(editorHasPage("Wheels"))
nextPage.performClick(nil)
precondition(editorHasPage("Color Map"))

func gestureEvent(_ type: NSEvent.EventType, _ location: CGPoint) -> NSEvent {
    NSEvent.mouseEvent(with: type, location: drawingTool.convert(location, to: nil),
                       modifierFlags: [], timestamp: 0, windowNumber: combinedEditor.window.windowNumber,
                       context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
}
func stroke() {
    let center = CGPoint(x: drawingTool.bounds.midX, y: drawingTool.bounds.midY)
    let location = drawingTool.convert(center, to: nil)
    precondition(combinedPaper.hitTest(location) === drawingTool, "Active brush must receive clicks over the photo")
    precondition(!drawingTool.mouseDownCanMoveWindow && !combinedEditor.window.isMovableByWindowBackground,
                 "Active brush must own the gesture")
    let before = combinedEditor.window.frame
    let end = CGPoint(x: center.x + 43, y: center.y - 27)
    drawingTool.mouseDown(with: gestureEvent(.leftMouseDown, center))
    drawingTool.mouseDragged(with: gestureEvent(.leftMouseDragged, end))
    drawingTool.mouseUp(with: gestureEvent(.leftMouseUp, end))
    precondition(combinedEditor.window.frame == before)
}
let undoWarp = controls.first { $0.accessibilityLabel() == "Undo last warp" }!
precondition(!undoWarp.isEnabled && drawingTool.warpDiameter != nil)
stroke()
precondition(undoWarp.isEnabled && drawingTool.strokes.isEmpty)
controls.first { $0.accessibilityLabel() == "Switch to Draw" }!.performClick(nil)
let inkSwatch = descendants(combinedPaper).compactMap { $0 as? PhotoEditorSwatch }.first!
inkSwatch.performClick(nil)
precondition(sharedPicker.isVisible)
sharedPicker.cancelOperation(nil)
stroke()
precondition(drawingTool.strokes.count == 1 && drawingTool.warpDiameter == nil)
precondition(visibleGradeWindows().count == 3 && colorWindow.frame == moved)
arrow(selectors[1], "Next").performClick(nil)
precondition(visibleGradeWindows().count == 3 && colorWindow.frame == moved)
arrow(selectors[1], "Previous").performClick(nil)
controls.first { $0.accessibilityLabel() == "Switch to Draw" }!.performClick(nil)
controls.first { $0.accessibilityLabel() == "Switch to Warp" }!.performClick(nil)
precondition(undoWarp.isEnabled)
undoWarp.performClick(nil)
precondition(!undoWarp.isEnabled && drawingTool.strokes.count == 1)
descendants(colorWindow.contentView!).compactMap { $0 as? PhotoEditorSwatch }.first!.performClick(nil)
precondition(sharedPicker.isVisible)
arrow(selectors[0], "Next").performClick(nil)
precondition(visibleGradeWindows().isEmpty && !sharedPicker.isVisible)
arrow(selectors[0], "Previous").performClick(nil)
precondition(visibleGradeWindows().count == 3)
combinedEditor.window.close()
precondition(visibleGradeWindows().isEmpty)
print("PASS composer Custom/Custom windows, picker rebind and dismissal, retained position, and independent still ink and warp undo")

let dragSource = imageURL.deletingLastPathComponent().appendingPathComponent("grade-drag-source.jpg")
let largeChecker = checker.transformed(by: CGAffineTransform(scaleX: 12, y: 9))
try context.jpegRepresentation(of: largeChecker, colorSpace: colorSpace)!.write(to: dragSource)
let liveGrade = MessageComposerWindow()
liveGrade.show()
let liveGradePaper = liveGrade.window.contentView!
let previewDrawing = descendants(liveGradePaper).compactMap { $0 as? PhotoDrawingView }.first!
liveGrade.setDraft(text: NSAttributedString(string: ""), attachmentURL: dragSource,
                   photoRecipe: PhotoRecipe(filters: CameraFilters(color: .custom)))
let renderWait = Date().addingTimeInterval(2)
while previewDrawing.photo == nil && Date() < renderWait { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
precondition(previewDrawing.photo != nil)
let gradePanel = visibleGradeWindows().first { $0.title == "Color Editor" }!
let curvesPanel = visibleGradeWindows().first { $0.title == "Curves" }!

func dragUpdates(_ view: NSView, label: String, from start: CGPoint, to end: CGPoint) {
    func event(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
        let position = CGPoint(x: point.x * view.bounds.width, y: point.y * view.bounds.height)
        return NSEvent.mouseEvent(with: type, location: view.convert(position, to: nil), modifierFlags: [],
                                  timestamp: 0, windowNumber: view.window!.windowNumber, context: nil,
                                  eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    func samplePreview() -> Data {
        let frame = previewDrawing.photo!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let sample = CGContext(data: nil, width: 18, height: 15, bitsPerComponent: 8,
                               bytesPerRow: 72, space: colorSpace,
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        sample.draw(frame, in: CGRect(x: 0, y: 0, width: 18, height: 15))
        return Data(bytes: sample.data!, count: 72 * 15)
    }
    var changedFrames: Set<Data> = [samplePreview()]
    view.mouseDown(with: event(.leftMouseDown, start))
    for step in 1...27 {
        let fraction = Double(step) / 27
        let point = CGPoint(x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction)
        view.mouseDragged(with: event(.leftMouseDragged, point))
        RunLoop.main.run(until: Date().addingTimeInterval(0.014))
        changedFrames.insert(samplePreview())
    }
    precondition(changedFrames.count >= 3, "\(label) must publish multiple edited frames while the pointer is still down")
    view.mouseUp(with: event(.leftMouseUp, end))
    RunLoop.main.run(until: Date().addingTimeInterval(0.07))
    print("PASS drag preview \(label) published \(changedFrames.count - 1) distinct changes before mouse-up")
}

let curvePad = descendants(curvesPanel.contentView!).compactMap { $0 as? PhotoCurvePad }.first!
dragUpdates(curvePad, label: "Curves", from: CGPoint(x: 0.46, y: 0.48), to: CGPoint(x: 0.49, y: 0.82))
for label in ["Temperature", "Tint", "Saturation", "Vibrance"] {
    let dial = descendants(gradePanel.contentView!).compactMap { $0 as? PhotoEditorSlider }
        .first { $0.accessibilityLabel() == label }!
    dragUpdates(dial, label: label, from: CGPoint(x: 0.5, y: 0.25), to: CGPoint(x: 0.83, y: 0.25))
}
let advance = descendants(gradePanel.contentView!).compactMap { $0 as? NSButton }
    .first { $0.title == "Next color editing page" }!
advance.performClick(nil)
let wheel = descendants(gradePanel.contentView!).compactMap { $0 as? PhotoWheelPad }.first!
dragUpdates(wheel, label: "Wheel", from: CGPoint(x: 0.5, y: 0.5), to: CGPoint(x: 0.75, y: 0.29))
let light = descendants(gradePanel.contentView!).compactMap { $0 as? PhotoEditorSlider }.first!
dragUpdates(light, label: "Wheel luminance", from: CGPoint(x: 0.5, y: 0.25), to: CGPoint(x: 0.64, y: 0.25))
advance.performClick(nil)
let amount = descendants(gradePanel.contentView!).compactMap { $0 as? PhotoEditorSlider }.first!
dragUpdates(amount, label: "Map amount", from: CGPoint(x: 0.1, y: 0.25), to: CGPoint(x: 0.89, y: 0.25))
let rampPad = descendants(gradePanel.contentView!).compactMap { $0 as? PhotoRampPad }.first!
dragUpdates(rampPad, label: "Gradient stop", from: CGPoint(x: 0.48, y: 0.32), to: CGPoint(x: 0.66, y: 0.32))
descendants(gradePanel.contentView!).compactMap { $0 as? PhotoEditorSwatch }.first!.performClick(nil)
let grainPicker = NSApp.windows.first { $0.title == "Pigment picker" && $0.isVisible }!
let squareView = descendants(grainPicker.contentView!).first { $0.accessibilityLabel() == "Hue and brightness" }!
dragUpdates(squareView, label: "Stop hue and brightness", from: CGPoint(x: 0.1, y: 0.55), to: CGPoint(x: 0.5, y: 0.76))
let saturationSlider = descendants(grainPicker.contentView!).compactMap { $0 as? PhotoEditorSlider }.first!
dragUpdates(saturationSlider, label: "Stop saturation", from: CGPoint(x: 0.91, y: 0.5), to: CGPoint(x: 0.2, y: 0.5))
try snapshot(grainPicker.contentView!, name: "watercolor-pigment-picker")
liveGrade.window.close()

let previewPresetDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
defer { try? FileManager.default.removeItem(at: previewPresetDir) }
let previewPresetStore = PhotoPresetStore(directory: previewPresetDir)
let presetComposer = MessageComposerWindow(presetStore: previewPresetStore)
var startGrade = PhotoGrade()
startGrade.basic[0] = 0.31
startGrade.curves[1].points.insert(CGPoint(x: 0.45, y: 0.69), at: 1)
var presetRecipe = PhotoRecipe(filters: CameraFilters(color: .custom), grade: startGrade)
presetComposer.show()
presetComposer.setDraft(text: NSAttributedString(string: ""), attachmentURL: dragSource, photoRecipe: presetRecipe)
let presetColorPanel = visibleGradeWindows().first { $0.title == "Color Editor" }!
let presetCurvesPanel = visibleGradeWindows().first { $0.title == "Curves" }!
func action(in window: NSWindow, title: String) -> NSButton {
    descendants(window.contentView!).compactMap { $0 as? NSButton }.first { $0.title == title }!
}
func settle(_ ready: () -> Bool) {
    let limit = Date().addingTimeInterval(2)
    while !ready(), Date() < limit { RunLoop.main.run(until: Date().addingTimeInterval(0.012)) }
    precondition(ready())
}

action(in: presetColorPanel, title: "Previous color editing page").performClick(nil)
let mapAmount = descendants(presetColorPanel.contentView!).compactMap { $0 as? PhotoEditorSlider }
    .first { $0.accessibilityLabel() == "Amount" }!
precondition(mapAmount.value == 0)
let presetDrawing = descendants(presetComposer.window.contentView!).compactMap { $0 as? PhotoDrawingView }.first!
settle { presetDrawing.photo != nil }
let beforeMap = presetDrawing.photo!.tiffRepresentation!
descendants(presetColorPanel.contentView!).compactMap { $0 as? PhotoEditorSwatch }.first!.performClick(nil)
let mapPicker = NSApp.windows.first { $0.title == "Pigment picker" && $0.isVisible }!
let hueSquare = descendants(mapPicker.contentView!).first { $0.accessibilityLabel() == "Hue and brightness" }!
let pigmentPoint = hueSquare.convert(CGPoint(x: 20, y: 175), to: nil)
let choosePigment = NSEvent.mouseEvent(with: .leftMouseDown, location: pigmentPoint, modifierFlags: [],
                                       timestamp: 0, windowNumber: mapPicker.windowNumber, context: nil,
                                       eventNumber: 0, clickCount: 1, pressure: 1)!
hueSquare.mouseDown(with: choosePigment)
precondition(mapAmount.value == 1, "Changing a stop should make the map visible immediately")
settle { presetDrawing.photo?.tiffRepresentation != beforeMap }
mapPicker.cancelOperation(nil)

action(in: presetCurvesPanel, title: "Save Preset").performClick(nil)
let presetPopup = NSApp.windows.first { $0.title == "Photo Presets" && $0.isVisible }!
let field = descendants(presetPopup.contentView!).compactMap { $0 as? NSTextField }
    .first { $0.accessibilityLabel() == "Preset name" }!
settle { action(in: presetPopup, title: "Save").isEnabled }
field.stringValue = "Mixed grade"
precondition(field.sendAction(field.action, to: field.target), "The naming field can submit Save with Return")
precondition(!presetPopup.isVisible)
let savedGrade = try previewPresetStore.load("Mixed grade")
let storedTiles = try previewPresetStore.tiles()
precondition(savedGrade.basic == startGrade.basic && savedGrade.curves == startGrade.curves && savedGrade.mapAmount == 1)
let imageData = storedTiles.first?.thumbnail
let presetThumbnail = imageData.flatMap(NSBitmapImageRep.init(data:))
precondition(presetThumbnail?.pixelsWide == 256, "Saving includes a bounded thumbnail of the edited photo")
presetRecipe.grade = PhotoGrade()
presetComposer.setDraft(text: NSAttributedString(string: ""), attachmentURL: dragSource, photoRecipe: presetRecipe)
action(in: presetColorPanel, title: "Load Preset").performClick(nil)
precondition(presetPopup.isVisible && !action(in: presetPopup, title: "Load").isEnabled)
func showsPresetName() -> Bool {
    descendants(presetPopup.contentView!).compactMap { $0 as? NSTextField }.contains { $0.stringValue == "Mixed grade" }
}
precondition(!showsPresetName(), "Gallery names must be hidden until selection")
let thumbButton = descendants(presetPopup.contentView!).compactMap { $0 as? NSButton }
    .first { $0.accessibilityLabel() == "Preset photo 1" }!
thumbButton.performClick(nil)
precondition(showsPresetName() && action(in: presetPopup, title: "Load").isEnabled)
RunLoop.main.run(until: Date().addingTimeInterval(0.14))
try snapshot(presetPopup.contentView!, name: "photo-preset-gallery")
precondition(mapAmount.value == 0, "Preview must leave the current grade unchanged")
action(in: presetPopup, title: "Load").performClick(nil)
precondition(!presetPopup.isVisible && mapAmount.value == 1)
action(in: presetColorPanel, title: "Save Preset").performClick(nil)
let replacement = descendants(presetPopup.contentView!).compactMap { $0 as? NSTextField }
    .first { $0.accessibilityLabel() == "Preset name" }!
settle { action(in: presetPopup, title: "Save").isEnabled }
replacement.stringValue = "Mixed grade"
action(in: presetPopup, title: "Save").performClick(nil)
precondition(presetPopup.isVisible && action(in: presetPopup, title: "Replace").isEnabled)
presetPopup.cancelOperation(nil)
precondition(!presetPopup.isVisible)
let afterCancel = try previewPresetStore.load("Mixed grade")
precondition(afterCancel == savedGrade)
action(in: presetCurvesPanel, title: "Load Preset").performClick(nil)
precondition(presetPopup.isVisible && !showsPresetName())
presetComposer.window.close()
precondition(!presetPopup.isVisible)
print("PASS gradient stop edits apply immediately and the shared preset gallery saves, previews and loads the complete grade")
