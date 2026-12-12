# Troubleshooting

## "DeskNotch can't be opened because Apple cannot check it"

DeskNotch isn't notarized yet. Right-click **DeskNotch** in Applications, choose **Open**, then **Open** again. You only need to do this once. On recent macOS versions you may need **System Settings ▸ Privacy & Security ▸ Open Anyway** instead.

## The notch doesn't open

- Point at the very top centre of the screen, at the camera notch or where it would be.
- Check DeskNotch is running: its capsule icon should be in the menu bar.
- If **Settings ▸ Behaviour ▸ Open after** is set high, hold the pointer there a moment longer.
- With several displays, DeskNotch uses the one with a camera notch, or else the main display.

## Music doesn't show

- DeskNotch shows whatever Control Centre's Now Playing shows: Music, Spotify, browsers, VLC and others. If Control Centre shows nothing, neither can DeskNotch.
- Music and Spotify show only while they are open.
- If you chose **Don't Allow** when macOS asked whether DeskNotch may control Music, turn it on in **System Settings ▸ Privacy & Security ▸ Automation ▸ DeskNotch**.

## No lyrics

Lyrics come from LRCLIB, a free community library. Not every song has synced lyrics there; DeskNotch shows nothing rather than lyrics that don't keep time. Check **Settings ▸ Behaviour ▸ Show lyrics on the Music page** is on.

## No events or reminders

Click **Connect** next to Calendar or Reminders in **Settings ▸ Today**. If you declined before, turn DeskNotch on in **System Settings ▸ Privacy & Security ▸ Calendars** (or Reminders). Events come from the accounts in the Mac's Calendar app, so add Google or Exchange there.

## No weather or prayer times

Set your city in **Settings ▸ Today**. Prayer times also need **Show prayer times** turned on.

## Ask says there's no key, or the key doesn't work

Paste your key in **Settings ▸ Ask AI** and click **Save**; the badge changes to *Key saved*. Check you picked the matching provider under **Answer with**. If the answer says the key is invalid or out of credit, check it at console.anthropic.com or aistudio.google.com.

## Text from screen copies nothing

The first time, macOS asks for Screen Recording permission. If you declined, turn DeskNotch on in **System Settings ▸ Privacy & Security ▸ Screen & System Audio Recording**, then quit and reopen DeskNotch.

## macOS keeps asking about the Downloads or Desktop folder

DeskNotch watches these folders for downloads and new screenshots. Choose **Allow**. If you'd rather not, turn off **Downloads** and **Screenshots** in **Settings ▸ Alerts**.

## The Mac's volume box still shows

Hiding it needs Accessibility: in **Settings ▸ Alerts**, click **Allow…** and turn DeskNotch on in **System Settings ▸ Privacy & Security ▸ Accessibility**.

## Something else

[Open an issue](https://github.com/ChromaDiv/DeskNotch/issues) with your Mac model, macOS version, the shape and theme you use, and what happened.
