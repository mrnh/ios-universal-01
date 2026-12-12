# Universal

An iPhone notes app built with SwiftUI and SwiftData, with a home screen widget (WidgetKit).

## Features

- Create, read, update and delete notes. Everything is stored on the device.
- A note has a title, a body written in Markdown and any number of photos from the photo library.
- The overview lists all notes, the most recently changed first, with a text preview and a thumbnail.
- The detail view shows the formatted note and switches to a plain-text Markdown editor with **Edit**.
- Checklist items can be checked off directly in the formatted view by tapping the item.
- While editing, a bar above the keyboard formats text: text style (title, heading, subheading, body),
  bulleted, numbered and checklist items, bold and italic.
- Pressing Return in a list item continues the list; on an empty item it ends the list.
- While the keyboard is open the note is plain markdown; when it closes the note turns into formatted text. Tap the formatted text to edit it again, with the cursor where you tapped. Links, checkboxes and photos keep working in the formatted view.
- Formatting while typing: Markdown is formatted as you type and its symbols are hidden ("# " makes a heading, "**" adds its closing pair and types bold). Press delete at the start of formatted text to see and edit its symbols. The formatting bar highlights the formatting at the cursor; tapping a highlighted button removes it.
- Links: the link button above the keyboard asks for an address and the text to show. In the formatted view, long-press a link and choose Edit URL to change or remove it.
- Tables: the table button above the keyboard adds a 2×2 table. In the formatted view, "+" buttons on the right and at the bottom add a column or a row; long-press a cell to delete its row or column.
- Photos sit in a small stack next to the title, with a counter. Flick the stack sideways to bring another photo on top; tap it for a full-screen view (swipe between photos, pinch or double-tap to zoom, swipe down to close).
  Long-press the top photo to make it the title image (shown first and in the list), copy it, paste an image over it, replace it, add photos or remove it.
- Home screen widget: a small or medium card with a short static text. Long-press the home screen, tap Edit > Add Widget and search for Universal-01.
- Training tab: plan and log strength training cycles (a native version of the Training Cycle web app). Choose a program (Russian Masters, Russian Squat Program, 5/3/1, Smolov Jr), enter your main lifts and 1RMs, and the app plans every session; planned weights are rounded up to the next 0.1 kg. During a session, tick sets, correct weight and reps, add exercises and notes, and use the rest timer, which notifies you when a rest is over even with the phone locked. Backups of the web app (data version 10) can be imported and exported from the overview's menu.

Supported Markdown: headings, paragraphs, **bold**, *italic*, `code`, ~~strikethrough~~, links,
bullet and numbered lists (nested), task lists (`- [ ]`, `- [x]`), quotes, code blocks and dividers.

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

This runs the unit tests and the UI tests. Add `-only-testing:UniversalTests` for the fast unit tests only.
UI tests launch the app with `-ui-testing`, which uses an empty in-memory store (Debug builds only).
The photo tests need at least three photos in the simulator's library (`xcrun simctl addmedia booted <files>`); they are skipped otherwise.

### Install on an iPhone

```bash
scripts/install-on-iphone.sh
```

Builds a Release version and installs it on the first connected iPhone (cable or Wi-Fi), without launching it.
Pass a device UDID to pick a specific one (`xcrun devicectl list devices` lists them).
It needs `Config/Local.xcconfig` with your team ID, and Xcode signed in to that Apple account.

`DEVELOPER_DIR` is only needed when `xcode-select` points to the Command Line Tools instead of Xcode.

## Project layout

| Path | Contents |
| --- | --- |
| `Universal/` | App sources and asset catalog |
| `Universal/Model/` | Note model, versioned SwiftData schema, store setup, image processing (no UI code, so a widget can reuse it) |
| `Universal/Markdown/` | Markdown block parser and its SwiftUI renderer |
| `Universal/Views/` | Overview list and note detail screens |
| `Universal/Support/` | Logging, date labels, preview data |
| `UniversalWidget/` | Home screen widget extension (WidgetKit), its bundle ID ends in `.widget` |
| `UniversalTests/` | Unit tests (Swift Testing) |
| `UniversalUITests/` | UI tests of the main flows (XCTest) |
| `scripts/` | Helper scripts, such as installing on an iPhone |
| `Config/Base.xcconfig` | Shared build settings: bundle ID prefix, version, deployment target, Swift version |
| `Config/Local.xcconfig` | Your own signing team (git-ignored) |

The source folders are synchronized with Xcode, so new files added on disk appear in the project automatically.

## Versioning and identifiers

- Version and build number live in `Config/Base.xcconfig` (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`).
- Bundle ID: `com.mrnh.universal01` (widget: `com.mrnh.universal01.widget`, tests: `com.mrnh.universal01.tests`). It can still change until the app is registered with Apple.
