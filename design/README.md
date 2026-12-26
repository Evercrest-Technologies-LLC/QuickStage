# Evercrest Island design

A Mac app that turns the notch into a small island. This folder holds the mockup we are reviewing before any app code is written.

- `overview.png`: every state on one sheet.
- `screenshots/`: one picture per state. The page was scrolled in a few, so up to 12px is missing at the top.
- `mockup.dc.html`: source of the clickable mockup. It needs its design canvas to run, so use the pictures to see it and this file for exact sizes, colors and copy.

## What Jeff has said

- He likes what Veylit does. He finds it cluttered, clunky and ugly.
- He liked the first mockup (400 wide), but wanted it "as space efficient as possible".
- He rejected a 480 wide, very flat strip: "make it narrower and taller but not so tall that it looks stupid".
- On the current version: "i like it but the UI is still off". He wants it closer to his design preferences.

## Features

1. Now playing: album art, skip, scrub, volume
2. Clipboard history: search, pin, paste
3. File shelf: park files while switching windows
4. AirPods and Mac battery
5. Undo: reopen a closed app, bring back a moved or deleted file
6. Alarms and live activities from iPhone
7. Screen glow when plugging in or running low
8. Privacy: hide titles while the screen is shared
9. Settings

No calendar, notes, focus timer, lock screen player, or sending to a PC or Android phone.

## Jeff's design rules

From his own UI system, which was written for websites and apps. Goal: work that looks hand-made by a designer, not AI-generated.

- **Type:** Cormorant Garamond for headings (500 or 600), Instrument Sans for body. If something looks off, fix spacing, widths, alignment and line breaks first. Do not shrink headings or swap fonts as a first move.
- **Color:** warm off-white `#faf8f5`, alt `#f1ede6`, ink `#1c1a17`, muted `#5c574f`, line `#ddd6cb`. On dark: text `#faf8f5`, muted `#c4bdb2`, line `rgba(250,248,245,.22)`. One accent. Evercrest navy is `#1c405f`; on dark the mockup uses `#a9cdea`. Text contrast at least 4.5:1.
- **Spacing scale:** 4, 8, 12, 16, 24, 32.
- **Corners:** 4 badges, 6 tags and switches, 8 buttons and inputs, 12 dialogs. No pills.
- **Lines:** 1px hairlines carry structure. No card shadows.
- **Flat:** no gradients, glass, blur or textures. The screen glow is a feature Jeff picked, so it is the one exception.
- **Motion:** 150ms color changes, 240ms fades, `cubic-bezier(.2,.7,.2,1)`. No bounce.
- **Icons:** Lucide, 2px stroke, only where they do a job. No emoji.
- **Copy:** plain and specific. Title Case on buttons, sentence case elsewhere. No em dashes.

## Current sizes

300 wide. Closed 246 x 34, music 172 tall, shelf 130, clipboard 218, settings 182 to 238, alerts 34 or 76. The camera covers about 190 x 34 at the top center, so nothing can sit there.
