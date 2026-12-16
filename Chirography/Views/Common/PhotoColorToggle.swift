import SwiftUI

/// 拍照临摹时紧挨「底图」左侧的紧凑开关。
/// 勾选：底图保留照片原色；取消勾选：底图转为灰度（默认）。
struct PhotoColorToggle: View {
    @Binding var isOn: Bool
    let tint: Color

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            VStack(spacing: 2) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 17))
                Text(L("photo.color.short"))
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: 44, height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(isOn ? tint : .secondary)
        .accessibilityLabel(L("photo.color.keep"))
        .accessibilityValue(isOn ? L("photo.color.on") : L("photo.color.off"))
    }
}
