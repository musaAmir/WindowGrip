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
    case topLeft = "Top left"
    case topRight = "Top right"
    case bottomLeft = "Bottom left"
    case bottomRight = "Bottom right"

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

    static func at(_ pointer: CGPoint, in screen: CGRect) -> Self? {
        let edge: CGFloat = 7
        let corner: CGFloat = 28
        let left = pointer.x - screen.minX
        let right = screen.maxX - pointer.x
        let top = pointer.y - screen.minY
        let bottom = screen.maxY - pointer.y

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
