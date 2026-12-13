import Foundation
import SwiftUI
import UIKit

enum ElementKind: String, Codable, CaseIterable, Identifiable {
    case slab = "Slab"
    case footing = "Footing"
    case column = "Column"
    case beam = "Beam"
    case wall = "Wall"
    case pit = "Pit / Excavation"
    case other = "Other"
    var id: String { rawValue }
}

enum ConcreteMethod: String, Codable {
    case manual = "Manual"
    case arCorners = "AR corners"
    case lidarScan = "LiDAR scan"
}

struct ConcreteElement: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String = "Element"
    var kind: ElementKind = .slab
    var method: ConcreteMethod = .manual
    var area: Double = 0                 // m² plan / cross-section area
    var depth: Double = 0                // m thickness / depth / height
    var quantity: Int = 1
    var scannedVolume: Double? = nil     // m³ from a LiDAR scan (replaces area × depth when set)
    var photo: String? = nil
    var note: String = ""

    var volumeEach: Double { scannedVolume ?? (area * depth) }
    var volume: Double { volumeEach * Double(max(quantity, 1)) }
}

enum CountMethod: String, Codable {
    case manual = "Manual"
    case spacing = "Spacing × span"
    case area = "Mat area ÷ spacing"
    case photo = "Photo count (confirmed)"
}

struct SteelItem: Codable, Identifiable, Equatable {
    static let diameters = [8, 10, 12, 16, 20, 25, 32]

    var id = UUID()
    var name: String = "Bottom mat"
    var diameter: Int = 12
    var barCount: Int = 0
    var barLength: Double = 0          // m, each bar
    var lapMultiplier: Double = 50     // lap length = n × d
    var stockLength: Double = 12       // m; one lap is added for every extra stock length
    var countMethod: CountMethod = .manual
    var photo: String? = nil
    var note: String = ""

    var lapLength: Double { lapMultiplier * Double(diameter) / 1000 }
    var lapsPerBar: Int { (stockLength > 0 && barLength > stockLength) ? Int(ceil(barLength / stockLength)) - 1 : 0 }
    var lengthPerBar: Double { barLength + Double(lapsPerBar) * lapLength }
    var totalLength: Double { Double(max(barCount, 0)) * lengthPerBar }
    /// Standard unit weight: 0.00617 × d² kg/m (d in mm) = d²/162.
    var kgPerMetre: Double { 0.00617 * Double(diameter * diameter) }
    var weightKg: Double { kgPerMetre * totalLength }
}

struct Report: Codable, Identifiable, Equatable {
    var id = UUID()
    var project: String = "New project"
    var location: String = ""
    var createdAt = Date()
    var updatedAt = Date()
    var wastagePercent: Double = 5
    var concrete: [ConcreteElement] = []
    var steel: [SteelItem] = []
    var notes: String = ""

    var netConcrete: Double { concrete.reduce(0) { $0 + $1.volume } }
    var orderConcrete: Double { netConcrete * (1 + wastagePercent / 100) }
    var steelKg: Double { steel.reduce(0) { $0 + $1.weightKg } }
    var steelByDiameter: [(diameter: Int, kg: Double)] {
        let g = Dictionary(grouping: steel, by: { $0.diameter })
        return g.map { (diameter: $0.key, kg: $0.value.reduce(0) { $0 + $1.weightKg }) }.sorted { $0.diameter < $1.diameter }
    }
    var photos: [String] { concrete.compactMap { $0.photo } + steel.compactMap { $0.photo } }
}

/// All reports in Documents/reports.json, photos in Documents/photos. Nothing leaves the phone
/// except a PDF the user shares.
final class ReportStore: ObservableObject {
    @Published var reports: [Report] = []
    @Published var currentID: UUID?
    let fileURL: URL
    let photoDir: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("reports.json")
        photoDir = docs.appendingPathComponent("photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: photoDir, withIntermediateDirectories: true)
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        reports = (try? dec.decode([Report].self, from: data)) ?? []
        if let s = UserDefaults.standard.string(forKey: "sq.current"), let u = UUID(uuidString: s),
           reports.contains(where: { $0.id == u }) {
            currentID = u
        }
    }

    func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(reports) { try? data.write(to: fileURL, options: .atomic) }
        UserDefaults.standard.set(currentID?.uuidString, forKey: "sq.current")
    }

    func currentOrNew() -> UUID {
        if let c = currentID, reports.contains(where: { $0.id == c }) { return c }
        return create()
    }

    @discardableResult
    func create() -> UUID {
        var r = Report()
        r.project = "Project \(reports.count + 1)"
        reports.insert(r, at: 0)
        currentID = r.id
        save()
        return r.id
    }

    func setCurrent(_ id: UUID) {
        currentID = id
        save()
    }

    func report(_ id: UUID) -> Report? { reports.first { $0.id == id } }

    func update(_ id: UUID, _ change: (inout Report) -> Void) {
        guard let i = reports.firstIndex(where: { $0.id == id }) else { return }
        change(&reports[i])
        reports[i].updatedAt = Date()
        save()
    }

    func binding(_ id: UUID) -> Binding<Report> {
        Binding(get: { self.report(id) ?? Report() }, set: { new in self.update(id) { $0 = new } })
    }

    func delete(_ id: UUID) {
        if let r = report(id) {
            for p in r.photos { try? FileManager.default.removeItem(at: photoURL(p)) }
        }
        reports.removeAll { $0.id == id }
        if currentID == id { currentID = nil }
        save()
    }

    func savePhoto(_ image: UIImage?) -> String? {
        guard let image = image, let data = image.upright(maxSide: 1600).jpegData(compressionQuality: 0.72) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: photoURL(name))
            return name
        } catch {
            return nil
        }
    }

    func photoURL(_ name: String) -> URL { photoDir.appendingPathComponent(name) }
    func image(_ name: String?) -> UIImage? {
        guard let name = name else { return nil }
        return UIImage(contentsOfFile: photoURL(name).path)
    }
}
