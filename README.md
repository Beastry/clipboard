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
- Xcode 15 or later

No Apple Developer account is required. The target uses an ad-hoc signature (`CODE_SIGN_IDENTITY = -`, "Sign to Run Locally") so the app can launch on the same Mac. This repository does not contain signing certificates, notarization keys, Sparkle keys, update feeds, or release configuration.

不需要 Apple Developer 账号。工程使用临时签名（ad-hoc，`CODE_SIGN_IDENTITY = -`，即 Sign to Run Locally），以便在同一台 Mac 上启动。仓库中没有签名证书、公证密钥、Sparkle 密钥、更新源或发布配置。

## Build and launch / 构建并启动

From the repository root / 在仓库根目录执行：

```bash
xcodebuild \
  -project Clipboard.xcodeproj \
  -scheme Clipboard \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="" \
  AD_HOC_CODE_SIGNING_ALLOWED=YES \
  build

open build/Build/Products/Debug/Clipboard.app
```

You can also open `Clipboard.xcodeproj` in Xcode and run the **Clipboard** scheme (Product > Run). Leave the team unset so signing stays ad-hoc.

也可以用 Xcode 打开 `Clipboard.xcodeproj`，运行 **Clipboard** scheme（Product > Run）。不要选择 Development Team，以保持临时签名。

The bundle identifier is `app.beastry.clipboard`.

Bundle ID 为 `app.beastry.clipboard`。

A successful launch shows a window titled Clipboard. The window states that the name is provisional and that clipboard history is not implemented.

启动成功后会出现标题为 Clipboard 的窗口，并写明名称是暂定的、剪贴板历史尚未实现。

## Out of scope / 不在本骨架内

- Clipboard history, sync, search, and pinned snippets
- Windows, Linux, and iOS projects
- Signing certificates, notarization, Sparkle, Homebrew, and release CI
- An official product name or mascot

- 剪贴板历史、同步、搜索和钉住片段
- Windows、Linux 和 iOS 工程
- 签名证书、公证、Sparkle、Homebrew 和发布用 CI
- 正式产品名或吉祥物
