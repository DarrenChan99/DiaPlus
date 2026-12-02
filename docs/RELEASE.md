# Releasing DiaPlus

Copy and paste each block into Terminal. Run them in order.

## 1. Publish v0.1.0 (first time only)

```sh
cd ~/DiaPlus

# Upload the update-signing key as a GitHub secret (the release workflow signs DiaPlus.zip with it)
gh secret set DIAPLUS_UPDATE_PRIVATE_KEY --repo DarrenChan99/DiaPlus < ~/.config/diaplus/update-private-key

# Push the code, then push ONLY the v0.1.0 tag
git push -u origin main
git tag v0.1.0
git push origin v0.1.0
```

> ⚠️ Never run `git push --tags`. The repo has old `v0.10.x`–`v0.12.x` tags from upstream daypatch, and pushing them would publish fake DiaPlus releases.

Watch the release build (takes a few minutes):

```sh
gh run watch --repo DarrenChan99/DiaPlus $(gh run list --repo DarrenChan99/DiaPlus --workflow release.yml --limit 1 --json databaseId -q '.[0].databaseId')
```

Check the release has both files, `DiaPlus.zip` and `DiaPlus.zip.sig`:

```sh
gh release view v0.1.0 --repo DarrenChan99/DiaPlus
```

## 2. Patch your Dia

Open the DiaPlus window and click **Patch**. Or run it from Terminal:

```sh
~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --patch
~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --status
```

Then open Dia+ and check that the **DiaPlus** pane appears in Settings and that ⌘T opens the command bar.

To turn automatic re-patching after Dia updates back on (it was paused during setup), either toggle **Patch automatically** in the DiaPlus window, or:

```sh
osascript -e 'quit app "DiaPlus"'
defaults write io.github.darrenchan99.diaplus autoRepatch -bool true
open ~/Applications/DiaPlus.app
```

To undo the patch:

```sh
~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --restore
```

## 3. Every later release (e.g. 0.1.1)

1. Set the new version and add a changelog section. The release fails if `VERSION`, the tag and the `## x.y.z` heading in `CHANGELOG.md` don't all match.

```sh
cd ~/DiaPlus
echo 0.1.1 > VERSION
```

2. Open `CHANGELOG.md` and add a section like this above `## 0.1.0`:

```md
## 0.1.1

- What changed.
```

3. Test, commit, tag and push:

```sh
./tests/run.sh
git commit -am "Release 0.1.1"
git push
git tag v0.1.1
git push origin v0.1.1
```

4. Once the release run is green, the installed DiaPlus shows **Update DiaPlus to 0.1.1** in its menu (it checks once a day; click **Check** in the DiaPlus window to check sooner).

## Backups

Back up `~/.config/diaplus/update-private-key` somewhere safe, such as a password manager. If you lose it, installed copies of DiaPlus can't verify any new release, and you'd have to reinstall them by hand with a new key.

## Pulling upstream daypatch fixes

```sh
git fetch upstream --no-tags
git merge upstream/main
./tests/run.sh
```
