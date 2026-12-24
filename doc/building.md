# Building and Running Meridian

This guide covers toolchain prerequisites, build scripts, and launcher commands for running Meridian locally. For repository conventions, local CI, lint, formatting, and Git hook commands, see [AGENTS.md](../AGENTS.md).

## Prerequisites

### Rust toolchain

The repository pins its toolchain in [`rust-toolchain.toml`](../rust-toolchain.toml):

- **Channel:** `stable`
- **Components:** `rustfmt`, `rust-src`

Install Rust via [rustup](https://rustup.rs/); `rustup` automatically selects the `stable` channel and required components from `rust-toolchain.toml` when you run Cargo in the repository.

### Platform dependencies

- **Linux (Debian / Ubuntu):** C toolchain and the ALSA and udev development libraries (matching `.github/actions/setup-linux-deps/action.yml`):
  ```bash
  sudo apt-get install -y build-essential libasound2-dev libudev-dev
  ```
- **macOS:** Xcode Command Line Tools (`xcode-select --install`), which provide the compiler toolchain as well as `lipo` and `codesign` for `--universal` and `--bundle` builds.
- **Windows:** [Visual Studio Build Tools](https://visualstudio.microsoft.com/visual-cpp-build-tools/) (Desktop development with C++ / MSVC) and PowerShell or Git Bash.

## Building

Use `build.sh` on macOS, Linux, or Windows (Git Bash), or `build.ps1` on Windows PowerShell. Both scripts compile the workspace and copy the resulting launcher and engine library into `bin/`:

- **Linux:** `bin/meridian` and `bin/libphx.so`
- **macOS:** `bin/meridian` and `bin/libphx.dylib`
- **Windows:** `bin/meridian.exe` and `bin/phx.dll`

### macOS / Linux / Git Bash (`build.sh`)

```bash
# Fast optimized build (thin LTO) for local play-testing
./build.sh --fast

# Full optimized release build (what CI ships)
./build.sh

# Debug build
./build.sh --debug
```

Supported `build.sh` flags:

| Flag | Description |
| --- | --- |
| `-h`, `--help` | Show brief help and exit. |
| `--fast` | Optimized build with thin LTO (`--profile release-fast`), for local play-testing (not for shipping). |
| `--debug` | Build (and run tests, if `--run-tests` is passed) in debug mode (`dev` profile). |
| `--run-tests` | Also run `cargo clippy` and `cargo test` (`ci-test` profile for optimized builds, `dev` for `--debug`). |
| `--profile-server` | `--fast` build with the `stats-server` feature compiled in; starts the live stats/profiler dashboard on `http://127.0.0.1:8777` (see [STAT_SERVER.md](STAT_SERVER.md)). |
| `--bundle` | Assemble a macOS `.app` bundle (macOS only). |
| `--no-console` | Compile with the `no-console` feature so the game opens no console window (Windows only; for releases). |
| `--universal` | Build a universal macOS binary (`arm64` + `x86_64`; macOS only; requires `lipo`, `codesign`, and both `aarch64-apple-darwin` and `x86_64-apple-darwin` targets via `rustup target add`). |

### Windows PowerShell (`build.ps1`)

```powershell
# Fast optimized build (thin LTO) for local play-testing
.\build.ps1 --fast

# Full optimized release build (what CI ships)
.\build.ps1

# Debug build
.\build.ps1 --debug
```

`build.ps1` supports `-h`/`--help`, `--fast`, `--debug`, `--run-tests`, `--profile-server`, and `--bundle` (macOS-only; use `./build.sh --bundle` on macOS). Flags may also be written in PowerShell single-dash style (for example, `-fast`, `-debug`, `-run-tests`, `-profile-server`). `--no-console` and `--universal` are `build.sh`-only.

If Windows refuses to run scripts ("running scripts is disabled on this system"), invoke it with:

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

(Append any build flags after `.\build.ps1`, e.g. `powershell -ExecutionPolicy Bypass -File .\build.ps1 --fast`.)

## Running

Run the launcher from the repository root so it can locate `script/` and `res/`:

```bash
# macOS / Linux
./bin/meridian
```

```powershell
# Windows
./bin/meridian.exe
```

### Menu smoke test

To exercise every main menu screen and exit with status `0` on success (`script/States/App/Tests/MenuSmokeTest.lua`):

```bash
# macOS / Linux
./bin/meridian MenuSmokeTest

# Windows
./bin/meridian.exe MenuSmokeTest
```

### Live stats server

When built with `--profile-server`, the stats dashboard starts automatically on `http://127.0.0.1:8777`. To choose a different port:

```bash
./bin/meridian --stats-server <port>
```

See [STAT_SERVER.md](STAT_SERVER.md) for endpoint and usage details.

## Local CI, Lints, Formatting, and Git Hooks

[AGENTS.md](../AGENTS.md) is the single source of truth for:

- Enabling the repository's pre-push hook (`git config core.hooksPath .githooks`)
- Rust formatting (`cargo +nightly fmt` / `./format.sh`), clippy, and test commands
- Lua static analysis, headless tests, config/resource/save-schema checks, and simulation smoke tests
- Python, JavaScript, and workflow checks
