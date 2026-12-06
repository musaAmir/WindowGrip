import CoreGraphics

// What one edge or corner does: whether it snaps at all, the layout a quick
// release applies, and the other layouts its picker offers.
struct SnapZone: Codable, Equatable {
    var enabled: Bool
    var layout: SnapLayout
    var alternates: Set<SnapLayout>
}

struct SnapZones: Codable, Equatable {
    private var zones: [SnapEdge: SnapZone]

    static let standard = SnapZones(zones: Dictionary(uniqueKeysWithValues: SnapEdge.allCases.map { edge in
        (edge, SnapZone(enabled: true, layout: edge.layouts[edge.defaultIndex], alternates: Set(edge.layouts)))
    }))

    subscript(edge: SnapEdge) -> SnapZone {
        get { zones[edge] ?? Self.standardZone(edge) }
        set { zones[edge] = newValue }
    }

    var enabledEdges: Set<SnapEdge> {
        Set(SnapEdge.allCases.filter { self[$0].enabled })
    }

    // The zone's picker, ordered along its edge so sliding moves through the
    // layouts in the direction they sit on screen. Without the picker, only
    // the quick-snap layout applies.
    func layouts(for edge: SnapEdge, includingAlternates: Bool) -> [SnapLayout] {
        let zone = self[edge]
        guard includingAlternates else { return [zone.layout] }
        let chosen = zone.alternates.union([zone.layout])
        return SnapLayout.allCases.filter(chosen.contains).sorted { Self.precedes($0, $1, along: edge) }
    }

    private static func standardZone(_ edge: SnapEdge) -> SnapZone {
        SnapZone(enabled: true, layout: edge.layouts[edge.defaultIndex], alternates: Set(edge.layouts))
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
