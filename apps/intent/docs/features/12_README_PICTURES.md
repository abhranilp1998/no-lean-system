# README pictures and documentation convention

## Usage and convention

Main README files should include current app pictures as well as explanatory
text. Both the repository's Intent introduction and apps/intent/README.md use
relative links to committed images in docs/images. Alt text describes the
screen. Captions identify synthetic records and the build/phase captured.

When a visible feature changes, refresh its screenshots and its Markdown usage/
progress note in the same delivery. Keep historical delivery notes historical.
Do not use private user data, imply that synthetic activity is real progress,
or present generated mockups as screenshots of implemented behavior.

## Implementation and progress

- [x] Phase 4 pictures captured from the final release-mode Intent Android APK.
- [x] Habit check-ins, combined activity and weekly recap pictures committed.
- [x] Relative image embeds in both main README files.
- [x] Synthetic-data/build provenance and refresh instructions documented.
- [ ] Refresh pictures whenever future visible changes make them stale.

## Reproduction

Use a disposable read-only emulator clone and Intent-only synthetic records.
Run the ordinary habit create/check-in/correction and Progress/weekly flows.
Capture with adb exec-out screencap -p; save the unaltered PNGs under docs/images.
README HTML image widths control presentation without changing source pixels.
Record commands/results in PHASE_4.md and validate the local image links. Stop
that emulator when done. Never inspect or modify NO LEAN's installed storage.
