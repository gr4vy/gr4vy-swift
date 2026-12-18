//
//  Gr4vyThreeDSPresentationContext.swift
//  gr4vy-swift
//
//  Created by Gr4vy
//

import Combine
import SwiftUI
import ThreeDS_SDK

/// Presents the 3DS challenge screen from a SwiftUI view hierarchy.
///
/// Keep one per screen with `@StateObject`, attach it with `gr4vyThreeDSHost(_:)` to a view that stays
/// on screen while the challenge runs, and pass it to
/// `tokenize(checkoutSessionId:cardData:presentationContext:sdkMaxTimeoutMinutes:authenticate:uiCustomization:preferredScheme:)`.
@MainActor
public final class Gr4vyThreeDSPresentationContext: ObservableObject {
    let threeDSContext: ThreeDSPresentationContext

    /// Creates a context. Attach it to a view with `gr4vyThreeDSHost(_:)` before calling `tokenize`.
    public init() {
        threeDSContext = ThreeDSPresentationContext()
    }

    /// Whether this context is presenting a 3DS challenge.
    public var isPresenting: Bool {
        threeDSContext.isPresenting
    }

    /// Fires before `isPresenting` changes.
    nonisolated public var objectWillChange: ObservableObjectPublisher {
        threeDSContext.objectWillChange
    }
}

extension View {
    /// Lets `context` present the 3DS challenge screen from this view.
    ///
    /// Attach it to a view that stays on screen while the challenge runs, such as the view that holds your
    /// `NavigationStack` or `TabView`, not to a row or a screen that can be popped.
    /// - Parameter context: The context you pass to `tokenize`
    @MainActor
    public func gr4vyThreeDSHost(_ context: Gr4vyThreeDSPresentationContext) -> some View {
        threeDSPresentationHost(context.threeDSContext)
    }
}
