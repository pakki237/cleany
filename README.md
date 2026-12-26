# Cleany

A free Mac app and menu bar widget that shows what's filling up your storage and clears out the junk.
Clean every cache in one click, or pick what goes. Anything that's in use stays locked.

## Install

**[Download Cleany for Mac](https://github.com/pakki237/cleany/releases/latest/download/Cleany.dmg)**

You need a Mac with an Apple chip (M1 or newer) and macOS 14 or later.

1. Open the DMG and drag Cleany onto the Applications folder.
2. Open Cleany from Applications. macOS will block it the first time, because the app isn't registered with Apple yet.
3. To allow it, go to System Settings > Privacy & Security and click **Open Anyway**.

New to Cleany? Choose **Move to Trash** the first time you clean, so you can put anything back.

## Build it yourself

- Build: `./Scripts/build-app.sh`, then open `build/Cleany.app`
- Make a DMG: `./Scripts/make-dmg.sh`
- Test: `swift test` (uses throwaway folders, never your real files)
- Try it on fake files: `./Scripts/build-app.sh debug`, then
  `open --env CLEANY_HOME=/path/to/fake/home build/Cleany.app`

`Sources/CleanyCore` finds and removes files. `Sources/Cleany` is the interface.
Every place Cleany may touch is listed in `Sources/CleanyCore/JunkLocation.swift`.
