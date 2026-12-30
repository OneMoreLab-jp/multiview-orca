import AppKit

// main.swift の先頭はメインスレッドだが、型の上では分からないので明示する
MainActor.assumeIsolated {
    let app = NSApplication.shared
    // NSApplication は delegate を強く持たない。run() が戻らないので、この束縛が持ち続ける
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
