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

    func walls(at pointer: CGPoint, among displays: [DisplayGeometry]) -> DisplayWalls {
        DisplayWalls.at(pointer, in: frame, others: displays.filter { $0.id != id }.map(\.frame))
    }

    func edge(at pointer: CGPoint, among displays: [DisplayGeometry]) -> SnapEdge? {
        SnapEdge.at(pointer, in: frame, walls: walls(at: pointer, among: displays))
    }

    static func quickTarget(at pointer: CGPoint, in displays: [DisplayGeometry]) -> SnapTarget? {
        guard let display = display(at: pointer, in: displays),
              let edge = display.edge(at: pointer, among: displays) else { return nil }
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

    var metrics: PickerMetrics {
        PickerMetrics(count: edge.layouts.count, vertical: edge.isVertical)
    }

    var target: SnapTarget {
        let layout = edge.layouts[index]
        return SnapTarget(layout: layout, frame: layout.frame(in: display.visibleFrame))
    }
}

final class SnapGuide {
    private static let exitTolerance: CGFloat = 18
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
            let metrics = candidate.metrics
            let index = metrics.index(at: pointer, in: menuFrame)
                ?? candidate.edge.selection(at: pointer, from: candidate.anchor, itemLength: metrics.itemLength)
            if index != candidate.index {
                candidate.index = index
                self.candidate = candidate
                show(candidate)
            }
            return
        }

        let edge = display.edge(at: pointer, among: displays)
        if edge == nil, let candidate, candidate.display.id == display.id, candidate.menuFrame == nil,
           candidate.edge.isNear(pointer, in: display.frame, tolerance: Self.exitTolerance) {
            return
        }
        guard let edge else { clear(); return }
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
        let placed = candidate.metrics.frame(centering: edge.defaultIndex, on: candidate.anchor)
        let width = placed.width
        let height = placed.height
        var x = placed.minX
        var y = placed.minY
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
        panels.showPicker(frame: frame, layouts: candidate.edge.layouts, selected: candidate.index, metrics: candidate.metrics)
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

    func showPicker(frame: CGRect, layouts: [SnapLayout], selected: Int, metrics: PickerMetrics) {
        let root = LayoutPicker(layouts: layouts, selected: selected, metrics: metrics)
        let panel = picker ?? makePanel(level: .statusBar)
        if let pickerContent {
            pickerContent.rootView = root
        } else {
            let view = NSHostingView(rootView: root)
            panel.contentView = view
            panel.hasShadow = true
            panel.setAccessibilityElement(false)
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
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 12, yRadius: 12)
        NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
        box.fill()
        NSColor.controlAccentColor.withAlphaComponent(0.8).setStroke()
        box.lineWidth = 2
        box.stroke()
    }
}

struct LayoutPicker: View {
    let layouts: [SnapLayout]
    let selected: Int
    let metrics: PickerMetrics

    var body: some View {
        let stack = metrics.vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        VStack(spacing: 0) {
            stack {
                ForEach(Array(layouts.enumerated()), id: \.element) { index, layout in
                    let isSelected = index == selected
                    LayoutGlyph(layout: layout)
                        .frame(width: 28, height: 19)
                        .foregroundStyle(isSelected ? Color.white : Color.secondary)
                        .frame(width: PickerMetrics.item.width - 6, height: PickerMetrics.item.height - 6)
                        .background(isSelected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                        .frame(width: PickerMetrics.item.width, height: PickerMetrics.item.height)
                }
            }
            .frame(width: metrics.tilesSize.width, height: metrics.tilesSize.height)

            Text(layouts[min(max(selected, 0), layouts.count - 1)].rawValue)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .frame(height: PickerMetrics.labelHeight)
        }
        .padding(PickerMetrics.padding)
        .frame(width: metrics.size.width, height: metrics.size.height, alignment: .top)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.1)))
    }
}

private struct LayoutGlyph: View {
    let layout: SnapLayout

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 0.75, dy: 0.75)
            let outline = Path(roundedRect: bounds, cornerRadius: 3)
            let filled = layout.frame(in: bounds.insetBy(dx: 2.5, dy: 2.5))
            context.stroke(outline, with: .foreground, lineWidth: 1.5)
            context.fill(Path(roundedRect: filled, cornerRadius: 1.5), with: .foreground)
        }
    }
}
