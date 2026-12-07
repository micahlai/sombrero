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
for _ in CameraColorFilter.allCases {
    nextColor.performClick(nil)
    precondition(colorLabel.frame.width >= colorLabel.intrinsicContentSize.width + 6)
}
for _ in CameraDistortionFilter.allCases {
    nextDistortion.performClick(nil)
    precondition(distortionLabel.frame.width >= distortionLabel.intrinsicContentSize.width + 6)
}
precondition(Array(selectedFilters.prefix(4)) == [
    CameraFilters(color: .xRay),
    CameraFilters(color: .xRay, distortion: .squashedFace),
    CameraFilters(distortion: .squashedFace),
    CameraFilters()
])
let colorSteps = selectedFilters.dropFirst(4).prefix(CameraColorFilter.allCases.count)
let distortionSteps = selectedFilters.suffix(CameraDistortionFilter.allCases.count)
precondition(colorSteps.map(\.color) == Array(CameraColorFilter.allCases.dropFirst()) + [.none])
precondition(colorSteps.allSatisfy { $0.distortion == .none })
precondition(distortionSteps.map(\.distortion) == Array(CameraDistortionFilter.allCases.dropFirst()) + [.none])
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
drawingComposer.onDraftChanged = { _, _, strokes in savedStrokeCounts.append(strokes.count) }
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
let colorFilters = CameraColorFilter.allCases.filter { $0 != .none }
let distortionFilters = CameraDistortionFilter.allCases.filter { $0 != .none }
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
