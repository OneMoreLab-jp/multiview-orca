import CoreGraphics

/// AX で読んだ Orca のウィンドウ1枚。座標は AX（主画面の左上が原点、下向きが正）。
public struct AXWindowInfo: Equatable, Sendable {
    public let handle: WindowHandle
    /// AX の題名（`<window list の title> — Orca`。頭に `◌ ` などが付くことがある）
    public let title: String
    public let frame: CGRect
    public let isMinimized: Bool
    public let isFullScreen: Bool

    public init(handle: WindowHandle, title: String, frame: CGRect, isMinimized: Bool, isFullScreen: Bool) {
        self.handle = handle
        self.title = title
        self.frame = frame
        self.isMinimized = isMinimized
        self.isFullScreen = isFullScreen
    }
}

/// 画面とウィンドウを読む・動かす口。本物は AX と CG で、テストでは偽物に差し替える。
public protocol WindowDriving {
    /// アクセシビリティの許可があれば true（許可を求める画面は出さない）
    func isTrusted() -> Bool
    /// つないでいる画面。座標は AX の向き
    func screens() -> [ScreenInfo]
    /// Orca のウィンドウの一覧。Orca が見つからなければ nil。
    /// 同じ AX ウィンドウには、呼び出しをまたいで同じ `handle` を返す。
    func orcaWindows() -> [AXWindowInfo]?
    /// Orca の手前のウィンドウ（`kAXFocusedWindowAttribute`）の枠。AX の座標。読めなければ nil
    func focusedOrcaWindowFrame() -> CGRect?
    /// 閉じるボタンを押す。押せたら true（閉じたかどうかは `window list` で確かめる）
    func pressClose(_ handle: WindowHandle) -> Bool
    /// 最小化を戻す
    func unminimize(_ handle: WindowHandle)
    /// それぞれを目標の枠へ動かし、目標に着いたと確かめられたものを返す
    /// （本物は、全部が動き終えたあとに `ArrivalCheck` で確かめ直す）
    func place(_ targets: [WindowHandle: CGRect]) -> Set<WindowHandle>
}
