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
    @State private var menu = false
    @State private var settings = false
    @State private var outbox = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.white.ignoresSafeArea()
            PetStage(pet: pet, hasUnread: messages.unreadCount > 0,
                     openMenu: { menu = true }, showMessages: { open(.inbox) })
                .ignoresSafeArea()
            switch pet.panel {
            case .compose:
                Composer(messages: messages, close: pet.closePanel)
            case .inbox:
                Inbox(messages: messages, close: pet.closePanel)
            case .bible:
                BiblePanel(verse: pet.verse, close: pet.closePanel)
            case nil:
                EmptyView()
            }
        }
        .confirmationDialog("Sombrero", isPresented: $menu, titleVisibility: .visible) {
            Button("Send message") { open(.compose) }
            Button("Show message") { open(.inbox) }
            Button("Read today’s passage") { pet.open(.bible) }
            Button("Outbox") { outbox = true }
            Button("Message connection") { settings = true }
            Button("Cancel", role: .cancel) {}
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

    private func open(_ panel: MobilePet.Panel) {
        guard messages.connected else { settings = true; return }
        pet.open(panel)
    }
}
