import AppKit
import SwiftUI

struct DisplayGeometry: Equatable {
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

    // With `seams` off, a side shared with another display never snaps, so
    // windows pass between displays cleanly.
    func edge(
        at pointer: CGPoint, among displays: [DisplayGeometry], distance: CGFloat, seams: Bool,
        enabled: Set<SnapEdge> = Set(SnapEdge.allCases)
    ) -> SnapEdge? {
        let walls = seams ? DisplayWalls.all : walls(at: pointer, among: displays)
        return SnapEdge.at(pointer, in: frame, walls: walls, distance: distance, enabled: enabled)
    }

    static func quickTarget(
        at pointer: CGPoint, in displays: [DisplayGeometry], distance: CGFloat, seams: Bool,
        zones: SnapZones = .standard
    ) -> SnapTarget? {
        guard let display = display(at: pointer, in: displays),
              let edge = display.edge(
                at: pointer, among: displays, distance: distance, seams: seams, enabled: zones.activeEdges
              ) else {
            return nil
        }
        guard let layout = zones[edge].layout else { return nil }
        return SnapTarget(layout: layout, frame: layout.frame(in: display.visibleFrame, centerScale: zones.centerFraction))
    }
}

struct SnapCandidate: Equatable {
    let display: DisplayGeometry
    let edge: SnapEdge
    let anchor: CGPoint
    // What a release applies when no picker layout is selected.
    let quick: SnapLayout?
    // The picker's layouts, and which of them is the quick-snap layout.
    let layouts: [SnapLayout]
    let home: Int?
    let centerScale: CGFloat
    var index: Int?
    var menuFrame: CGRect?

    var metrics: PickerMetrics {
        PickerMetrics(count: layouts.count, vertical: edge.isVertical)
    }

    var layout: SnapLayout? { index.map { layouts[$0] } ?? quick }

    var target: SnapTarget? {
        layout.map { SnapTarget(layout: $0, frame: $0.frame(in: display.visibleFrame, centerScale: centerScale)) }
    }
}

// Decides which edge, layout, and picker apply as the pointer moves. It has
// no UI so the transitions can be tested.
struct SnapTracker {
    static let exitTolerance: CGFloat = 12
    // With no quick-snap layout in the picker, the pointer has to slide this
    // far along the edge before a picker layout is chosen.
    static let slideDeadZone: CGFloat = 12

    let displays: [DisplayGeometry]
    let distance: CGFloat
    let seams: Bool
    let zones: SnapZones
    private(set) var candidate: SnapCandidate?

    init(displays: [DisplayGeometry], distance: CGFloat, seams: Bool, zones: SnapZones = .standard) {
        self.displays = displays
        self.distance = distance
        self.seams = seams
        self.zones = zones
    }

    mutating func clear() { candidate = nil }

    mutating func update(at pointer: CGPoint) {
        guard let display = DisplayGeometry.display(at: pointer, in: displays) else { candidate = nil; return }
        let zone = display.edge(
            at: pointer, among: displays, distance: distance, seams: seams, enabled: zones.activeEdges
        )

        if var current = candidate, current.display == display {
            // Hovering a tile always picks it.
            if let menu = current.menuFrame, let index = current.metrics.index(at: pointer, in: menu) {
                current.index = index
                candidate = current
                return
            }
            // A corner takes over from an edge the pointer slides along.
            let entersCorner = zone?.isCorner == true && zone != current.edge
            if !entersCorner, keeps(current, at: pointer) {
                if current.edge.isCorner {
                    if current.edge.zone(in: display.frame, distance: distance).contains(pointer) {
                        current.index = current.home
                    }
                } else if current.edge.isNear(pointer, in: display.frame, tolerance: distance + Self.exitTolerance) {
                    current.index = slideSelection(for: current, at: pointer)
                }
                candidate = current
                return
            }
        }

        guard let zone else { candidate = nil; return }
        let settings = zones[zone]
        let layouts = zones.pickerLayouts(for: zone)
        let home = settings.layout.flatMap { layouts.firstIndex(of: $0) }
        var next = SnapCandidate(
            display: display, edge: zone, anchor: pointer, quick: settings.layout, layouts: layouts, home: home,
            centerScale: zones.centerFraction, index: home
        )
        // A picker that only repeats the quick-snap layout has nothing to choose.
        if !layouts.isEmpty, layouts != [settings.layout].compactMap({ $0 }) {
            next.menuFrame = pickerFrame(for: next)
        }
        candidate = next
    }

    // Sliding along the edge steps through the picker from the quick-snap
    // layout. Without one, the layout in line with the pointer is chosen once
    // it has moved a little, and sliding back to the start chooses nothing.
    private func slideSelection(for candidate: SnapCandidate, at pointer: CGPoint) -> Int? {
        guard let menu = candidate.menuFrame else { return candidate.home }
        if let home = candidate.home {
            return candidate.edge.selection(
                at: pointer, from: candidate.anchor, itemLength: candidate.metrics.itemLength,
                defaultIndex: home, count: candidate.layouts.count
            )
        }
        let displacement = candidate.edge.isVertical ? pointer.y - candidate.anchor.y : pointer.x - candidate.anchor.x
        guard abs(displacement) >= Self.slideDeadZone else { return nil }
        return candidate.metrics.index(alongside: pointer, in: menu)
    }

    private func keeps(_ candidate: SnapCandidate, at pointer: CGPoint) -> Bool {
        let screen = candidate.display.frame
        let tolerance = Self.exitTolerance
        if candidate.edge.isNear(pointer, in: screen, tolerance: distance + tolerance) { return true }
        guard let menu = candidate.menuFrame else { return false }
        return candidate.edge.reach(of: menu, in: screen, distance: distance)
            .insetBy(dx: -tolerance, dy: -tolerance)
            .contains(pointer)
    }

    // The picker sits just inside the usable area, with the default layout's
    // tile lined up with where the pointer reached the edge.
    private func pickerFrame(for candidate: SnapCandidate) -> CGRect {
        let edge = candidate.edge
        let visible = candidate.display.visibleFrame.insetBy(dx: 10, dy: 10)
        let center = candidate.home.map(CGFloat.init) ?? CGFloat(candidate.layouts.count - 1) / 2
        let placed = candidate.metrics.frame(centering: center, on: candidate.anchor)
        var x = placed.minX
        var y = placed.minY
        if edge.isVertical {
            x = edge == .left ? visible.minX : visible.maxX - placed.width
        } else {
            y = edge.isTop ? visible.minY : visible.maxY - placed.height
        }
        return CGRect(
            x: min(max(x, visible.minX), visible.maxX - placed.width),
            y: min(max(y, visible.minY), visible.maxY - placed.height),
            width: placed.width,
            height: placed.height
        )
    }
}

final class SnapGuide {
    private let panels: SnapPanels
    private var tracker: SnapTracker

    private(set) var target: SnapTarget?

    init(panels: SnapPanels, tracker: SnapTracker) {
        self.panels = panels
        self.tracker = tracker
    }

    func update(at pointer: CGPoint) {
        let previous = tracker.candidate
        tracker.update(at: pointer)
        guard tracker.candidate != previous else { return }
        show(tracker.candidate)
    }

    func clear() {
        tracker.clear()
        target = nil
        panels.hide()
    }

    private func show(_ candidate: SnapCandidate?) {
        guard let candidate else { target = nil; panels.hide(); return }
        target = candidate.target
        if let target { panels.showPreview(target.frame) } else { panels.hidePreview() }
        guard let frame = candidate.menuFrame else { panels.hidePicker(); return }
        panels.showPicker(frame: frame, layouts: candidate.layouts, selected: candidate.index, metrics: candidate.metrics)
    }
}

final class SnapPanels {
    // Short enough that the preview still feels immediate.
    private enum Motion {
        static let appear: TimeInterval = 0.16
        static let morph: TimeInterval = 0.14
        static let disappear: TimeInterval = 0.1
    }

    private(set) var preview: NSPanel?
    private(set) var picker: NSPanel?
    private var pickerContent: NSHostingView<LayoutPicker>?
    // Panels that should be on screen. A panel that's fading out is still
    // visible to AppKit but no longer in this set.
    private var shown: Set<ObjectIdentifier> = []

    func showPreview(_ frame: CGRect) {
        let inset = frame.insetBy(dx: 6, dy: 6)
        guard inset.width > 0, inset.height > 0 else { return }
        let panel = preview ?? makePanel(level: .floating)
        if preview == nil {
            panel.contentView = PreviewView()
            preview = panel
        }
        present(panel, at: inset, grows: true)
    }

    func showPicker(frame: CGRect, layouts: [SnapLayout], selected: Int?, metrics: PickerMetrics) {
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
        present(panel, at: frame, grows: false)
    }

    func hidePicker() { dismiss(picker) }

    func hidePreview() { dismiss(preview) }

    func hide() {
        dismiss(preview)
        hidePicker()
    }

    // Fades a panel in, growing it slightly into place when `grows` is set.
    // A panel that's already up glides to a new frame instead.
    private func present(_ panel: NSPanel, at frame: CGRect, grows: Bool) {
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        let target = DisplayGeometry.flip(frame, around: top)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        if shown.contains(ObjectIdentifier(panel)) {
            guard panel.frame != target else { return }
            if grows && !reduceMotion {
                animate(Motion.morph) { panel.animator().setFrame(target, display: true) }
            } else {
                panel.setFrame(target, display: true)
            }
            return
        }

        shown.insert(ObjectIdentifier(panel))
        if !panel.isVisible || !grows || reduceMotion {
            panel.alphaValue = panel.isVisible ? panel.alphaValue : 0
            panel.setFrame(grows && !reduceMotion ? Self.shrunk(target) : target, display: false)
            panel.orderFrontRegardless()
        }
        animate(Motion.appear) {
            panel.animator().alphaValue = 1
            if grows && !reduceMotion { panel.animator().setFrame(target, display: true) }
        }
    }

    private func dismiss(_ panel: NSPanel?) {
        guard let panel, shown.remove(ObjectIdentifier(panel)) != nil else { return }
        animate(Motion.disappear) {
            panel.animator().alphaValue = 0
        } completion: { [weak self, weak panel] in
            guard let self, let panel, !self.shown.contains(ObjectIdentifier(panel)) else { return }
            panel.orderOut(nil)
        }
    }

    private static func shrunk(_ frame: CGRect) -> CGRect {
        frame.insetBy(dx: min(frame.width * 0.03, 18), dy: min(frame.height * 0.03, 18))
    }

    private func animate(_ duration: TimeInterval, _ changes: () -> Void, completion: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            changes()
        }, completionHandler: completion)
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

// A neutral, mostly transparent outline. The dark gray stroke reads on
// light windows and the faint light hairline outside it on dark ones.
final class PreviewView: NSView {
    // Redraw while the panel animates between sizes.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let outer = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12)
        NSColor(white: 0.12, alpha: 0.42).setFill()
        outer.fill()
        NSColor(white: 1, alpha: 0.28).setStroke()
        outer.lineWidth = 1
        outer.stroke()

        let inner = NSBezierPath(roundedRect: bounds.insetBy(dx: 2.5, dy: 2.5), xRadius: 10.5, yRadius: 10.5)
        NSColor(white: 0.22, alpha: 0.8).setStroke()
        inner.lineWidth = 1.5
        inner.stroke()
    }
}

struct LayoutPicker: View {
    let layouts: [SnapLayout]
    let selected: Int?
    let metrics: PickerMetrics

    var body: some View {
        let stack = metrics.vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        VStack(spacing: 0) {
            stack {
                ForEach(Array(layouts.enumerated()), id: \.element) { index, layout in
                    let isSelected = index == selected
                    LayoutGlyph(layout: layout)
                        .frame(width: 28, height: 19)
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .frame(width: PickerMetrics.item.width - 6, height: PickerMetrics.item.height - 6)
                        .background(isSelected ? Color.primary.opacity(0.13) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                        .frame(width: PickerMetrics.item.width, height: PickerMetrics.item.height)
                }
            }
            .frame(width: metrics.tilesSize.width, height: metrics.tilesSize.height)

            Text(selected.map { layouts[min(max($0, 0), layouts.count - 1)].title } ?? "Slide to choose")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(selected == nil ? .secondary : .primary)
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
