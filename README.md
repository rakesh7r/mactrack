# MacTrack

Control brightness, volume, and playback from the edges and corners of your MacBook trackpad. Try gestures in Practice mode, then switch to Live to control your Mac.

[Interactive demo](https://mactrack-mac.pages.dev/) · [Download the free DMG](https://mactrack-mac.pages.dev/MacTrack.dmg) · [Gesture and setup guide](MacTrack.md)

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

The [X post gate](website/index.html) remembers the matching post in local storage and sends returning visitors to the [MacTrack homepage](website/home.html) at `/home`. The homepage and DMG remain publicly accessible. The standalone [gesture playground](index.html) works offline. On Apple silicon, run `./package-website.sh` to test the app and regenerate the DMG and checksum in `website/`.

Cloudflare Pages serves the `website/` directory from the `main` branch. The DMG and checksum are committed together so the static site can serve the release without a macOS build on Cloudflare.
