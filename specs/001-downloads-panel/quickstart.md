# Quickstart: validate the downloads panel

## Build and deploy

```sh
./tests/run.sh                                   # must pass (compile -Wall -Werror + checks)
./companion/build.sh --launch
osascript -e 'quit app "Dia"'; while pgrep -xq Dia; do sleep 1; done
~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --patch
open -a Dia
grep -A20 '"checks"' ~/Library/Application\ Support/diaplus/health.json | grep "Downloads panel"   # expect true (1)
```

## Scenarios

| # | Do | Expect | Covers |
|---|---|---|---|
| Q1 | Look where Dia's downloads button was | The DiaPlus glyph is in exactly that spot. Dia's glyph is gone | FR-001, US2 |
| Q2 | Click it | The popover attaches to the button and lists recent downloads newest first, with icon, name and size · age | FR-003/004 |
| Q3 | Click a row; click its magnifier | The file opens; Finder reveals it | FR-005 |
| Q4 | Download a file over 100 MB | The ring appears within ~1 s and fills smoothly. The row shows "x of y MB". Dia's own popover never appears | FR-002/006, SC-002/004 |
| Q5 | Drag a finished row to the Desktop, then click a tab, the URL bar and a link | The file lands. All three clicks work | US1, SC-001 |
| Q6 | Repeat Q5 ten times, including Esc-cancelled drags | Clicks still work every time | SC-001 |
| Q7 | Delete a downloaded file in Finder, reopen the panel | Its row is dimmed and reads "Moved or deleted" | edge case |
| Q8 | Use ↑/↓, ↩, ⌘↩, Esc | Select, open, reveal, close | FR-008 |
| Q9 | Turn on System Settings › Accessibility › Reduce motion, then start a download of unknown size | Opacity pulse, no spin | contracts/ui.md |

## Fallback check

If `health.json` shows `"Downloads panel": false` after a Dia update, Dia's own button must still be there and work. DiaPlus does nothing.
