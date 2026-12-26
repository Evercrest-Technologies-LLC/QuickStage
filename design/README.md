# Design

The rules the app is held to. Apple's look comes first, following Apple's guidance on [materials](https://developer.apple.com/design/human-interface-guidelines/materials) and [adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass).

## Behavior

- Resting the pointer on the closed island for 90ms opens the last page. A quick pass does not.
- It closes 280ms after the pointer leaves, however it was opened. A drag on a slider holds it open until release.
- Switching to a shorter page does not count as leaving.
- In full screen it is hidden, and reaching the very top of the screen brings it out. A setting keeps it there instead. Only an alarm comes out by itself.
- Alerts leave by themselves: 2.6 seconds for a copy, 6 for the rest. An alarm stays until it is answered.
- Copying shows an alert that fits what was copied. It never opens the Clipboard page.
- Clicking an older copy makes it the next paste. It adds no new entry and keeps its time and place in the list. The next copy takes over.

## Look

- **Black when closed, glass when open.** The closed island is solid black so it joins the camera. Pages and alerts are glass, black at the camera and clearing below it.
- **One glass surface.** The regular variant, never clear, because it holds text. Rows, search and the page bar are plain translucent fills on it, not more glass.
- **Text:** the system font. White, with 82% white for secondary text, and at least 4.5:1 over any wallpaper.
- **Color:** green for on and charging, red for low battery, orange for alarms, yellow for pins. The waveform takes its color from the album art. Nothing else is colored.
- **Shape:** 25pt outer corners with an 8pt margin and a 17pt page bar inside, so the curves nest. Capsule buttons.
- **Icons:** SF Symbols.
- **Motion:** 420ms, no bounce. Respects Reduce Motion and Reduce Transparency.
- **Size:** about 300 wide and only as tall as its content. Nothing sits under the camera.
- **Words:** short and plain, sentence case.
