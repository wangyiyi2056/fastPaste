<p align="center">
  <img src="Resources/Brand.png" width="112" height="112" alt="fastPaste 图标">
</p>

<h1 align="center">fastPaste</h1>

<p align="center">把剪贴板历史直接粘贴到原来的光标处。</p>

<p align="center">
  <a href="https://github.com/wangyiyi2056/fastPaste/releases/latest"><strong>下载 macOS 版</strong></a>
  &nbsp;·&nbsp;
  <a href="README.md">English</a>
</p>

<p align="center">macOS 13 或更高版本 · Apple 芯片和 Intel · SwiftUI 和 AppKit</p>

<p align="center">
  <img src="docs/history.png" width="390" alt="fastPaste 历史面板展示了置顶条目、链接和键盘操作">
</p>

## 安装

1. [直接下载 v0.3.1 通用版 ZIP](https://github.com/wangyiyi2056/fastPaste/releases/download/v0.3.1/fastPaste-0.3.1-macOS-universal.zip)。其他版本和校验文件可在[发布页](https://github.com/wangyiyi2056/fastPaste/releases)查看。
2. 解压后将 `fastPaste.app` 拖到「应用程序」并打开。菜单栏会出现剪贴板图标。
3. 复制一段文字，再按 **⌃⇧⌘V** 打开历史。全局快捷键可以在「设置」里更改。

若旧版正在运行，请先退出。已有历史、置顶和快捷键设置可以继续使用。发布包采用临时签名。如果 macOS 拦截首次打开，可参考 [Apple 的应用打开说明](https://support.apple.com/zh-cn/102445)。

## 粘贴到光标处

在 fastPaste 打开**设置 → 直接粘贴 → 设置辅助功能**，在 macOS 的**系统设置 → 隐私与安全性 → 辅助功能**中允许 fastPaste。把光标放在编辑器或输入框内，打开历史并选中记录。如果应用无法确认原来的输入位置，或者权限尚未开启，内容会留在剪贴板，可以手动按 **⌘V**。

| 快捷键 | 操作 |
| --- | --- |
| `⌃⇧⌘V` | 打开或关闭历史（可自定义） |
| `↑` / `↓` | 在当前列表中选择 |
| `Return` | 使用选中项 |
| `⌘1`–`⌘9` | 使用当前列表中对应编号的条目 |
| `⌥Return` | 仅复制 |
| `⌘Return` | 预览全文 |
| `Esc` | 退出预览或关闭面板 |

## 历史与隐私

- 搜索最近最多 100 条文本或网页链接，重复复制的内容会合并。
- 最多置顶 20 条，常规清理会保留置顶项，也可以只查看「置顶」。
- 面板支持暂停记录、删除单条记录和清理未置顶历史。
- 历史仅保存在本机的 `~/Library/Application Support/ClipMemo/history.json`。应用会跳过带有敏感标记的条目。复制敏感内容前也可以手动暂停记录。

## 从源码构建

安装 Xcode 或 Xcode Command Line Tools 后，在仓库目录运行以下命令。

```sh
bash Scripts/build.sh
open build/fastPaste.app
```

构建脚本生成同时包含 `arm64` 和 `x86_64` 的通用应用，并通过 `Scripts/DrawIcon.swift` 生成内置图标。应用没有第三方运行时依赖。

## 开源协议

fastPaste 按 [MIT 协议](LICENSE)发布。

[版本历史](https://github.com/wangyiyi2056/fastPaste/releases) · [反馈问题](https://github.com/wangyiyi2056/fastPaste/issues)
