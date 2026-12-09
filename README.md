<p align="center">
  <img src="Resources/Brand.png" width="112" height="112" alt="fastPaste icon">
</p>

<h1 align="center">fastPaste</h1>

<p align="center">Clipboard history that pastes right where you left your cursor.</p>

<p align="center">
  <a href="https://github.com/wangyiyi2056/fastPaste/releases/latest"><strong>Download for macOS</strong></a>
  &nbsp;·&nbsp;
  <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">macOS 13 or later · Apple silicon and Intel · SwiftUI and AppKit</p>

<p align="center">
  <img src="docs/history.png" width="390" alt="fastPaste history panel showing a pinned clip, a link, and keyboard shortcuts">
</p>

## Install

1. [Download the v0.3.1 universal ZIP](https://github.com/wangyiyi2056/fastPaste/releases/download/v0.3.1/fastPaste-0.3.1-macOS-universal.zip). See [all releases](https://github.com/wangyiyi2056/fastPaste/releases) for other versions and checksums.
2. Unzip it, move `fastPaste.app` to **Applications**, and open it. The clipboard icon appears in the menu bar.
3. Copy some text, then press **⌃⇧⌘V** to open your history. You can change the global shortcut in **Settings (设置)**.

If you already run an earlier build, quit it before opening fastPaste. Your history, pins, and shortcut settings carry over. Release builds are ad hoc signed. If macOS blocks the first launch, see [Apple’s instructions for opening an app safely](https://support.apple.com/en-us/102445).

## Paste at the cursor

In fastPaste, open **Settings (设置) → Direct Paste (直接粘贴) → Set Up Accessibility (设置辅助功能)** and allow fastPaste under **System Settings → Privacy & Security → Accessibility**. Put the cursor in an editor, open the history, and choose a clip. If the original input cannot be verified or permission is missing, the clip stays on the clipboard for **⌘V**.

| Shortcut | Action |
| --- | --- |
| `⌃⇧⌘V` | Open or close history (customizable) |
| `↑` / `↓` | Move through the visible results |
| `Return` | Use the selected clip |
| `⌘1`–`⌘9` | Use a clip by its number in the current list |
| `⌥Return` | Copy without pasting |
| `⌘Return` | Preview the full clip |
| `Esc` | Leave the preview or close history |

## History and privacy

- Search up to 100 recent text and web link clips. Repeated copies are merged.
- Pin up to 20 clips. Pins survive routine cleanup, and the **Pinned (置顶)** filter shows them on their own.
- Pause recording, delete individual clips, or clear unpinned history from the panel.
- History stays on your Mac in `~/Library/Application Support/ClipMemo/history.json`. Clips marked as sensitive are skipped. You can also pause recording manually before copying sensitive material.

## Build from source

Install Xcode or the Xcode Command Line Tools, then run these commands in the repository.

```sh
bash Scripts/build.sh
open build/fastPaste.app
```

The build script produces a universal `arm64` and `x86_64` application and generates the bundled icon from `Scripts/DrawIcon.swift`. There are no third-party runtime dependencies.

## License

fastPaste is distributed under the [MIT License](LICENSE).

[Release history](https://github.com/wangyiyi2056/fastPaste/releases) · [Report an issue](https://github.com/wangyiyi2056/fastPaste/issues)
