import SwiftUI
import ARKit

enum ConcreteStart { case manual, ar, lidar }

struct ConcreteDraft: Identifiable {
    let id = UUID()
    var element: ConcreteElement
    var isNew: Bool
    var start: ConcreteStart
}

var deviceHasLiDAR: Bool { ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) }

struct ConcreteView: View {
    @EnvironmentObject var store: ReportStore
    let reportID: UUID
    @State var draft: ConcreteDraft?

    var report: Report { store.report(reportID) ?? Report() }

    var body: some View {
        BannerScaffold {
            VStack(spacing: 0) {
                List {
                    projectSection
                    elementsSection
                    totalsSection
                    Section { Text(accuracyNote).font(.footnote).foregroundColor(Brand.muted) }
                }
                .listStyle(.insetGrouped)
                addBar
            }
        }
        .navigationTitle("Concrete")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { hideKeyboard() } } }
        .onAppear {
            #if SCREENSHOTS
            if ScreenshotDemo.route == "element", let e = report.concrete.first {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { draft = ConcreteDraft(element: e, isNew: false, start: .manual) }
            }
            #endif
        }
        .sheet(item: $draft) { d in
            ConcreteEditor(element: d.element, isNew: d.isNew, start: d.start) { saved in
                store.update(reportID) { r in
                    if let i = r.concrete.firstIndex(where: { $0.id == saved.id }) { r.concrete[i] = saved } else { r.concrete.append(saved) }
                }
            }
            .environmentObject(store)
        }
    }

    var projectSection: some View {
        Section("Project / pour") {
            TextField("Project name", text: store.binding(reportID).project)
            TextField("Location / pour reference (optional)", text: store.binding(reportID).location)
            Stepper(value: store.binding(reportID).wastagePercent, in: 0...30, step: 0.5) {
                HStack { Text("Wastage"); Spacer(); Text("\(Fmt.n(report.wastagePercent, 1)) %").foregroundColor(Brand.teal) }
            }
        }
    }

    var elementsSection: some View {
        Section("Elements in this pour") {
            if report.concrete.isEmpty {
                Text("No elements yet. Add one with AR corners, manual entry or a LiDAR scan.").foregroundColor(Brand.muted)
            }
            ForEach(report.concrete) { e in
                Button { draft = ConcreteDraft(element: e, isNew: false, start: .manual) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name).font(.headline).foregroundColor(Brand.ink)
                            Text("\(e.kind.rawValue) · \(e.method.rawValue)" + (e.quantity > 1 ? " · ×\(e.quantity)" : ""))
                                .font(.caption).foregroundColor(Brand.muted)
                        }
                        Spacer()
                        Text("\(Fmt.n(e.volume, 3)) m³").font(.headline).foregroundColor(Brand.teal)
                    }
                }
            }
            .onDelete { idx in store.update(reportID) { $0.concrete.remove(atOffsets: idx) } }
        }
    }

    var totalsSection: some View {
        Section("Totals") {
            ResultRow(label: "Net volume", value: "\(Fmt.n(report.netConcrete, 3)) m³")
            ResultRow(label: "Wastage \(Fmt.n(report.wastagePercent, 1)) %", value: "\(Fmt.n(report.orderConcrete - report.netConcrete, 3)) m³")
            ResultRow(label: "Order volume", value: "\(Fmt.n(report.orderConcrete, 2)) m³", bold: true)
            ResultRow(label: "Ready-mix trucks (8 m³)", value: "\(Int(ceil(report.orderConcrete / 8)))")
        }
    }

    var addBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button { draft = newDraft(.ar) } label: { Label("AR corners", systemImage: "viewfinder") }
                    .buttonStyle(PrimaryButtonStyle())
                Button { draft = newDraft(.manual) } label: { Label("Manual", systemImage: "keyboard") }
                    .buttonStyle(PrimaryButtonStyle(color: Brand.ink))
            }
            if deviceHasLiDAR {
                Button { draft = newDraft(.lidar) } label: { Label("Scan pit / excavation (LiDAR)", systemImage: "cube.transparent") }
                    .buttonStyle(PrimaryButtonStyle(color: Brand.steel))
            }
        }
        .padding(12)
        .background(Brand.paper)
    }

    func newDraft(_ s: ConcreteStart) -> ConcreteDraft {
        var e = ConcreteElement()
        e.kind = s == .lidar ? .pit : .slab
        e.method = s == .lidar ? .lidarScan : (s == .ar ? .arCorners : .manual)
        e.name = "\(e.kind.rawValue) \(report.concrete.count + 1)"
        return ConcreteDraft(element: e, isNew: true, start: s)
    }
}

struct ConcreteEditor: View {
    @EnvironmentObject var store: ReportStore
    @Environment(\.dismiss) var dismiss
    @State var e: ConcreteElement
    let isNew: Bool
    let start: ConcreteStart
    let onSave: (ConcreteElement) -> Void
    @State var arTarget: MeasureTarget?
    @State var showScan = false
    @State var lenL: Double = 0
    @State var lenW: Double = 0
    @State var started = false

    init(element: ConcreteElement, isNew: Bool, start: ConcreteStart, onSave: @escaping (ConcreteElement) -> Void) {
        _e = State(initialValue: element)
        self.isNew = isNew
        self.start = start
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            BannerScaffold {
                Form {
                    Section("Element") {
                        TextField("Name", text: $e.name)
                        Picker("Type", selection: $e.kind) { ForEach(ElementKind.allCases) { Text($0.rawValue).tag($0) } }
                        Stepper("Quantity: \(e.quantity)", value: $e.quantity, in: 1...500)
                    }
                    if let sv = e.scannedVolume { scanSection(sv) }
                    areaSection
                    depthSection
                    Section("Result") {
                        ResultRow(label: "Volume each", value: "\(Fmt.n(e.volumeEach, 3)) m³")
                        ResultRow(label: "Volume × \(e.quantity)", value: "\(Fmt.n(e.volume, 3)) m³", bold: true)
                    }
                    if let img = store.image(e.photo) {
                        Section("Photo") { Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 220) }
                    }
                    Section("Note") { TextField("Optional note", text: $e.note) }
                }
            }
            .navigationTitle(isNew ? "Add element" : "Edit element")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { onSave(e); dismiss() } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { hideKeyboard() } }
            }
        }
        .fullScreenCover(item: $arTarget) { t in
            ARMeasureView(target: t) { res in apply(t, res) }
        }
        .fullScreenCover(isPresented: $showScan) {
            LiDARScanView { r in
                e.scannedVolume = r.volume
                e.area = r.rimArea
                e.depth = r.avgDepth
                e.method = .lidarScan
                e.note = "LiDAR scan, floor coverage \(Int(r.coverage * 100))%"
                if let p = store.savePhoto(r.snapshot) { e.photo = p }
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                if start == .ar { arTarget = .area }
                if start == .lidar { showScan = true }
            }
        }
    }

    func scanSection(_ sv: Double) -> some View {
        Section("LiDAR scan") {
            ResultRow(label: "Scanned volume", value: "\(Fmt.n(sv, 3)) m³", bold: true)
            Button("Rescan") { showScan = true }
            Button("Use area × depth instead", role: .destructive) { e.scannedVolume = nil; e.method = .manual }
        }
    }

    var areaSection: some View {
        Section("Plan / cross-section area") {
            NumberField(label: "Area", unit: "m²", value: $e.area)
            Button { arTarget = .area } label: { Label("Measure area in AR (tap corners)", systemImage: "viewfinder") }
            NumberField(label: "Length", unit: "m", value: $lenL)
            NumberField(label: "Width", unit: "m", value: $lenW)
            Button("Area = length × width") {
                e.area = lenL * lenW
                e.scannedVolume = nil
                if e.method == .lidarScan { e.method = .manual }
            }
            .disabled(lenL <= 0 || lenW <= 0)
        }
        .disabled(e.scannedVolume != nil)
    }

    var depthSection: some View {
        Section("Depth / thickness / height") {
            NumberField(label: "Depth", unit: "m", value: $e.depth)
            Button { arTarget = .depth } label: { Label("Measure depth in AR", systemImage: "ruler") }
        }
        .disabled(e.scannedVolume != nil)
    }

    func apply(_ t: MeasureTarget, _ r: MeasureResult) {
        switch t {
        case .area, .matArea:
            e.area = r.value
            if let q = Geo.quadSides(r.points) { lenL = q.length; lenW = q.width }   // exactly 4 corners only
            e.scannedVolume = nil
            e.method = .arCorners
            if let p = store.savePhoto(r.snapshot) { e.photo = p }
        default:
            e.depth = r.value
        }
    }
}
