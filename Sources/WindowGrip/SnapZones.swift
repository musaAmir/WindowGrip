import CoreGraphics

// What one edge or corner does. Every part is optional: a zone can have a
// quick-snap layout, a picker, both, or neither.
struct SnapZone: Codable, Equatable {
    var enabled: Bool
    // Where a quick release puts the window. `nil` means nothing happens
    // unless a layout is chosen in the picker.
    var layout: SnapLayout?
    // The layouts the zone's picker offers.
    var picker: Set<SnapLayout>

    // Saved as "alternates" by earlier versions.
    private enum CodingKeys: String, CodingKey {
        case enabled, layout
        case picker = "alternates"
    }

    // A zone with nothing to apply behaves as if it were off.
    var isActive: Bool { enabled && (layout != nil || !picker.isEmpty) }
}

struct SnapZones: Codable, Equatable {
    static let centerScaleRange: ClosedRange<Double> = 0.5...0.95

    private var zones: [SnapEdge: SnapZone]
    // How much of the usable display the Center layout covers.
    var centerScale: Double

    static let standard = SnapZones(
        zones: Dictionary(uniqueKeysWithValues: SnapEdge.allCases.map { ($0, standardZone($0)) }),
        centerScale: 0.75
    )

    private enum CodingKeys: String, CodingKey { case zones, centerScale }

    private init(zones: [SnapEdge: SnapZone], centerScale: Double) {
        self.zones = zones
        self.centerScale = centerScale
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        zones = try container.decode([SnapEdge: SnapZone].self, forKey: .zones)
        centerScale = try container.decodeIfPresent(Double.self, forKey: .centerScale) ?? 0.75
    }

    subscript(edge: SnapEdge) -> SnapZone {
        get { zones[edge] ?? Self.standardZone(edge) }
        set { zones[edge] = newValue }
    }

    var activeEdges: Set<SnapEdge> {
        Set(SnapEdge.allCases.filter { self[$0].isActive })
    }

    var centerFraction: CGFloat {
        CGFloat(min(max(centerScale, Self.centerScaleRange.lowerBound), Self.centerScaleRange.upperBound))
    }

    // The picker's layouts, ordered along the edge so sliding moves through
    // them in the direction they sit on screen.
    func pickerLayouts(for edge: SnapEdge) -> [SnapLayout] {
        SnapLayout.allCases.filter(self[edge].picker.contains).sorted { Self.precedes($0, $1, along: edge) }
    }

    private static func standardZone(_ edge: SnapEdge) -> SnapZone {
        SnapZone(enabled: true, layout: edge.layouts[edge.defaultIndex], picker: Set(edge.layouts))
    }

    private static func precedes(_ a: SnapLayout, _ b: SnapLayout, along edge: SnapEdge) -> Bool {
        let unit = CGRect(x: 0, y: 0, width: 100, height: 100)
        let first = a.frame(in: unit)
        let second = b.frame(in: unit)
        let position = edge.isVertical ? first.midY : first.midX
        let other = edge.isVertical ? second.midY : second.midX
        if position != other { return position < other }
        // Same center: the smaller layout sits toward the end it's nearer to,
        // so a corner's quarter lands at the corner end of its picker.
        let area = first.width * first.height
        let otherArea = second.width * second.height
        if area == otherArea {
            return SnapLayout.allCases.firstIndex(of: a)! < SnapLayout.allCases.firstIndex(of: b)!
        }
        return position < 50 ? area < otherArea : area > otherArea
    }
}
