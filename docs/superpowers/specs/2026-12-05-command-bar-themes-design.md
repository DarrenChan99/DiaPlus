# Command bar: per-space accuracy, themes, and ideas mockups

Branch `feat/local-agent-tabs`, 2026-12-05.

## 1. The bar follows the focused space

**Problem:**
- `profileDir()` read Chromium's `Local State` → `profile.last_used`. That field records which profile last opened a window, not which space is focused, and Chromium writes it lazily.
- So after a space switch, the ⌘T bar showed the wrong space's bookmarks bar, search engine, history and favicons until Dia rewrote the file.
- Every ⌘T also re-parsed `Bookmarks` and `Preferences`.

**Fix:**
- `TweakProfileDirFor(window)` reads the space's name through the scripting window (`TweakScriptWindowFor(w).activeProfile.name`) and maps it to a folder through `Local State` → `profile.info_cache[dir].name`.
- If that fails, it falls back to `last_used`, then to `Default`.
- `Local State` is cached by its modification time.
- Two spaces with the same name resolve to the first match (marked `ponytail:`).
- `prepareForWindow:` stores the folder (an atomic `profileDir` property, also read on the history queue). Bookmarks, the search engine, History, Favicons and site-icon learning all read it.
- Each profile's parsed bookmarks and search template are cached, keyed by the modification times of `Bookmarks` and `Preferences`. Switching spaces and reopening the bar are then cache hits, and edits show on the next ⌘T.
- The 15-minute site-icon timer keeps using `last_used`.

**Out of scope:** re-rendering the open bar on a space switch. The bar closes when it loses key focus, so that case doesn't come up.

## 2. Themes

- **Setting:** `daypatch.commandBarTheme` (`TweakCommandBarTheme`: Classic 0, Liquid Glass 1, Solid 2, Dia Warm 3; default Classic).
- **What a theme can change:** colors, material and corners only, never layout.
- **Look values:** `TweakBarLookFor(theme, dark)` (`Common.m`) returns a `TweakBarLook`: material, fill, selection, text on the selection, hover, tile, symbol on a tile, subtle tile, chip, border and radius. The results view, bookmark strip and tint view read it at draw time.
- **Panel:** every subview lives in one container. `applyTheme` (run on each open) puts that container in:
  - an `NSVisualEffectView` for Classic and Dia Warm;
  - an `NSGlassEffectView` for Liquid Glass (looked up with `NSClassFromString`; Classic below macOS 26);
  - nothing for Solid, where the container itself is the content view.
- **Settings:** a "Command bar theme" popup under "Command bar", enabled only for the DiaPlus style. Liquid Glass is listed only when it's available.
- **Review images:** `design/themes/*.png`, from `tools/screenshots/shots.m` `themes()`.

## 3. Ideas

`design/IDEAS.md` rates each idea for feasibility and links its mockup in `design/ideas/`:
- the command bar mockups come from `shots.m` `ideas()`;
- the sidebar mockup comes from `tools/mockups/ideas.swift`.
