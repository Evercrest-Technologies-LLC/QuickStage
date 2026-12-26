# QuickStage

Turns the notch on your Mac into a small glass island. Rest the pointer on it to open it, and move away to close it.

![The Playing, Clipboard and Battery pages](docs/pages.png)

## Install

Paste this into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/Evercrest-Technologies-LLC/Evercrest-Island/main/install.sh | bash
```

It downloads the newest release, puts QuickStage in Applications and opens it. Run it again any time to update. You can [read the script](install.sh) first.

It needs macOS 14 or later, on Apple silicon or Intel. The Liquid Glass look needs macOS 26; older versions get the standard blur. Macs without a notch get a small island in the same place.

## What it does

- **Playing:** controls for whatever is playing, in any app or browser tab.
- **Clipboard:** everything you copied in the last day, with times, search and pins. Click an older copy and it is what ⌘V pastes next.
- **Undo:** reopen an app you quit, or put back a file you moved, renamed or trashed in Finder.
- **Battery:** your Mac, your AirPods and other Bluetooth devices, with connect and disconnect.
- **Alerts:** a brief look at what you copied, plus charging, low battery, AirPods, and files and apps you can bring back.

Right-click the island for updates and to quit.

## Privacy

Everything stays on your Mac. There is no account and no tracking. The only connection QuickStage makes is to GitHub, to look for updates, and you can turn that off.

- Copies that a password manager marks as private are never kept. Neither is anything copied while a password manager is in front.
- History is deleted after 24 hours, or 7 days if you choose. You can lock it with Touch ID. It is stored in your account's Library folder and is not separately encrypted.
- Titles and copies hide themselves while you share your screen.

## Permissions

macOS asks for these when they are needed. QuickStage works without them.

| Permission | What it is for |
| --- | --- |
| Bluetooth | AirPods battery and connecting |
| Finder | Taking a file back out of the Trash |
| Accessibility | iPhone alarms and activities, off until you turn it on |

## Good to know

- QuickStage is not notarized by Apple. The Terminal command works as is, but if you download the zip in a browser, macOS blocks the first launch until you allow it in System Settings, under Privacy & Security.
- After an update, macOS may ask for a permission again.
- iPhone activities are read from the Mac's menu bar, because Apple offers no other way. They only appear if macOS shows them there, and an iPhone alarm cannot be stopped from the Mac.
- Reading what is playing, AirPods levels and screen sharing uses parts of macOS that Apple does not document, so a macOS update can break them.

## Remove it

Quit it from the right-click menu, then drag QuickStage from Applications to the Trash. Its history is in `~/Library/Application Support/QuickStage`.

## Build it

With Xcode 26 and cmake:

```bash
scripts/build.sh
swift test
```

## License

[MIT](LICENSE). Parts are adapted from [Veylit](https://github.com/code-savan/veylit), and it bundles [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter). See [THIRD-PARTY.md](THIRD-PARTY.md).
