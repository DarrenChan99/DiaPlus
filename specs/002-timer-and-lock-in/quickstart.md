# Quickstart: validate timer and lock-in

## Build and install (Dia stays open until the last step)

```bash
bash tests/run.sh                 # -Werror build + timer_parse asserts
bash companion/build.sh           # bundles the dylib into DiaPlus.app
# then: quit Dia, ~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --patch, open Dia
cat ~/Library/Application\ Support/diaplus/health.json   # "Timer button": true, "Lock-in button": true
```

## Timer
1. **Buttons:** with nothing running, the footer shows a gray timer glyph (left) and a gray lock (right). There's no shelf and no color.
2. **Countdown:** click the timer and type `tea 4m`. The field reads "Tea · 4 min". Press ↩ and a row shows "4:00 … Tea · 4 min · ends h:mm".
3. **Clock times:** type `4pm` (before 4 PM) and the field reads "Today, 4:00 PM". `4pm tmrw` reads "Tomorrow, 4:00 PM". `9am` after 9 AM reads "9:00 AM has passed · ↩ for tomorrow".
4. **Shelf:** start a 1-minute timer. The shelf appears above the footer with an orange ring.
   - Turning "Show in sidebar" off collapses the shelf, and the button becomes a gray `0:42` capsule.
5. **Done:** at 0:00 a card rises ("Tea", "Started …", ↻, ✕) with one chime and the button pulses. Focus stays in the page.
   - Ignored, it chimes once more at +1 min.
6. **Persistence:** relaunch Dia mid-countdown and the remaining time is correct (±1 s).
7. **Chips:** after a few timers, the chips show your most-used lengths.

## Lock-in
1. **Start:** click the lock and lock a group plus one pinned tab (Slack/Gmail), bell off for Gmail. Pick 30m and press "Lock in · 30 min".
   - The group's tabs move into a collapsed "Locked" group.
   - The pinned tile goes gray.
   - The shelf shows a crimson row, and the lock button is tinted.
2. **Blocked click:** click the gray pinned tile. The tile shakes, a small lock spits off, and the URL pill reads "Gmail is locked · 29 min". The page doesn't change.
3. **Blocked group tab:** expand "Locked" and click a tab inside. Same result.
4. **Keyboard:** press ⌃Tab onto a locked tab, or pick it in the ⌘T bar. It snaps back to the previous tab and shows the notice.
5. **Extend and end:** "+10 min" extends. Hold "Hold to end early" for less than 5 s and it drains back; hold 5 s and the session ends.
   - Tabs return to their original groups and order, and the tile regains color.
6. **Crash safety:** start a session, quit Dia and relaunch. The session resumes with the same end time.
7. **Fallback trigger:** if steps 2–4 still fail after two debug rounds, switch to the redirect-to-blocked-page fallback (plan.md).
