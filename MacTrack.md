# MacTrack for macOS

MacTrack is a menu bar utility for a MacBook’s built-in trackpad. The web demo in `index.html` is independent of the native app.

## Try it

Open MacTrack. In **Practice**, use one finger on the actual trackpad while the window is open. The dot shows contact position, the two meters show practice levels, and the center shows shortcut feedback. You can also click the illustrated corners and drag the meters in Practice.

Use **Allow Accessibility…** to enable MacTrack in System Settings. The pointer guard uses this permission to reduce unwanted clicks and cursor movement during a gesture. It filters mouse events during a recognized touch and briefly after a tap. A separate mouse used at that instant may also be affected. Without permission, ordinary pointer movement and tap-to-click can occur alongside gestures. Practice simulates MacTrack actions but does not disable normal macOS clicks.

Select **Live** to control the Mac. Close the window to keep Live running. Click the trackpad icon in the menu bar to reopen settings, pause, switch modes, or quit. The mode and your preferences are remembered. MacTrack does not install a login item.

| Gesture | Default action |
| --- | --- |
| Swipe up or down on the left edge | Increase or decrease built-in display brightness |
| Swipe up or down on the right edge | Increase or decrease default output volume |
| Tap the upper or lower half of either edge, outside the corners | Add or subtract five percentage points |
| Tap either top corner | Play or pause the current media player |
| Tap bottom left or bottom right | Previous or next track |

A swipe adjusts the current level relative to where your finger started. **Set by position** maps a tap directly to the level between the two corner zones. A high tap can set full volume. Live brightness has a 3% floor. The outer 8% of each side is active by default. The top and bottom 14.5% of each strip are corners. Start inside a zone, use a short light tap, and lift between gestures. A second finger, typing, long rests, and large sideways movements cancel recognition.

## Optional assignments

- **Mute microphone** toggles the default input device’s hardware mute property where supported. Check the microphone indicator in your meeting app. The meeting app can use a different device or keep its own mute state.
- **Mission Control** opens the macOS application.
- **Screenshot** sends Shift-Command-3. This requires Accessibility and the standard macOS keyboard shortcut.
- **Do Not Disturb** runs a local Apple shortcut named **MacTrack Focus**. In Shortcuts, create a shortcut with that name, add **Set Focus**, select **Do Not Disturb**, and change **Turn** to **Toggle**. Run it once in Shortcuts to check it.
- **Off** leaves that corner unassigned.

## Build and verify

Use the macOS Command Line Tools on macOS 14 or later. No package downloads are required.

```sh
./test.sh
./build.sh
build/MacTrack.app/Contents/MacOS/MacTrack --diagnose
open build/MacTrack.app
```

The diagnostic starts and stops the built-in sensor and checks control availability without changing levels or playing media. The build targets the current Mac architecture and is ad hoc signed. Quit the installed copy before replacing it. macOS may require Accessibility to be granted again after a rebuild.

MacTrack reads positions in memory and saves settings in local user defaults. It does not store touch histories or collect typed characters. The built-in trackpad, display brightness and playback integrations use private Apple frameworks that can change in macOS updates. External trackpads and displays are outside this build’s scope. Fixed-volume outputs and some microphones may lack a writable control.
