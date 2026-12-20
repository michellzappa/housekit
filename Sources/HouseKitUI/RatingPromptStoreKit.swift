import HouseKitCore

#if canImport(StoreKit) && (os(iOS) || os(macOS))
import StoreKit
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// The StoreKit call for `RatingPromptController`. It lives in a rating prompt file on purpose:
// the factory check (`ratings.mjs`) allows the review API only in such a file. It uses the modern
// `AppStore.requestReview(in:)`, never the deprecated `SKStoreReviewController`.

extension RatingPromptController {
    /// A controller that asks the OS through StoreKit. Call `recordSatisfaction()` at the moment the
    /// person finishes something that matters in the app.
    public static func native(
        store: any RatingPromptStore = UserDefaultsRatingPromptStore(),
        config: RatingPromptConfig = .houseDefault,
        isSuppressed: @escaping @Sendable () -> Bool = { RatingPromptController.environmentSuppressed }
    ) -> RatingPromptController {
        RatingPromptController(
            store: store,
            config: config,
            isSuppressed: isSuppressed,
            requestHandler: { RatingPromptController.requestNativeReview() }
        )
    }

    /// Shows the OS rating sheet in the active window scene. Does nothing when no scene is active.
    public static func requestNativeReview() {
        #if os(iOS)
        Task { @MainActor in
            let scenes = UIApplication.shared.connectedScenes
            guard
                let scene = scenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
                    ?? scenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene
            else { return }
            AppStore.requestReview(in: scene)
        }
        #elseif os(macOS)
        Task { @MainActor in
            guard
                let controller = NSApplication.shared.keyWindow?.contentViewController
                    ?? NSApplication.shared.mainWindow?.contentViewController
            else { return }
            AppStore.requestReview(in: controller)
        }
        #endif
    }
}
#endif
