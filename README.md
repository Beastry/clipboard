# Clipboard（暂定名）

**Clipboard** is a provisional name. The official product name and mascot are not decided yet.

**Clipboard** 是暂定名。正式产品名与吉祥物尚未确定。

Idea source / 想法来源: https://github.com/Beastry/ideas/issues/1

This repository holds a native macOS menu-bar app that keeps a local plain-text clipboard history and pastes a chosen item back into the previously frontmost app.

本仓库是一个原生 macOS 菜单栏应用。它在本地保存纯文本剪贴板历史，并把选中的一项粘贴回之前处于前台的应用。

The earlier skeleton opened one window at launch. That window is gone. Launch leaves a menu-bar icon and no window. The history panel opens from that icon or from the global shortcut Control-Option-V. Closing the panel does not quit the app.

早先的骨架会在启动时打开一个窗口。那个窗口已经去掉。启动后只有菜单栏图标，没有窗口。历史面板从该图标或全局快捷键 Control-Option-V 打开。关掉面板不会退出应用。

The history panel includes a filter field. Typing shows only saved plain-text items whose full stored text contains that keyword. Clearing the field shows the full history again, newest first. Filtering is local and in memory. It is not a search engine, and it does not use an account, the network, or sync.

历史面板有一个过滤框。输入关键字后，只显示已保存纯文本里完整内容包含该关键字的条目。清空输入框后，重新显示完整历史，最新的在最上面。过滤只在本机内存中进行。它不是搜索引擎，也不使用账号、网络或同步。

A license has not been chosen. That decision is left to the maintainer.

许可证尚未选择，由维护者决定。

## Requirements / 环境

- macOS 14 or later
- Xcode Command Line Tools (`swiftc`, `xcrun` or the Command Line Tools macOS SDK, and `codesign`)

Full Xcode.app is not required for `scripts/build-app.sh`. That script does not call `xcodebuild`.

不需要完整的 Xcode.app 也能运行 `scripts/build-app.sh`。该脚本不调用 `xcodebuild`。

No Apple Developer account is required. `scripts/build-app.sh` ad-hoc signs the app with `codesign --sign -` so it can launch on the same Mac. This repository does not contain signing certificates, notarization keys, Sparkle keys, update feeds, entitlements, or release configuration.

不需要 Apple Developer 账号。`scripts/build-app.sh` 使用 `codesign --sign -` 做临时签名（ad-hoc），以便在同一台 Mac 上启动。仓库中没有签名证书、公证密钥、Sparkle 密钥、更新源、entitlements 或发布配置。

Pasting into another app needs Accessibility permission. The global shortcut does not request Input Monitoring. See below.

把内容粘贴到另一个应用需要辅助功能权限。全局快捷键不请求“输入监听”。见下文。

## Build and launch / 构建并启动

From the repository root / 在仓库根目录执行：

```bash
scripts/build-app.sh
open build/Clipboard.app
```

`scripts/build-app.sh` compiles the Swift sources under `Clipboard/` with `swiftc`, copies `Clipboard/Info.plist` into `build/Clipboard.app`, and ad-hoc signs that bundle. The bundle identifier is `app.beastry.clipboard`.

`scripts/build-app.sh` 用 `swiftc` 编译 `Clipboard/` 下的 Swift 源文件，把 `Clipboard/Info.plist` 放进 `build/Clipboard.app`，再做临时签名。Bundle ID 是 `app.beastry.clipboard`。

`Clipboard/Info.plist` sets `LSUIElement` so the Command Line Tools build is a menu-bar agent. The Xcode target sets the same key, plus `NSAccessibilityUsageDescription`, through `INFOPLIST_KEY_*` build settings because `Clipboard.xcodeproj` generates its Info.plist. Keep those two descriptions in sync if you change them.

`Clipboard/Info.plist` 里的 `LSUIElement` 让 Command Line Tools 构建成为菜单栏代理应用。Xcode 目标会生成自己的 Info.plist，因此同样的键以及 `NSAccessibilityUsageDescription` 写在 `INFOPLIST_KEY_*` 构建设置里。如果修改说明文字，请让这两处保持一致。

A successful launch does not open a window and does not log a window frame. The process logs one line:

启动成功时不会打开窗口，也不会再记录窗口外框。进程会写一行日志：

```text
clipboard: ready items=N hotkey=ok accessibility=not-trusted
```

`hotkey` is `ok` or `failed`. `accessibility` is `trusted` or `not-trusted`. Logs never include clipboard text.

`hotkey` 为 `ok` 或 `failed`。`accessibility` 为 `trusted` 或 `not-trusted`。日志不会包含剪贴板文字。

Look for a clipboard icon in the menu bar. Left-click opens the history panel. Right-click, or control-click, opens a small menu with Open History and Quit. The panel itself also has Quit. Command-Q quits while the panel is focused. The app keeps running after the panel closes.

在菜单栏找到剪贴板图标。左键打开历史面板。右键或按住 Control 点击会打开一个小菜单，其中有 Open History 和 Quit。面板里也有 Quit。面板处于焦点时可以用 Command-Q 退出。面板关闭后应用仍会继续运行。

There is no app-icon asset. The menu-bar image is a template SF Symbol, or a small drawn fallback if that symbol is missing.

没有应用图标资源。菜单栏图像是模板 SF Symbol；如果系统没有该符号，则退回到一个简单绘制的图标。

### Optional: Xcode.app / 可选

If Xcode.app is installed, open `Clipboard.xcodeproj` and run the **Clipboard** scheme. `xcodebuild` needs Xcode.app. Command Line Tools alone cannot run `xcodebuild`. Leave the development team unset; the project is set to ad-hoc signing. The Xcode product is a different `Clipboard.app` than `build/Clipboard.app`. Grant Accessibility to the copy you actually launch.

若已安装 Xcode.app，可打开 `Clipboard.xcodeproj` 并运行 **Clipboard** scheme。`xcodebuild` 需要 Xcode.app，仅有 Command Line Tools 时无法运行。不要选择 Development Team；工程配置为临时签名。Xcode 产物是另一个 `Clipboard.app`，与 `build/Clipboard.app` 不是同一个文件。请给实际启动的那一份授予辅助功能权限。

## How to use / 怎么用

1. Launch the app and leave it running.
2. Copy plain text in any app. Within about half a second it is added to history. If plain text is already on the pasteboard at launch and is not stored yet, it is added once. A string that is already stored keeps its previous timestamp.
3. Open the panel from the menu bar or press Control-Option-V. Each time the panel opens, the filter field is cleared and focused, and the newest item is selected.
4. Type in the filter field to show only matching saved items, or leave it empty to see the full history. Click a visible row, or press Return. The app writes that text to the system pasteboard, returns to the previously frontmost app, waits 0.15 seconds, and posts Command-V.

1. 启动应用并让它保持运行。
2. 在任意应用中复制纯文本。大约半秒内会进入历史。若启动时剪贴板上已有纯文本且尚未保存，会追加一次。已经保存过的同一段文字会保留原来的时间戳。
3. 从菜单栏打开面板，或按 Control-Option-V。每次打开都会清空过滤框、把焦点放在该框上，并选中最新的一项。
4. 在过滤框中输入关键字，列表只保留匹配的已保存条目；留空则显示完整历史。点击可见的一行，或按 Return。应用把该文字写入系统剪贴板，切回之前的前台应用，等待 0.15 秒，再发送 Command-V。

Up and Down move the selection among the visible rows, including while the filter field is focused. Left and Right move the caret in that field. Return pastes the selected visible row. Esc closes the panel and returns to the previous app. While an input method is composing marked text, Return, Esc, and the arrow keys are left to that input method: Return confirms the composition, and Esc cancels it instead of closing the panel. The next Esc, once nothing is being composed, closes the panel.

上下键在可见行之间移动选择，过滤框处于焦点时也是如此。左右键移动过滤框里的光标。Return 粘贴当前选中的可见行。Esc 关闭面板并回到上一个应用。输入法正在组合标记文本时，Return、Esc 和方向键交给输入法：Return 确认组合，Esc 取消组合而不会关闭面板。组合结束后，再按一次 Esc 才会关闭面板。

Only plain text is stored (`NSPasteboard.PasteboardType.string`). Images, files, and other types without a plain-text value are ignored. Items marked with the pasteboard type `org.nspasteboard.ConcealedType` are skipped and are not written to the history file or to the log. They never enter the in-memory list, so the filter cannot show them.

只保存纯文本（`NSPasteboard.PasteboardType.string`）。没有纯文本值的图片、文件和其他类型会被忽略。带有 `org.nspasteboard.ConcealedType` 标记的项会跳过，不会写入历史文件，也不会写入日志。它们不会进入内存中的列表，因此过滤结果里也不会出现。

The same stored string is not inserted twice. Copying it again updates that row’s time and moves it to the top. A paste performed by this app writes the pasteboard but does not create another history row.

同一段已保存的文字不会插入第二次。再次复制它会更新该行的时间并移到顶部。本应用自己执行的粘贴会写入剪贴板，但不会因此再增加一条历史。

Clear asks for confirmation, then deletes the saved list. It does not clear the system pasteboard. It also clears the filter field.

Clear 会先要求确认，然后删除已保存的列表。它不会清空系统剪贴板。它也会清空过滤框。

## Search / 搜索

The filter reads the in-memory history only. It does not read `history.json` again, and it does not send the query or the saved text anywhere. The query is not written to the history file and is not logged. Opening the panel clears the query. Clearing the field while the panel is open, with the clear button or by deleting the text, restores the full list.

过滤只读取内存中的历史。它不会再次读取 `history.json`，也不会把查询或已保存的文字发送到任何地方。查询不会写入历史文件，也不会写入日志。打开面板会清空查询。面板打开时，用清除按钮或删掉文字来清空输入框，列表会恢复为完整历史。

Match rule / 匹配规则:

- Trim leading and trailing whitespace in the query. If nothing remains, there is no filter: the list is the full history, newest first, still capped at 200.
- Otherwise an item is shown when the full stored string contains the trimmed query as a substring. The comparison is Foundation `String.range(of:options:locale:)` with the `.caseInsensitive` option and locale `en_US_POSIX`. The Mac's language settings do not change the rule.
- Latin letters match in either case. The examples `Alpha`, `alpha`, and `ALPHA` match each other.
- Chinese and other characters that have no case match as a substring of the stored text. A query `会议` matches a stored string that contains `会议`.
- This is not a fuzzy search, not diacritic-insensitive, and not fullwidth/halfwidth folding. `A` does not match fullwidth `Ａ`.
- The haystack is the full stored string, the same string paste uses. It is not the 400-character row preview. A keyword that appears only after those 400 characters still matches. Text removed by the 64 KiB UTF-8 cap was never stored, so it cannot match. This change does not alter either cap.
- Items marked `org.nspasteboard.ConcealedType` are skipped before they are stored, so they are not in the list and do not appear in results.
- Visible rows stay newest first. If the selected row still matches, it stays selected. If it does not, the first visible row is selected. If nothing matches, the panel shows an empty state and Return does not paste.
- There is no separate title field. Each row previews the stored plain text.

- 去掉查询首尾的空白。若去掉后为空，则不过滤：列表是完整历史，最新的在前，上限仍是 200。
- 否则，当完整的已保存字符串包含去掉首尾空白后的查询（子串）时，该条会显示。比较方式是 Foundation 的 `String.range(of:options:locale:)`，选项为 `.caseInsensitive`，locale 为 `en_US_POSIX`。Mac 的语言设置不会改变这条规则。
- 拉丁字母忽略大小写。示例 `Alpha`、`alpha` 和 `ALPHA` 彼此匹配。
- 没有大小写的字符（包括中文）按已保存文本的子串匹配。查询 `会议` 能匹配包含 `会议` 的已保存字符串。
- 这不是模糊搜索，也不忽略变音符号，也不把全角和半角折成同一个字符。`A` 不能匹配全角 `Ａ`。
- 被搜索的是完整的已保存字符串，也就是粘贴时使用的那一段，不是行上最多 400 个字符的预览。只出现在这 400 个字符之后的关键字仍然能匹配。被 64 KiB UTF-8 上限裁掉的文字从未保存，因此不能匹配。本次改动不改变这两个上限。
- 带有 `org.nspasteboard.ConcealedType` 的项在保存之前就被跳过，所以它们不在列表里，也不会出现在结果中。
- 可见行仍然是最新的在前。若当前选中的行仍然匹配，则保持选中。若不匹配，则选中第一条可见行。若没有任何匹配，面板显示空状态，Return 不会粘贴。
- 没有单独的标题字段。每一行显示的是已保存纯文本的预览。

If a paste fails and the panel opens again to explain why, the current filter is left as it was. The next normal open from the menu bar or Control-Option-V clears it.

若粘贴失败并且面板再次打开以说明原因，当前过滤会保持原样。下一次从菜单栏或 Control-Option-V 正常打开时会清空它。

## Permissions / 权限

Automatic paste sends a synthetic Command-V with `CGEvent`. macOS delivers that only if this app is enabled under Accessibility. Without it, the panel states that paste did not happen, leaves the chosen text on the system pasteboard, and tells you to press Command-V yourself. It does not pretend the paste succeeded.

自动粘贴通过 `CGEvent` 发送模拟的 Command-V。只有在“辅助功能”中允许本应用，macOS 才会送达该按键。若未授权，面板会写明没有自动粘贴，把选中的文字留在系统剪贴板上，并提示你自己按 Command-V。它不会假装粘贴已经成功。

Grant it on the Mac where you run the app:

在运行应用的那台 Mac 上授权：

1. Open the history panel. If paste is unavailable, the panel says so.
2. Click **Request Permission**. macOS shows the Accessibility prompt and adds this app to the list. The prompt does not by itself turn the switch on.
3. Or click **Open Settings**, which tries the System Settings URL for Privacy & Security → Accessibility. If that URL fails, the panel says so. Open the pane yourself.
4. Turn on **Clipboard** for the `Clipboard.app` you launched (`build/Clipboard.app` from the script, or the Xcode product).
5. Quit Clipboard and open it again. Ad-hoc builds change identity when recompiled. After a rebuild, remove the old Clipboard entry and add the new app, then quit and reopen.

1. 打开历史面板。若不能粘贴，面板会直接说明。
2. 点击 **Request Permission**。macOS 会显示辅助功能提示，并把本应用加入列表。该提示本身不会把开关打开。
3. 或点击 **Open Settings**。它会尝试打开“系统设置 → 隐私与安全性 → 辅助功能”的 URL。若 URL 打不开，面板会说明。请自行打开该设置页。
4. 为你启动的那个 **Clipboard** 打开开关（脚本产物是 `build/Clipboard.app`，或 Xcode 的产物）。
5. 退出 Clipboard 再打开。临时签名的构建在重新编译后身份会变。重新构建后，请移除旧的 Clipboard 条目，加入新的 app，然后退出并重新打开。

This build does not install a keyboard event tap and does not request Input Monitoring. Control-Option-V is registered with Carbon `RegisterEventHotKey`. If registration fails, the panel shows the OSStatus and the menu bar still opens history. That failure is also logged as `clipboard: hotkey register failed status=…` with no clipboard text.

本版本不安装键盘事件钩子，也不请求“输入监听”。Control-Option-V 通过 Carbon 的 `RegisterEventHotKey` 注册。若注册失败，面板会显示 OSStatus，菜单栏仍可打开历史。失败也会记入日志：`clipboard: hotkey register failed status=…`，其中没有剪贴板文字。

On macOS 14 and later, returning to the previous app uses `yieldActivation(to:)` and `activate(from:)`. The deprecated “ignore other apps” activation option is not used.

在 macOS 14 及之后，切回上一个应用使用 `yieldActivation(to:)` 和 `activate(from:)`。不使用已弃用的“忽略其他应用”激活选项。

## Persistence / 持久化

History is a JSON file on this Mac only:

历史只放在这台 Mac 上的一个 JSON 文件里：

```text
~/Library/Application Support/app.beastry.clipboard/history.json
```

The directory name follows the bundle identifier. The file mode is `0600`. It is not synced. Nothing in this repository is a copy of that file.

目录名使用 Bundle ID。文件权限是 `0600`。它不会同步。仓库里没有任何该文件的副本。

The document is `{ "version": 1, "items": [ … ] }`. Each item has an id, the stored plain text, a timestamp, and whether the text was shortened. Writes are atomic. Copies are queued on a background queue. Clear and quit write synchronously. If the file cannot be decoded, it is moved to `history.json.unreadable` when that rename succeeds, and the log does not include the file body.

文档格式是 `{ "version": 1, "items": [ … ] }`。每项有 id、已保存的纯文本、时间戳，以及文字是否被截短。写入是原子的。复制产生的保存放在后台队列。清除和退出时会同步写入。若文件无法解码，且重命名成功，它会被移到 `history.json.unreadable`。日志不会包含文件正文。

The panel is not restorable, so AppKit is not asked to archive its contents.

面板关闭了窗口状态恢复，因此不会要求 AppKit 归档面板内容。

## History design and scale / 历史的设计与规模

These are design limits, not measured real-Mac timings. No timing run on a physical Mac is claimed here.

以下是设计上限，不是在真实 Mac 上测得的耗时。这里不声称做过任何真机计时。

- At most 200 items, newest first. A 201st copy drops the oldest.
- Each stored string is at most 64 KiB of UTF-8, cut on a UTF-8 boundary. The row shows “Shortened · 已截短”. Paste uses the stored text.
- The panel reads the in-memory array. Opening it does not read `history.json`. Filtering does not read it either.
- The list is a lazy stack of the capped array, so it builds visible rows rather than a new view for every copy. Each row lays out at most the first 400 characters. Paste still uses the full stored string. The filter compares the full stored string, not that preview.
- The filter scans that in-memory array on the main thread when the query changes. At the 200-item cap this is a scan of the stored strings, not of the file. No timing on a physical Mac is claimed.
- The pasteboard is polled every 0.5 seconds (timer tolerance 0.15 seconds). Each tick compares `changeCount`. The plain-text value is read only when the count changes.
- One paste is one pasteboard write, one activation handoff, a fixed 0.15 second wait, and one Command-V. The wait is a constant, not a tuned measurement.
- Assumption: at the 200-item cap, opening the panel and pasting stay responsive because neither path scans the file and the row count is bounded. Changing the filter scans the stored strings in memory and builds only the matching rows. A single very large pasteboard read can still occupy the main thread once, before the stored copy is shortened.

- 最多 200 条，最新的在前。第 201 次复制会丢掉最旧的一条。
- 每段保存的文字最多 64 KiB UTF-8，并在 UTF-8 字符边界截断。该行会显示“Shortened · 已截短”。粘贴使用已保存的文字。
- 面板读取内存中的数组。打开面板不会读取 `history.json`。过滤也不会读取它。
- 列表是这条有上限数组的惰性栈，因此它构建可见行，而不是为每一次复制新建一整个视图树。每一行最多排版前 400 个字符。粘贴仍使用完整的已保存文字。过滤比较的是完整的已保存字符串，而不是这段预览。
- 查询变化时，过滤在主线程上扫描这个内存数组。在 200 条上限内，扫描的是已保存的字符串，而不是文件。这里不声称在真实 Mac 上测过耗时。
- 每 0.5 秒轮询一次剪贴板（计时器容差 0.15 秒）。每次只比较 `changeCount`。只有计数变化时才读取纯文本。
- 一次粘贴是一次剪贴板写入、一次激活交接、固定的 0.15 秒等待，以及一次 Command-V。这个等待是常数，不是调优后的测量值。
- 假设：在 200 条上限内，打开面板和粘贴仍然轻快，因为这两条路径都不扫描文件，且行数有上限。更改过滤条件时，会在内存中扫描已保存的字符串，并且只构建匹配的行。单次特别大的剪贴板读取仍可能在截短之前占用一次主线程。

## Continuous integration / 持续集成

`.github/workflows/macos-build.yml` compiles this app on a GitHub-hosted macOS runner. It runs `scripts/build-app.sh`, then `xcodebuild` for `Clipboard.xcodeproj` with code signing disabled for that compile. The jobs are serial. A green run only means those commands compiled. It does not launch the app, and it does not replace a real-Mac check of copy, restart, invoke, or paste.

`.github/workflows/macos-build.yml` 在 GitHub 托管的 macOS 运行器上编译本应用。它先运行 `scripts/build-app.sh`，再对 `Clipboard.xcodeproj` 运行关闭代码签名的 `xcodebuild`。两个 job 串行。检查变绿只表示这两条命令编译成功。它不会启动应用，也不能代替在真实 Mac 上对复制、重启、呼出或粘贴做的检查。

## Out of scope / 不在本版本内

- Pinned snippets, iCloud, and multi-device sync
- Windows, Linux, and iOS projects
- Signing certificates, notarization, Sparkle, Homebrew, and release CI
- An official product name or mascot

- 钉住片段、iCloud 和多设备同步
- Windows、Linux 和 iOS 工程
- 签名证书、公证、Sparkle、Homebrew 和发布用 CI
- 正式产品名或吉祥物
