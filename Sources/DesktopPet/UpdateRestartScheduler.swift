import Foundation

/// Hold Sparkle's installation callback until restarting will not interrupt use.
@MainActor
final class UpdateRestartScheduler {
    var canRestart: () -> Bool = { false }
    private var installation: (() -> Void)?
    private var timer: Timer?

    func schedule(_ installation: @escaping () -> Void) {
        cancel()
        self.installation = installation
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.installIfReady() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // Sparkle requires its delegate to return YES before invoking the block.
        DispatchQueue.main.async { [weak self] in self?.installIfReady() }
    }

    func installIfReady() {
        guard installation != nil, canRestart() else { return }
        let install = installation
        cancel()
        install?()
    }

    func cancel() {
        timer?.invalidate(); timer = nil
        installation = nil
    }
}
