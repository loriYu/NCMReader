import SwiftUI

/// iOS 16 兼容的空状态视图。
/// ContentUnavailableView 是 iOS 17 才有的 API，在 iOS 16 上不仅编不过，
/// 就算硬编进去运行时也会因为找不到 SwiftUI 符号直接 dyld 崩溃。
struct EmptyStateView<Actions: View>: View {
    let title: String
    let systemImage: String
    let message: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.title3.bold())
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            VStack(spacing: 8) {
                actions()
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 20)
    }
}

/// 没有动作按钮的空状态
extension EmptyStateView where Actions == EmptyView {
    init(title: String, systemImage: String, message: String) {
        self.init(title: title, systemImage: systemImage, message: message, actions: { EmptyView() })
    }
}
