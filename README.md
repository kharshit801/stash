<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/brand/lockup-dark.svg">
  <img src="docs/assets/brand/lockup.svg" width="250" alt="stash." />
</picture>

**Everything you copy, one keystroke away.**

A fast, native clipboard history for macOS. Press <kbd>⌘</kbd><kbd>⇧</kbd><kbd>V</kbd>, type, hit <kbd>↩</kbd>.

<p>
  <a href="https://github.com/kharshit801/stash/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/kharshit801/stash/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="macOS 15+" src="https://img.shields.io/badge/platform-macOS%2015%2B-000000">
  <img alt="Swift" src="https://img.shields.io/badge/swift-SwiftUI-F05138?logo=swift&logoColor=white">
  <img alt="Zero dependencies" src="https://img.shields.io/badge/dependencies-0-22C55E">
  <img alt="Memory" src="https://img.shields.io/badge/memory-~40%20MB-D8C49A">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-333333"></a>
</p>

<p>
  <a href="#install">Install</a> ·
  <a href="#keys">Keys</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#roadmap">Roadmap</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

<img src="docs/assets/panel.png" width="760" alt="The Stash panel: pinned and recent clips on the left, a large preview on the right" />

</div>

## Why Stash

macOS remembers exactly one thing you copied. Copy something new and the last thing is gone.
Stash keeps all of it — text, images and files — a keystroke away, then gets out of your way.

## Features

- **Instant.** Open, search, paste. <kbd>↩</kbd> pastes straight into the app you were using.
- **Text, images and files.** Screenshots, browser images, PDFs and documents all get real previews.
- **Pin what you reuse.** <kbd>⌘</kbd><kbd>P</kbd> keeps a snippet at the top, forever.
- **Featherweight.** Native Swift, ~40 MB of memory and ~0% CPU when idle. Images live on disk; only thumbnails are loaded.
- **Private by default.** Nothing leaves your Mac. No network, no analytics. Password-manager copies are never saved.
- **Feels right.** Spring animations, tiny synthesized sounds, and a dark, tactile design.

## Install

<a href="https://github.com/kharshit801/stash/releases/latest/download/Stash.dmg"><img alt="Download Stash for macOS" src="https://img.shields.io/badge/Download-Stash.dmg-0B0B0D?style=for-the-badge&logo=apple&logoColor=white"></a>

macOS 15 or later · Apple Silicon and Intel

1. Open **Stash.dmg** and drag Stash into **Applications**.
2. Open Stash. macOS says it can't verify the developer — click **Done**.
3. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

Step 3 is one time only. Stash isn't notarized by Apple (that takes a paid developer account),
but it's open source: read every line, or build it yourself.

Stash lives in your menu bar. Press <kbd>⌘</kbd><kbd>⇧</kbd><kbd>V</kbd> anywhere. The first <kbd>↩</kbd> asks for
**Accessibility** — it's only used to press <kbd>⌘</kbd><kbd>V</kbd> for you. Without it, Stash copies and you paste.

<details>
<summary>Build from source</summary>

Needs Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/kharshit801/stash && cd stash
./build.sh && open build/Stash.app
```
</details>

## Keys

| Key | | Key | |
|---|---|---|---|
| <kbd>⌘</kbd><kbd>⇧</kbd><kbd>V</kbd> | open / close | <kbd>⌘</kbd><kbd>P</kbd> | pin / unpin |
| <kbd>↑</kbd> <kbd>↓</kbd> | move | <kbd>⌘</kbd><kbd>⌫</kbd> | delete |
| <kbd>↩</kbd> | paste | <kbd>⌘</kbd><kbd>C</kbd> | copy only |
| <kbd>⌘</kbd><kbd>1</kbd>–<kbd>9</kbd> | paste item 1–9 | <kbd>⇥</kbd> | cycle filters |
| <kbd>⌘</kbd><kbd>O</kbd> | open the file, image or link | <kbd>⌘</kbd><kbd>,</kbd> | settings |
| <kbd>esc</kbd> | clear search, then close | | |

## Settings

<img src="docs/assets/settings.png" width="380" align="right" alt="Stash settings" />

- Record your own shortcut
- Launch at login
- Paste on <kbd>↩</kbd>, or copy only
- Keep the last 100 – 1,000 items
- Save images on or off
- Sounds and volume
- Storage usage and one-click clear

<br clear="right"/>

## Privacy

- **Local only.** History lives in `~/Library/Application Support/Stash`. Stash makes no network requests.
- **Secrets are skipped.** Anything an app marks as concealed or transient — the way most password managers flag copied passwords — is never stored.
- **Pause any time** from the menu bar, before copying something sensitive.

## Roadmap

- [ ] Full-fidelity capture: keep rich text, spreadsheet cells and design objects intact
- [ ] Paste as plain text (<kbd>⌥</kbd><kbd>↩</kbd>)
- [ ] Ignore list for apps
- [ ] Automatic updates

Ideas welcome in [issues](https://github.com/kharshit801/stash/issues).

## License

[MIT](LICENSE) © Stash contributors
