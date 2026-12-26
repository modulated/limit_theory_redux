# Versions and releases

The game's version is `version` under `[workspace.package]` in `Cargo.toml`.
Every build names itself from it, and only the workflows below change it.

## Bump the version

Actions > **Bump Patch Version** (0.7.1 to 0.7.2) or **Bump Minor Version**
(0.7.1 to 0.8.0) > Run workflow, on `main`.

It runs `tools/ci/bump_version.py` (`Cargo.toml` and the workspace crates in
`Cargo.lock`) on a `version/v<new>` branch and opens a pull request. Merging
that pull request is what changes the version.

- Needs Settings > Actions > General > Workflow permissions > **Allow GitHub
  Actions to create and approve pull requests**.
- GitHub starts no workflows for a pull request that a workflow opened, so its
  checks do not run by themselves. The change is the version number alone.

## Release

Actions > **Release** > Run workflow, on `main`:

| Choice | What it publishes |
| --- | --- |
| `nightly` (default) | an unsigned prerelease `<version>-<sha>` that replaces the `latest` release |
| `signed` | release `v<version>`: archives, `SHA256SUMS`, Minisign signatures and build provenance. The workflow creates the tag on the commit it built, and refuses a version whose tag already exists |

Pushing a tag `v<version>` does the same as `signed`. A tag that is not the
version in `Cargo.toml` (or a pre-release of it, such as `v0.8.0-rc.1` for
0.8.0) is refused.

The usual round: **Bump Patch Version**, then merge its pull request, then
**Release** with `signed`.

### Platform artifacts

Each release builds and publishes archives for Windows (`meridian-windows.zip`),
Linux (`meridian-linux.zip`), and macOS (`meridian-macos.zip`).

- **Windows and Linux** have the game at the top of the archive: `meridian`
  (`.exe`) and its library, the `res`, `script` and `engine` folders it reads,
  and `licenses`. `tools/ci/stage_release.sh` assembles it. Local builds still go
  to `bin/`.
- **Collision shapes** (`res/shapes`, Windows and Linux): made by the start-up test
  of the release build (`MERIDIAN_SHAPES_DIR`), so a player's first new game
  doesn't work them out. On macOS, and after a hull is changed locally, the game
  makes them once itself and keeps them in the user's cache folder.
- **Left out on every platform:** documents, tests, testbeds, editor type
  annotations and other developer files (`copy_game_files` in `utils.sh`).
- **No console on Windows** (`./build.sh --no-console`): the log is in `log/`
  and crash reports in `crash/`, beside the game. Local builds keep the console.
- **macOS (`meridian-macos.zip`)** contains an ad-hoc signed universal
  `Meridian.app` bundle combining both Apple Silicon (`aarch64-apple-darwin`)
  and Intel (`x86_64-apple-darwin`) Mach-O slices via `lipo` (targeting macOS
  11.0 or later), with `licenses` both beside `Meridian.app` and inside
  `Meridian.app/Contents/Resources/licenses/`. Both `meridian` and
  `libphx.dylib` are universalized.

## The signing key

Signed releases are signed with [Minisign](https://jedisct1.github.io/minisign/).
The private key lives in the `game-release-signing` environment as the secret
`GAME_SIGNING_PRIVATE_KEY`. A signed run without it fails; it never publishes
unsigned.

To make a key (once), on your own machine:

```sh
minisign -G -W -p meridian.pub -s meridian.key
```

`-W` leaves the key without a password: the workflow signs with no one there to
type one. Keep `meridian.key` private and somewhere safe. Anyone who has it can
sign releases as you.

To store it: Settings > Environments > New environment, named
`game-release-signing`. Under Environment secrets, add a secret named
`GAME_SIGNING_PRIVATE_KEY`, and paste the whole of `meridian.key` (both lines)
as its value. To make every signed release wait for your approval, add yourself
under Required reviewers there.

`meridian.pub` is public: publish it, for example in the repository or on the
release page, so players can check a download with
`minisign -Vm <archive>.zip -p meridian.pub`.
