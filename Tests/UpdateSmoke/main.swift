import Foundation

@main
struct UpdateSmoke {
    @MainActor static func main() async {
        let restart = UpdateRestartScheduler()
        var idle = false
        var enabled = true
        var installs = 0
        restart.canRestart = { idle && enabled }
        restart.schedule { installs += 1 }
        restart.installIfReady()
        precondition(installs == 0, "An active interaction must defer installation")
        idle = true; enabled = false
        restart.installIfReady()
        precondition(installs == 0, "Turning automatic updates off must defer installation")
        enabled = true
        restart.installIfReady(); restart.installIfReady()
        precondition(installs == 1, "Install once when the interaction ends")
        restart.schedule { installs += 10 }
        restart.cancel(); restart.installIfReady()
        precondition(installs == 1, "Stopping the updater must discard its pending callback")
        restart.schedule { installs += 100 }
        restart.schedule { installs += 1 }
        precondition(installs == 1, "Never invoke Sparkle's callback before its delegate returns")
        // Exercise the actual asynchronous dispatch, not just direct polling.
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
        precondition(installs == 2, "The latest pending update must run asynchronously when idle")
        restart.installIfReady()
        precondition(installs == 2, "An asynchronous install must not repeat")
        print("PASS automatic update deferral, opt-out, cancellation, replacement, and asynchronous relaunch callback")
    }
}
