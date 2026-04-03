import AppKit

// icone dock + fenetre au premier plan au lancement
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let sym = NSImage(systemSymbolName: "waveform.circle.fill", accessibilityDescription: "whispermlx") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 512, weight: .medium)
            NSApp.applicationIconImage = sym.withSymbolConfiguration(cfg)
        }
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            for w in NSApp.windows { w.makeKeyAndOrderFront(nil) }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for w in sender.windows { w.makeKeyAndOrderFront(nil) }
        }
        NSApp.activate(ignoringOtherApps: true)
        return true
    }
}
