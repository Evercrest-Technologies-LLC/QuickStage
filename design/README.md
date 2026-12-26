# Evercrest Island design

A Mac app that turns the notch into a small island. This folder holds the mockup we are reviewing before any app code is written.

- `overview.png`: every state on one sheet.
- `screenshots/`: one picture per state, plus the glass over other wallpapers.
- `mockup.dc.html`: source of the clickable mockup. It needs its design canvas to run, so use the pictures to see it and this file for exact sizes, colors and copy.

## What Jeff has said

- He likes what Veylit does. He finds it cluttered, clunky and ugly.
- He liked the first mockup (400 wide), but wanted it "as space efficient as possible".
- He rejected a 480 wide, very flat strip: "make it narrower and taller but not so tall that it looks stupid".
- On the flat version before this one: "i like it but the UI is still off".
- Then, 2026-12-26: "it looks very apple premium because it is my macbook so give it the new Glass effect that apple does but within reason, it needs to look so much like an original apple thing". This replaces the flat, no-glass, Cormorant Garamond direction for this app.

- On the glass version: "love it! this is amazing!" He then asked for hover to open and leaving to close, battery and undo pages, a new icon order, and the same glass on alerts.

## Behavior

- Resting the pointer on the closed island for 90ms opens the last page. A quick pass does not.
- It closes 280ms after the pointer leaves, however it was opened. A drag on a slider holds it open until release.
- Switching to a shorter page does not count as leaving.
- Alerts are not closed by the pointer. They leave after 6 seconds, except an alarm.

## How the clipboard works

- Every ⌘C is added to the history with its time and the app it came from. The newest copy is what ⌘V pastes.
- Clicking an older item makes that the next paste. It does not add a new entry, change its time or move it in the list.
- The next ⌘C takes over. The older items stay in the list.
- "Ready to paste" at the top always shows what ⌘V will paste.
- Search covers the text, the kind (link, photo, file, color), the app, the time and the day.
- Pinned items stay at the top.
- For the app: skip anything a password manager marks as private, and keep the history on this Mac only.

## Features

Pages, in this order:

1. Playing: anything playing, not just music. Art, skip, scrub, volume
2. Clipboard: everything copied in the last day, with search, times and pins
3. Undo: reopen a closed app, bring back a moved or deleted file
4. Battery: Mac and AirPods rings, connect and disconnect
5. Settings

Alerts and the rest:

6. Alarms and live activities from iPhone
7. Screen glow when plugging in or running low
8. Privacy: hide titles while the screen is shared

No file shelf (Jeff: "just remove the shelf, i find it useless"), calendar, notes, focus timer, lock screen player, or sending to a PC or Android phone.

## Design rules

Apple's look first. The base is Apple's guidance on [materials](https://developer.apple.com/design/human-interface-guidelines/materials) and [adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass).

- **Black when closed, glass when open.** The closed island is solid black so it joins the camera. Pages and alerts are glass, black at the camera and clearing below it.
- **One glass surface.** Use the regular variant, never clear, because it holds text. Rows, search and the page bar are plain translucent fills on it, not more glass.
- **Text:** the system font (SF Pro on a Mac). White, with 80% white for secondary text. At least 4.5:1 over any wallpaper.
- **Color:** system green for on and charging, red for low battery, orange for alarms, yellow for pins. The waveform takes its color from the album art. Nothing else is colored.
- **Shape:** 25px outer corners with an 8px margin and a 17px page bar inside, so the curves nest. Capsule buttons.
- **Icons:** SF Symbols in the app. The mockup uses similar drawn icons, because SF Symbols are not licensed for web pages.
- **Motion:** 420ms, `cubic-bezier(.32,.72,0,1)`, no bounce. Respect Reduce Motion and Reduce Transparency.
- **Copy:** short and plain, sentence case. No em dashes.

From Jeff's own apps: one accent used sparingly, thin lines between rows, a soft fill for the selected item, few words.

## Current sizes

300 wide. Closed 256 x 34, playing 212 tall, clipboard up to 336, undo 130 to 256, battery 242, settings 218 to 282, alerts 316 x 82. The camera covers about 190 x 34 at the top center, so nothing can sit there.
