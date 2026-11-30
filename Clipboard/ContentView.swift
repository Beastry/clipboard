import SwiftUI

/// Placeholder window for the macOS skeleton. Not a clipboard history UI.
struct ContentView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Clipboard（暂定名）")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Official product name and mascot are not decided yet.")
            Text("正式产品名与吉祥物尚未确定。")

            Text("This window is a local-build skeleton. Clipboard history is not implemented.")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("clipboard.skeleton.status")
            Text("本窗口只是本地构建骨架，尚未实现剪贴板历史。")
                .foregroundStyle(.secondary)
        }
        .padding(28)
        .frame(minWidth: 480, minHeight: 280, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("clipboard.skeleton")
    }
}
