import Foundation
import SwiftUI

/// 用纯 SwiftUI 文本渲染内置法律/指南文档，保持完全离线合规。
struct LegalTextView: View {
    let title: String
    let resourceName: String

    @EnvironmentObject private var language: LanguageManager

    private var content: String {
        // 英文界面读 _en 文档；缺失时回退中文，避免空白页。
        let names = language.effectiveLanguageIsChinese
            ? [resourceName]
            : [resourceName + "_en", resourceName]
        var candidates: [URL] = []
        for name in names {
            candidates.append(contentsOf: [
                Bundle.main.url(forResource: name, withExtension: "txt", subdirectory: "Legal"),
                Bundle.main.url(forResource: name, withExtension: "txt", subdirectory: "Resources/Legal"),
                Bundle.main.url(forResource: name, withExtension: "txt")
            ].compactMap { $0 })
        }
        for url in candidates {
            if let text = try? String(contentsOf: url, encoding: .utf8) { return text }
        }
        return L("legal.unavailable")
    }

    var body: some View {
        ScrollView {
            Text(content)
                .font(.body)
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
