# xcb

`xcb` is a tiny wrapper around `xcrun xcodebuild` focused on LLM-friendly ergonomics:

- Build by scheme: `xcb MyScheme`
- List schemes: `xcb schemes` (or `xcb schemes --json`)
- SwiftPM packages: uses `.swiftpm/xcode/package.xcworkspace` when present (so it can build UIKit/SwiftUI packages that `swift build` can’t)
- Reuses your normal Xcode DerivedData (warm builds): `xcb` intentionally does not set `-derivedDataPath`
- If `xcpretty` is installed, `xcb` uses it by default for minimal output (use `--verbose` for raw xcodebuild logs)

## Install (local)

```sh
swift build -c release
cp .build/release/xcb /usr/local/bin/xcb
```

## Shell completion

Install completion scripts:

```sh
make install-completions
```

Note: `xcb init` writes a local Codex skill to `.codex/skills/xcb-config` in your project to help configure `xcb.json`. This directory is safe to ignore in git.

Zsh setup (add to `~/.zshrc` if not already):

```sh
fpath=("$HOME/.zsh/completions" $fpath)
autoload -Uz compinit
compinit
```

Bash setup (add to `~/.bashrc` if not already):

```sh
if [ -d "$HOME/.bash_completion.d" ]; then
  for f in "$HOME/.bash_completion.d"/*; do
    [ -r "$f" ] && . "$f"
  done
fi
```

## Usage

```sh
xcb <scheme> [--destination ...] [--configuration ...]
xcb schemes [--json]
xcb init
```

## Development

Tests: none yet.

## `xcb.json` (recommended)

In projects with multiple workspaces/projects, create `xcb.json` so `xcb <scheme>` is deterministic:

```sh
xcb init
```

Then edit `xcb.json` to map each scheme to its container and (optionally) a destination/configuration.

If `xcb.json` references exactly one container (one `.xcodeproj` / `.xcworkspace` / `packageDir`), `xcb` will also let you build *any* scheme from that container. In that case, the first entry’s `destination` / `configuration` / `sdk` act as defaults.

You can also control what `xcb open` does:

```json
{
  "open": {
    "defaultTarget": "app",
    "aliases": { "demo": "demo-app" }
  }
}
```

- `open.defaultTarget` refers to a build entry `id` (preferred) or `scheme`.
- `open.aliases` maps short names to build entry `id`/`scheme`.

## Swift Package Manager notes

For a Swift package, `xcb` prefers:

- `.swiftpm/xcode/package.xcworkspace` (created after opening the package in Xcode)

If it can’t find that, you can generate a top-level Xcode project:

- `xcrun swift package generate-xcodeproj`

Note: the generated `.xcodeproj` may not share the same DerivedData folder as Xcode.
