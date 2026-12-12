# How DeskNotch works

DeskNotch is a single native app in Swift and SwiftUI, about 5,000 lines, with no dependencies beyond macOS.

## The window

The notch is one borderless, non-activating `NSPanel` at the top of the screen, above the menu bar and on every Space, including full-screen apps. It never takes focus from the app you're in: clicks go through to its buttons without activating DeskNotch, and only Ask makes it the key window, so you can type.

The panel is larger than the notch, with room for the open notch and its shadow; everything outside the notch's shape lets clicks through to the windows beneath. Hovering is tracked with global mouse monitors against the notch's rectangle in screen points, so the pointer never has to be "in" DeskNotch's window to open it.

On a MacBook, DeskNotch reads the camera housing's size from `NSScreen.auxiliaryTopLeftArea` and `auxiliaryTopRightArea`. The Notch shape sits just inside it at rest; the Pill floats below it. On other screens it draws its own notch, the height of the menu bar.

## Shapes and motion

The outline is one `Shape` whose flared top corners and rounded bottom animate between closed and open with springs. Every change of size, page or state is a spring, so a gesture can interrupt any animation and it carries on from where it is. Page turns slide the new page in while the old one fades out quickly, and a two-finger swipe moves the page with your fingers, with growing resistance, until it turns or springs back.

## Keeping it light

- **Nothing redraws while nothing changes.** Themes are drawn once; the one that moves, Twilight, breathes with a Core Animation opacity animation that runs in the window server, not in the app.
- **The level meter** is a Core Animation layer too, so music in the closed notch costs almost no CPU.
- **Music** listens for the players' own change notifications, and asks for the position only while a song plays.
- **Timers** carry tolerance so macOS can group their wake-ups, and the per-page ones (system stats) stop when their page closes.

Measured on a MacBook: about 0.3% CPU with the notch open and near zero closed, around 50 MB of memory.

## Where things come from

| Feature | Source |
|---|---|
| Now playing | AppleScript to Music and Spotify (only ones already running), plus their distributed notifications. Every other app (browsers, VLC...) comes from macOS's Now Playing (MediaRemote): macOS answers it only for Apple's own programs, so DeskNotch runs the system `/usr/bin/perl` with its small reader library (`helper/nowplaying.m`), which streams changes as JSON lines and takes play, pause, skip and seek commands. Nothing leaves your Mac. |
| Lyrics | LRCLIB's API, synced (LRC) lyrics matched by title, artist and length |
| Events, reminders | EventKit |
| Weather, city search | Open-Meteo forecast and geocoding APIs |
| Prayer times | AlAdhan's timings API |
| Currency | ExchangeRate-API's open endpoint |
| Ask | Anthropic's Messages API or Google's Gemini API, streamed over server-sent events, with your key from the keychain |
| Sums | A small expression parser in the app (`Calc`), checked by the self-test |
| Text from screen | `screencapture -i` for the selection, then Vision's text recognition, on device |
| Downloads | Watching the Downloads folder for browsers' partial-download files |
| Screenshots | Watching the screenshot folder for files that macOS tags as screen captures |
| Camera and mic dots | CoreMediaIO and Core Audio's "running somewhere" properties |
| Volume and brightness | Core Audio and DisplayServices; with Accessibility, an event tap catches the keys so the Mac's own box stays hidden |
| System stats | `host_processor_info`, `host_statistics64` and interface counters |

## Settings

Settings are in `UserDefaults` (domain `com.mymaclab.desknotch`), except API keys, which are in the keychain. The Settings window is a SwiftUI `NavigationSplitView`; while it's open, DeskNotch becomes a regular app with a Dock icon, so the window opens on your desktop like any other app's.

## The self-test

`DeskNotch --selftest` checks the sum parser, currency parsing and other pure logic, and exits. `build-app.sh` runs it before every build.
