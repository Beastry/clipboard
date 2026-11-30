# Clipboard（暂定名）

**Clipboard** is a provisional name. The official product name and mascot are not decided yet.

**Clipboard** 是暂定名。正式产品名与吉祥物尚未确定。

Idea source / 想法来源: https://github.com/Beastry/ideas/issues/1

This repository holds a minimal native macOS Swift/SwiftUI app. It opens a small window so a developer can build and launch it locally. It does not read, store, or restore clipboard contents.

本仓库目前只有一个可在本地构建并启动的原生 macOS Swift/SwiftUI 骨架，会打开一个小窗口。它不会读取、保存或还原剪贴板内容。

A license has not been chosen. That decision is left to the maintainer.

许可证尚未选择，由维护者决定。

## Requirements / 环境

- macOS 14 or later
- Xcode Command Line Tools (`swiftc`, `xcrun` or the Command Line Tools macOS SDK, and `codesign`)

Full Xcode.app is not required. The local build does not call `xcodebuild`.

不需要完整的 Xcode.app。本地构建不调用 `xcodebuild`。

No Apple Developer account is required. `scripts/build-app.sh` ad-hoc signs the app with `codesign --sign -` so it can launch on the same Mac. This repository does not contain signing certificates, notarization keys, Sparkle keys, update feeds, or release configuration.

不需要 Apple Developer 账号。`scripts/build-app.sh` 使用 `codesign --sign -` 做临时签名（ad-hoc），以便在同一台 Mac 上启动。仓库中没有签名证书、公证密钥、Sparkle 密钥、更新源或发布配置。

## Build and launch / 构建并启动

From the repository root / 在仓库根目录执行：

```bash
scripts/build-app.sh
open build/Clipboard.app
```

`scripts/build-app.sh` compiles `Clipboard/ClipboardApp.swift` and `Clipboard/ContentView.swift` with `swiftc`, copies `Clipboard/Info.plist` into `build/Clipboard.app`, and ad-hoc signs that bundle. The bundle identifier in the plist is `app.beastry.clipboard`.

`scripts/build-app.sh` 用 `swiftc` 编译上述两个 Swift 文件，把 `Clipboard/Info.plist` 放进 `build/Clipboard.app`，再做临时签名。plist 中的 Bundle ID 是 `app.beastry.clipboard`。

A successful launch shows one window titled Clipboard. The content size is 480×280 points and the window origin is (240, 240), so the frame is larger than the content by the title bar. The body states that the name is provisional and that clipboard history is not implemented. On launch the process logs `clipboard-skeleton: window appeared frame=...` with that frame.

启动成功后会出现一个标题为 Clipboard 的窗口。内容区为 480×280 点，原点在 (240, 240)，外框会再加上标题栏的高度。正文会写明名称是暂定的、剪贴板历史尚未实现。启动时进程会记下 `clipboard-skeleton: window appeared frame=...`，其中包含该外框。

### Optional: Xcode.app / 可选

If Xcode.app is installed, open `Clipboard.xcodeproj` and run the **Clipboard** scheme. `xcodebuild` needs Xcode.app. Command Line Tools alone cannot run `xcodebuild`. Leave the development team unset; the project is set to ad-hoc signing.

若已安装 Xcode.app，可打开 `Clipboard.xcodeproj` 并运行 **Clipboard** scheme。`xcodebuild` 需要 Xcode.app，仅有 Command Line Tools 时无法运行。不要选择 Development Team；工程配置为临时签名。

## Continuous integration / 持续集成

`.github/workflows/macos-build.yml` compiles this skeleton on a GitHub-hosted macOS runner. It runs `xcodebuild` for `Clipboard.xcodeproj` with code signing disabled for that compile, and it runs `scripts/build-app.sh`. A green run only means those commands compiled. It does not launch the app, and it does not replace a real-Mac window or smoke check.

`.github/workflows/macos-build.yml` 在 GitHub 托管的 macOS 运行器上编译本骨架。它会用关闭代码签名的 `xcodebuild` 构建 `Clipboard.xcodeproj`，并运行 `scripts/build-app.sh`。检查变绿只表示这两条命令编译成功。它不会启动应用，也不能代替在真实 Mac 上对窗口做的冒烟验证。

## Out of scope / 不在本骨架内

- Clipboard history, sync, search, and pinned snippets
- Windows, Linux, and iOS projects
- Signing certificates, notarization, Sparkle, Homebrew, and release CI
- An official product name or mascot

- 剪贴板历史、同步、搜索和钉住片段
- Windows、Linux 和 iOS 工程
- 签名证书、公证、Sparkle、Homebrew 和发布用 CI
- 正式产品名或吉祥物
