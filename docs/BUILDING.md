# Building DeskNotch

## What you need

- macOS 14 or later
- Swift 5.9 or later: Xcode, or just the command-line tools (`xcode-select --install`)

DeskNotch is a Swift package with no dependencies, so there's nothing else to install.

## Build and run

```sh
git clone https://github.com/ChromaDiv/DeskNotch.git
cd DeskNotch
./build-app.sh
open build/DeskNotch.app
```

`build-app.sh` builds a universal (Apple silicon and Intel) release binary, runs the self-test, puts together `build/DeskNotch.app` with its `Info.plist` and icon, and signs it ad hoc so it runs on your Mac.

`./build-app.sh --zip` also makes `build/DeskNotch-mac.zip`, the file attached to each release.

## While you work

```sh
swift build            # a quick debug build
swift run DeskNotch    # runs without the app bundle (no icon; permissions may not prompt)
.build/debug/DeskNotch --selftest
```

Run the app bundle for anything involving permissions (Calendar, Automation, Screen Recording): macOS ties them to the bundle identifier `com.mymaclab.desknotch`. Ad-hoc signing changes with every build, so macOS may ask for some permissions again after you rebuild.

## The code

| File | What's in it |
|---|---|
| `main.swift` | App delegate, menu bar item, Settings window |
| `NotchPanel.swift` | The panel, hovering, gestures, hot keys, opening and closing |
| `NotchModel.swift` | State: pages, sizes, what the closed notch shows |
| `NotchViews.swift` | The notch's shape, themes, closed and open layouts |
| `HomeView.swift`, `TodayView.swift`, `TabViews.swift`, `ToolsMirror.swift` | The pages |
| `Music.swift` | Now playing and lyrics |
| `Services.swift` | Calendar, weather, focus, prayer, water, text from screen |
| `Live.swift` | Downloads, screenshots, camera and mic, volume and brightness, Bluetooth, stats |
| `ShelfClipboard.swift` | Shelf and clipboard history |
| `Ask.swift` | Claude and Gemini streaming, translation, sums and currency |
| `Prefs.swift` | Settings, themes, the `@Local` view-state wrapper |
| `Settings.swift` | The Settings window |
| `SelfTest.swift` | The `--selftest` checks |

Views use `@Local` instead of `@State`: the `@State` macro needs a compiler plugin that ships with Xcode but not with the command-line tools, and `@Local` does the same job without it.

## The icon

The icon is an Icon Composer document, `design/DeskNotch.icon`: artwork only, so macOS adds its own background and restyles it for Light, Dark, Clear and Tinted. `design/make-icons.sh` regenerates `AppIcon.icns` from it.
