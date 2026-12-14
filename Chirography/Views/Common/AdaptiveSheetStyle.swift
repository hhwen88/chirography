import Foundation
import SwiftUI

/// iPad 上的弹窗用 formSheet（居中卡片、四角圆角、可拖拽调整），
/// iPhone 上保持系统默认 pageSheet。避免 .presentationDetents 在 iPad 上
/// 出现「medium 高度过矮 / large 占满全屏且不可调」的怪异表现。
struct AdaptiveSheetStyle: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        Group {
            if sizeClass == .regular {
                content.presentationStyle(.formSheet)
            } else {
                content
            }
        }
    }
}
