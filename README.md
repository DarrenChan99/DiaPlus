# DiaPlus

A menu bar app that patches [Dia](https://www.diabrowser.com) into **Dia+**: an Arc-style command bar, sidebar URL bar, extra shortcuts, privacy and performance switches, plus a DiaPlus pane in Dia's Settings.

DiaPlus re-patches Dia automatically after Dia updates itself. It also updates itself from this repo's signed GitHub releases.

Unofficial. Not affiliated with The Browser Company.

## Install

> The latest release can lag behind `main`. For the newest features, build from source ([On a new Mac](#on-a-new-mac-steps-an-agent-can-follow)).

Download `DiaPlus.zip` from [Releases](https://github.com/DarrenChan99/DiaPlus/releases), unzip it, move `DiaPlus.app` to Applications and open it. If the build isn't notarized, right-click it and choose Open the first time. Then click **Patch**. **Restore Original Dia** undoes the patch at any time.

## Build from source

```sh
./tests/run.sh               # compile + checks
./companion/build.sh --launch   # builds ~/Applications/DiaPlus.app and starts it
~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --status
```

### On a new Mac (steps an agent can follow)

Prerequisites (Apple silicon only):

- Dia installed in `/Applications/Dia.app` and opened once.
- Command line tools: `xcode-select -p` prints a path, or run `xcode-select --install`.
- Optional, for AI Tabs: macOS 26+ and full Xcode in `/Applications/Xcode.app` (for its `metal` compiler). Check with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun -sdk macosx metal --version`. If it says the Metal toolchain is missing (Xcode 26+), run `xcodebuild -downloadComponent MetalToolchain` with that same `DEVELOPER_DIR`. A fresh Xcode may also need `sudo xcodebuild -license accept` (a person has to type the password). Without a working `metal`, the build prints `warning: AI helper failed to build` and skips AI Tabs; everything else works.

```sh
git clone https://github.com/DarrenChan99/DiaPlus.git ~/DiaPlus && cd ~/DiaPlus
./tests/run.sh                                         # must end with all checks passing
./companion/build.sh --launch                          # installs ~/Applications/DiaPlus.app (first run: 15-20 min, see below)
ls ~/Applications/DiaPlus.app/Contents/Helpers/diaplus-agent   # present = AI Tabs built
osascript -e 'quit app "Dia"'; while pgrep -xq Dia; do sleep 1; done   # patching needs Dia fully closed
~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --patch
~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --status   # expect "state: upToDate"
open -a Dia
```

The first `build.sh` compiles MLX for the AI helper and takes 15–20 minutes, so agents should run it in the background or with a long timeout. Later builds take seconds.

If `--patch` reports that macOS blocked it, allow the app it names in System Settings › Privacy & Security › App Management (macOS may credit the terminal rather than DiaPlus; a person has to click this). Or click **Patch** in the DiaPlus window instead. The AI model (a few GB) downloads on first use. Settings made in the DiaPlus pane don't carry over; set them again in Dia's Settings. To cut releases from that Mac too, copy `~/.config/diaplus/update-private-key` across privately (never commit it); see [docs/RELEASE.md](docs/RELEASE.md).

## Releasing

1. One time: `./scripts/make-update-key.sh`, then run the `gh secret set` command it prints. Commit `companion/update-public-key.txt`.
2. Bump `VERSION`, add a matching `## x.y.z` section to `CHANGELOG.md`, commit, then `git tag vx.y.z && git push origin vx.y.z`.

## Credits

DiaPlus is a fork of [TA3/daypatch](https://github.com/TA3/daypatch) (MIT). The original README is kept at [docs/UPSTREAM-README.md](docs/UPSTREAM-README.md).
To pull in upstream fixes: `git fetch upstream && git merge upstream/main`.
