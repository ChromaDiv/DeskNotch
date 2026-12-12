# Contributing to DeskNotch

Thanks for helping. Bug reports, ideas and pull requests are all welcome.

## Reporting a bug

[Open an issue](https://github.com/ChromaDiv/DeskNotch/issues) with:

- your Mac model, and whether its screen has a camera notch,
- your macOS version,
- the shape and theme you use (Settings ▸ Appearance),
- what you did, what you expected, and what happened.

A screenshot or short screen recording of the notch helps a lot.

## Pull requests

1. [Build the app](docs/BUILDING.md) and make sure `./build-app.sh` passes its self-test.
2. Keep changes focused: one fix or feature per pull request.
3. Try your change on a screen with a notch and one without if you can, and in a light and a dark theme.
4. Describe what you tested, on which Mac.

## Style

- Match the code around you. DeskNotch has no dependencies beyond macOS; please keep it that way unless there's a strong reason.
- Views use the `@Local` property wrapper (in `Prefs.swift`) instead of `@State`, so the app also builds with only the command-line tools.
- Keep it light: animate with springs, never poll faster than you must, and stop timers when their page closes.
- Comment *why*, not *what*.
- Write user-facing text plainly: say what happens, in the user's words.

By contributing, you agree your work is released under the [MIT license](LICENSE).
