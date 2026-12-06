import CoreGraphics

enum GestureMode {
    case move
    case resize
}

struct ResizeAnchor {
    private enum Side {
        case minimum, fixed, maximum
    }

    private let horizontal: Side
    private let vertical: Side

    var movesLeftEdge: Bool { horizontal == .minimum }
    var movesTopEdge: Bool { vertical == .minimum }

    init(pointer: CGPoint, frame: CGRect) {
        let x = Self.side(pointer.x, start: frame.minX, length: frame.width)
        let y = Self.side(pointer.y, start: frame.minY, length: frame.height)
        horizontal = x == .fixed && y == .fixed ? .maximum : x
        vertical = x == .fixed && y == .fixed ? .maximum : y
    }

    private static func side(_ value: CGFloat, start: CGFloat, length: CGFloat) -> Side {
        if value < start + length / 3 { return .minimum }
        if value > start + length * 2 / 3 { return .maximum }
        return .fixed
    }

    func size(from frame: CGRect, delta: CGPoint) -> CGSize {
        CGSize(
            width: change(frame.width, by: delta.x, side: horizontal),
            height: change(frame.height, by: delta.y, side: vertical)
        )
    }

    func origin(from frame: CGRect, size: CGSize) -> CGPoint {
        CGPoint(
            x: movesLeftEdge ? frame.maxX - size.width : frame.minX,
            y: movesTopEdge ? frame.maxY - size.height : frame.minY
        )
    }

    private func change(_ length: CGFloat, by delta: CGFloat, side: Side) -> CGFloat {
        switch side {
        case .minimum: max(1, length - delta)
        case .fixed: length
        case .maximum: max(1, length + delta)
        }
    }
}

enum SnapLayout: String, CaseIterable, Codable {
    case fill, center, left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight

    var title: String {
        switch self {
        case .fill: "Fill"
        case .center: "Center"
        case .left: "Left half"
        case .right: "Right half"
        case .top: "Top half"
        case .bottom: "Bottom half"
        case .topLeft: "Upper-left quarter"
        case .topRight: "Upper-right quarter"
        case .bottomLeft: "Lower-left quarter"
        case .bottomRight: "Lower-right quarter"
        }
    }

    // `centerScale` is the share of each dimension the Center layout covers.
    func frame(in bounds: CGRect, centerScale: CGFloat = 0.75) -> CGRect {
        let leftWidth = floor(bounds.width / 2)
        let topHeight = floor(bounds.height / 2)
        let right = bounds.minX + leftWidth
        let bottom = bounds.minY + topHeight

        switch self {
        case .fill: return bounds
        case .center:
            let width = floor(bounds.width * centerScale)
            let height = floor(bounds.height * centerScale)
            return CGRect(
                x: bounds.minX + floor((bounds.width - width) / 2), y: bounds.minY + floor((bounds.height - height) / 2),
                width: width, height: height
            )
        case .left:
            return CGRect(x: bounds.minX, y: bounds.minY, width: leftWidth, height: bounds.height)
        case .right:
            return CGRect(x: right, y: bounds.minY, width: bounds.width - leftWidth, height: bounds.height)
        case .top:
            return CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: topHeight)
        case .bottom:
            return CGRect(x: bounds.minX, y: bottom, width: bounds.width, height: bounds.height - topHeight)
        case .topLeft:
            return SnapLayout.left.frame(in: bounds).intersection(SnapLayout.top.frame(in: bounds))
        case .topRight:
            return SnapLayout.right.frame(in: bounds).intersection(SnapLayout.top.frame(in: bounds))
        case .bottomLeft:
            return SnapLayout.left.frame(in: bounds).intersection(SnapLayout.bottom.frame(in: bounds))
        case .bottomRight:
            return SnapLayout.right.frame(in: bounds).intersection(SnapLayout.bottom.frame(in: bounds))
        }
    }

    func align(size: CGSize, in destination: CGRect) -> CGPoint {
        // Keep the outside edge aligned when an app imposes its own minimum size.
        if self == .center {
            return CGPoint(x: destination.midX - size.width / 2, y: destination.midY - size.height / 2)
        }
        let trailing = self == .right || self == .topRight || self == .bottomRight
        let bottom = self == .bottom || self == .bottomLeft || self == .bottomRight
        return CGPoint(
            x: trailing ? destination.maxX - size.width : destination.minX,
            y: bottom ? destination.maxY - size.height : destination.minY
        )
    }
}

enum SnapEdge: String, CaseIterable, Codable {
    case top, left, right, bottom
    case topLeft, topRight, bottomLeft, bottomRight

    var title: String {
        switch self {
        case .top: "Top edge"
        case .left: "Left edge"
        case .right: "Right edge"
        case .bottom: "Bottom edge"
        case .topLeft: "Top-left corner"
        case .topRight: "Top-right corner"
        case .bottomLeft: "Bottom-left corner"
        case .bottomRight: "Bottom-right corner"
        }
    }

    // Corners stay a little larger than the edge band so they're easy to hit.
    static func cornerSize(for distance: CGFloat) -> CGFloat {
        max(28, distance + 24)
    }

    // `distance` is how close to an edge the pointer must be. `walls` lists
    // the sides that can snap; leave out a side to ignore it. A zone missing
    // from `enabled` is skipped, so a disabled corner falls back to its edge.
    static func at(
        _ pointer: CGPoint, in screen: CGRect, walls: DisplayWalls = .all, distance: CGFloat = 7,
        enabled: Set<SnapEdge> = Set(allCases)
    ) -> Self? {
        let edge = distance
        let corner = cornerSize(for: distance)
        let left = walls.contains(.left) ? pointer.x - screen.minX : .infinity
        let right = walls.contains(.right) ? screen.maxX - pointer.x : .infinity
        let top = walls.contains(.top) ? pointer.y - screen.minY : .infinity
        let bottom = walls.contains(.bottom) ? screen.maxY - pointer.y : .infinity

        func near(_ a: CGFloat, _ b: CGFloat) -> Bool { a <= corner && b <= corner && min(a, b) <= edge }
        let corners: [(SnapEdge, Bool)] = [
            (.topLeft, near(left, top)), (.topRight, near(right, top)),
            (.bottomLeft, near(left, bottom)), (.bottomRight, near(right, bottom))
        ]
        if let corner = corners.first(where: { $0.1 && enabled.contains($0.0) }) { return corner.0 }
        // Near a disabled corner both sides can qualify; take the closer one.
        let sides: [(SnapEdge, CGFloat)] = [(.top, top), (.left, left), (.right, right), (.bottom, bottom)]
        return sides
            .filter { $0.1 <= edge && enabled.contains($0.0) }
            .min { $0.1 < $1.1 }?.0
    }

    // A slightly wider exit zone keeps the preview steady when the pointer
    // drifts a few pixels off the edge while the user pauses.
    func isNear(_ pointer: CGPoint, in screen: CGRect, tolerance: CGFloat) -> Bool {
        let left = pointer.x - screen.minX
        let right = screen.maxX - pointer.x
        let top = pointer.y - screen.minY
        let bottom = screen.maxY - pointer.y
        let corner = Self.cornerSize(for: tolerance)
        switch self {
        case .top: return top <= tolerance
        case .left: return left <= tolerance
        case .right: return right <= tolerance
        case .bottom: return bottom <= tolerance
        case .topLeft: return left <= corner && top <= corner && min(left, top) <= tolerance
        case .topRight: return right <= corner && top <= corner && min(right, top) <= tolerance
        case .bottomLeft: return left <= corner && bottom <= corner && min(left, bottom) <= tolerance
        case .bottomRight: return right <= corner && bottom <= corner && min(right, bottom) <= tolerance
        }
    }

    var isVertical: Bool { self == .left || self == .right }

    var isCorner: Bool {
        switch self {
        case .topLeft, .topRight, .bottomLeft, .bottomRight: true
        default: false
        }
    }

    var isTop: Bool { self == .top || self == .topLeft || self == .topRight }

    func zone(in screen: CGRect, distance: CGFloat) -> CGRect {
        let corner = Self.cornerSize(for: distance)
        switch self {
        case .top: return CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: distance)
        case .bottom: return CGRect(x: screen.minX, y: screen.maxY - distance, width: screen.width, height: distance)
        case .left: return CGRect(x: screen.minX, y: screen.minY, width: distance, height: screen.height)
        case .right: return CGRect(x: screen.maxX - distance, y: screen.minY, width: distance, height: screen.height)
        case .topLeft: return CGRect(x: screen.minX, y: screen.minY, width: corner, height: corner)
        case .topRight: return CGRect(x: screen.maxX - corner, y: screen.minY, width: corner, height: corner)
        case .bottomLeft: return CGRect(x: screen.minX, y: screen.maxY - corner, width: corner, height: corner)
        case .bottomRight: return CGRect(x: screen.maxX - corner, y: screen.maxY - corner, width: corner, height: corner)
        }
    }

    // The area the pointer can cross between the edge and an open picker
    // without dismissing it: the picker stretched back to its edge, or for a
    // corner, the box spanning the corner and the picker.
    func reach(of menu: CGRect, in screen: CGRect, distance: CGFloat) -> CGRect {
        switch self {
        case .top: return menu.union(CGRect(x: menu.minX, y: screen.minY, width: menu.width, height: 1))
        case .bottom: return menu.union(CGRect(x: menu.minX, y: screen.maxY - 1, width: menu.width, height: 1))
        case .left: return menu.union(CGRect(x: screen.minX, y: menu.minY, width: 1, height: menu.height))
        case .right: return menu.union(CGRect(x: screen.maxX - 1, y: menu.minY, width: 1, height: menu.height))
        default: return menu.union(zone(in: screen, distance: distance))
        }
    }

    // The built-in layouts for each zone, used until the user changes them.
    var layouts: [SnapLayout] {
        switch self {
        case .top: [.left, .fill, .right]
        case .left: [.topLeft, .left, .bottomLeft]
        case .right: [.topRight, .right, .bottomRight]
        case .bottom: [.bottomLeft, .bottom, .bottomRight]
        case .topLeft: [.topLeft, .left, .top]
        case .topRight: [.top, .right, .topRight]
        case .bottomLeft: [.bottomLeft, .left, .bottom]
        case .bottomRight: [.bottom, .right, .bottomRight]
        }
    }

    var defaultIndex: Int {
        switch self {
        case .topLeft, .bottomLeft: 0
        case .topRight, .bottomRight: 2
        default: 1
        }
    }

    func selection(
        at pointer: CGPoint, from anchor: CGPoint, itemLength: CGFloat, defaultIndex: Int? = nil, count: Int? = nil
    ) -> Int {
        let displacement = isVertical ? pointer.y - anchor.y : pointer.x - anchor.x
        let steps = Int((displacement / itemLength).rounded())
        return min(max((defaultIndex ?? self.defaultIndex) + steps, 0), (count ?? layouts.count) - 1)
    }
}

struct DisplayWalls: OptionSet {
    let rawValue: Int
    static let top = Self(rawValue: 1 << 0)
    static let left = Self(rawValue: 1 << 1)
    static let right = Self(rawValue: 1 << 2)
    static let bottom = Self(rawValue: 1 << 3)
    static let all: Self = [.top, .left, .right, .bottom]

    // Checks the pixel just past each side at the pointer's row or column, so
    // a display that only partly borders this one still leaves a wall.
    static func at(_ pointer: CGPoint, in screen: CGRect, others: [CGRect]) -> Self {
        func open(_ point: CGPoint) -> Bool { others.contains { $0.contains(point) } }
        let y = min(max(pointer.y, screen.minY), screen.maxY - 1)
        let x = min(max(pointer.x, screen.minX), screen.maxX - 1)
        var walls = Self.all
        if open(CGPoint(x: screen.minX - 1, y: y)) { walls.remove(.left) }
        if open(CGPoint(x: screen.maxX, y: y)) { walls.remove(.right) }
        if open(CGPoint(x: x, y: screen.minY - 1)) { walls.remove(.top) }
        if open(CGPoint(x: x, y: screen.maxY)) { walls.remove(.bottom) }
        return walls
    }
}

// Picker geometry in Quartz coordinates: a row or column of layout tiles
// with a single label for the selected layout underneath.
struct PickerMetrics: Equatable {
    static let item = CGSize(width: 54, height: 42)
    static let padding: CGFloat = 6
    static let labelHeight: CGFloat = 22
    static let minimumWidth: CGFloat = 140

    let count: Int
    let vertical: Bool

    var itemLength: CGFloat { vertical ? Self.item.height : Self.item.width }

    var tilesSize: CGSize {
        let count = CGFloat(count)
        return vertical
            ? CGSize(width: Self.item.width, height: Self.item.height * count)
            : CGSize(width: Self.item.width * count, height: Self.item.height)
    }

    var size: CGSize {
        CGSize(
            width: max(tilesSize.width, Self.minimumWidth) + 2 * Self.padding,
            height: tilesSize.height + Self.labelHeight + 2 * Self.padding
        )
    }

    func tileArea(in frame: CGRect) -> CGRect {
        CGRect(
            x: frame.midX - tilesSize.width / 2, y: frame.minY + Self.padding,
            width: tilesSize.width, height: tilesSize.height
        )
    }

    // The tile in line with `pointer` along the picker, even when the
    // pointer is off the picker itself.
    func index(alongside pointer: CGPoint, in frame: CGRect) -> Int {
        let area = tileArea(in: frame)
        let offset = vertical ? pointer.y - area.minY : pointer.x - area.minX
        return min(count - 1, max(0, Int(floor(offset / itemLength))))
    }

    // Only the tiles choose a layout; the label strip and padding don't.
    func index(at pointer: CGPoint, in frame: CGRect) -> Int? {
        let area = tileArea(in: frame)
        guard area.contains(pointer) else { return nil }
        let offset = vertical ? pointer.y - area.minY : pointer.x - area.minX
        return min(count - 1, max(0, Int(offset / itemLength)))
    }

    // Places the panel so tile `index` is centered on `point`. A fractional
    // index centers a spot between tiles.
    func frame(centering index: CGFloat, on point: CGPoint) -> CGRect {
        let size = size
        let along = (index + 0.5) * itemLength
        let x = vertical ? point.x - size.width / 2 : point.x - along - (size.width - tilesSize.width) / 2
        let y = vertical ? point.y - along - Self.padding : point.y - Self.padding - Self.item.height / 2
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}
