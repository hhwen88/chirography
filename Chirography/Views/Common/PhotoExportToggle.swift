import SwiftUI

/// 拍照临摹时紧挨「保存」左侧的紧凑开关。
/// 勾选：成品保留照片底图；取消勾选：成品只保留墨迹。
struct PhotoExportToggle: View {
    @Binding var isOn: Bool
    let tint: Color

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            VStack(spacing: 2) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 17))
                Text(L("photo.export.short"))
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: 48, minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(isOn ? tint : .secondary)
        .accessibilityLabel(L("photo.export.keep"))
        .accessibilityValue(isOn ? L("photo.export.on") : L("photo.export.off"))
    }
}
