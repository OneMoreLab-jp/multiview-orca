import ApplicationServices

/// アクセシビリティ権限。Shift 3回の検出(`NSEvent.addGlobalMonitorForEvents`)と、
/// ウィンドウの読み書き(AX)に要る。
public enum AccessibilityPermission {
    /// 許可されているか。promptIfNeeded が true なら、未許可のとき OS の許可ダイアログを出す。
    public static func isTrusted(promptIfNeeded: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: promptIfNeeded] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }
}
