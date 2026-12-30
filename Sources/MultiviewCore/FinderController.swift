import AppKit

public enum FinderController {
    private static let finderURL = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")

    /// Finderでフォルダを開く。開くのはフォルダだけで、ファイルやパッケージ（.app など）は開かない。
    /// Launch Servicesへ依頼したらすぐ戻るため、Finderやネットワークボリュームの応答待ちで塞がない。
    /// 戻り値は「依頼した」なら true。
    @discardableResult
    public static func raiseOrOpen(folderPath: String) -> Bool {
        guard openableFolderURL(folderPath) != nil else { return false }
        DispatchQueue.main.async {
            // 待っている間に差し替えられていないか、開く直前にもう一度確かめる
            guard let url = openableFolderURL(folderPath) else { return }
            NSWorkspace.shared.open([url], withApplicationAt: finderURL,
                                    configuration: NSWorkspace.OpenConfiguration())
        }
        return true
    }

    /// 絶対パスで、（シンボリックリンクを解決した先が）パッケージでないフォルダなら true。
    static func isOpenableFolder(_ path: String) -> Bool {
        openableFolderURL(path) != nil
    }

    /// 開いてよいときだけ、確かめた先（解決後）の URL を返す。
    private static func openableFolderURL(_ path: String) -> URL? {
        guard path.hasPrefix("/") else { return nil }
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
              values.isDirectory == true, values.isPackage != true else { return nil }
        return url
    }
}
