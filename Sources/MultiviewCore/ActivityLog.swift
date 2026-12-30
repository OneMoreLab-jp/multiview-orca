import Foundation

/// 動いた結果を1行ずつ残す記録。
public enum ActivityLog {
    /// `~/Library/Logs/Multiview/multiview.log`
    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/Multiview/multiview.log")
    }

    /// `<ISO8601 の時刻> <1行>` を足す。改行・制御文字は空白に置き換える。
    /// フォルダとファイルは無ければ作る（ファイルは本人だけが読める 0600）。書けなくても止めない
    public static func append(_ message: String, at date: Date, to url: URL) {
        var sanitized = String.UnicodeScalarView()
        for scalar in message.unicodeScalars {
            let breaksLine = scalar.properties.generalCategory == .control || CharacterSet.newlines.contains(scalar)
            sanitized.append(breaksLine ? " " : scalar)
        }
        let line = "\(ISO8601DateFormatter().string(from: date)) \(String(sanitized))\n"
        guard let data = line.data(using: .utf8) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil,
                                           attributes: [.posixPermissions: 0o600])
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
    }
}
