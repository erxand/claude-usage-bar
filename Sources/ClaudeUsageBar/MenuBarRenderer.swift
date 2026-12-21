import AppKit
import UsageCore

/// Draws the widgets into one image. The menu bar and the settings window both use it,
/// so what the settings show is always exact.
struct MenuBarRenderer {
    private struct Block {
        var width: CGFloat
        var alpha: CGFloat = 1
        var draw: (NSRect) -> Void
    }

    static let height: CGFloat = 22

    let settings: AppSettings
    let windows: [WindowID: UsageWindow]
    let now: Date
    let isStale: (UsageWindow) -> Bool
    let needsAttention: Bool

    @MainActor
    init(model: AppModel) {
        settings = model.settings
        windows = model.windows
        now = model.now
        needsAttention = model.needsAttention
        isStale = { [now, stale = settings.staleAfterMinutes * 60] in now.timeIntervalSince($0.updatedAt) > stale }
    }

    func image() -> NSImage {
        var groups = settings.limits.filter(\.on)
            .map { limit in limit.activeWidgets.map { block($0, limit, windows[limit.window]) } }
            .filter { !$0.isEmpty }
        if settings.lineBetweenLimits, !groups.isEmpty { groups = Array(groups.map { [$0] }.joined(separator: [[line]])) }
        var blocks = Array(groups.joined())
        if needsAttention { blocks.append(symbol("clock.badge.exclamationmark")) }
        if blocks.isEmpty { blocks = [symbol("gauge.with.dots.needle.33percent")] }
        return image(blocks)
    }

    /// One widget by itself, for the settings window. Without real numbers it shows invented ones,
    /// because a row of dashes says nothing about what each widget looks like.
    func image(of widget: BarWidget, in limit: LimitSettings) -> NSImage {
        var window = windows[limit.window]
        if window?.isExpired(at: now) ?? true || window?.pace(at: now, duration: limit.window.duration) == nil {
            window = UsageWindow(usedPercent: 40, resetsAt: now.addingTimeInterval(limit.window.duration * 0.6), updatedAt: now)
        }
        window?.updatedAt = now
        return image([block(widget, limit, window)])
    }

    private func image(_ blocks: [Block]) -> NSImage {
        let spacing = settings.spacing
        let width = blocks.map(\.width).reduce(0, +) + spacing * CGFloat(blocks.count - 1)
        // The handler runs each time the image is shown, so colors follow the menu bar's appearance.
        let image = NSImage(size: NSSize(width: max(ceil(width), 1), height: Self.height), flipped: false) { _ in
            var x: CGFloat = 0
            for block in blocks {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current?.cgContext.setAlpha(block.alpha)
                block.draw(NSRect(x: x, y: 0, width: block.width, height: Self.height))
                NSGraphicsContext.restoreGraphicsState()
                x += block.width + spacing
            }
            return true
        }
        image.cacheMode = .never
        return image
    }

    /// The same content in words, for VoiceOver.
    func spokenText() -> String {
        settings.limits.filter(\.on).map { limit in
            let words = limit.activeWidgets.filter { $0.kind != .label }.map { widget in
                let content = WidgetContent(widget: widget, limit: limit, window: windows[limit.window], now: now)
                return "\(widget.kind.title) \(content.text)"
            }
            return "\(limit.window.title): \(words.joined(separator: ", "))"
        }.joined(separator: ". ")
    }

    // MARK: Widgets

    private func block(_ widget: BarWidget, _ limit: LimitSettings, _ window: UsageWindow?) -> Block {
        let content = WidgetContent(widget: widget, limit: limit, window: window, now: now)
        let hasLabelAbove = widget.labelAbove && widget.kind != .label && !limit.label.isEmpty
        let color = color(widget, content.level)
        var block: Block
        if widget.kind.isBar {
            block = bar(content.fraction, width: widget.width, color: color)
        } else if widget.kind.isRing {
            block = ring(content.fraction, color: color)
        } else {
            block = text(content.text, size: hasLabelAbove ? min(settings.fontSize, 11) : settings.fontSize, color: color)
        }
        if hasLabelAbove { block = labelled(block, limit.label) }
        if let window, isStale(window) { block.alpha = 0.45 }
        return block
    }

    private func color(_ widget: BarWidget, _ level: WidgetContent.Level) -> NSColor {
        guard widget.color == BarWidget.automaticColor else { return NSColor(hex: widget.color) ?? .labelColor }
        if widget.kind == .label { return .labelColor.faded(0.65) }
        switch level {
        case .normal: return .labelColor
        case .warning: return NSColor(hex: settings.warnColor) ?? .labelColor
        case .critical: return NSColor(hex: settings.criticalColor) ?? .labelColor
        }
    }

    private func text(_ string: String, size: Double, color: NSColor) -> Block {
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: settings.boldText ? .bold : .medium)
        let text = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        let textSize = text.size()
        return Block(width: ceil(textSize.width)) { rect in
            text.draw(at: NSPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2))
        }
    }

    private func bar(_ fraction: Double?, width: CGFloat, color: NSColor) -> Block {
        Block(width: width) { rect in
            let track = NSRect(x: rect.minX, y: rect.midY - 3.5, width: rect.width, height: 7)
            let shape = NSBezierPath(roundedRect: track, xRadius: 3.5, yRadius: 3.5)
            NSColor.labelColor.faded(0.22).setFill()
            shape.fill()
            guard let fraction, fraction > 0 else { return }
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            color.setFill()
            NSRect(x: track.minX, y: track.minY, width: max(track.width * fraction, 2), height: track.height).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    private func ring(_ fraction: Double?, color: NSColor) -> Block {
        Block(width: 15) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            // With a label on top there is less room, so shrink to what is there.
            let radius = min(rect.width, rect.height) / 2 - 1.5
            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            track.lineWidth = 3
            NSColor.labelColor.faded(0.22).setStroke()
            track.stroke()
            guard let fraction, fraction > 0 else { return }
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 360 * fraction, clockwise: true)
            arc.lineWidth = 3
            color.setStroke()
            arc.stroke()
        }
    }

    private func labelled(_ block: Block, _ string: String) -> Block {
        let label = NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: 8, weight: .medium), .foregroundColor: NSColor.labelColor.faded(0.65),
        ])
        let size = label.size()
        return Block(width: max(block.width, ceil(size.width))) { rect in
            label.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.maxY - size.height + 0.5))
            block.draw(NSRect(x: rect.midX - block.width / 2, y: 0, width: block.width, height: 14))
        }
    }

    private var line: Block {
        let color = NSColor.labelColor.faded(0.35)
        return Block(width: 1) { rect in
            color.setFill()
            NSRect(x: rect.minX, y: rect.midY - 6, width: 1, height: 12).fill()
        }
    }

    private func symbol(_ name: String) -> Block {
        let style = NSImage.SymbolConfiguration(pointSize: settings.fontSize, weight: .medium)
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(style) else {
            return Block(width: 0) { _ in }
        }
        let size = symbol.size
        return Block(width: ceil(size.width)) { rect in
            let target = NSRect(x: rect.minX, y: rect.midY - size.height / 2, width: size.width, height: size.height)
            let tinted = NSImage(size: size, flipped: false) { bounds in
                symbol.draw(in: bounds)
                NSColor.labelColor.set()
                bounds.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: target)
        }
    }
}

extension NSColor {
    /// Like withAlphaComponent, which fixes a system color to the current appearance. This one still
    /// changes with the menu bar, whose appearance can differ from the rest of the system.
    func faded(_ alpha: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            var color = self
            appearance.performAsCurrentDrawingAppearance { color = self.withAlphaComponent(alpha) }
            return color
        }
    }

    /// "#RRGGBB"; nil for anything else.
    convenience init?(hex: String) {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : hex[...]
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255, alpha: 1
        )
    }

    var hex: String {
        guard let color = usingColorSpace(.sRGB) else { return "" }
        let parts = [color.redComponent, color.greenComponent, color.blueComponent]
        return "#" + parts.map { String(format: "%02X", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }
}
