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

## Releasing

1. One time: `./scripts/make-update-key.sh`, then run the `gh secret set` command it prints. Commit `companion/update-public-key.txt`.
2. Bump `VERSION`, add a matching `## x.y.z` section to `CHANGELOG.md`, commit, then `git tag vx.y.z && git push origin vx.y.z`.

## Credits

DiaPlus is a fork of [TA3/daypatch](https://github.com/TA3/daypatch) (MIT). The original README is kept at [docs/UPSTREAM-README.md](docs/UPSTREAM-README.md).
To pull in upstream fixes: `git fetch upstream && git merge upstream/main`.
