import Foundation

/// `orca window list --json` の1件。
public struct OrcaWindow: Equatable, Sendable {
    public let windowKey: String
    public let kind: String
    public let title: String
    /// `claims` のうち `kind == "workspace"` の `workspaceKey`（ターミナル等の claim は含まない）
    public let workspaceKeys: [String]
    /// Orca が「手前」と答えたウィンドウなら true
    public let focused: Bool
    /// そのウィンドウで表示中のワークスペース（`view.activeWorkspace.workspaceKey`）。無い・空なら nil
    public let activeWorkspaceKey: String?

    public init(windowKey: String, kind: String, title: String, workspaceKeys: [String],
                focused: Bool = false, activeWorkspaceKey: String? = nil) {
        self.windowKey = windowKey
        self.kind = kind
        self.title = title
        self.workspaceKeys = workspaceKeys
        self.focused = focused
        self.activeWorkspaceKey = activeWorkspaceKey
    }
}

public enum OrcaWindowList {
    /// `orca window list --json` の出力を読む。`ok: false` や形の違うものは throw する。
    public static func decode(_ data: Data) throws -> [OrcaWindow] {
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.ok else { throw OrcaWorkspaceList.DecodeError.notOk }
        guard let result = envelope.result else {
            throw DecodingError.keyNotFound(
                Envelope.CodingKeys.result,
                .init(codingPath: [], debugDescription: "result がありません"))
        }
        return result.windows.map(\.window)
    }

    // MARK: JSON の中間型（足りない項目に寛容。windowKey だけは必須）

    private struct Envelope: Decodable {
        let ok: Bool
        let result: Result?

        enum CodingKeys: String, CodingKey { case ok, result }

        struct Result: Decodable { let windows: [Item] }
    }

    private struct Item: Decodable {
        let windowKey: String
        let kind: String?
        let title: String?
        let claims: [Claim]?
        let focused: Bool?
        let view: View?

        struct View: Decodable {
            let activeWorkspace: ActiveWorkspace?
            struct ActiveWorkspace: Decodable { let workspaceKey: String? }
        }

        struct Claim: Decodable {
            let kind: String?
            let workspaceKey: String?
        }

        var window: OrcaWindow {
            let activeKey = view?.activeWorkspace?.workspaceKey
            return OrcaWindow(
                windowKey: windowKey,
                kind: kind ?? "",
                title: title ?? "",
                workspaceKeys: (claims ?? []).compactMap { $0.kind == "workspace" ? $0.workspaceKey : nil },
                focused: focused ?? false,
                activeWorkspaceKey: activeKey?.isEmpty == false ? activeKey : nil)
        }
    }
}

/// Orca のウィンドウの AX タイトル（`AXTitle`）を、`orca window list` の `title` と照らし合わせるための候補にする。
public enum AXTitle {
    /// 末尾の ` — Orca`（EM DASH の前後に空白）
    private static let orcaSuffix = " \u{2014} Orca"

    /// - t1: 末尾の ` — Orca` を外したもの
    /// - t2: t1 の先頭が「文字・数字でない1文字＋空白」なら、それを外したもの（外せるときだけ）
    public static func candidates(_ axTitle: String) -> [String] {
        let t1 = axTitle.hasSuffix(orcaSuffix) ? String(axTitle.dropLast(orcaSuffix.count)) : axTitle
        var result = [t1]
        if let first = t1.first, !first.isLetter, !first.isNumber {
            let rest = t1.dropFirst()
            if rest.first == " " {
                result.append(String(rest.dropFirst()))
            }
        }
        return result
    }
}
