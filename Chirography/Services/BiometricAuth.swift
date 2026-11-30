import Foundation
import LocalAuthentication

/// 指纹 / 人脸认证服务。设备不支持或未设置时返回 true，绝不把用户锁死在门外。
enum BiometricAuth {
    /// 当前设备是否支持生物识别/设备密码。
    static var isAvailable: Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    /// 生物识别类型名称（Face ID / Touch ID / 设备密码）。
    static var biometricName: String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return L("auth.passcode")
        }
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
            switch context.biometryType {
            case .faceID: return "Face ID"
            case .touchID: return "Touch ID"
            default: return L("auth.passcode")
            }
        }
        return L("auth.passcode")
    }

    /// 发起认证，返回是否通过。
    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // 设备无生物识别/密码：视为通过，避免应用不可用。
            return true
        }
        return await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                cont.resume(returning: success)
            }
        }
    }
}
