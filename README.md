# MacTrack

Control brightness, volume, and playback from the edges and corners of your MacBook trackpad. Try gestures in Practice mode, then switch to Live to control your Mac.

[Interactive demo](https://mactrack-mac.vercel.app/) · [Download the free DMG](https://mactrack-mac.vercel.app/MacTrack.dmg) · [Gesture and setup guide](MacTrack.md)

The downloadable preview requires an Apple silicon MacBook running macOS 14 or later. It is ad hoc signed and has no Apple notarization, so macOS may block it from opening.

## Build locally

With the macOS Command Line Tools installed, run the following from the repository root.

```sh
./test.sh
./build.sh
open build/MacTrack.app
```

See the [guide](MacTrack.md) for permissions, compatibility, and diagnostics.

## Website

Open [website/index.html](website/index.html) locally to try the public page. The standalone [gesture playground](index.html) works offline. On Apple silicon, run `./package-website.sh` to test the app and regenerate the DMG and checksum in `website/`.
