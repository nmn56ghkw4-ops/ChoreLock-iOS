import Foundation
import UIKit

/// Quiet haptic helper — respects owner's phone-notifications-only policy.
/// Never flashes the torch, plays siren audio, seizes the audio session, or interrupts music/podcasts.
@MainActor
final class LoudAlertController: ObservableObject {
    @Published var isActive = false
    @Published var flashRed = false

    func start(durationSeconds: Double = 0) {
        // Legacy flashing siren overlay intentionally disabled per owner's Dec 21 instructions.
        isActive = false
        flashRed = false
    }

    func stop() {
        isActive = false
        flashRed = false
    }

    /// Subtle non-audio haptic when a photo needs attention. Never touches torch or audio session.
    func triggerFailureBuzz() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
