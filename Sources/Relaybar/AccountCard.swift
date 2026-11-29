import AppKit
import RelaybarCore

final class AccountCard: NSView {
    private let account: Account
    private let logo: NSImage
    private let opens: String?
    private let open: (String) -> Void
    private let status: () -> PoolStatus?
    static let width: CGFloat = 250
    static let inset: CGFloat = 14
    static let rowHeight: CGFloat = 18
    static let nameFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let smallFont = NSFont.systemFont(ofSize: 11)
    static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)

    init(
        account: Account, logo: NSImage, opens: String?, status: @escaping () -> PoolStatus? = { nil },
        open: @escaping (String) -> Void
    ) {
        self.account = account
        self.logo = logo
        self.opens = opens
        self.open = open
        self.status = status
        let count = [account.session, account.weekly].compactMap { $0 }.count + account.extras.count
        let rows = CGFloat(max(1, count + (account.stale ? 1 : 0)))
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 32 + rows * Self.rowHeight))
        toolTip = opens.map { "Open " + URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
    }

    override func mouseUp(with event: NSEvent) {
        guard let opens else { return }
        enclosingMenuItem?.menu?.cancelTracking()
        open(opens)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let inset = Self.inset
        if opens != nil, enclosingMenuItem?.isHighlighted == true {
            NSColor.quaternaryLabelColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 1), xRadius: 6, yRadius: 6).fill()
        }
        Render.tint(logo, account.tint.color).draw(
            in: NSRect(x: inset, y: 7, width: 14, height: 14), from: .zero,
            operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        Self.draw(account.menuName, font: Self.nameFont, color: .labelColor, at: NSPoint(x: inset + 21, y: 5), maxWidth: 160)
        drawStatus()

        var y: CGFloat = 28
        let hasExtras = !account.extras.isEmpty
        let labelWidth: CGFloat = hasExtras ? 48 : 24
        let primary: [(String, Window?)] = [
            (hasExtras ? "Gem 5h" : "5h", account.session),
            (hasExtras ? "Gem 7d" : "7d", account.weekly),
        ]
        let rows: [(String, Window)] =
            primary.compactMap { label, window in window.map { (label, $0) } }
            + account.extras.map { ($0.label, $0.window) }
        for (label, window) in rows {
            Self.drawRow(
                label, window, y: y, width: bounds.width, labelWidth: labelWidth, value: account.tint.color,
                bar: account.tint == .plain ? NSColor.secondaryLabelColor : account.tint.color)
            y += Self.rowHeight
        }
        if account.stale {
            Self.draw("Login expired", font: Self.smallFont, color: .systemOrange, at: NSPoint(x: inset, y: y), maxWidth: 200)
        } else if rows.isEmpty {
            Self.draw(
                "Waiting for \(account.kind.displayName)", font: Self.smallFont, color: .tertiaryLabelColor,
                at: NSPoint(x: inset, y: y), maxWidth: 200)
        }
    }

    private func drawStatus() {
        guard let status = status() else { return }
        let text: String
        let color: NSColor
        switch status {
        case .inUse: (text, color) = ("in use", PoolStatus.color)
        case .paused: (text, color) = ("paused", .tertiaryLabelColor)
        case .signedOut: (text, color) = ("signed out", .systemRed)
        }
        let attributes: [NSAttributedString.Key: Any] = [.font: Self.smallFont, .foregroundColor: color]
        let width = ceil((text as NSString).size(withAttributes: attributes).width)
        let right = bounds.width - Self.inset
        (text as NSString).draw(at: NSPoint(x: right - width, y: 7), withAttributes: attributes)
        guard status == .inUse else { return }
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: right - width - 11, y: 11, width: 6, height: 6)).fill()
    }

    static func drawRow(
        _ label: String, _ window: Window, y: CGFloat, width: CGFloat, labelWidth: CGFloat = 24, value color: NSColor, bar: NSColor
    ) {
        let inset = Self.inset
        let right = width - inset
        let low = window.left <= 10
        Self.draw(label, font: Self.smallFont, color: .secondaryLabelColor, at: NSPoint(x: inset, y: y), maxWidth: labelWidth)

        let reset = Self.resets(window)
        let resetAttributes: [NSAttributedString.Key: Any] = [.font: Self.smallFont, .foregroundColor: NSColor.secondaryLabelColor]
        let resetWidth = (reset as NSString).size(withAttributes: resetAttributes).width
        (reset as NSString).draw(at: NSPoint(x: right - resetWidth, y: y), withAttributes: resetAttributes)

        let valueRight = right - 52
        let value = "\(window.left)%"
        let valueAttributes: [NSAttributedString.Key: Any] = [.font: Self.valueFont, .foregroundColor: low ? Tint.low : color]
        let valueWidth = (value as NSString).size(withAttributes: valueAttributes).width
        (value as NSString).draw(at: NSPoint(x: valueRight - valueWidth, y: y - 1), withAttributes: valueAttributes)

        let track = NSRect(x: inset + labelWidth, y: y + 6, width: valueRight - 40 - inset - labelWidth, height: 4)
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        guard window.left > 0 else { return }
        let fill = NSRect(x: track.minX, y: track.minY, width: max(4, track.width * CGFloat(window.left) / 100), height: track.height)
        (low ? Tint.low : bar).setFill()
        NSBezierPath(roundedRect: fill, xRadius: 2, yRadius: 2).fill()
    }

    static func draw(_ text: String, font: NSFont, color: NSColor, at point: NSPoint, maxWidth: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
        (text as NSString).draw(
            in: NSRect(x: point.x, y: point.y, width: maxWidth, height: font.boundingRectForFont.height),
            withAttributes: attributes)
    }

    static func resets(_ window: Window) -> String {
        guard let date = window.resetsAt else { return "" }
        let seconds = date.timeIntervalSinceNow
        if seconds < 86_400 {
            let minutes = max(0, Int(seconds / 60))
            return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
        }
        let format = DateFormatter()
        format.setLocalizedDateFormatFromTemplate("EEE")
        return format.string(from: date)
    }
}
