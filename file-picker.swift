import Cocoa

final class FilePicker: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private struct Entry {
        let url: URL
        let isDirectory: Bool
    }

    private let table = NSTableView()
    private let pathField = NSTextField()
    private let message = NSTextField(labelWithString: "")
    private let attach = NSButton()
    private let selectsDirectories: Bool
    private let onClose: ([URL]?, URL) -> Void
    private var directory: URL
    private var entries: [Entry] = []
    private var finished = false

    init(
        directory: URL, sourceHost: String, allowsMultipleSelection: Bool, selectsDirectories: Bool,
        onClose: @escaping ([URL]?, URL) -> Void
    ) {
        self.directory = directory
        self.selectsDirectories = selectsDirectories
        self.onClose = onClose
        super.init(frame: .zero)
        configure(sourceHost: sourceHost, allowsMultipleSelection: allowsMultipleSelection)
        openDirectory(directory)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func focusList() { window?.makeFirstResponder(table) }
    @objc func cancel() { finish(with: nil) }

    private func configure(sourceHost: String, allowsMultipleSelection: Bool) {
        appearance = NSAppearance(named: .darkAqua)
        wantsLayer = true
        layer?.backgroundColor = NSColor(srgbRed: 0.16, green: 0.07, blue: 0.09, alpha: 1).cgColor

        let title = NSTextField(labelWithString: selectsDirectories ? "Выбери папку" : "Выбери файлы")
        title.font = .systemFont(ofSize: 21, weight: .semibold)
        let subtitle = NSTextField(labelWithString: sourceHost.isEmpty ? "Прикрепление к странице" : "Для сайта \(sourceHost)")
        subtitle.textColor = .secondaryLabelColor
        subtitle.lineBreakMode = .byTruncatingMiddle

        pathField.target = self
        pathField.action = #selector(openPath)
        pathField.setAccessibilityLabel("Путь к папке")
        pathField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let up = NSButton(title: "↑", target: self, action: #selector(goUp))
        up.toolTip = "Родительская папка"
        let home = NSButton(title: "Домой", target: self, action: #selector(goHome))
        let downloads = NSButton(title: "Загрузки", target: self, action: #selector(openDownloads))
        let locations = NSStackView(views: [up, home, downloads, pathField])
        locations.distribution = .fill
        locations.alignment = .centerY
        locations.spacing = 6

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("file"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 26
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.autoresizingMask = [.width]
        table.usesAlternatingRowBackgroundColors = true
        table.allowsMultipleSelection = allowsMultipleSelection
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(openRow)
        table.setAccessibilityLabel("Файлы и папки")

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        message.textColor = .secondaryLabelColor
        message.lineBreakMode = .byTruncatingTail
        message.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let cancelButton = NSButton(title: "Отмена", target: self, action: #selector(cancel))
        attach.title = selectsDirectories ? "Выбрать папку" : "Прикрепить"
        attach.target = self
        attach.action = #selector(confirmSelection)
        attach.bezelStyle = .rounded
        let footer = NSStackView(views: [message, cancelButton, attach])
        footer.distribution = .fill
        footer.alignment = .centerY
        footer.spacing = 8

        let body = NSStackView(views: [title, subtitle, locations, scroll, footer])
        body.orientation = .vertical
        body.distribution = .fill
        body.alignment = .leading
        body.spacing = 8
        body.translatesAutoresizingMaskIntoConstraints = false
        addSubview(body)
        NSLayoutConstraint.activate([
            body.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            body.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            body.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            body.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            subtitle.widthAnchor.constraint(equalTo: body.widthAnchor),
            locations.widthAnchor.constraint(equalTo: body.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: body.widthAnchor),
            footer.widthAnchor.constraint(equalTo: body.widthAnchor)
        ])
    }

    private func openDirectory(_ url: URL) {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        directory = url.standardizedFileURL
        pathField.stringValue = directory.path
        table.deselectAll(nil)
        do {
            let children = try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
            )
            entries = children.compactMap { child in
                var values = try? child.resourceValues(forKeys: keys)
                if values?.isSymbolicLink == true {
                    values = try? child.resolvingSymlinksInPath().resourceValues(forKeys: keys)
                }
                if values?.isDirectory == true { return Entry(url: child, isDirectory: true) }
                guard !selectsDirectories, values?.isRegularFile == true else { return nil }
                return Entry(url: child, isDirectory: false)
            }.sorted { a, b in
                if a.isDirectory != b.isDirectory { return a.isDirectory }
                return a.url.lastPathComponent.localizedStandardCompare(b.url.lastPathComponent) == .orderedAscending
            }
            message.stringValue = entries.isEmpty ? "В папке ничего нет для выбора" : ""
        } catch {
            entries = []
            message.stringValue = "Не удалось открыть папку"
        }
        table.reloadData()
        updateSelection()
    }

    @objc private func goUp() { openDirectory(directory.deletingLastPathComponent()) }
    @objc private func goHome() { openDirectory(FileManager.default.homeDirectoryForCurrentUser) }
    @objc private func openDownloads() {
        if let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
            openDirectory(downloads)
        }
    }

    @objc private func openPath() {
        let value = pathField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let path = (value as NSString).expandingTildeInPath
        guard path.hasPrefix("/") else {
            message.stringValue = "Введи полный путь к папке"
            return
        }
        openDirectory(URL(fileURLWithPath: path, isDirectory: true))
        focusList()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let entry = entries[row]
        let name = NSTextField(labelWithString: entry.url.lastPathComponent)
        name.lineBreakMode = .byTruncatingMiddle
        let symbol = entry.isDirectory ? "folder" : "doc"
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.contentTintColor = entry.isDirectory ? .systemOrange : .secondaryLabelColor
        icon.widthAnchor.constraint(equalToConstant: 16).isActive = true
        let cell = NSStackView(views: [icon, name])
        cell.spacing = 7
        cell.edgeInsets = NSEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) { updateSelection() }

    private var selection: [Entry] {
        table.selectedRowIndexes.compactMap { entries.indices.contains($0) ? entries[$0] : nil }
    }

    private func updateSelection() {
        let selected = selection
        attach.isEnabled = !selected.isEmpty && selected.allSatisfy { $0.isDirectory == selectsDirectories }
    }

    @objc private func openRow() {
        let row = table.clickedRow
        guard entries.indices.contains(row) else { return }
        let entry = entries[row]
        if entry.isDirectory { openDirectory(entry.url) }
        else { confirmSelection() }
    }

    @objc private func confirmSelection() {
        guard attach.isEnabled else { return }
        finish(with: selection.map { $0.url.resolvingSymlinksInPath() })
    }

    private func finish(with urls: [URL]?) {
        guard !finished else { return }
        finished = true
        onClose(urls, directory)
    }
}
