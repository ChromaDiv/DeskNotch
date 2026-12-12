# Security and privacy

DeskNotch sits at the top of your screen and can see what's playing, your calendar and your clipboard, so it's worth being clear about what it touches and where anything goes.

## Where your data goes

- **Nowhere, mostly.** DeskNotch has no servers, accounts, analytics or tracking. Your clipboard history, shelf, to-dos, water count and settings stay on your Mac.
- **The few requests it makes** are listed in the [README](README.md#privacy): lyrics (LRCLIB), weather (Open-Meteo), prayer times (AlAdhan) and currency rates (ExchangeRate-API), each with only what it needs: a song's title and artist, or the city you chose. DeskNotch never asks for your location.
- **Ask** sends your question only to the company you picked, Anthropic or Google, and only when you ask. DeskNotch adds nothing and keeps no copy elsewhere.

## Your API keys

Claude and Gemini keys are stored in your Mac's keychain, never in a file or in DeskNotch's settings. They're sent only to the provider they belong to, over HTTPS.

## The clipboard

DeskNotch skips anything a password manager marks as concealed or transient, so copied passwords never enter the history. The history stays on your Mac, and you choose how much of it to keep.

## Permissions

macOS asks you for each permission the first time a feature needs it. Turn a feature off in Settings and its permission goes unused:

| Permission | Used for |
|---|---|
| Automation (Music, Spotify) | Showing and controlling the song that's playing |
| Calendars, Reminders | Your next events, and reminders on Focus |
| Downloads and Desktop folders | Download progress, and new screenshots onto the Shelf |
| Camera | The Mirror page. Nothing is recorded |
| Bluetooth | Showing when AirPods and other devices connect |
| Accessibility | Only if you hide the Mac's own volume and brightness box |
| Screen Recording | Only for Text from screen (⌃⌥O) |

## The app itself

The download is built from this repository's source. It's ad-hoc signed but not notarized yet, which is why the first launch needs right-click ▸ Open. If you'd rather not trust a download, [build it yourself](docs/BUILDING.md).

## Reporting a vulnerability

Please don't open a public issue for security problems. Use GitHub's **private vulnerability reporting** on this repository (the *Security* tab ▸ *Report a vulnerability*). We'll reply as soon as we can and credit you in the fix, unless you'd rather not be named.
