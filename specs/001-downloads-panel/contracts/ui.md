# UI contract: downloads button and panel

Reference visual: `design/ideas/downloads-panel.png`.

## Button (`TweakDownloadsButton`)

- **Frame**: fills `TabSurface.DownloadsButtonView` bounds. Visible exactly when Dia's view is.
- **Glyph**: SF Symbol `arrow.down.circle`, 13 pt, medium, `secondaryLabelColor`. Hover makes it `labelColor` and adds a 6 pt rounded fill at 8% white. Press scales it to 0.94 for 100 ms.
- **Ring**: shown when `activeCount > 0`. A 2 pt stroke around the glyph, `controlAccentColor`, with the track at 15%.
  - Progress = Σreceived / Σtotal across active rows, animated with a critically damped spring (response 0.3 s).
  - Unknown total: a rotating 25% arc. Under Reduce Motion it pulses opacity instead.
- **Completion**: the glyph tints accent for 1.2 s, then cross-fades back.
- **Accessibility**: role button, label "Downloads". The value reads "2 downloading, 40%" when active.
- **Action**: click or ↩ opens the panel. A second click closes it.

## Panel (`NSPopover`, behavior `.transient`)

- **Anchor**: the button's bounds, preferred edge = away from the sidebar edge (the arrow points at the button).
- **Size**: 340 pt wide. Height = min(rows × 48 + header 36 + footer 36, 420); scrolls past that.
- **Header**: "Downloads", 13 pt semibold, 16 pt leading inset.
- **Row** (48 pt, 8 pt horizontal inset, 6 pt continuous-corner highlight):
  - Finder icon 32 pt · name 13 pt medium, middle-truncated · status 11 pt `secondaryLabelColor` (see `data-model.md` display states).
  - Hover/selected: 8% fill, plus a trailing `magnifyingglass` reveal button (20 pt hit area, tooltip "Show in Finder").
  - Click opens with `NSWorkspace openURL:`. The reveal button calls `activateFileViewerSelectingURLs:`.
  - Drag (after a 4 pt threshold): an `NSDraggingSession` with the file URL. Copy outside the app, none inside.
- **Empty**: "No downloads yet", centered, secondary.
- **Footer** (hairline above): "Downloads folder" (left) · "Show all" (right), both plain 12 pt buttons in accent color.
- **Keyboard**: ↑/↓ select, ↩ opens, ⌘↩ reveals, Esc closes.
- **Motion**: the system popover appearance. Row insert/remove cross-fades over 150 ms. Nothing slides.

## Dia hooks (behavioral contract)

| Hook | Effect when feature active |
|---|---|
| `TabSurface.DownloadsButtonView -layout` | ensure our button exists at bounds; hide Dia's subviews |
| `DownloadsButton.DownloadsMenuPopover -showRelativeToRect:ofView:preferredEdge:` | don't show; open the DiaPlus panel for that window instead |
| `DownloadsButton.…ClickjackingProtectionOverlay -hitTest:` (if found) | return `nil` |
| class missing | no-op. `health.json` reports `"Downloads panel": false` |
