# Quickstart: Site lists and timer pills

## Prerequisites

- `./tests/run.sh` passes. It prints `ok   timer parse`, which now includes the footer pick cases, and `ok   focus rules`.
- Build and relaunch patched Dia once (the same flow as 002). Check `health.json`: "Timer button" and "Lock-in button" pass.

## Timer footer (US1, US2)

1. **Idle**: the footer timer is a gray glyph. No orange anywhere.
2. **Start 10m, 3m and a stopwatch**: two stacked gray pills appear, `2:5x` above `0:0x`. There is no icon, and the pills don't touch the spaces bar (3 spaces).
3. **Hide the 3m timer** (eye in its panel row): the top pill becomes `9:5x`. Hide the stopwatch: a single centered pill remains.
4. **Hide all**: the plain glyph. Unhide one and relaunch Dia: the hidden/shown choices persist.
5. **Pause the 10m timer**: its pill disappears.
6. **Let a 1m timer end**: the done card and chime appear. The footer doesn't flash orange.
7. **Open the timer panel** with the window at the left screen edge: no bent arrow. Lock-in and downloads panels are arrowless too.
8. **The panel** has no "Show in sidebar" switch. No Now shelf ever appears above the footer.

## Lock button (US3)

9a. **Worst-case footer**: run a timer, a stopwatch *and* a lock-in together with 3 spaces. Neither the two timer pills (left) nor the lock capsule (right, grows inward) may touch the spaces bar.
9. **Start a 30-min lock-in on one tab**: the lock button is a compact crimson capsule `🔒 29:59`. Hold to end: it returns to the gray glyph.

## Site lists (US4–US6)

10. **Lock-in panel → Sites → New list**: name it "No socials" and paste `https://www.discord.com/channels/@me`. The chip reads `discord.com`. Type `hello` + ↩: the field shakes and nothing is added.
11. **Start a 5-min lock-in** with only "No socials" picked (no tabs). The session starts.
12. **New tab → `discord.com`**: within 0.5 s the tab goes blank and stays open, and the notice reads "discord.com is blocked · No socials".
13. **`ptb.discord.com`** is blocked. **`github.com`** loads. **A second window** blocks discord.com too.
14. **During the session**, the "No socials" row can't be edited or deleted.
15. **Session ends**: discord.com loads.
16. **Create "Deep work"** (Only allow: `github.com`) and switch **Always on**. The lock glyph shows a crimson dot. `github.com` loads, `news.ycombinator.com` is turned away, and Dia's new-tab page loads.
17. **Relaunch Dia**: Deep work is still on and enforced. Switch it off: the dot disappears, and HN loads.
