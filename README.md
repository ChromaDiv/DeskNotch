# DeskNotch

The notch at the top of your Mac, put to work. Point at it and it opens: the song that's playing with synced
lyrics, your next events and the weather, a shelf for files, everything you've copied, a focus timer and to-dos,
and Ask, which answers questions, translates and does sums from any app with ⌃⌥Space.

Free and open source, from [MyMacLab](https://mymaclab.com). No account, no ads, no tracking.

## What's in it

- **Now playing**: Music or Spotify, artwork, scrubbing, and lyrics that light up line by line (LRCLIB).
  While music plays the closed notch shows the artwork and a level meter on either side of the camera.
- **Shelf**: drag files onto the notch to hold them, then drag them out where you need them, or AirDrop them.
- **Clipboard**: everything you copy, searchable, with pins. Copies that password managers mark as concealed are never read.
- **Ask**: Claude or Gemini with your own key (kept in the keychain), streamed into the notch. Translate mode,
  and sums (`1,250*1.17`) and currency (`100 usd to pkr`) answered as you type.
- **Home**: your next events from the Mac's Calendar (iCloud, Google and Exchange accounts added there) and the weather (Open-Meteo).
- **Focus**: a timer that counts down in the closed notch, and a to-do list.
- **Today**: prayer times for your city (AlAdhan; choice of calculation and Asr method) with the next one
  counting down and an alert in the notch, and a water tracker with optional reminders.
- **Text from screen** (⌃⌥O): drag over anything on screen and its text is copied, recognised on the Mac.
- **Closed-notch widgets**: weather, next prayer, time, battery or water beside the camera when nothing's playing.
- **Pages**: swipe sideways with two fingers to move between pages; a mouse wheel over the top bar works too.
- **Looks**: Notch or Pill shape, in twelve themes: Black, Porcelain, Frosted Dark, Frosted Light, Glass Dark, Glass Light, Glow, Nebula, Pearl, Vinyl, Ember, Lagoon; three pill widths (Compact, Medium, Large);
  six accents including one taken from the artwork.

Works on Macs without a notch too: it draws its own at the top of the screen.

## Build

Needs macOS 14 or later and the Swift toolchain (Xcode or the command-line tools).

```sh
./build-app.sh        # build/DeskNotch.app, ad-hoc signed; runs the self-test first
open build/DeskNotch.app
```

`design/make-icons.sh` regenerates `AppIcon.icns` from `design/DeskNotch.icon` (Icon Composer).

## Privacy

Everything stays on your Mac. The only network requests: LRCLIB for lyrics, Open-Meteo for weather, AlAdhan for prayer times,
ExchangeRate-API for currency, and, only when you ask something, the AI provider you chose, with your key.

Lyrics from [LRCLIB](https://lrclib.net) · Weather by [Open-Meteo](https://open-meteo.com) (CC BY 4.0) · Prayer times from [AlAdhan](https://aladhan.com) ·
Rates by [ExchangeRate-API](https://www.exchangerate-api.com)
