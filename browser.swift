import Cocoa
import Carbon
import WebKit

private let startPage = """
<!doctype html>
<html lang="ru">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<title>Стартовая</title>
<style>
  :root { color-scheme: dark; }
  * { box-sizing: border-box; }
  body {
    margin: 0;
    min-height: 100vh;
    display: grid;
    place-items: center;
    background: radial-gradient(ellipse at 80% 45%, #65272c, #35171f 48%, #211116 80%);
    color: #fff2e9;
    font: 16px/1.5 -apple-system, system-ui, sans-serif;
  }
  main {
    width: min(100% - 5rem, 52rem);
    padding: 2.5rem 0;
    display: grid;
    grid-template-columns: minmax(0, 1fr) 36%;
    align-items: center;
    gap: 2rem;
  }
  h1 {
    margin: 0;
    font-size: clamp(2.75rem, 7.5vw, 6rem);
    font-weight: 720;
    line-height: .93;
    letter-spacing: -.075em;
  }
  h1 span { display: block; font: italic 450 .67em/.99 ui-serif, Georgia, serif; color: #ff9c76; }
  p { margin: 1.3rem 0 0; color: #e9c2b9; }
  .keys { display: flex; flex-wrap: wrap; gap: .8rem 1.25rem; margin-top: 1.6rem; font-size: .79rem; }
  .keys span { display: inline-flex; align-items: center; gap: .45rem; }
  kbd {
    white-space: nowrap; color: #ffe2d4; font: inherit;
    border: 1px solid #8e4b45; border-radius: .35rem; padding: .12rem .4rem;
  }
  .art {
    width: 100%; aspect-ratio: 1; position: relative; display: grid; place-items: center;
    isolation: isolate;
  }
  .art::before, .art::after {
    content: ""; position: absolute; width: 100%; height: 72%;
    border: 1px solid #f9a28b38; border-radius: 50%; transform: rotate(-28deg);
  }
  .art::before { width: 119%; height: 78%; transform: rotate(25deg); }
  .fruit {
    width: 67%; aspect-ratio: 1.07; position: relative; z-index: 1;
    border-radius: 50% 48% 49% 49%;
    background: radial-gradient(ellipse at 35% 25%, #ffca84, #ff8651 38%, #db422b 76%, #8f2429 100%);
    box-shadow: 0 1.2rem 4rem #19090e91, inset -.7rem -.9rem 1.6rem #a1222d69;
    transform: rotate(-13deg);
  }
  .fruit::before {
    content: ""; position: absolute; width: 30%; height: 23%; top: -11%; left: 48%;
    border-radius: 88% 8% 85% 12%; transform: rotate(-20deg);
    background: linear-gradient(140deg, #b8bf73, #6e7b48 73%);
  }
  .fruit::after {
    content: ""; position: absolute; inset: 0; border-radius: inherit; opacity: .25;
    background: radial-gradient(circle, #691728 0 .5px, transparent .8px) 0 0 / 5px 5px;
  }
  @media (max-width: 620px) {
    main { width: calc(100% - 3rem); gap: 1rem; grid-template-columns: minmax(0, 1fr) 28%; }
    .keys { gap: .55rem; }
  }
</style>
<main>
  <div>
    <h1>Mandarin <span>Browser</span></h1>
    <p>Введи адрес сайта в верхней строке.</p>
    <div class="keys">
      <span><kbd>⌘ L</kbd> Адрес</span>
      <span><kbd>⌘ T</kbd> Новая вкладка</span>
      <span><kbd>⌘ ⇧ T</kbd> Вернуть вкладку</span>
    </div>
  </div>
  <div class="art" aria-hidden="true"><div class="fruit"></div></div>
</main>
</html>
"""

private final class BrowserTab {
    let web: WKWebView
    var isHome = true
    var requestedURL: URL?
    var error: String?

    init(delegate: WKNavigationDelegate & WKUIDelegate, dataStore: WKWebsiteDataStore) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = delegate
        web.uiDelegate = delegate
    }

    var title: String {
        if isHome { return "Стартовая" }
        if let title = web.title, !title.isEmpty { return title }
        return requestedURL?.host ?? web.url?.host ?? "Загрузка…"
    }
}

private struct Visit {
    let title: String
    let url: URL
}

final class Browser: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
    private let startingAddress: String?
    private let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1050, height: 720),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    private let address = NSTextField()
    private let tabScroll = NSScrollView()
    private let tabStrip = NSStackView()
    private let pageView = NSView()
    private let status = NSTextField(wrappingLabelWithString: "")
    private let opacityLabel = NSTextField(labelWithString: "")
    private let chrome = NSColor(srgbRed: 0.16, green: 0.07, blue: 0.09, alpha: 1)
    private let surface = NSColor(srgbRed: 0.25, green: 0.12, blue: 0.15, alpha: 1)
    private let accent = NSColor(srgbRed: 1, green: 0.62, blue: 0.47, alpha: 1)
    private let ink = NSColor(srgbRed: 1, green: 0.94, blue: 0.91, alpha: 1)
    private let preferences = UserDefaults(suiteName: "app.mandarin.browser") ?? .standard
    private let websiteData = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "EA76B583-B43C-48BB-B104-946C220F2957")!)

    private var back: NSButton!
    private var forward: NSButton!
    private var allDesktops: NSButton!
    private var onTop: NSButton!
    private var tabs: [BrowserTab] = []
    private var selected = 0
    private var visits: [Visit] = []
    private var closedTabs: [BrowserTab] = []
    private var filePicker: FilePicker?
    private var uploadDirectory = FileManager.default.homeDirectoryForCurrentUser
    private var current: BrowserTab { tabs[selected] }

    init(startingAddress: String?) {
        self.startingAddress = startingAddress
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureWindow()
        addTab(startingAddress)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        if current.isHome { focusAddress() }
    }

    private func configureWindow() {
        window.title = "Mandarin Browser"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = chrome
        window.minSize = NSSize(width: 520, height: 360)
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.sharingType = .none
        window.delegate = self

        back = toolbarButton("chevron.left", "Назад", #selector(goBack))
        forward = toolbarButton("chevron.right", "Вперёд", #selector(goForward))
        let reload = toolbarButton("arrow.clockwise", "Обновить", #selector(refresh))
        let home = toolbarButton("house", "Стартовая", #selector(goHome))
        let history = toolbarButton("clock.arrow.circlepath", "История", #selector(showHistory))
        let add = toolbarButton("plus", "Новая вкладка", #selector(newTab))
        allDesktops = windowModeButton("rectangle.on.rectangle", "На всех рабочих столах", #selector(changeWindowMode))
        onTop = windowModeButton("pin", "Поверх окон", #selector(changeWindowMode))
        allDesktops.state = preferences.bool(forKey: "allDesktops") ? .on : .off
        onTop.state = preferences.bool(forKey: "onTop") ? .on : .off
        applyWindowMode()

        address.placeholderAttributedString = NSAttributedString(
            string: "Адрес сайта  ·  ⌘ L",
            attributes: [.foregroundColor: NSColor(srgbRed: 0.77, green: 0.63, blue: 0.62, alpha: 1)]
        )
        address.font = .systemFont(ofSize: 13)
        address.textColor = ink
        address.backgroundColor = surface
        address.drawsBackground = true
        address.isBezeled = false
        address.isBordered = false
        address.target = self
        address.action = #selector(useAddress)
        address.setAccessibilityLabel("Адрес сайта")
        address.setContentHuggingPriority(.defaultLow, for: .horizontal)
        address.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let addressWell = NSView()
        addressWell.wantsLayer = true
        addressWell.layer?.backgroundColor = surface.cgColor
        addressWell.layer?.cornerRadius = 8
        addressWell.layer?.borderWidth = 1
        addressWell.layer?.borderColor = accent.withAlphaComponent(0.22).cgColor
        address.translatesAutoresizingMaskIntoConstraints = false
        addressWell.addSubview(address)
        NSLayoutConstraint.activate([
            addressWell.heightAnchor.constraint(equalToConstant: 32),
            addressWell.widthAnchor.constraint(greaterThanOrEqualToConstant: 100),
            address.leadingAnchor.constraint(equalTo: addressWell.leadingAnchor, constant: 10),
            address.trailingAnchor.constraint(equalTo: addressWell.trailingAnchor, constant: -10),
            address.centerYAnchor.constraint(equalTo: addressWell.centerYAnchor)
        ])

        tabStrip.orientation = .horizontal
        tabStrip.spacing = 6
        tabScroll.documentView = tabStrip
        tabScroll.drawsBackground = false
        tabScroll.hasHorizontalScroller = true
        tabScroll.scrollerStyle = .overlay
        tabScroll.heightAnchor.constraint(equalToConstant: 34).isActive = true

        let wordmark = NSTextField(labelWithString: "Mandarin Browser")
        wordmark.textColor = accent
        wordmark.font = .systemFont(ofSize: 12, weight: .semibold)
        wordmark.setContentCompressionResistancePriority(.required, for: .horizontal)
        let tabRow = NSStackView(views: [wordmark, tabScroll, add])
        tabRow.distribution = .fill
        tabRow.alignment = .centerY
        tabRow.spacing = 10
        let toolbar = NSStackView(views: [
            back, forward, reload, home, addressWell, history, allDesktops, onTop, makeOpacityControl()
        ])
        toolbar.distribution = .fill
        toolbar.spacing = 6
        toolbar.alignment = .centerY

        status.textColor = .white
        status.font = .systemFont(ofSize: 12)
        status.isHidden = true

        let body = NSStackView(views: [tabRow, toolbar, status, pageView])
        body.orientation = .vertical
        body.distribution = .fill
        body.alignment = .leading
        body.spacing = 8
        body.setHuggingPriority(.defaultLow, for: .vertical)
        pageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        pageView.wantsLayer = true
        pageView.layer?.cornerRadius = 9
        pageView.layer?.masksToBounds = true
        pageView.layer?.backgroundColor = chrome.cgColor
        body.translatesAutoresizingMaskIntoConstraints = false
        let content = window.contentView!
        content.addSubview(body)
        let layoutTop = (window.contentLayoutGuide as? NSLayoutGuide)?.topAnchor ?? content.topAnchor
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: layoutTop, constant: 6),
            body.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 10),
            body.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            body.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -10),
            tabRow.widthAnchor.constraint(equalTo: body.widthAnchor),
            toolbar.widthAnchor.constraint(equalTo: body.widthAnchor),
            status.widthAnchor.constraint(equalTo: body.widthAnchor),
            pageView.widthAnchor.constraint(equalTo: body.widthAnchor)
        ])

        let browserEvents: NSEvent.EventTypeMask = [.keyDown, .rightMouseDown, .rightMouseUp, .leftMouseDown]
        NSEvent.addLocalMonitorForEvents(matching: browserEvents) { [weak self] event in
            guard let self, event.window === self.window else { return event }
            switch event.type {
            case .rightMouseDown, .rightMouseUp:
                return nil
            case .leftMouseDown:
                return event.modifierFlags.contains(.control) ? nil : event
            case .keyDown:
                break
            default:
                return event
            }
            if event.keyCode == 53, let picker = self.filePicker {
                picker.cancel()
                return nil
            }
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            let key = event.charactersIgnoringModifiers?.lowercased()
            if modifiers == [.command, .shift], key == "t" {
                if let index = self.closedTabs.indices.last { self.restoreTab(at: index) }
                return nil
            }
            guard modifiers == [.command] else { return event }
            let editAction: Selector? = switch (key, event.keyCode) {
            case ("a", _), (_, UInt16(kVK_ANSI_A)): #selector(NSText.selectAll(_:))
            case ("c", _), (_, UInt16(kVK_ANSI_C)): #selector(NSText.copy(_:))
            case ("v", _), (_, UInt16(kVK_ANSI_V)): #selector(NSText.paste(_:))
            default: nil
            }
            if let editAction {
                return NSApp.sendAction(editAction, to: nil, from: self) ? nil : event
            }
            switch key {
            case "l": self.focusAddress()
            case "r": self.refresh()
            case "t": self.newTab()
            case "w": self.closeTab(at: self.selected)
            case "9": self.activateTab(at: self.tabs.count - 1)
            default:
                guard let key, let number = Int(key), (1...8).contains(number) else { return event }
                self.activateTab(at: number - 1)
            }
            return nil
        }
    }

    private func makeOpacityControl() -> NSStackView {
        let savedOpacity = preferences.object(forKey: "windowOpacity") as? Double ?? 0.94
        let slider = NSSlider(
            value: savedOpacity, minValue: 0.65, maxValue: 1,
            target: self, action: #selector(changeOpacity(_:))
        )
        slider.isContinuous = true
        slider.controlSize = .small
        slider.toolTip = "Непрозрачность окна"
        slider.setAccessibilityLabel("Непрозрачность окна")
        slider.widthAnchor.constraint(equalToConstant: 72).isActive = true

        opacityLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        opacityLabel.textColor = ink
        opacityLabel.alignment = .right
        opacityLabel.widthAnchor.constraint(equalToConstant: 34).isActive = true
        applyOpacity(slider.doubleValue)

        let control = NSStackView(views: [slider, opacityLabel])
        control.alignment = .centerY
        control.spacing = 4
        return control
    }

    @objc private func changeOpacity(_ slider: NSSlider) {
        applyOpacity(slider.doubleValue)
        preferences.set(slider.doubleValue, forKey: "windowOpacity")
    }

    private func applyOpacity(_ opacity: Double) {
        window.alphaValue = CGFloat(opacity)
        opacityLabel.stringValue = "\(Int((opacity * 100).rounded()))%"
    }

    private func toolbarButton(_ symbol: String, _ label: String, _ action: Selector) -> NSButton {
        let button = NSButton(title: "", target: self, action: action)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.contentTintColor = ink
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.widthAnchor.constraint(equalToConstant: 28).isActive = true
        button.heightAnchor.constraint(equalToConstant: 28).isActive = true
        return button
    }

    private func windowModeButton(_ symbol: String, _ label: String, _ action: Selector) -> NSButton {
        let button = toolbarButton(symbol, label, action)
        button.setButtonType(.pushOnPushOff)
        button.wantsLayer = true
        button.layer?.cornerRadius = 7
        return button
    }

    @objc private func changeWindowMode() {
        preferences.set(allDesktops.state == .on, forKey: "allDesktops")
        preferences.set(onTop.state == .on, forKey: "onTop")
        applyWindowMode()
    }

    private func applyWindowMode() {
        let followsDesktops = allDesktops.state == .on
        let floats = onTop.state == .on
        var behavior = window.collectionBehavior
        behavior.remove([.canJoinAllSpaces, .fullScreenAuxiliary])
        if followsDesktops { behavior.insert(.canJoinAllSpaces) }
        if followsDesktops && floats { behavior.insert(.fullScreenAuxiliary) }
        window.collectionBehavior = behavior
        window.level = floats ? .floating : .normal

        for button in [allDesktops!, onTop!] {
            let active = button.state == .on
            button.contentTintColor = active ? chrome : ink
            button.layer?.backgroundColor = (active ? accent : surface).cgColor
        }
    }

    private func addTab(_ address: String? = nil) {
        let tab = BrowserTab(delegate: self, dataStore: websiteData)
        tabs.append(tab)
        showTab(at: tabs.count - 1)
        if let address {
            navigate(address, in: tab)
        } else {
            loadHome(in: tab)
        }
    }

    private func showTab(at index: Int) {
        selected = index
        let web = current.web
        if web.superview !== pageView {
            filePicker?.cancel()
            pageView.subviews.forEach { $0.removeFromSuperview() }
            pageView.addSubview(web)
            web.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                web.leadingAnchor.constraint(equalTo: pageView.leadingAnchor),
                web.trailingAnchor.constraint(equalTo: pageView.trailingAnchor),
                web.topAnchor.constraint(equalTo: pageView.topAnchor),
                web.bottomAnchor.constraint(equalTo: pageView.bottomAnchor)
            ])
        }
        updateToolbar(forceAddress: true)
        updateTabStrip()
        tabStrip.layoutSubtreeIfNeeded()
        tabStrip.scrollToVisible(tabStrip.arrangedSubviews[index].frame)
    }

    private func updateTabStrip() {
        for view in tabStrip.arrangedSubviews {
            tabStrip.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        for (index, tab) in tabs.enumerated() {
            let label = NSButton(title: tab.title, target: self, action: #selector(selectTab(_:)))
            label.isBordered = false
            label.tag = index
            label.alignment = .left
            label.lineBreakMode = .byTruncatingTail
            label.attributedTitle = NSAttributedString(
                string: tab.title, attributes: [
                    .foregroundColor: index == selected ? accent : ink,
                    .font: NSFont.systemFont(ofSize: 12, weight: index == selected ? .semibold : .regular)
                ]
            )
            label.toolTip = tab.title
            label.widthAnchor.constraint(equalToConstant: 134).isActive = true
            let close = toolbarButton("xmark", "Закрыть вкладку", #selector(closeTabButton(_:)))
            close.tag = index

            let cell = NSStackView(views: [label, close])
            cell.spacing = 2
            cell.edgeInsets = NSEdgeInsets(top: 1, left: 10, bottom: 1, right: 3)
            cell.wantsLayer = true
            cell.layer?.cornerRadius = 8
            cell.layer?.backgroundColor = surface.cgColor
            cell.layer?.borderWidth = index == selected ? 1 : 0
            cell.layer?.borderColor = accent.withAlphaComponent(0.5).cgColor
            tabStrip.addArrangedSubview(cell)
        }
        tabStrip.frame.size = tabStrip.fittingSize
    }

    private func updateToolbar(forceAddress: Bool = false) {
        if forceAddress || address.currentEditor() == nil {
            address.stringValue = current.isHome ? "" :
                (current.requestedURL ?? current.web.url)?.absoluteString ?? ""
        }
        back.isEnabled = current.web.canGoBack
        forward.isEnabled = current.web.canGoForward
        status.stringValue = current.error ?? ""
        status.isHidden = current.error == nil
    }

    private func focusAddress() {
        window.makeFirstResponder(address)
        address.selectText(nil)
    }

    private func loadHome(in tab: BrowserTab) {
        tab.isHome = true
        tab.requestedURL = nil
        tab.error = nil
        tab.web.loadHTMLString(startPage, baseURL: nil)
        if tab === current {
            updateToolbar(forceAddress: true)
            updateTabStrip()
        }
    }

    private func navigate(_ input: String, in tab: BrowserTab) {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            loadHome(in: tab)
            return
        }
        let candidate = value.contains("://") ? value : "https://" + value
        guard let url = URL(string: candidate),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host, !host.isEmpty else {
            tab.error = "Введи действительный адрес HTTP или HTTPS."
            updateToolbar()
            address.stringValue = value
            return
        }
        tab.isHome = false
        tab.requestedURL = url
        tab.error = nil
        tab.web.load(URLRequest(url: url))
        if tab === current {
            updateToolbar(forceAddress: true)
            updateTabStrip()
        }
    }

    @objc private func useAddress() {
        let value = address.stringValue
        filePicker?.cancel()
        window.makeFirstResponder(current.web)
        navigate(value, in: current)
    }

    @objc private func goHome() {
        filePicker?.cancel()
        loadHome(in: current)
        focusAddress()
    }

    @objc private func goBack() {
        filePicker?.cancel()
        current.web.goBack()
    }

    @objc private func goForward() {
        filePicker?.cancel()
        current.web.goForward()
    }

    @objc private func refresh() {
        filePicker?.cancel()
        if current.isHome { loadHome(in: current) }
        else { current.web.reload() }
    }

    @objc private func newTab() {
        addTab()
        focusAddress()
    }

    @objc private func selectTab(_ sender: NSButton) {
        activateTab(at: sender.tag)
    }

    private func activateTab(at index: Int) {
        guard tabs.indices.contains(index), index != selected else { return }
        window.makeFirstResponder(nil)
        showTab(at: index)
    }

    @objc private func closeTabButton(_ sender: NSButton) {
        closeTab(at: sender.tag)
    }

    private func closeTab(at index: Int) {
        guard tabs.indices.contains(index) else { return }
        if tabs.count == 1 {
            window.performClose(nil)
            return
        }
        let active = current
        let tab = tabs.remove(at: index)
        closedTabs.append(tab)
        if closedTabs.count > 12 { closedTabs.removeFirst() }
        let next = tabs.firstIndex { $0 === active } ?? min(index, tabs.count - 1)
        if active === tab { window.makeFirstResponder(nil) }
        showTab(at: next)
    }

    @objc private func showHistory(_ sender: NSButton) {
        let menu = NSMenu()
        menu.addItem(historyHeading("Недавно закрытые вкладки"))
        if closedTabs.isEmpty { menu.addItem(historyHeading("Пока пусто")) }
        for index in closedTabs.indices.reversed() {
            let tab = closedTabs[index]
            let item = NSMenuItem(title: tab.title, action: #selector(reopenTab(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.toolTip = tab.web.url?.absoluteString
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(historyHeading("Посещённые страницы"))
        if visits.isEmpty { menu.addItem(historyHeading("Пока пусто")) }
        for visit in visits.prefix(15) {
            let item = NSMenuItem(title: visit.title, action: #selector(openVisit(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = visit.url
            item.toolTip = visit.url.absoluteString
            menu.addItem(item)
        }
        if !visits.isEmpty || !closedTabs.isEmpty {
            menu.addItem(.separator())
            let clear = NSMenuItem(title: "Очистить историю", action: #selector(clearHistory), keyEquivalent: "")
            clear.target = self
            menu.addItem(clear)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.minY), in: sender)
    }

    private func historyHeading(_ title: String) -> NSMenuItem {
        NSMenuItem(title: title, action: nil, keyEquivalent: "")
    }

    @objc private func reopenTab(_ sender: NSMenuItem) {
        restoreTab(at: sender.tag)
    }

    private func restoreTab(at index: Int) {
        guard closedTabs.indices.contains(index) else { return }
        window.makeFirstResponder(nil)
        tabs.append(closedTabs.remove(at: index))
        showTab(at: tabs.count - 1)
    }

    @objc private func openVisit(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        addTab(url.absoluteString)
    }

    @objc private func clearHistory() {
        visits.removeAll()
        closedTabs.removeAll()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let tab = tabs.first(where: { $0.web === webView }) ??
                closedTabs.first(where: { $0.web === webView }) else { return }
        tab.error = nil
        tab.requestedURL = nil
        tab.isHome = webView.url?.scheme == "about" || webView.url == nil
        guard tabs.contains(where: { $0 === tab }) else { return }
        if let url = webView.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            visits.removeAll { $0.url == url }
            visits.insert(Visit(title: tab.title, url: url), at: 0)
            if visits.count > 15 { visits.removeLast() }
        }
        if tab === current { updateToolbar() }
        updateTabStrip()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        reportNavigationError(error, in: webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        reportNavigationError(error, in: webView)
    }

    private func reportNavigationError(_ error: Error, in web: WKWebView) {
        guard (error as NSError).code != NSURLErrorCancelled,
              let tab = tabs.first(where: { $0.web === web }) else { return }
        tab.error = "Не удалось открыть страницу. \(error.localizedDescription)"
        if tab === current { updateToolbar() }
        updateTabStrip()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if !tabs.isEmpty, webView === current.web { filePicker?.cancel() }
    }

    func webView(
        _ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void
    ) {
        guard !tabs.isEmpty, webView === current.web, filePicker == nil else {
            completionHandler(nil)
            return
        }

        // Keep file selection in the same window as the page.
        let picker = FilePicker(
            directory: uploadDirectory,
            sourceHost: frame.securityOrigin.host,
            allowsMultipleSelection: parameters.allowsMultipleSelection,
            selectsDirectories: parameters.allowsDirectories
        ) { [weak self, weak webView] urls, directory in
            if let self {
                self.filePicker?.removeFromSuperview()
                self.filePicker = nil
                webView?.isHidden = false
                if let webView, webView === self.current.web { self.window.makeFirstResponder(webView) }
                if urls != nil { self.uploadDirectory = directory }
            }
            completionHandler(urls)
        }
        filePicker = picker
        picker.translatesAutoresizingMaskIntoConstraints = false
        pageView.addSubview(picker, positioned: .above, relativeTo: webView)
        NSLayoutConstraint.activate([
            picker.leadingAnchor.constraint(equalTo: pageView.leadingAnchor),
            picker.trailingAnchor.constraint(equalTo: pageView.trailingAnchor),
            picker.topAnchor.constraint(equalTo: pageView.topAnchor),
            picker.bottomAnchor.constraint(equalTo: pageView.bottomAnchor)
        ])
        webView.isHidden = true
        picker.focusList()
    }

    func windowWillClose(_ notification: Notification) { filePicker?.cancel() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
private enum MandarinBrowserApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        var arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.first == "--hotkey-host" {
            arguments.removeFirst()
            let executable = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
            let launcher = HotkeyLauncher(executable: executable, arguments: arguments)
            app.delegate = launcher
            withExtendedLifetime(launcher) { app.run() }
            return
        }
        if arguments.first == "--hotkey-child" {
            arguments.removeFirst()
            FileHandle.standardInput.readabilityHandler = { input in
                guard input.availableData.isEmpty else { return }
                input.readabilityHandler = nil
                DispatchQueue.main.async { NSApp.terminate(nil) }
            }
        }
        let delegate = Browser(startingAddress: arguments.first)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
