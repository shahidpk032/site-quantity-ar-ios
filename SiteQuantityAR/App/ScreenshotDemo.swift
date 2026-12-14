#if SCREENSHOTS
import SwiftUI

/// Simulator-only helper for the App Store screenshots (compiled ONLY with the SCREENSHOTS flag, never in the shipped app).
/// Seeds one demo project with typed-in figures and opens a real screen chosen by the launch argument -sqRoute.
/// No AR imagery is faked: AR cannot run in the simulator, so only real non-AR screens are captured.
enum ScreenshotDemo {
    static var route: String { UserDefaults.standard.string(forKey: "sqRoute") ?? "home" }

    static func apply(store: ReportStore, path: inout [Route]) {
        var r = Report()
        r.project = "Tower B – Level 3 slab"
        r.location = "Business Bay, Dubai"
        r.wastagePercent = 5
        var slab = ConcreteElement(); slab.name = "Slab L3"; slab.kind = .slab; slab.method = .arCorners; slab.area = 412.6; slab.depth = 0.2
        var foot = ConcreteElement(); foot.name = "Footing F1"; foot.kind = .footing; foot.method = .manual; foot.area = 2.25; foot.depth = 0.6; foot.quantity = 24
        var col = ConcreteElement(); col.name = "Column C1"; col.kind = .column; col.method = .manual; col.area = 0.16; col.depth = 3.2; col.quantity = 36
        r.concrete = [slab, foot, col]
        var s1 = SteelItem(); s1.name = "Bottom mat X"; s1.diameter = 16; s1.barCount = 86; s1.barLength = 14.5; s1.countMethod = .spacing
        var s2 = SteelItem(); s2.name = "Top mat Y"; s2.diameter = 12; s2.barCount = 120; s2.barLength = 6.0; s2.countMethod = .area
        var s3 = SteelItem(); s3.name = "Column bars"; s3.diameter = 25; s3.barCount = 144; s3.barLength = 4.2; s3.countMethod = .manual
        r.steel = [s1, s2, s3]
        store.reports = [r]
        store.currentID = r.id
        switch route {
        case "concrete", "element": path = [.concrete(r.id)]
        case "steel", "steelitem": path = [.steel(r.id)]
        case "summary": path = [.report(r.id)]
        default: path = []
        }
    }
}
#endif
