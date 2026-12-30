import Foundation

/// ワークスペースごとの「列の数」。`orca terminal list --include-visual-layouts --json` の分割の木から数える。
public enum ColumnCount {
    /// 1つのワークスペースの列の数の上限
    public static let maxColumns = 8

    /// `result.visualLayouts[]` を読み、`worktreeId` → 列の数（1〜`maxColumns`）にする。
    /// `ok: false` や `result` 無しは throw。`visualLayouts` が無ければ空。
    /// 同じ `worktreeId` が複数あれば、`root` が読めた中で先のもの。`root` が読めない1件は飛ばす。
    public static func decode(_ data: Data) throws -> [String: Int] {
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.ok else { throw OrcaWorkspaceList.DecodeError.notOk }
        guard let result = envelope.result else {
            throw DecodingError.keyNotFound(
                Envelope.CodingKeys.result,
                .init(codingPath: [], debugDescription: "result がありません"))
        }
        var counts: [String: Int] = [:]
        for layout in (result.visualLayouts ?? []).compactMap(\.value) {
            guard let root = layout.root?.value, counts[layout.worktreeId] == nil else { continue }
            counts[layout.worktreeId] = min(root.columns, maxColumns)
        }
        return counts
    }

    // MARK: JSON の中間型（足りない項目・読めない項目に寛容）

    /// 読めなければ `value` が nil になるだけで、周りを巻き込んで失敗しない
    private struct Lenient<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws {
            value = try? T(from: decoder)
        }
    }

    private struct Envelope: Decodable {
        let ok: Bool
        let result: Result?

        enum CodingKeys: String, CodingKey { case ok, result }

        struct Result: Decodable { let visualLayouts: [Lenient<Layout>]? }
    }

    private struct Layout: Decodable {
        let worktreeId: String
        let root: Lenient<Node>?
    }

    /// 分割の木の1ノード。`group` は1列、`split` は向きで子を足すか大きいほうを取る。知らない `type` は1列。
    private final class Node: Decodable {
        let type: String?
        let direction: String?
        let first: Lenient<Node>?
        let second: Lenient<Node>?

        var columns: Int {
            guard type == "split" else { return 1 }
            let children = [first?.value, second?.value].compactMap { $0?.columns }
            guard !children.isEmpty else { return 1 }
            return direction == "horizontal" ? children.reduce(0, +) : children.max() ?? 1
        }
    }
}
