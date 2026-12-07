import SwiftUI
import PetCore

@main
struct SombreroApp: App {
    var body: some Scene {
        WindowGroup {
            SombreroHome()
                .preferredColorScheme(.light)
        }
    }
}

private struct SombreroHome: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var pet = MobilePet()
    @StateObject private var messages = MobileMessages()
    @State private var settings = false
    @State private var outbox = false
    @State private var keptMessage: ChatMessage?

    var body: some View {
        ZStack(alignment: .top) {
            Color.white.ignoresSafeArea()
            switch pet.panel {
            case .compose:
                Composer(messages: messages, close: pet.closePanel).padding(.top, 46)
            case .inbox:
                Inbox(messages: messages, close: pet.closePanel) { message in
                    keptMessage = message
                    pet.closePanel()
                }
                .padding(.top, 46)
            case .bible, nil:
                if let keptMessage {
                    let current = messages.history.first { $0.id == keptMessage.id } ?? keptMessage
                    ReceivedMessage(messages: messages, message: current, close: { self.keptMessage = nil })
                        .id(current.id)
                        .padding(.top, 46)
                }
            }
            toolbar
            PetStage(pet: pet, hasUnread: messages.unreadCount > 0, openMessage: open)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $settings) { MessageConnection(messages: messages) }
        .sheet(isPresented: $outbox) { Outbox(messages: messages) }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                pet.resume()
                messages.start()
            case .background:
                pet.background()
                messages.stop()
            default:
                break
            }
        }
        .onChange(of: messages.lastAcknowledged) { _, id in
            if id != nil, pet.panel == .compose { pet.messageSent() }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Spacer()
            Menu {
                Button("Message connection") { pet.closeSpeech(); settings = true }
                Button("Outbox") { pet.closeSpeech(); outbox = true }
            } label: {
                Image(systemName: "gearshape").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
            Button(action: pet.toggleSpeech) {
                Image(systemName: pet.isAway ? "arrow.uturn.backward" : pet.speech.visible ? "ellipsis.bubble.fill" : "ellipsis.bubble")
                    .frame(width: 44, height: 44)
            }
            .disabled(pet.isEntering || pet.panel == .compose || pet.panel == .inbox)
            .accessibilityLabel(pet.isAway ? "Come back now" : pet.speech.visible ? "Close speech bubble" : "Open speech bubble")
        }
        .buttonStyle(.plain)
        .font(.system(size: 21))
        .foregroundStyle(CardStyle.ink)
        .padding(.trailing, 10)
    }

    private func open(_ panel: MobilePet.Panel) {
        guard messages.connected else { pet.closeSpeech(); settings = true; return }
        pet.open(panel)
    }
}

struct MobileSpeechBubble: View {
    @ObservedObject var pet: MobilePet
    let hasUnread: Bool
    let flipped: Bool
    let openMessage: (MobilePet.Panel) -> Void

    private static let scale = 1.5
    private static let ink = Color(red: PetConstants.Speech.ink.red,
                                   green: PetConstants.Speech.ink.green, blue: PetConstants.Speech.ink.blue)

    var body: some View {
        GeometryReader { geometry in
            let bounds = geometry.size
            let controls = PetConstants.Speech.controls
            ZStack(alignment: .topLeading) {
                Canvas { context, size in drawFrame(context, in: size) }
                    .flipsForRightToLeftLayoutDirection(false)
                    .scaleEffect(x: flipped ? -1 : 1, y: 1)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)

                if pet.speech.expanded {
                    VStack(alignment: .leading, spacing: PetConstants.Speech.controlSpacing * Self.scale) {
                        if pet.panel == .bible, let verse = pet.verse {
                            MobileBibleReader(verse: verse, openLastPage: pet.markBibleRead, close: pet.closePanel)
                                .id(verse.id)
                        } else if pet.showsAwayOptions {
                            row("Until I call you") { pet.goAway(minutes: nil) }
                            ForEach(PetConstants.Interaction.awayMinuteOptions, id: \.self) { minutes in
                                let duration = minutes == 60 ? "1 hour" : minutes < 60 ? "\(minutes) minutes" : "\(minutes / 60) hours"
                                row("In \(duration)") { pet.goAway(minutes: minutes) }
                            }
                            row("Back") { pet.showAwayOptions(false) }
                        } else {
                            row("Go away…") { pet.showAwayOptions(true) }
                            row("Show message", unread: hasUnread) { openMessage(.inbox) }
                            row("Send message") { openMessage(.compose) }
                            if pet.canReadBible {
                                row("Read Bible verse") { pet.open(.bible) }
                            }
                        }
                    }
                    .frame(width: bounds.width * controls.width, height: bounds.height * controls.height, alignment: .topLeading)
                    .offset(x: bounds.width * controls.x, y: bounds.height * (1 - controls.y - controls.height))
                }
            }
            .foregroundStyle(Self.ink)
            .clipped()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(pet.panel == .bible ? "Bible verse" : "Duck speech menu")
    }

    private func row(_ title: String, unread: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title)
                    .font(CardStyle.swiftFont(PetConstants.Speech.bodyFontSize * Self.scale))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if unread, let image = pet.notificationImage {
                    Image(uiImage: image).resizable().scaledToFit().frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, PetConstants.Speech.horizontalTextPadding * Self.scale)
            .frame(minHeight: PetConstants.Speech.buttonHeight * Self.scale)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(unread ? "\(title), new messages" : title)
    }

    private func drawFrame(_ context: GraphicsContext, in size: CGSize) {
        let frames = pet.sprites.speechFrames
        let crop = PetConstants.Speech.crop
        if frames.indices.contains(pet.speech.index) {
            let widthScale = size.width / crop.width
            let heightScale = size.height / crop.height
            let top = PetConstants.Speech.sourceHeight - crop.y - crop.height
            let rect = CGRect(x: -crop.x * widthScale, y: -top * heightScale,
                              width: PetConstants.Speech.sourceWidth * widthScale,
                              height: PetConstants.Speech.sourceHeight * heightScale)
            context.draw(Image(decorative: frames[pet.speech.index], scale: 1), in: rect)
        }
    }

    static func preferredSize(reader: Bool, away: Bool) -> CGSize {
        if reader { return CGSize(width: PetConstants.Speech.readerWidth * scale, height: PetConstants.Speech.readerMaximumHeight * scale) }
        let count = away ? 5.0 : 4.0
        let height = (count * PetConstants.Speech.buttonHeight + (count - 1) * PetConstants.Speech.controlSpacing) / PetConstants.Speech.controls.height
        return CGSize(width: PetConstants.Speech.width * scale, height: max(PetConstants.Speech.height, height) * scale)
    }

    static func placement(around duck: CGRect, in area: CGRect, preferred: CGSize) -> (rect: CGRect, flipped: Bool) {
        let width = min(preferred.width, area.width)
        let height = min(preferred.height, area.height)
        let gap = PetConstants.Speech.gap
        let tail = PetConstants.Speech.tailFraction
        let flip = duck.midX + width * (1 - tail) > area.maxX
        let x = min(max(duck.midX - width * (flip ? 1 - tail : tail), area.minX), area.maxX - width)
        let y = min(max(duck.minY - height * (1 - PetConstants.Speech.sideAlignment), area.minY), area.maxY - height)
        let candidates: [(rect: CGRect, flipped: Bool)] = [
            (CGRect(x: x, y: duck.minY - gap - height, width: width, height: height), flip),
            (CGRect(x: duck.maxX + gap, y: y, width: width, height: height), false),
            (CGRect(x: duck.minX - gap - width, y: y, width: width, height: height), true),
            (CGRect(x: x, y: duck.maxY + gap, width: width, height: height), flip)
        ]
        if let clear = candidates.first(where: { area.contains($0.rect) && !$0.rect.intersects(duck) }) { return clear }
        return (CGRect(x: x, y: min(max(candidates[0].rect.minY, area.minY), area.maxY - height),
                       width: width, height: height), flip)
    }
}

private struct MobileBibleReader: View {
    let verse: BibleVerse
    var openLastPage: () -> Void
    var close: () -> Void
    @State private var index = 0
    @State private var pages: [String] = []

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 5) {
                Text(verse.reference).font(CardStyle.swiftFont(16))
                if pages.indices.contains(index) {
                    ScrollView {
                        Text(pages[index]).font(CardStyle.swiftFont(18))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                HStack {
                    if pages.count > 1 {
                        Button("Previous") { show(index - 1) }.disabled(index == 0)
                        Text("\(index + 1)/\(pages.count)")
                        Button("Next") { show(index + 1) }.disabled(index >= pages.count - 1)
                    }
                    Spacer(minLength: 2)
                    Button("Done", action: close)
                }
                .font(CardStyle.swiftFont(13))
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
            .onAppear {
                let font = CardStyle.font(18)
                let available = CGSize(width: max(1, geometry.size.width - 8), height: 10_000)
                let height = max(40, geometry.size.height - 56)
                pages = BiblePagination.pages(verse.text) { text in
                    text.boundingRect(with: available, options: [.usesLineFragmentOrigin, .usesFontLeading],
                                      attributes: [.font: font], context: nil).height <= height
                }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                show(0)
            }
        }
    }

    private func show(_ page: Int) {
        guard pages.indices.contains(page) else { return }
        index = page
        if page == pages.count - 1 { openLastPage() }
    }
}
