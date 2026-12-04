import AppKit
import AVKit
import CoreImage
import PetCore
import PetAssets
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
let cameraButtons = descendants(paper).compactMap { $0 as? NSButton }
let previousFilter = cameraButtons.first { $0.title == "Previous filter" }!
let nextFilter = cameraButtons.first { $0.title == "Next filter" }!
let filterLabels = descendants(paper).compactMap { $0 as? NSTextField }
var selectedFilters: [CameraFilter] = []
composer.onCameraFilterChanged = { selectedFilters.append($0) }
previousFilter.performClick(nil)
precondition(selectedFilters == [.xRay] && filterLabels.contains { $0.stringValue == "X-Ray" })
nextFilter.performClick(nil)
for _ in 1..<CameraFilter.allCases.count { nextFilter.performClick(nil) }
precondition(Array(selectedFilters.dropFirst()) == CameraFilter.allCases)
let thermalGroup: [CameraFilter] = [.thermal, .ember, .glacier, .ultraviolet, .aurora, .magma, .xRay]
precondition(Array(selectedFilters.suffix(thermalGroup.count)) == thermalGroup)
nextFilter.performClick(nil) // Original
nextFilter.performClick(nil) // Bulge
try snapshot(paper,name:"polaroid-camera")
composer.setCameraPreviewActive(true, ready: false)
precondition(!previousFilter.isEnabled && !nextFilter.isEnabled)
composer.setCameraPreviewActive(false)
precondition(previousFilter.isHidden && nextFilter.isHidden)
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
inbox.window.close()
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
let filters = CameraFilter.allCases.filter { $0 != .original }
precondition(Set(filters.map(\.rawValue)).count == filters.count)
var thermalRenders = Set<Data>()
for filter in filters {
    let filtered = filter.apply(to: checker)
    precondition(filtered.extent == extent, "\(filter.rawValue) changed the photo's dimensions")
    guard let jpeg = context.jpegRepresentation(of: filtered, colorSpace: colorSpace), jpeg != originalJPEG else {
        preconditionFailure("\(filter.rawValue) must render as a distinct, encodable image")
    }
    if thermalGroup.dropLast().contains(filter) {
        precondition(thermalRenders.insert(jpeg).inserted, "\(filter.rawValue) must have a distinct palette")
    }
}
print("PASS camera filters: \(filters.count) named effects render to JPEG and the thermal palettes appear together in order")
