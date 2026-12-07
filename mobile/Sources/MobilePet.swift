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
        var entryProgress = 0.0
    }

    @Published private(set) var pose = Pose()
    @Published private(set) var panel: Panel?
    @Published private(set) var verse: BibleVerse?
    private(set) var entry: Entry = .bottom
    private var request: Panel?
    private var needsEntry = true
    private var controller = DuckController()
    private var clock = DrawingClock()
    private var playback: SpritePlayback
    let sprites: SpriteLibrary
    private let bibleStore = DailyBibleStore()
    private lazy var daily = bibleStore.load()
    private lazy var catalog = BibleLibrary(directory: Bundle.main.resourceURL?.appendingPathComponent("Bible")).catalog

    init() {
        let sprites = SpriteLibrary(directory: Bundle.main.resourceURL?.appendingPathComponent("FinalDuck"))
        self.sprites = sprites
        playback = SpritePlayback(frameCounts: sprites.frameCounts)
    }

    func resume() {
        guard needsEntry else { return }
        needsEntry = false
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
    }

    func tick(_ now: TimeInterval) {
        guard !needsEntry else { return }
        let delta = clock.sample(at: now, running: true)
        playback.advance(by: min(delta, 0.25), controller: &controller) { Double.random(in: 0..<1) }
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
            }
        }
    }

    func pet() {
        guard panel == nil, request == nil else { return }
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
            if panel == .bible, let verse, let today = daily.today(at: .now),
               daily.markRead(localDate: today.localDate, verseID: verse.id) {
                bibleStore.save(daily)
            }
            controller.finishRoutine()
        }
        hidePanel()
    }

    func messageSent() {
        controller.finishRoutine()
        hidePanel()
    }

    private func hidePanel() {
        panel = nil
        controller.setDialogueOpen(false)
    }

    private func publishPose() {
        let count = sprites.frameCounts[playback.state] ?? 1
        let progress = Double(playback.frameIndex) / Double(max(1, count - 1))
        let next = Pose(state: playback.state, index: playback.frameIndex, entryProgress: progress)
        if next != pose { pose = next }
    }
}

struct PetStage: View {
    @ObservedObject var pet: MobilePet
    var hasUnread: Bool
    var openMenu: () -> Void
    var showMessages: () -> Void
    private let timer = Timer.publish(every: 1 / PetConstants.Animation.updateFPS, on: .main, in: .common).autoconnect()
    private static let notificationFrames: [UIImage] = (0..<5).compactMap { index in
        let filename = String(format: "Notifications/ex%04d.png", index)
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(filename) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    var body: some View {
        GeometryReader { geometry in
            let viewport = min(geometry.size.width * 0.78, 340)
            let origin = spriteOrigin(in: geometry.size, viewport: viewport)
            let flip = pet.pose.state == .peek && pet.entry == .right
            let occupied = pet.sprites.occupiedBounds(state: .look) ?? CGRect(x: 0.3, y: 0.25, width: 0.4, height: 0.45)
            let duckCenter = CGPoint(x: origin.x + viewport * occupied.midX,
                                      y: origin.y + viewport * (1 - occupied.midY))
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    if let frame = pet.sprites.frame(state: pet.pose.state, index: pet.pose.index) {
                        let placement = frame.placement
                        let x = flip ? (1 - placement.maxX) : placement.minX
                        let rectangle = CGRect(x: origin.x + x * viewport, y: origin.y + (1 - placement.maxY) * viewport,
                                               width: placement.width * viewport, height: placement.height * viewport)
                        let image = Image(decorative: frame.image, scale: 1)
                        if flip {
                            var mirrored = context
                            mirrored.translateBy(x: 2 * rectangle.midX, y: 0)
                            mirrored.scaleBy(x: -1, y: 1)
                            mirrored.draw(image, in: rectangle)
                        } else {
                            context.draw(image, in: rectangle)
                        }
                    }
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                if pet.panel == nil, pet.pose.state != .peek, pet.pose.state != .windowPeek {
                    Color.clear
                        .frame(width: max(44, viewport * occupied.width), height: max(44, viewport * occupied.height))
                        .contentShape(Rectangle())
                        .position(duckCenter)
                        .gesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in openMenu() }
                            .exclusively(before: TapGesture().onEnded { pet.pet() }))
                        .accessibilityElement()
                        .accessibilityLabel("Sombrero")
                        .accessibilityHint("Tap to pet Sombrero. Touch and hold for actions.")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { pet.pet() }
                        .accessibilityAction(named: "Sombrero actions", openMenu)
                    if hasUnread, !Self.notificationFrames.isEmpty {
                        Button(action: showMessages) {
                            TimelineView(.animation(minimumInterval: 1.0 / 6)) { context in
                                let frame = Int(context.date.timeIntervalSinceReferenceDate * 6) % Self.notificationFrames.count
                                Image(uiImage: Self.notificationFrames[frame]).resizable().scaledToFit()
                            }
                            .frame(width: 42, height: 42)
                        }
                        .buttonStyle(.plain)
                        .position(x: duckCenter.x, y: origin.y + viewport * (1 - occupied.maxY) - 18)
                        .accessibilityLabel("Unread messages")
                    }
                }
            }
            .clipped()
        }
        .onReceive(timer) { _ in pet.tick(ProcessInfo.processInfo.systemUptime) }
    }

    private func spriteOrigin(in size: CGSize, viewport: CGFloat) -> CGPoint {
        let dock = CGPoint(x: (size.width - viewport) / 2,
                           y: size.height - 86 - viewport * (1 - PetConstants.Geometry.groundAnchor.y))
        let start: CGPoint
        switch pet.pose.state {
        case .peek:
            let frame = pet.sprites.frame(state: .peek, index: 0)
            let cut = frame.map { $0.placement.minX + $0.placement.width * PetConstants.ScreenEntry.sourceCutX / Double($0.image.width) } ?? 0.5
            let left = pet.entry == .left
            start = CGPoint(x: left ? -cut * viewport : size.width - (1 - cut) * viewport, y: dock.y)
        case .windowPeek:
            let frame = pet.sprites.frame(state: .windowPeek, index: 0)
            let ledge = frame.map { 1 - $0.placement.maxY + $0.placement.height * PetConstants.WindowEntry.sourceLedgeY / Double($0.image.height) } ?? 0.74
            start = CGPoint(x: dock.x, y: size.height - ledge * viewport)
        default:
            return dock
        }
        let phase = max(0, (pet.pose.entryProgress - 0.78) / 0.22)
        let eased = phase * phase * (3 - 2 * phase)
        return CGPoint(x: start.x + (dock.x - start.x) * eased, y: start.y + (dock.y - start.y) * eased)
    }
}
