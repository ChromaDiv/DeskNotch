<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/icon-dark.png">
    <img src="docs/images/icon-light.png" width="112" alt="DeskNotch icon">
  </picture>
</p>

<h1 align="center">DeskNotch</h1>

<p align="center">
  <strong>The notch on your Mac, put to work.</strong><br>
  Point at the top of your screen and it opens: your music with synced lyrics, your day, a shelf for files,<br>
  everything you've copied, a focus timer and an AI that answers from any app. Free and open source.
</p>

<p align="center">
  <a href="https://github.com/ChromaDiv/DeskNotch/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/ChromaDiv/DeskNotch?style=flat-square&label=release&color=5AB8FF"></a>
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-22252C?style=flat-square&logo=apple">
  <img alt="Apple silicon and Intel" src="https://img.shields.io/badge/Apple%20silicon%20%7C%20Intel-22252C?style=flat-square">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-22252C?style=flat-square"></a>
</p>

<p align="center">
  <a href="https://github.com/ChromaDiv/DeskNotch/releases/latest"><b>Download</b></a> ·
  <a href="docs/USER-GUIDE.md">User guide</a> ·
  <a href="docs/HOW-IT-WORKS.md">How it works</a> ·
  <a href="docs/TROUBLESHOOTING.md">Troubleshooting</a> ·
  <a href="docs/BUILDING.md">Build from source</a> ·
  <a href="https://mymaclab.com/desknotch/">Website</a>
</p>

<p align="center">
  <img src="docs/images/hero.png" width="860" alt="DeskNotch open under a Mac's camera notch, showing the song playing with its artwork, controls and progress">
</p>

---

## Why DeskNotch

The notch is the one part of a MacBook's screen nothing uses. DeskNotch turns it, or the top of any Mac's screen, into a small live space that's there when you point at it and gone when you don't.

- **It feels built in.** Springy, interruptible animations, a shape that grows out of the camera notch, and no Dock icon. It uses almost no CPU while open and none while closed.
- **It's yours.** No account, no ads, no analytics. Everything stays on your Mac, and Ask uses your own Claude or Gemini key.
- **It works on every Mac.** On a MacBook it wraps the camera notch; on other screens it draws its own at the top.

## Features

### Music, with lyrics that follow along

<img src="docs/images/closed.png" width="420" align="right" alt="The closed notch while music plays: album art on the left of the camera, a level meter on the right">

- **Anything playing:** Music, Spotify, YouTube in Chrome or Safari, VLC and more, with artwork, play, pause, skip and a scrubber you can drag.
- **Synced lyrics** that light up line by line, from LRCLIB.
- **While a song plays,** the closed notch shows its artwork and a moving level meter on either side of the camera.

<br clear="right">

### Your day

| | |
|---|---|
| **Today** | The weather for your city and your next events from the Mac's Calendar (iCloud, Google and Exchange accounts added there) |
| **Prayer** | Prayer times for your city with a countdown to the next one and an optional alert, in your choice of calculation and Asr method |
| **Water** | A daily goal, a Drink button and optional reminders between 8 am and 10 pm |
| **Focus** | A focus timer that counts down in the closed notch, a timer and stopwatch, and your to-dos (with times: "Call Ali at 5pm") and reminders |

<p align="center">
  <img src="docs/images/prayer.png" width="420" alt="The Prayer page: the next prayer and a countdown, and the day's five prayers on an arc">
  <img src="docs/images/water.png" width="420" alt="The Water page: 6 of 8 glasses, a Drink button and a ring gauge">
</p>

### A shelf, your clipboard and your tools

- **Shelf:** drag files onto the notch to hold them, then drag them out where you need them, or AirDrop them. New screenshots can land there too.
- **Clipboard:** everything you copy, searchable, with pins. Copies that password managers mark as concealed are never read.
- **Tools:** CPU, memory and network at a glance, and your Shortcuts one click away.
- **Mirror:** your camera, to check how you look before a call. Nothing is recorded.
- **Text from screen** (⌃⌥O): drag over anything on screen and its text is copied, recognised on your Mac.

### Ask, from any app

- **⌃⌥Space** opens Ask wherever you are. Answers stream into the notch from **Claude or Gemini, with your own key**, kept in your Mac's keychain.
- **Translate** into fifteen languages.
- **Sums and currency as you type,** with no AI and no key: `1,250*1.17`, `200*15%`, `100 usd to pkr`.

### Live in the notch

Downloads with progress (then onto the Shelf), meeting countdowns with a Join button, volume and brightness, Caps Lock, keyboard language, AirPods connecting, charging, and small dots while an app uses your camera or microphone. Turn each on or off in Settings ▸ Alerts.

### Make it yours

<img src="docs/images/settings.png" width="400" align="right" alt="DeskNotch Settings, Appearance page: Notch or Pill, theme cards and accent colours">

- **Notch or Pill.** The Notch wraps a MacBook's camera; the Pill floats just below it, in three widths.
- **Twelve themes:** Black, Pearl, Glass Dark, Glass Light, Frosted Dark and Twilight, plus Gold, Titanium, Nebula, Vinyl, Ember and Lagoon.
- **Six accent colours,** including one taken from the album art.
- **Pages you don't use** can be switched off. Swipe sideways with two fingers, or press ⌘← ⌘→, to move between the rest.

<br clear="right">

## Install

1. Download **DeskNotch-mac.zip** from the [latest release](https://github.com/ChromaDiv/DeskNotch/releases/latest) and unzip it.
2. Drag **DeskNotch** into Applications.
3. The first time, **right-click DeskNotch ▸ Open**, then **Open**. DeskNotch isn't notarized yet, so macOS asks once.
4. Point at the top centre of your screen.

Settings are in the menu bar (the capsule icon) or behind the gear in the open notch. See the [user guide](docs/USER-GUIDE.md) for everything else.

## Privacy

Everything stays on your Mac. DeskNotch has no servers, accounts, analytics or tracking. The only requests it makes:

| What | Where | When |
|---|---|---|
| Lyrics | [LRCLIB](https://lrclib.net) | A song starts, with its title and artist |
| Weather and city search | [Open-Meteo](https://open-meteo.com) | Every 20 minutes, with the city you chose |
| Prayer times | [AlAdhan](https://aladhan.com) | Every few hours while prayer times are on, with the city you chose |
| Currency rates | [ExchangeRate-API](https://www.exchangerate-api.com) | When you convert currency |
| Your question | Anthropic or Google, the one you picked | Only when you ask something, with your key |

More in [Security and privacy](SECURITY.md).

## Roadmap

- Notarized download, and updates from inside the app
- More music players
- Your own pages from Shortcuts

## Credits

Free and open source, from [MyMacLab](https://mymaclab.com) by ChromaDiv. Lyrics from [LRCLIB](https://lrclib.net) · Weather by [Open-Meteo](https://open-meteo.com) (CC BY 4.0) · Prayer times from [AlAdhan](https://aladhan.com) · Rates by [ExchangeRate-API](https://www.exchangerate-api.com).

Released under the [MIT license](LICENSE).
