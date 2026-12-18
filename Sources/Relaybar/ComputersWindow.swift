import AppKit
import RelaybarCore

@MainActor
final class ComputersWindow: NSObject, NSWindowDelegate {
    private unowned let pool: PoolController
    private var window: NSWindow?
    private let map = ComputersMap()
    private var shown: PoolComputersModel?

    init(pool: PoolController) {
        self.pool = pool
    }

    func show() {
        guard let model = pool.computersModel() else { return }
        let window = self.window ?? makeWindow()
        self.window = window
        shown = model
        map.update(model, pool: pool)
        window.setContentSize(map.frame.size)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        map.setFlowing(true)
    }

    func refreshIfVisible() {
        guard let window else { return }
        guard let model = pool.computersModel() else {
            window.close()
            return
        }
        map.applyFlow()
        guard window.isVisible || window.isMiniaturized, model != shown else { return }
        shown = model
        map.update(model, pool: pool)
        window.setContentSize(map.frame.size)
    }

    func windowWillClose(_ notification: Notification) {
        map.setFlowing(false)
        window = nil
        shown = nil
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        map.setFlowing(window?.occlusionState.contains(.visible) == true)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: map.frame.size), styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered, defer: false)
        window.title = "Computers"
        window.isReleasedWhenClosed = false
        window.contentView = map
        window.delegate = self
        window.center()
        return window
    }
}

@MainActor
final class ComputersMap: NSView {
    private static let width: CGFloat = 600
    private static let cardSize = NSSize(width: 172, height: 72)
    private static let cloudParts: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [(-58, -26, 42), (10, -54, 54), (68, -28, 44)]
    private let cloudShape = CAShapeLayer()
    private var lines: [CAShapeLayer] = []
    private var visible = false
    private var flowing = false
    private var movingLines: [CAShapeLayer] = []

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 356))
        wantsLayer = true
        cloudShape.lineWidth = 1.5
        layer?.addSublayer(cloudShape)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.applyFlow() } }
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    func setFlowing(_ on: Bool) {
        visible = on
        applyFlow()
    }

    func applyFlow() {
        flowing = visible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for line in movingLines {
            if flowing {
                guard line.animation(forKey: "flow") == nil else { continue }
                let animation = CABasicAnimation(keyPath: "lineDashPhase")
                let period = (line.lineDashPattern ?? []).reduce(0) { $0 + $1.doubleValue }
                animation.fromValue = 0
                animation.toValue = -period
                animation.duration = period / 10
                animation.repeatCount = .infinity
                line.add(animation, forKey: "flow")
            } else {
                line.removeAnimation(forKey: "flow")
            }
        }
    }

    func update(_ model: PoolComputersModel, pool: PoolController) {
        for view in subviews { view.removeFromSuperview() }
        for line in lines { line.removeFromSuperlayer() }
        lines = []
        movingLines = []

        var entries: [CardEntry] = []
        if let mac = model.thisMac { entries.append(.card(mac, name: "This Mac")) }
        entries += model.computers.map { .card($0, name: $0.host ?? "") }
        if model.canAddComputer { entries.append(.add) }
        let rows = max(2, (entries.count + 1) / 2)
        let height = max(356, CGFloat(rows) * 86 + 20)
        setFrameSize(NSSize(width: Self.width, height: height))
        let center = CGPoint(x: Self.width / 2, y: height / 2 - 2)
        let path = cloudPath(center: center)
        cloudShape.path = path

        for (index, entry) in entries.enumerated() {
            let left = index % 2 == 0
            let row = index / 2
            let top = 16 + CGFloat(row) * (height - 32 - Self.cardSize.height) / CGFloat(rows - 1)
            let x = left ? 10 : Self.width - 10 - Self.cardSize.width
            let frame = NSRect(x: x, y: top, width: Self.cardSize.width, height: Self.cardSize.height)
            if let route = entry.route {
                addLine(from: center, to: CGPoint(x: left ? frame.maxX : frame.minX, y: frame.midY), route: route)
            }
            addSubview(makeCard(entry, frame: frame, pool: pool))
        }
        let routes = entries.compactMap(\.route)
        let legend = NSStackView(views: [PoolComputerRoute.tailscale, .homeNetwork].filter(routes.contains).map(Self.legend))
        legend.spacing = 16
        let size = legend.fittingSize
        legend.frame = NSRect(x: (Self.width - size.width) / 2, y: height - size.height - 12, width: size.width, height: size.height)
        addSubview(legend)
        addSubview(makeHub(model, center: center, cloud: path, pool: pool))
        applyColors()
        applyFlow()
    }

    private func cloudPath(center: CGPoint) -> CGPath {
        let body = CGPath(
            roundedRect: CGRect(x: center.x - 110, y: center.y - 38, width: 220, height: 76), cornerWidth: 38, cornerHeight: 38,
            transform: nil)
        return Self.cloudParts.reduce(body) { path, part in
            let circle = CGPath(
                ellipseIn: CGRect(x: center.x + part.x - part.r, y: center.y + part.y - part.r, width: 2 * part.r, height: 2 * part.r),
                transform: nil)
            return path.union(circle)
        }
    }

    private func addLine(from start: CGPoint, to end: CGPoint, route: PoolComputerRoute) {
        let path = CGMutablePath()
        path.move(to: start)
        let dx = end.x - start.x
        path.addCurve(
            to: end, control1: CGPoint(x: start.x + dx * 0.45, y: start.y), control2: CGPoint(x: start.x + dx * 0.55, y: end.y))
        let line = CAShapeLayer()
        line.path = path
        line.fillColor = nil
        line.lineWidth = route == .tailscale ? 4 : 2
        line.lineCap = route == .tailscale ? .round : .butt
        line.lineDashPattern = route == .tailscale ? [0.1, 8] : [6, 6]
        line.name = route == .tailscale ? "tailscale" : "home"
        movingLines.append(line)
        layer?.insertSublayer(line, below: cloudShape)
        lines.append(line)
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let cyan = CardView.routeColor
            cloudShape.fillColor = NSColor.controlBackgroundColor.cgColor
            cloudShape.strokeColor = NSColor.secondaryLabelColor.cgColor
            for line in lines {
                switch line.name {
                case "tailscale": line.strokeColor = cyan.cgColor
                default: line.strokeColor = NSColor.secondaryLabelColor.cgColor
                }
            }
        }
    }

    private func makeHub(_ model: PoolComputersModel, center: CGPoint, cloud: CGPath, pool: PoolController) -> NSView {
        let dot = NSView(frame: NSRect(x: 0, y: 0, width: 8, height: 8))
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 4
        dot.layer?.backgroundColor = (model.hubReachable ? PoolStatus.color : NSColor.secondaryLabelColor).cgColor
        dot.widthAnchor.constraint(equalToConstant: 8).isActive = true
        dot.heightAnchor.constraint(equalToConstant: 8).isActive = true
        let name = Self.text(model.hubName, size: 15, color: .labelColor, weight: .semibold)
        let title = NSStackView(views: [name, dot])
        title.spacing = 6
        title.alignment = .centerY
        let status = Self.text(model.hubReachable ? "The helper · in use" : "Cannot reach", size: 11, color: .labelColor)
        let counts = Self.text(model.counts.map(\.text).joined(separator: " · "), size: 11, color: .labelColor)
        let stack = NSStackView(views: [title, status, counts])
        stack.orientation = .vertical
        stack.spacing = 3
        stack.alignment = .leading
        let size = stack.fittingSize
        let hit = HubView(frame: NSRect(x: center.x - 114, y: center.y - 110, width: 228, height: 150), shape: cloud)
        stack.frame = NSRect(x: 114 - size.width / 2, y: 74, width: size.width, height: size.height)
        hit.addSubview(stack)
        hit.menu = Self.menu(model.hubActions.map(Self.item), target: pool)
        return hit
    }

    private static func item(_ action: PoolHubAction) -> (String, Selector, String?) {
        switch action {
        case .addAccount: ("Add an account…", #selector(PoolController.addAnAccount), nil)
        case .changeOrder: ("Change order…", #selector(PoolController.changeOrder), nil)
        case .moveHelper: ("Move the helper…", #selector(PoolController.moveHelper), nil)
        case .useAwayFromHome: ("Use it away from home…", #selector(PoolController.setUpTailscale), nil)
        case .connectToNewComputer: ("Connect to the new computer…", #selector(PoolController.connectToNewComputer), nil)
        }
    }

    private func makeCard(_ entry: CardEntry, frame: NSRect, pool: PoolController) -> NSView {
        switch entry {
        case .add:
            let card = CardView(frame: frame, symbol: "plus", ghost: true)
            card.add(title: "Add a computer…", status: nil, problem: false)
            card.onClick = { [weak pool] in pool?.addComputer() }
            return card
        case .card(let info, let name):
            let card = CardView(frame: frame, symbol: info.host == nil ? "laptopcomputer" : "server.rack", ghost: false)
            let relink = info.status == .t3LinkExpired && info.canLinkT3
            card.add(title: name, status: relink ? "Expired · click to fix" : info.status.text, problem: info.status.isProblem)
            if let host = info.host {
                var items: [(String, Selector, String?)] = []
                if info.canLinkT3 {
                    items.append((info.linked ? "Re-link T3 Code" : "Link T3 Code", #selector(PoolController.relinkT3Computer(_:)), host))
                }
                items.append(("Remove \(host)…", #selector(PoolController.removeComputer(_:)), host))
                card.menu = Self.menu(items, target: pool)
            }
            return card
        }
    }

    static func menu(_ items: [(String, Selector, String?)], target: AnyObject) -> NSMenu {
        let menu = NSMenu()
        for (title, selector, host) in items {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = target
            item.representedObject = host
            menu.addItem(item)
        }
        return menu
    }

    static func text(_ string: String, size: CGFloat, color: NSColor, weight: NSFont.Weight = .regular) -> NSTextField {
        let field = NSTextField(labelWithString: string)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = color
        field.lineBreakMode = .byTruncatingTail
        return field
    }

    private static func legend(_ route: PoolComputerRoute) -> NSTextField {
        let color: NSColor = route == .tailscale ? CardView.routeColor : .secondaryLabelColor
        let text = NSMutableAttributedString(
            string: route == .tailscale ? "•••  " : "– – –  ",
            attributes: [.foregroundColor: color, .font: NSFont.systemFont(ofSize: 17, weight: .black)])
        text.append(
            NSAttributedString(
                string: route.label, attributes: [.foregroundColor: NSColor.labelColor, .font: NSFont.systemFont(ofSize: 11)]))
        return NSTextField(labelWithAttributedString: text)
    }

}

private final class HubView: NSView {
    private let shape: CGPath

    init(frame: NSRect, shape: CGPath) {
        self.shape = shape
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        shape.contains(point) ? super.hitTest(point) : nil
    }

    override func mouseDown(with event: NSEvent) {
        if let menu { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }
}

private enum CardEntry {
    case card(PoolComputerCard, name: String)
    case add

    var route: PoolComputerRoute? {
        if case .card(let info, _) = self { return info.route }
        return nil
    }
}

@MainActor
private final class CardView: NSView {
    var onClick: (() -> Void)?
    private let ghost: Bool

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { !ghost }

    init(frame: NSRect, symbol: String, ghost: Bool) {
        self.ghost = ghost
        super.init(frame: frame)
        wantsLayer = true
        let icon = NSImageView(frame: NSRect(x: 12, y: ghost ? (frame.height - 24) / 2 : 17, width: 24, height: 24))
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.contentTintColor = ghost ? .labelColor : .secondaryLabelColor
        addSubview(icon)
        if !ghost {
            layer?.cornerRadius = 12
            layer?.borderWidth = 1
        }
    }

    required init?(coder: NSCoder) { nil }

    static let routeColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? PoolStatus.color : NSColor(srgbRed: 0, green: 0.38, blue: 0.62, alpha: 1)
    }

    static let problemColor = NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return dark ? NSColor(srgbRed: 1, green: 0.55, blue: 0.5, alpha: 1) : NSColor(srgbRed: 0.72, green: 0.08, blue: 0.08, alpha: 1)
    }

    private var hasProblem = false

    func add(title: String, status: String?, problem: Bool) {
        hasProblem = problem
        needsDisplay = true
        let name = ComputersMap.text(
            title, size: 13, color: .labelColor, weight: ghost ? .regular : .semibold)
        name.frame = NSRect(x: 44, y: status == nil ? (bounds.height - 17) / 2 : 12, width: bounds.width - 52, height: 17)
        addSubview(name)
        if let status {
            let line = ComputersMap.text(
                status, size: 11, color: problem ? CardView.problemColor : .labelColor)
            line.frame = NSRect(x: 44, y: 31, width: bounds.width - 52, height: 15)
            addSubview(line)
        }
    }

    override func updateLayer() {
        layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        layer?.borderColor = (hasProblem ? CardView.problemColor : NSColor.secondaryLabelColor).cgColor
    }

    override func draw(_ dirtyRect: NSRect) {
        guard ghost else { return }
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12)
        path.lineWidth = 1.5
        path.setLineDash([5, 4], count: 2, phase: 0)
        NSColor.secondaryLabelColor.setStroke()
        path.stroke()
    }

    override func rightMouseDown(with event: NSEvent) {
        if let onClick { onClick() } else { super.rightMouseDown(with: event) }
    }

    override func mouseDown(with event: NSEvent) {
        if let onClick {
            onClick()
        } else if let menu {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        } else {
            super.mouseDown(with: event)
        }
    }
}
