# Changelog

What changed in each release of the Gr4vy Native SDK for Swift. The Release workflow publishes a version's section as its GitHub release notes, and the [docs](https://docs.gr4vy.com/updates/swift) show them. Add the section in the PR that bumps the version: see [RELEASE.md](RELEASE.md).

Each section uses some of these headings, in this order: `Breaking changes`, `Added`, `Changed`, `Fixed`. Every entry is a list item, written for a merchant's developer. Links may only go to `github.com/gr4vy` or `docs.gr4vy.com`.

## 2.1.0 - 2026-12-18

### Added

- A SwiftUI app can now present the 3DS challenge from a view. Keep a `Gr4vyThreeDSPresentationContext`, attach it with `gr4vyThreeDSHost(_:)` to a view that stays on screen during the challenge, and pass it to `tokenize` as `presentationContext`. See [Presenting the challenge from SwiftUI](https://github.com/gr4vy/gr4vy-swift#presenting-the-challenge-from-swiftui).

### Changed

- The SDK now uses version 2.7.10 of the Netcetera 3DS SDK.
- If you pass `presentationContext` and no view has it attached with `gr4vyThreeDSHost(_:)`, `tokenize` returns `Gr4vyError.uiContextError`.

## 2.0.0 - 2026-12-09

### Breaking changes

- `Gr4vyError` has a new case, `tokenizeInProgress`. If your app switches over `Gr4vyError` without a `default`, add a branch for it, or the app won't compile. It means a 3DS `tokenize` is already running for this checkout session; the call already running still returns its result, so you can ignore this one.

### Fixed

- In debug mode, an error response that isn't JSON now logs a fixed message instead of the response body.

## 1.3.2 - 2026-11-30

### Changed

- Debug mode no longer logs request or response bodies. It logs each response's status and, for an error, one line with Gr4vy's error code and message.

### Fixed

- After `updateToken`, the 3DS `tokenize` calls now send the new token. Before, they kept sending the token the SDK started with.

## 1.3.1 - 2026-11-18

### Changed

- No changes to the SDK. This release changes how the SDK is released.

## 1.3.0 - 2026-11-17

### Added

- All four 3DS `tokenize` overloads take an optional `preferredScheme`, such as `carte-bancaire`, so 3DS runs on the brand the cardholder picked on a co-badged card. If that scheme isn't set up for 3DS, `tokenize` returns `attempted = false` with no error.

## 1.2.0 - 2026-10-05

### Changed

- The 3DS SDK is now Netcetera 2.7.01.

## 1.1.0 - 2026-09-08

### Changed

- The 3DS SDK is now Netcetera 2.7.0.0, from Netcetera's current Swift package, `ios-3ds-sdk-spm`. The package this SDK used before was retired in January 2026.

## 1.0.2 - 2026-08-11

### Changed

- The `User-Agent` product token is now `Gr4vy-Swift` instead of `Gr4vy-iOS-SDK`, to match `Gr4vy-Kotlin` and to tell it apart from the separate [gr4vy-ios](https://github.com/gr4vy/gr4vy-ios) SDK. If you match on the User-Agent or key analytics on it, update the token.

### Fixed

- The Netcetera 3DS SDK is pinned to 2.5.32 again, so the package resolves after Netcetera moved its files.

## 1.0.1 - 2026-01-19

### Breaking changes

- Fields that the API may leave out are now optionals, such as `method`, `mode`, `canStorePaymentMethod` and `canDelayCapture` on payment options, so a response without them no longer fails to decode. Code that reads them may need to unwrap them.

## 1.0.0 - 2026-01-13

### Changed

- First stable release, supported for production. It has no functional changes from 1.0.0-beta.3.
