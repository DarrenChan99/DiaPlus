# DiaPlus

A menu bar app that patches [Dia](https://www.diabrowser.com) into **Dia+**: an Arc-style command bar, sidebar URL bar, extra shortcuts, privacy and performance switches, plus a DiaPlus pane in Dia's Settings.

DiaPlus re-patches Dia automatically after Dia updates itself. It also updates itself from this repo's signed GitHub releases.

Unofficial. Not affiliated with The Browser Company.

## Install

Download `DiaPlus.zip` from [Releases](https://github.com/DarrenChan99/DiaPlus/releases), unzip it, move `DiaPlus.app` to Applications and open it. If the build isn't notarized, right-click it and choose Open the first time. Then click **Patch**. **Restore Original Dia** undoes the patch at any time.

## Build from source

```sh
./tests/run.sh               # compile + checks
./companion/build.sh --launch   # builds ~/Applications/DiaPlus.app and starts it
~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --status
```

### On a new Mac

Needs Dia in `/Applications`, Xcode command line tools, and (for the on-device AI helper) macOS 26 + full Xcode for its `metal` compiler. Without those, the app still builds, just without AI Tabs.

```sh
git clone https://github.com/DarrenChan99/DiaPlus.git ~/DiaPlus && cd ~/DiaPlus
./companion/build.sh --launch
~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --patch
```

The AI model (a few GB) downloads on first use. To cut releases from that Mac too, copy `~/.config/diaplus/update-private-key` across privately (never commit it); see [docs/RELEASE.md](docs/RELEASE.md).

## Releasing

1. One time: `./scripts/make-update-key.sh`, then run the `gh secret set` command it prints. Commit `companion/update-public-key.txt`.
2. Bump `VERSION`, add a matching `## x.y.z` section to `CHANGELOG.md`, commit, then `git tag vx.y.z && git push origin vx.y.z`.

## Credits

DiaPlus is a fork of [TA3/daypatch](https://github.com/TA3/daypatch) (MIT). The original README is kept at [docs/UPSTREAM-README.md](docs/UPSTREAM-README.md).
To pull in upstream fixes: `git fetch upstream && git merge upstream/main`.
