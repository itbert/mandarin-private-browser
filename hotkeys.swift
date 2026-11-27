import Cocoa
import Carbon

@MainActor
final class HotkeyLauncher: NSObject, NSApplicationDelegate {
    private enum Shortcut: UInt32, CaseIterable {
        case open = 1
        case quit = 2

        var keyCode: UInt32 {
            switch self {
            case .open: UInt32(kVK_ANSI_M)
            case .quit: UInt32(kVK_ANSI_X)
            }
        }
    }

    private let signature: OSType = 0x4D4E4452 // MNDR
    private let executable: URL
    private let arguments: [String]
    private var eventHandler: EventHandlerRef?
    private var registeredKeys: [EventHotKeyRef] = []
    private var stopSignals: [DispatchSourceSignal] = []
    private var browser: Process?
    private var browserInput: FileHandle?
    private var reopenAfterExit = false
    private var stopping = false
    private var hotkeysActive = false

    init(executable: URL, arguments: [String]) {
        self.executable = executable
        self.arguments = arguments
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotkeysActive = registerHotkeys()
        stopSignals = [SIGINT, SIGTERM].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { [weak self] in self?.stop() }
            source.resume()
            return source
        }

        if hotkeysActive {
            print("Mandarin Browser · ⌃⇧⌘M открыть · ⌃⇧⌘X закрыть · Control+C завершить слушатель")
        }
        openBrowser()
        if browser == nil && !hotkeysActive { NSApp.terminate(nil) }
    }

    private func registerHotkeys() -> Bool {
        let target = GetApplicationEventTarget()
        var type = EventTypeSpec(eventClass: UInt32(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let result = GetEventParameter(
                event, OSType(kEventParamDirectObject), OSType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &key
            )
            guard result == noErr else { return result }
            let launcher = Unmanaged<HotkeyLauncher>.fromOpaque(context).takeUnretainedValue()
            return MainActor.assumeIsolated { launcher.handleHotkey(key) }
        }
        let status = InstallEventHandler(target, callback, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        guard status == noErr else { return reportRegistrationError(status) }

        for shortcut in Shortcut.allCases {
            let id = EventHotKeyID(signature: signature, id: shortcut.rawValue)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(shortcut.keyCode, UInt32(controlKey | shiftKey | cmdKey), id, target, 0, &ref)
            guard status == noErr, let ref else {
                unregisterHotkeys()
                return reportRegistrationError(status)
            }
            registeredKeys.append(ref)
        }
        return true
    }

    private func reportRegistrationError(_ status: OSStatus) -> Bool {
        fputs("Mandarin Browser: macOS не зарегистрировала хоткеи (\(status)). Запускаю браузер без них.\n", stderr)
        return false
    }

    private func unregisterHotkeys() {
        for key in registeredKeys { UnregisterEventHotKey(key) }
        registeredKeys.removeAll()
        if let eventHandler { RemoveEventHandler(eventHandler) }
        eventHandler = nil
    }

    private func handleHotkey(_ key: EventHotKeyID) -> OSStatus {
        guard key.signature == signature, let shortcut = Shortcut(rawValue: key.id) else {
            return OSStatus(eventNotHandledErr)
        }
        switch shortcut {
        case .open: openBrowser()
        case .quit: closeBrowser()
        }
        return noErr
    }

    private func openBrowser() {
        guard !stopping else { return }
        if let browser {
            if browserInput == nil {
                reopenAfterExit = true
            } else if browser.isRunning {
                NSRunningApplication(processIdentifier: browser.processIdentifier)?.activate(options: [.activateAllWindows])
            } else {
                reopenAfterExit = true
            }
            return
        }

        let child = Process()
        let pipe = Pipe()
        child.executableURL = executable
        child.arguments = ["--hotkey-child"] + arguments
        child.standardInput = pipe
        child.terminationHandler = { [weak self] process in
            DispatchQueue.main.async { self?.browserDidExit(process) }
        }
        do {
            try child.run()
            browser = child
            browserInput = pipe.fileHandleForWriting
        } catch {
            fputs("Mandarin Browser: не удалось открыть окно. \(error.localizedDescription)\n", stderr)
        }
    }

    private func closeBrowser() {
        reopenAfterExit = false
        // EOF asks the browser to quit normally, even if it is still starting.
        try? browserInput?.close()
        browserInput = nil
    }

    private func browserDidExit(_ process: Process) {
        guard browser === process else { return }
        try? browserInput?.close()
        browserInput = nil
        browser = nil
        if stopping || !hotkeysActive {
            NSApp.terminate(nil)
        } else if reopenAfterExit {
            reopenAfterExit = false
            openBrowser()
        }
    }

    private func stop() {
        guard !stopping else { return }
        stopping = true
        unregisterHotkeys()
        closeBrowser()
        if browser == nil { NSApp.terminate(nil) }
    }
}
