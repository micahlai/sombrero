import Combine
import SwiftUI
import PetCore

@MainActor
final class MobilePet: ObservableObject {
    enum Panel {
        case compose, inbox, bible
    }

    enum Entry {
        case left, right, bottom
    }

    struct Pose: Equatable {
        var state: DuckState = .look
        var index = 0
    }

    struct SpeechFrame: Equatable {
        var index = 0
        var visible = false
        var expanded = false
    }

    @Published private(set) var speech = SpeechFrame()
    @Published private(set) var showsAwayOptions = false
    @Published private(set) var speechIsReader = false
    @Published private(set) var isAway = false
    @Published private(set) var draggedOrigin: CGPoint?
    @Published private(set) var pose = Pose()
    @Published private(set) var panel: Panel?
    @Published private(set) var verse: BibleVerse?
    private(set) var entry: Entry = .bottom
    private var request: Panel?
    private var needsEntry = true
    private var controller = DuckController()
    private var clock = DrawingClock()
    private var playback: SpritePlayback
    private var speechPlayback = SpeechBubblePlayback()
    private var returnTask: Task<Void, Never>?
    let sprites: SpriteLibrary
    let gestureBounds: CGRect
    let sideCut: CGFloat
    let bottomLedge: CGFloat
    private let notificationFrames: [UIImage] = (0..<5).compactMap { index in
        let name = String(format: "Notifications/ex%04d.png", index)
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(name) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
    var notificationImage: UIImage? { notificationFrames.first }

    func notificationFrame(at index: Int) -> UIImage? {
        guard !notificationFrames.isEmpty else { return nil }
        return notificationFrames[index % notificationFrames.count]
    }
    private let bibleStore = DailyBibleStore()
    private lazy var daily = bibleStore.load()
    private lazy var catalog = BibleLibrary(directory: Bundle.main.resourceURL?.appendingPathComponent("Bible")).catalog

    init() {
        let sprites = SpriteLibrary(directory: Bundle.main.resourceURL?.appendingPathComponent("FinalDuck"))
        self.sprites = sprites
        let restingStates: [DuckState] = [.look, .alternateLook, .sitting, .sittingLook]
        let restingBounds = restingStates.compactMap { sprites.occupiedBounds(state: $0) }.reduce(CGRect.null) { $0.union($1) }
        gestureBounds = restingBounds.isNull ? CGRect(x: 0.3, y: 0.25, width: 0.4, height: 0.45) : restingBounds
        sideCut = sprites.frame(state: .peek, index: 0).map { frame in
            frame.placement.minX + frame.placement.width * PetConstants.ScreenEntry.sourceCutX / Double(frame.image.width)
        } ?? 0.5
        bottomLedge = sprites.frame(state: .windowPeek, index: 0).map { frame in
            1 - frame.placement.maxY + frame.placement.height * PetConstants.WindowEntry.sourceLedgeY / Double(frame.image.height)
        } ?? 0.74
        playback = SpritePlayback(frameCounts: sprites.frameCounts)
    }

    func resume() {
        guard needsEntry else { return }
        needsEntry = false
        playEntry()
    }

    private func playEntry() {
        returnTask?.cancel()
        isAway = false
        draggedOrigin = nil
        showsAwayOptions = false
        speechIsReader = false
        speechPlayback = SpeechBubblePlayback()
        publishSpeech()
        let roll = Double.random(in: 0..<1)
        entry = roll < 0.5 ? .bottom : roll < 0.75 ? .left : .right
        controller.reset(to: entry == .bottom ? .windowPeek : .peek)
        clock = DrawingClock()
        playback.synchronize(with: controller)
        publishPose()
    }

    func background() {
        needsEntry = true
        panel = nil
        request = nil
        returnTask?.cancel()
        speechPlayback = SpeechBubblePlayback()
        publishSpeech()
    }

    func tick(_ now: TimeInterval) {
        guard !needsEntry else { return }
        let delta = min(clock.sample(at: now, running: true), 0.25)
        speechPlayback.advance(by: delta)
        publishSpeech()
        controller.setDialogueOpen(speech.visible || panel != nil)
        playback.advance(by: delta, controller: &controller) { Double.random(in: 0..<1) }
        publishPose()
        if let request, panel == nil {
            let ready: DuckState = switch request {
            case .compose: .cameraIdle
            case .inbox: .showingPhoto
            case .bible: .bibleIdle
            }
            if controller.state == ready {
                panel = request
                self.request = nil
                controller.setDialogueOpen(true)
                if panel == .bible {
                    speechIsReader = true
                    speechPlayback.open()
                    publishSpeech()
                }
            }
        }
    }

    var canReadBible: Bool { catalog != nil }

    var isEntering: Bool { pose.state == .peek || pose.state == .windowPeek }

    func move(to normalizedOrigin: CGPoint) {
        guard !isEntering, !isAway, panel == nil else { return }
        draggedOrigin = normalizedOrigin
    }

    func toggleSpeech() {
        if isAway {
            playEntry()
        } else if panel == .bible {
            closePanel()
        } else if panel == nil, request == nil, !isEntering {
            if speechPlayback.wantsOpen {
                closeSpeech()
            } else {
                showsAwayOptions = false
                speechIsReader = false
                speechPlayback.open()
                controller.setDialogueOpen(true)
                publishSpeech()
            }
        }
    }

    func closeSpeech() {
        speechPlayback.close()
        publishSpeech()
    }

    func showAwayOptions(_ show: Bool) { showsAwayOptions = show }

    func goAway(minutes: Int?) {
        closeSpeech()
        controller.dismiss()
        isAway = true
        if let minutes {
            returnTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(minutes * 60)) }
                catch { return }
                self?.playEntry()
            }
        }
    }

    func pet() {
        guard panel == nil, request == nil, !speech.visible else { return }
        controller.setPet(true)
        controller.setPet(false)
        playback.synchronize(with: controller)
        publishPose()
    }

    func open(_ panel: Panel) {
        guard self.panel == nil, request == nil else { return }
        if panel == .bible {
            guard let catalog else { return }
            if daily.reconcile(at: .now, catalog: catalog) { bibleStore.save(daily) }
            guard let today = daily.today(at: .now) else { return }
            verse = catalog.verses.first { $0.id == today.verseID }
        }
        closeSpeech()
        request = panel
        switch panel {
        case .compose: controller.request(.photoTake)
        case .inbox: controller.request(.photoShow)
        case .bible: controller.request(.bibleRead)
        }
    }

    func closePanel() {
        if panel == .compose {
            controller.cancel(.photoTake)
        } else {
            if panel == .bible { closeSpeech() }
            controller.finishRoutine()
        }
        hidePanel()
    }

    func markBibleRead() {
        if let verse, let today = daily.today(at: .now),
           daily.markRead(localDate: today.localDate, verseID: verse.id) {
            bibleStore.save(daily)
        }
    }

    func messageSent() {
        controller.finishRoutine()
        hidePanel()
    }

    private func hidePanel() {
        panel = nil
        controller.setDialogueOpen(speech.visible)
    }

    private func publishPose() {
        let next = Pose(state: playback.state, index: playback.frameIndex)
        if next != pose { pose = next }
    }

    private func publishSpeech() {
        let next = SpeechFrame(index: speechPlayback.frameIndex,
                               visible: speechPlayback.isVisible, expanded: speechPlayback.isExpanded)
        if next != speech { speech = next }
    }
}

struct PetStage: View {
    @ObservedObject var pet: MobilePet
    var hasUnread: Bool
    var openMessage: (MobilePet.Panel) -> Void
    @State private var dragStart: CGPoint?
    private let timer = Timer.publish(every: 1 / PetConstants.Animation.updateFPS, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let viewport = min(size.width * 0.78, 340) * 1.5
            let origin = spriteOrigin(in: size, viewport: viewport)
            let paint = viewRect(pet.gestureBounds, at: origin, viewport: viewport)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    renderSprite(context, origin: origin, viewport: viewport)
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)

                if pet.panel == nil, !pet.isEntering, !pet.isAway {
                    Color.clear
                        .frame(width: max(44, paint.width), height: max(44, paint.height))
                        .contentShape(Rectangle())
                        .position(x: paint.midX, y: paint.midY)
                        .gesture(drag(in: size, origin: origin, viewport: viewport)
                            .exclusively(before: TapGesture().onEnded { pet.pet() }))
                        .accessibilityElement()
                        .accessibilityLabel("Sombrero")
                        .accessibilityHint("Tap to pet. Drag to move.")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { pet.pet() }
                    if hasUnread, !pet.speech.visible, pet.notificationImage != nil {
                        Button { openMessage(.inbox) } label: {
                            TimelineView(.animation(minimumInterval: 1.0 / 6)) { context in
                                let index = Int(context.date.timeIntervalSinceReferenceDate * 6)
                                if let image = pet.notificationFrame(at: index) {
                                    Image(uiImage: image).resizable().scaledToFit()
                                }
                            }
                            .frame(width: 42, height: 42)
                        }
                        .buttonStyle(.plain)
                        .position(x: paint.midX, y: paint.minY - 18)
                        .accessibilityLabel("Unread messages")
                    }
                }

                if pet.speech.visible {
                    let workArea = CGRect(x: 8, y: min(94, size.height / 4),
                                          width: max(1, size.width - 16), height: max(1, size.height - 132))
                    let preferred = MobileSpeechBubble.preferredSize(reader: pet.speechIsReader, away: pet.showsAwayOptions)
                    let placement = MobileSpeechBubble.placement(around: paint, in: workArea, preferred: preferred)
                    MobileSpeechBubble(pet: pet, hasUnread: hasUnread, flipped: placement.flipped,
                                       openMessage: openMessage)
                        .frame(width: placement.rect.width, height: placement.rect.height)
                        .position(x: placement.rect.midX, y: placement.rect.midY)
                }
            }
            .coordinateSpace(name: "pet-stage")
            .clipped()
        }
        .onChange(of: pet.isEntering) { _, entering in
            if entering { dragStart = nil }
        }
        .onReceive(timer) { _ in pet.tick(ProcessInfo.processInfo.systemUptime) }
    }

    private func renderSprite(_ context: GraphicsContext, origin: CGPoint, viewport: CGFloat) {
        guard let frame = pet.sprites.frame(state: pet.pose.state, index: pet.pose.index) else { return }
        let flip = pet.pose.state == .peek && pet.entry == .right
        let placement = frame.placement
        let reflected = CGRect(x: 1 - placement.maxX, y: placement.minY, width: placement.width, height: placement.height)
        let rectangle = viewRect(flip ? reflected : placement, at: origin, viewport: viewport)
        var drawing = context
        if flip {
            drawing.translateBy(x: 2 * rectangle.midX, y: 0)
            drawing.scaleBy(x: -1, y: 1)
        }
        drawing.draw(Image(decorative: frame.image, scale: 1), in: rectangle)
    }

    private func viewRect(_ rect: CGRect, at origin: CGPoint, viewport: CGFloat) -> CGRect {
        CGRect(x: origin.x + rect.minX * viewport, y: origin.y + (1 - rect.maxY) * viewport,
               width: rect.width * viewport, height: rect.height * viewport)
    }

    private func spriteOrigin(in size: CGSize, viewport: CGFloat) -> CGPoint {
        if let dragged = pet.draggedOrigin {
            return CGPoint(x: dragged.x * size.width, y: dragged.y * size.height)
        }
        switch pet.entry {
        case .left, .right:
            let y = size.height - 86 - viewport * (1 - PetConstants.Geometry.groundAnchor.y)
            let x = pet.entry == .left ? -pet.sideCut * viewport : size.width - (1 - pet.sideCut) * viewport
            return CGPoint(x: x, y: y)
        case .bottom:
            return CGPoint(x: (size.width - viewport) / 2, y: size.height - pet.bottomLedge * viewport)
        }
    }

    private func drag(in size: CGSize, origin: CGPoint, viewport: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named("pet-stage"))
            .onChanged { value in
                guard size.width > 0, size.height > 0 else { return }
                if dragStart == nil { dragStart = origin }
                guard let start = dragStart else { return }
                let bounds = viewRect(pet.gestureBounds, at: .zero, viewport: viewport)
                // Preserve an entry placement if its artwork intentionally reaches slightly beyond an edge.
                let minX = min(start.x, -bounds.minX), maxX = max(start.x, size.width - bounds.maxX)
                let minY = min(start.y, -bounds.minY), maxY = max(start.y, size.height - bounds.maxY)
                let x = min(maxX, max(minX, start.x + value.translation.width))
                let y = min(maxY, max(minY, start.y + value.translation.height))
                pet.move(to: CGPoint(x: x / size.width, y: y / size.height))
            }
            .onEnded { _ in dragStart = nil }
    }
}
