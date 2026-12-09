# Design review

Images to review before they ship. Render them again after changing the bar:

```sh
clang -fobjc-arc -framework AppKit -framework QuartzCore -framework CoreImage -lsqlite3 \
  tools/screenshots/shots.m $(ls src/*.m | grep -v DayPatch.m) -o build/shots && build/shots design
swift tools/mockups/ideas.swift design/ideas
rm design/commandbar.png design/settings.png   # README shots; not part of this review
```

## Command bar themes (`themes/`)

Pick one in **Settings → URL bar → Command bar theme**. It's enabled when the command bar is "DiaPlus (Arc-style)" and applies the next time the bar opens. A theme changes colors, material and corners only, never sizes or layout.

| Theme | Material | Corner | Selection |
|---|---|---|---|
| Classic | Blur behind a near-opaque fill (the bar as it shipped) | 16 | Soft gray |
| Liquid Glass | `NSGlassEffectView` with a 38% fill so text stays readable on white pages. macOS 26+; falls back to Classic | 22 | Translucent white pill |
| Solid | None: opaque `#1C1C1E` or `#FFFFFF`, hairline border | 12 | Soft gray |
| Dia Warm | Blur behind a warm near-black or cream fill | 16 | Amber `#F5B53D` with dark text |

Each theme comes in `-dark` and `-light` versions, drawn over a sample page. `settings.png` shows the new Settings row.

**Caveat:** offscreen rendering can't capture real vibrancy or Liquid Glass. The page under the bar is blurred with `CIGaussianBlur` instead: a heavy blur for the vibrancy themes, a light one with a top-edge highlight for glass. The real glass refracts and shifts with what's behind it, so check it live over a white page and a dark page.

## Ideas (`ideas/`)

Mockups for [IDEAS.md](IDEAS.md). The command bar ones use the real results view.
