import Foundation
import SwiftUI
import MessageUI

/// 应用内邮件反馈；设备未配置邮箱时退回 mailto 链接。
struct ContactMailView: UIViewControllerRepresentable {
    let recipient: String
    let subject: String
    let body: String

    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let vc = MFMailComposeViewController()
        vc.setToRecipients([recipient])
        vc.setSubject(subject)
        vc.setMessageBody(body, isHTML: false)
        vc.mailComposeDelegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator { [dismiss] in dismiss() }
    }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        private let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult,
                                   error: Error?) {
            onFinish()
        }
    }
}

enum ContactSupport {
    static let email = "hi@chirography.app"

    static func defaultBody() -> String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let system = UIDevice.current.systemName + " " + UIDevice.current.systemVersion
        return "\n\n\n---\n" + L("contact.body", L("app.name"), version, system) + "\n"
    }

    static func canSend() -> Bool { MFMailComposeViewController.canSendMail() }

    static func mailtoURL() -> URL? {
        let encoded = defaultBody().addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "mailto:\(email)?subject=\(L("contact.subject"))&body=\(encoded)")
    }
}
