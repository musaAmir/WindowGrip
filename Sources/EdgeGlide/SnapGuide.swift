import AppKit
import SwiftUI

struct DisplayGeometry {
    let id: NSNumber
    let frame: CGRect
    let visibleFrame: CGRect

    static func current() -> [DisplayGeometry] {
        let screens = NSScreen.screens
        guard let desktopTop = screens.first?.frame.maxY else { return [] }
        return screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            return DisplayGeometry(
                id: id,
                frame: flip(screen.frame, around: desktopTop),
                visibleFrame: flip(screen.visibleFrame, around: desktopTop)
            )
        }
    }

    // AX and Quartz count down from the primary display's top edge.
    static func flip(_ frame: CGRect, around top: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
    }

    static func display(at pointer: CGPoint, in displays: [DisplayGeometry]) -> DisplayGeometry? {
        // Prefer a display whose interior contains the pointer at a shared seam.
        displays.first { $0.frame.contains(pointer) } ?? displays.first {
            pointer.x >= $0.frame.minX && pointer.x <= $0.frame.maxX
                && pointer.y >= $0.frame.minY && pointer.y <= $0.frame.maxY
        }
    }

    static func quickTarget(at pointer: CGPoint, in displays: [DisplayGeometry]) -> SnapTarget? {
        guard let display = display(at: pointer, in: displays),
              let edge = SnapEdge.at(pointer, in: display.frame) else { return nil }
        let layout = edge.layouts[edge.defaultIndex]
        return SnapTarget(layout: layout, frame: layout.frame(in: display.visibleFrame))
    }
}

private struct SnapCandidate {
    let display: DisplayGeometry
    let edge: SnapEdge
    var anchor: CGPoint
    var index: Int
    var menuFrame: CGRect?

    var target: SnapTarget {
        let layout = edge.layouts[index]
        return SnapTarget(layout: layout, frame: layout.frame(in: display.visibleFrame))
    }
}

final class SnapGuide {
    private static let tile: CGFloat = 66
    private static let cross: CGFloat = 52
    private static let padding: CGFloat = 5
    private let panels: SnapPanels
    private let displays: [DisplayGeometry]
    private let showsPicker: Bool
    private var candidate: SnapCandidate?
    private var dwell: Timer?

    private(set) var target: SnapTarget?

    init(panels: SnapPanels, displays: [DisplayGeometry], showsPicker: Bool) {
        self.panels = panels
        self.displays = displays
        self.showsPicker = showsPicker
    }

    func update(at pointer: CGPoint) {
        guard let display = DisplayGeometry.display(at: pointer, in: displays) else { clear(); return }
        if var candidate, candidate.display.id == display.id, let menuFrame = candidate.menuFrame,
           menuFrame.contains(pointer) || candidate.edge.canKeepMenu(at: pointer, in: display.frame, from: candidate.anchor) {
            let itemLength = candidate.edge.isVertical ? Self.cross : Self.tile
            let index: Int
            if menuFrame.insetBy(dx: Self.padding, dy: Self.padding).contains(pointer) {
                let offset = candidate.edge.isVertical ? pointer.y - menuFrame.minY : pointer.x - menuFrame.minX
                index = min(candidate.edge.layouts.count - 1, Int((offset - Self.padding) / itemLength))
            } else {
                index = candidate.edge.selection(at: pointer, from: candidate.anchor, itemLength: itemLength)
            }
            if index != candidate.index {
                candidate.index = index
                self.candidate = candidate
                show(candidate)
            }
            return
        }

        guard let edge = SnapEdge.at(pointer, in: display.frame) else { clear(); return }
        if var candidate, candidate.display.id == display.id, candidate.edge == edge, candidate.menuFrame == nil {
            if hypot(pointer.x - candidate.anchor.x, pointer.y - candidate.anchor.y) >= 9 {
                candidate.anchor = pointer
                self.candidate = candidate
                scheduleDwell()
            }
            return
        }

        let candidate = SnapCandidate(display: display, edge: edge, anchor: pointer, index: edge.defaultIndex)
        self.candidate = candidate
        show(candidate)
        scheduleDwell()
    }

    func clear() {
        dwell?.invalidate()
        dwell = nil
        candidate = nil
        target = nil
        panels.hide()
    }

    private func scheduleDwell() {
        dwell?.invalidate()
        guard showsPicker else { return }
        let timer = Timer(timeInterval: 0.32, repeats: false) { [weak self] _ in self?.openPicker() }
        dwell = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func openPicker() {
        guard var candidate else { return }
        let edge = candidate.edge
        let visible = candidate.display.visibleFrame.insetBy(dx: 10, dy: 10)
        let count = CGFloat(edge.layouts.count)
        let width = (edge.isVertical ? Self.tile : count * Self.tile) + 2 * Self.padding
        let height = (edge.isVertical ? count * Self.cross : Self.cross) + 2 * Self.padding
        var x = candidate.anchor.x - CGFloat(edge.defaultIndex) * Self.tile - Self.tile / 2 - Self.padding
        var y = candidate.anchor.y - CGFloat(edge.defaultIndex) * Self.cross - Self.cross / 2 - Self.padding
        if edge.isVertical {
            x = edge == .left ? visible.minX : visible.maxX - width
        } else {
            let top = edge == .top || edge == .topLeft || edge == .topRight
            y = top ? visible.minY : visible.maxY - height
        }
        candidate.menuFrame = CGRect(
            x: min(max(x, visible.minX), visible.maxX - width),
            y: min(max(y, visible.minY), visible.maxY - height),
            width: width,
            height: height
        )
        self.candidate = candidate
        show(candidate)
    }

    private func show(_ candidate: SnapCandidate) {
        target = candidate.target
        panels.showPreview(candidate.target.frame)
        guard let frame = candidate.menuFrame else { panels.hidePicker(); return }
        panels.showPicker(
            frame: frame, tile: Self.tile, cross: Self.cross, padding: Self.padding,
            layouts: candidate.edge.layouts, selected: candidate.index, vertical: candidate.edge.isVertical
        )
    }
}

final class SnapPanels {
    private var preview: NSPanel?
    private var picker: NSPanel?
    private var pickerContent: NSHostingView<LayoutPicker>?

    func showPreview(_ frame: CGRect) {
        let inset = frame.insetBy(dx: 6, dy: 6)
        guard inset.width > 0, inset.height > 0 else { return }
        let panel = preview ?? makePanel(level: .floating)
        if preview == nil {
            panel.contentView = PreviewView()
            preview = panel
        }
        position(panel, at: inset)
    }

    func showPicker(
        frame: CGRect, tile: CGFloat, cross: CGFloat, padding: CGFloat,
        layouts: [SnapLayout], selected: Int, vertical: Bool
    ) {
        let root = LayoutPicker(layouts: layouts, selected: selected, vertical: vertical, tile: tile, cross: cross, padding: padding)
        let panel = picker ?? makePanel(level: .statusBar)
        if let pickerContent {
            pickerContent.rootView = root
        } else {
            let view = NSHostingView(rootView: root)
            panel.contentView = view
            panel.hasShadow = true
            picker = panel
            pickerContent = view
        }
        position(panel, at: frame)
    }

    func hidePicker() { picker?.orderOut(nil) }

    func hide() {
        preview?.orderOut(nil)
        hidePicker()
    }

    private func position(_ panel: NSPanel, at frame: CGRect) {
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        let nativeFrame = DisplayGeometry.flip(frame, around: top)
        if panel.frame != nativeFrame { panel.setFrame(nativeFrame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func makePanel(level: NSWindow.Level) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = level
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.animationBehavior = .none
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        return panel
    }
}

private final class PreviewView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 13, yRadius: 13)
        NSColor.systemTeal.withAlphaComponent(0.20).setFill()
        box.fill()
        NSColor.systemTeal.withAlphaComponent(0.86).setStroke()
        box.lineWidth = 2
        box.stroke()
    }
}

private struct LayoutPicker: View {
    let layouts: [SnapLayout]
    let selected: Int
    let vertical: Bool
    let tile: CGFloat
    let cross: CGFloat
    let padding: CGFloat

    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(Array(layouts.enumerated()), id: \.element) { index, layout in
                VStack(spacing: 4) {
                    LayoutGlyph(layout: layout)
                        .frame(width: 23, height: 15)
                    Text(layout.rawValue)
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(1)
                }
                .frame(width: tile - 4, height: cross - 4)
                .foregroundStyle(index == selected ? Color.white : Color.primary)
                .background(index == selected ? Color.teal : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                .frame(width: tile, height: cross)
            }
        }
        .padding(padding)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct LayoutGlyph: View {
    let layout: SnapLayout

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let outline = Path(roundedRect: bounds, cornerRadius: 2)
            let filled = layout.frame(in: bounds.insetBy(dx: 2, dy: 2))
            context.stroke(outline, with: .foreground, lineWidth: 1)
            context.fill(Path(roundedRect: filled, cornerRadius: 1), with: .foreground)
        }
    }
}
