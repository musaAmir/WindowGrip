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

enum SnapLayout: String, CaseIterable {
    case fill = "Fill"
    case left = "Left half"
    case right = "Right half"
    case top = "Top half"
    case bottom = "Bottom half"
    case topLeft = "Upper-left quarter"
    case topRight = "Upper-right quarter"
    case bottomLeft = "Lower-left quarter"
    case bottomRight = "Lower-right quarter"

    func frame(in bounds: CGRect) -> CGRect {
        let leftWidth = floor(bounds.width / 2)
        let topHeight = floor(bounds.height / 2)
        let right = bounds.minX + leftWidth
        let bottom = bounds.minY + topHeight

        switch self {
        case .fill: return bounds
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
        let trailing = self == .right || self == .topRight || self == .bottomRight
        let bottom = self == .bottom || self == .bottomLeft || self == .bottomRight
        return CGPoint(
            x: trailing ? destination.maxX - size.width : destination.minX,
            y: bottom ? destination.maxY - size.height : destination.minY
        )
    }
}

enum SnapEdge: Equatable {
    case top, left, right, bottom
    case topLeft, topRight, bottomLeft, bottomRight

    private static let edgeBand: CGFloat = 7
    private static let cornerSize: CGFloat = 28

    // `walls` lists the sides the pointer can't cross. A side shared with
    // another display is a seam, so reaching it never starts a snap.
    static func at(_ pointer: CGPoint, in screen: CGRect, walls: DisplayWalls = .all) -> Self? {
        let edge = edgeBand
        let corner = cornerSize
        let left = walls.contains(.left) ? pointer.x - screen.minX : .infinity
        let right = walls.contains(.right) ? screen.maxX - pointer.x : .infinity
        let top = walls.contains(.top) ? pointer.y - screen.minY : .infinity
        let bottom = walls.contains(.bottom) ? screen.maxY - pointer.y : .infinity

        if left <= corner && top <= corner && min(left, top) <= edge { return .topLeft }
        if right <= corner && top <= corner && min(right, top) <= edge { return .topRight }
        if left <= corner && bottom <= corner && min(left, bottom) <= edge { return .bottomLeft }
        if right <= corner && bottom <= corner && min(right, bottom) <= edge { return .bottomRight }
        if top <= edge { return .top }
        if left <= edge { return .left }
        if right <= edge { return .right }
        if bottom <= edge { return .bottom }
        return nil
    }

    // A slightly wider exit zone keeps the preview steady when the pointer
    // drifts a few pixels off the edge while the user pauses.
    func isNear(_ pointer: CGPoint, in screen: CGRect, tolerance: CGFloat) -> Bool {
        let left = pointer.x - screen.minX
        let right = screen.maxX - pointer.x
        let top = pointer.y - screen.minY
        let bottom = screen.maxY - pointer.y
        let corner = Self.cornerSize + tolerance - Self.edgeBand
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

    func canKeepMenu(at pointer: CGPoint, in screen: CGRect, from anchor: CGPoint) -> Bool {
        switch self {
        case .left: pointer.x - screen.minX <= 22
        case .right: screen.maxX - pointer.x <= 22
        case .top: pointer.y - screen.minY <= 22
        case .bottom: screen.maxY - pointer.y <= 22
        case .topLeft, .topRight, .bottomLeft, .bottomRight:
            abs(pointer.y - anchor.y) <= 22
        }
    }

    func selection(at pointer: CGPoint, from anchor: CGPoint, itemLength: CGFloat) -> Int {
        let displacement = isVertical ? pointer.y - anchor.y : pointer.x - anchor.x
        let steps = Int((displacement / itemLength).rounded())
        return min(max(defaultIndex + steps, 0), layouts.count - 1)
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

    // Only the tiles choose a layout; the label strip and padding don't.
    func index(at pointer: CGPoint, in frame: CGRect) -> Int? {
        let area = tileArea(in: frame)
        guard area.contains(pointer) else { return nil }
        let offset = vertical ? pointer.y - area.minY : pointer.x - area.minX
        return min(count - 1, max(0, Int(offset / itemLength)))
    }

    // Places the panel so tile `index` is centered on `point`.
    func frame(centering index: Int, on point: CGPoint) -> CGRect {
        let size = size
        let along = (CGFloat(index) + 0.5) * itemLength
        let x = vertical ? point.x - size.width / 2 : point.x - along - (size.width - tilesSize.width) / 2
        let y = vertical ? point.y - along - Self.padding : point.y - Self.padding - Self.item.height / 2
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}
