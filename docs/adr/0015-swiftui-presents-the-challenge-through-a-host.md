---
status: accepted
date: 2026-12-15
---

# A SwiftUI app presents the 3DS challenge through a host view, using the 3DS SDK's own SwiftUI support

Until now the challenge was presented modally on a view controller: one the merchant passed in, or the top view controller the SDK found in the key window. A SwiftUI app has no view controller of its own to pass, so it relied on that lookup, which depends on how SwiftUI builds its hierarchy. Netcetera's 3DS SDK 2.7.1.0 (tag `2.7.10`) adds a supported way to present the challenge from SwiftUI: a presentation context, a `threeDSPresentationHost(_:)` modifier that attaches it to a view, and a `doChallenge` that takes the context instead of a view controller.

We use that path and wrap it in Gr4vy-owned types, as [ADR 0007](0007-netcetera-hidden-behind-gr4vy-types.md) requires:

- `Gr4vyThreeDSPresentationContext`, an `ObservableObject` the app keeps with `@StateObject`. It exposes `isPresenting`.
- `gr4vyThreeDSHost(_:)`, a `View` modifier that attaches the context to a view that stays on screen while the challenge runs.
- A `tokenize(…, presentationContext:, …)` overload, async and with a completion handler, with the same parameters and defaults as the view controller overloads. Those overloads don't change.

When the 3DS SDK can't present from the context (no host attached, the host isn't on screen, the context is unavailable, or it is already presenting a challenge), `tokenize` throws `Gr4vyError.uiContextError`, the error the view controller lookup already throws when it finds nothing. Other errors from starting the challenge pass through as they do on the view controller path. Cancelled and timed-out challenges are still results, not errors ([ADR 0008](0008-3ds-outcomes-are-results-not-errors.md)).

## Considered options

- **Keep the view controller lookup for SwiftUI apps.** It still works and stays the default, but the 3DS SDK now has its own way to present from SwiftUI, and the lookup guesses where to present.
- **Pass Netcetera's own context through our API.** Rejected by ADR 0007.
- **Wrap the challenge in our own `UIViewControllerRepresentable`.** Rejected: it would duplicate what the 3DS SDK now does and be ours to maintain.

## Consequences

- The SDK still ships no UI of its own ([ADR 0004](0004-separate-ui-less-native-sdk.md)). The modifier only tells the 3DS SDK where to present.
- The new path needs 3DS SDK 2.7.1.0 or later, so the pin in [ADR 0009](0009-netcetera-pinned-exact-everywhere.md) can't go back below `2.7.10`.
- The SwiftUI `doChallenge` is an extension method in the 3DS SDK, so a fake transaction can't stand in for it. The unit tests replace an internal seam that starts the challenge instead, and the SwiftUI host rows in `docs/QA.md` cover the real presentation.
- The tokenize-in-progress check ([ADR 0014](0014-second-tokenize-for-a-session-fails-fast.md)) covers the new overloads, and a session running through one overload blocks the others.
