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
        return controller.present(animated: true, completionHandler: nil)
    }
}
