# Universal

An iPhone app built with SwiftUI. Widgets (WidgetKit) will follow.

## Requirements

- Xcode 27.2 or later
- iOS 26.0 or later (deployment target)
- Swift 6 language mode

## Getting started

1. Open `Universal.xcodeproj` in Xcode.
2. To run on a real iPhone, set up signing once:
   - In Xcode > Settings > Apple Accounts, add your Apple ID. A free account creates a *Personal Team*.
   - Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and put your team ID in it.
     This file is git-ignored, so the project file stays free of personal settings.
3. Pick a simulator or your device and press Run.

The simulator needs no signing.

With a free Personal Team, an app installed on a device expires after 7 days and has to be run from Xcode again.

## Command line

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project Universal.xcodeproj -scheme Universal \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

`DEVELOPER_DIR` is only needed when `xcode-select` points to the Command Line Tools instead of Xcode.

## Project layout

| Path | Contents |
| --- | --- |
| `Universal/` | App sources and asset catalog |
| `UniversalTests/` | Unit tests (Swift Testing) |
| `Config/Base.xcconfig` | Shared build settings: bundle ID prefix, version, deployment target, Swift version |
| `Config/Local.xcconfig` | Your own signing team (git-ignored) |

The source folders are synchronized with Xcode, so new files added on disk appear in the project automatically.

## Versioning and identifiers

- Version and build number live in `Config/Base.xcconfig` (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`).
- Bundle ID: `com.mrnh.universal01` (tests: `com.mrnh.universal01.tests`). It can still change until the app is registered with Apple.
