import AppKit

struct TodoItem: Codable, Equatable, Identifiable {
    var id: UUID
    var text: String
    var done: Bool
}

final class TodoStore {
    static let shared = TodoStore()

    private(set) var items: [TodoItem] = []
    var onChange: (() -> Void)?

    private let fileURL: URL

    private init() {
        let fileManager = FileManager.default
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ngotak", isDirectory: true)
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true,
                                         attributes: [.posixPermissions: 0o700])
        fileURL = base.appendingPathComponent("todo.json")
        guard fileManager.fileExists(atPath: fileURL.path) else { return }
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([TodoItem].self, from: data) {
            items = decoded
        } else {
            // Keep the only copy for recovery instead of overwriting it with [].
            let backup = fileURL.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
            try? fileManager.moveItem(at: fileURL, to: backup)
            print("Ngotak: todo.json was unreadable; moved to \(backup.lastPathComponent)")
        }
    }

    func add(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        items.append(TodoItem(id: UUID(), text: trimmed, done: false))
        persist()
    }

    func toggle(_ item: TodoItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].done.toggle()
        persist()
    }

    func update(_ item: TodoItem, text: String) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].text = text
        persist()
    }

    func remove(_ item: TodoItem) {
        items.removeAll { $0.id == item.id }
        persist()
    }

    func clearCompleted() {
        items.removeAll { $0.done }
        persist()
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(items)
            try data.write(to: fileURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                                   ofItemAtPath: fileURL.path)
        } catch {
            print("Ngotak: todo save failed: \(error)")
        }
        onChange?()
    }
}

/// Floating todo list, modelled after Rectangle Pro's todo sidebar.
final class TodoWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    private let store = TodoStore.shared
    private let tableView = NSTableView()
    private let input = NSTextField()
    private let emptyState = EmptyStateView(title: "No tasks yet",
                                            message: "Add a task below and press Return.")

    init() {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 420),
                            styleMask: [.titled, .closable, .resizable, .utilityWindow],
                            backing: .buffered,
                            defer: false)
        panel.title = "Todo"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false // controller retains the panel; AppKit must not release it
        panel.center()
        super.init(window: panel)

        let container = NSView()

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        tableView.headerView = nil
        tableView.rowHeight = 24
        tableView.dataSource = self
        tableView.delegate = self
        tableView.setAccessibilityLabel("Todo list")
        let doneColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("done"))
        doneColumn.width = 24
        let textColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("text"))
        textColumn.width = 240
        let deleteColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("delete"))
        deleteColumn.width = 24
        tableView.addTableColumn(doneColumn)
        tableView.addTableColumn(textColumn)
        tableView.addTableColumn(deleteColumn)
        scroll.documentView = tableView
        container.addSubview(scroll)

        emptyState.translatesAutoresizingMaskIntoConstraints = false
        emptyState.isHidden = !store.items.isEmpty
        container.addSubview(emptyState)

        input.placeholderString = "Add a task and press Return"
        input.translatesAutoresizingMaskIntoConstraints = false
        input.target = self
        input.action = #selector(addTodo)
        input.setAccessibilityLabel("New task")
        container.addSubview(input)

        let add = NSButton(title: "Add", target: self, action: #selector(addTodo))
        add.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(add)

        let clear = NSButton(title: "Clear Completed", target: self, action: #selector(clearCompleted))
        clear.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(clear)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            scroll.bottomAnchor.constraint(equalTo: input.topAnchor, constant: -10),
            emptyState.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            emptyState.centerYAnchor.constraint(equalTo: scroll.centerYAnchor),
            emptyState.widthAnchor.constraint(lessThanOrEqualTo: scroll.widthAnchor, constant: -24),
            input.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            input.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -40),
            add.leadingAnchor.constraint(equalTo: input.trailingAnchor, constant: 8),
            add.centerYAnchor.constraint(equalTo: input.centerYAnchor),
            add.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            clear.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            clear.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -10)
        ])

        panel.contentView = container
        store.onChange = { [weak self] in
            self?.tableView.reloadData()
            self?.refreshEmptyState()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        let config = ConfigStore.shared.config
        if config.todoModeEnabled,
           let screen = NSScreen.main ?? NSScreen.screens.first {
            // Todo mode docks the list to a screen edge as a persistent sidebar.
            var frame = screen.visibleFrame
            let width = CGFloat(config.todoSidebarWidth)
            if config.todoSidebarPosition == .right {
                frame.origin.x = frame.maxX - width
            }
            frame.size.width = width
            window?.setFrame(frame, display: true)
        }
        tableView.reloadData()
        refreshEmptyState()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(input)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        store.items.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard store.items.indices.contains(row) else { return nil }
        let item = store.items[row]
        if tableColumn?.identifier.rawValue == "delete" {
            let button = NSButton(title: "×", target: self, action: #selector(deleteTodo(_:)))
            button.isBordered = false
            button.font = .systemFont(ofSize: 14)
            button.tag = row
            button.setAccessibilityLabel("Delete \(item.text)")
            return button
        }
        if tableColumn?.identifier.rawValue == "done" {
            let button = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleTodo(_:)))
            button.state = item.done ? .on : .off
            button.tag = row
            button.setAccessibilityLabel(item.text)
            return button
        }
        let field = NSTextField(labelWithString: item.text)
        field.lineBreakMode = .byTruncatingTail
        field.font = Theme.Font.body
        if item.done {
            field.attributedStringValue = NSAttributedString(string: item.text, attributes: [
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .foregroundColor: Theme.Color.textSecondary,
                .font: Theme.Font.body
            ])
        } else {
            field.textColor = Theme.Color.textPrimary
        }
        return field
    }

    @objc private func addTodo() {
        store.add(input.stringValue)
        input.stringValue = ""
    }

    @objc private func toggleTodo(_ sender: NSButton) {
        guard store.items.indices.contains(sender.tag) else { return }
        store.toggle(store.items[sender.tag])
    }

    @objc private func deleteTodo(_ sender: NSButton) {
        guard store.items.indices.contains(sender.tag) else { return }
        store.remove(store.items[sender.tag])
    }

    private func refreshEmptyState() {
        emptyState.isHidden = !store.items.isEmpty
    }

    @objc private func clearCompleted() {
        let alert = NSAlert()
        alert.messageText = "Clear completed tasks?"
        alert.informativeText = "Completed tasks are removed from the list."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Clear")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        store.clearCompleted()
    }
}
