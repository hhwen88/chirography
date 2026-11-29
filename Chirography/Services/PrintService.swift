import Foundation
import UIKit

@MainActor
final class PrintService {
    static let shared = PrintService()

    private init() {}

    var canPrint: Bool { UIPrintInteractionController.isPrintingAvailable }

    @discardableResult
    func printPDF(_ data: Data, jobName: String) -> Bool {
        guard canPrint else { return false }
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.outputType = .general
        info.jobName = jobName
        controller.printInfo = info
        controller.printingItem = data
        // iPad 必须用 present(from:in:) 指定锚点，否则 present(animated:) 返回 false。
        if let source = Self.topViewController {
            let anchor = CGRect(x: source.view.bounds.midX,
                                y: source.view.bounds.midY,
                                width: 1, height: 1)
            return controller.present(from: anchor, in: source.view,
                                      animated: true, completionHandler: nil)
        }
        return controller.present(animated: true, completionHandler: nil)
    }

    private static var topViewController: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
        let window = scenes
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        var controller = window?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }
}
