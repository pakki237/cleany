# Cleany

A Mac app and menu bar widget that shows junk files and removes the ones you choose.

- Build: `./Scripts/build-app.sh`, then open `build/Cleany.app`
- Make a DMG: `./Scripts/make-dmg.sh`
- Test: `swift test` (uses throwaway folders, never your real files)
- Try it on fake files: `./Scripts/build-app.sh debug`, then
  `open --env CLEANY_HOME=/path/to/fake/home build/Cleany.app`

`Sources/CleanyCore` finds and removes files. `Sources/Cleany` is the interface.
Every place Cleany may touch is listed in `Sources/CleanyCore/JunkLocation.swift`.
