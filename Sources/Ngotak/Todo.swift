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
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("todo.json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([TodoItem].self, from: data) {
            items = decoded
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
        if let data = try? encoder.encode(items) {
            try? data.write(to: fileURL, options: .atomic)
        }
        onChange?()
    }
}

/// Floating todo list, modelled after Rectangle Pro's todo sidebar.
final class TodoWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    private let store = TodoStore.shared
    private let tableView = NSTableView()
    private let input = NSTextField()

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
        let doneColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("done"))
        doneColumn.width = 24
        let textColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("text"))
        textColumn.width = 260
        tableView.addTableColumn(doneColumn)
        tableView.addTableColumn(textColumn)
        scroll.documentView = tableView
        container.addSubview(scroll)

        input.placeholderString = "Add a task and press Return"
        input.translatesAutoresizingMaskIntoConstraints = false
        input.target = self
        input.action = #selector(addTodo)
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
        if tableColumn?.identifier.rawValue == "done" {
            let button = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleTodo(_:)))
            button.state = item.done ? .on : .off
            button.tag = row
            return button
        }
        let field = NSTextField(labelWithString: item.text)
        field.lineBreakMode = .byTruncatingTail
        field.textColor = item.done ? .secondaryLabelColor : .labelColor
        field.font = item.done ? .systemFont(ofSize: 12) : .systemFont(ofSize: 13)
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

    @objc private func clearCompleted() {
        store.clearCompleted()
    }
}
