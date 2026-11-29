# Contributing

```sh
./build.sh && open build/Stash.app      # build + run
open build/Stash.app --args --show      # open the panel on launch
open build/Stash.app --args --settings  # open settings on launch
```

## Layout

| File | What's in it |
|---|---|
| `Model.swift` | clip items, history store, image storage |
| `System.swift` | clipboard monitor, paste, global hotkey, synthesized sounds |
| `Panel.swift` · `PanelView.swift` | the ⌘⇧V panel: view model, keyboard handling, UI |
| `Settings.swift` | preferences and the settings window |
| `Theme.swift` | colors, springs, keycaps, list metrics |
| `App.swift` | menu bar, toasts, app lifecycle |

## Keep it smooth

- **No blurred `.shadow` on anything that moves, scales or changes.** Use a solid offset layer for depth (see `SelectionCard`, `Keycap`). Static shadows are fine.
- **Fixed row heights** (`ListMetrics`) let the highlight and scroll move together on one spring.
- **Nothing expensive in `body`.** Counts, icons and thumbnails are cached.
- **Labels that swap reserve their widest width**, so nothing shifts (see `KeyHint`).
- **No `@State`.** On the macOS 27 SDK it's a macro that needs full Xcode; use `@StateObject` with a small `ObservableObject`.

## Commits

[Conventional commits](https://www.conventionalcommits.org): `feat(panel): …`, `fix(capture): …`, `docs: …`.
