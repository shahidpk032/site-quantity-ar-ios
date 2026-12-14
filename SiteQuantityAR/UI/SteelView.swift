import SwiftUI

enum SteelStart { case manual, photo, ar }

struct SteelDraft: Identifiable {
    let id = UUID()
    var item: SteelItem
    var isNew: Bool
    var start: SteelStart
}

struct SteelView: View {
    @EnvironmentObject var store: ReportStore
    let reportID: UUID
    @State var draft: SteelDraft?

    var report: Report { store.report(reportID) ?? Report() }

    var body: some View {
        BannerScaffold {
            VStack(spacing: 0) {
                List {
                    Section("Project") { TextField("Project name", text: store.binding(reportID).project) }
                    itemsSection
                    totalsSection
                    Section {
                        Text("Weight = 0.00617 × d² × total length (kg). Laps of n × d are added each time a bar is longer than the stock length.")
                            .font(.footnote).foregroundColor(Brand.muted)
                    }
                }
                .listStyle(.insetGrouped)
                addBar
            }
        }
        .navigationTitle("Steel placed")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { hideKeyboard() } } }
        .onAppear {
            #if SCREENSHOTS
            if ScreenshotDemo.route == "steelitem", let s = report.steel.first {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { draft = SteelDraft(item: s, isNew: false, start: .manual) }
            }
            #endif
        }
        .sheet(item: $draft) { d in
            SteelEditor(item: d.item, isNew: d.isNew, start: d.start) { saved in
                store.update(reportID) { r in
                    if let i = r.steel.firstIndex(where: { $0.id == saved.id }) { r.steel[i] = saved } else { r.steel.append(saved) }
                }
            }
            .environmentObject(store)
        }
    }

    var itemsSection: some View {
        Section("Bar lines") {
            if report.steel.isEmpty {
                Text("No bars yet. Count from a photo, measure in AR or enter manually.").foregroundColor(Brand.muted)
            }
            ForEach(report.steel) { s in
                Button { draft = SteelDraft(item: s, isNew: false, start: .manual) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name).font(.headline).foregroundColor(Brand.ink)
                            Text("\(s.barCount) × Ø\(s.diameter) × \(Fmt.n(s.barLength)) m · \(s.countMethod.rawValue)")
                                .font(.caption).foregroundColor(Brand.muted)
                        }
                        Spacer()
                        Text("\(Fmt.n(s.weightKg, 1)) kg").font(.headline).foregroundColor(Brand.teal)
                    }
                }
            }
            .onDelete { idx in store.update(reportID) { $0.steel.remove(atOffsets: idx) } }
        }
    }

    var totalsSection: some View {
        Section("Totals") {
            ForEach(report.steelByDiameter, id: \.diameter) { row in
                ResultRow(label: "Ø\(row.diameter) mm", value: "\(Fmt.n(row.kg, 1)) kg")
            }
            ResultRow(label: "Total steel", value: "\(Fmt.n(report.steelKg, 1)) kg", bold: true)
            ResultRow(label: "Total steel", value: "\(Fmt.n(report.steelKg / 1000, 3)) t", bold: true)
        }
    }

    var addBar: some View {
        HStack(spacing: 8) {
            Button { draft = newDraft(.photo) } label: { Label("Photo count", systemImage: "camera.viewfinder") }
                .buttonStyle(PrimaryButtonStyle())
            Button { draft = newDraft(.ar) } label: { Label("AR", systemImage: "ruler") }
                .buttonStyle(PrimaryButtonStyle(color: Brand.steel))
            Button { draft = newDraft(.manual) } label: { Label("Manual", systemImage: "keyboard") }
                .buttonStyle(PrimaryButtonStyle(color: Brand.ink))
        }
        .padding(12)
        .background(Brand.paper)
    }

    func newDraft(_ s: SteelStart) -> SteelDraft {
        var i = SteelItem()
        i.name = "Bar line \(report.steel.count + 1)"
        return SteelDraft(item: i, isNew: true, start: s)
    }
}

struct SteelEditor: View {
    @EnvironmentObject var store: ReportStore
    @Environment(\.dismiss) var dismiss
    @State var item: SteelItem
    let isNew: Bool
    let start: SteelStart
    let onSave: (SteelItem) -> Void
    @State var arTarget: MeasureTarget?
    @State var showCounter = false
    @State var span: Double = 0
    @State var spacingMM: Double = 150
    @State var matArea: Double = 0
    @State var started = false

    init(item: SteelItem, isNew: Bool, start: SteelStart, onSave: @escaping (SteelItem) -> Void) {
        _item = State(initialValue: item)
        self.isNew = isNew
        self.start = start
        self.onSave = onSave
    }

    var spacingCount: Int { (span > 0 && spacingMM > 0) ? Int(floor(span / (spacingMM / 1000) + 1e-6)) + 1 : 0 }
    var areaCount: Int {
        (matArea > 0 && item.barLength > 0 && spacingMM > 0) ? Int(ceil(matArea / item.barLength / (spacingMM / 1000))) + 1 : 0
    }

    var body: some View {
        NavigationStack {
            BannerScaffold {
                Form {
                    Section("Bar") {
                        TextField("Name (e.g. Bottom mat X)", text: $item.name)
                        Picker("Diameter", selection: $item.diameter) {
                            ForEach(SteelItem.diameters, id: \.self) { Text("Ø\($0) mm").tag($0) }
                        }
                        ResultRow(label: "Unit weight", value: "\(Fmt.n(item.kgPerMetre, 3)) kg/m")
                    }
                    countSection
                    spacingSection
                    lengthSection
                    Section("Result") {
                        ResultRow(label: "Length per bar incl. laps", value: "\(Fmt.n(item.lengthPerBar)) m")
                        ResultRow(label: "Total length", value: "\(Fmt.n(item.totalLength, 1)) m")
                        ResultRow(label: "Weight", value: "\(Fmt.n(item.weightKg, 1)) kg", bold: true)
                        ResultRow(label: "Weight", value: "\(Fmt.n(item.weightKg / 1000, 3)) t", bold: true)
                    }
                    if let img = store.image(item.photo) {
                        Section("Photo") { Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 220) }
                    }
                    Section("Note") { TextField("Optional note", text: $item.note) }
                }
            }
            .navigationTitle(isNew ? "Add bars" : "Edit bars")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { onSave(item); dismiss() } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { hideKeyboard() } }
            }
        }
        .fullScreenCover(item: $arTarget) { t in
            ARMeasureView(target: t) { r in apply(t, r) }
        }
        .fullScreenCover(isPresented: $showCounter) {
            BarCountView { count, image in
                item.barCount = count
                item.countMethod = .photo
                if let p = store.savePhoto(image) { item.photo = p }
            }
            .environmentObject(store)
        }
        .onAppear {
            guard !started else { return }
            started = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                if start == .photo { showCounter = true }
                if start == .ar { arTarget = .length }
            }
        }
    }

    var countSection: some View {
        Section("Number of bars") {
            IntField(label: "Bars", unit: "nos", value: $item.barCount)
            ResultRow(label: "Source", value: item.countMethod.rawValue)
            Button { showCounter = true } label: { Label("Count from photo (you confirm)", systemImage: "camera.viewfinder") }
        }
    }

    var spacingSection: some View {
        Section("Manual fallback: spacing") {
            NumberField(label: "Span across bars", unit: "m", value: $span)
            Button { arTarget = .span } label: { Label("Measure span in AR", systemImage: "ruler") }
            NumberField(label: "Spacing", unit: "mm", value: $spacingMM)
            Button { arTarget = .spacing } label: { Label("Measure spacing in AR", systemImage: "ruler") }
            Button("Use \(spacingCount) bars (span ÷ spacing + 1)") {
                item.barCount = spacingCount
                item.countMethod = .spacing
            }
            .disabled(spacingCount == 0)
            NumberField(label: "Mat area", unit: "m²", value: $matArea)
            Button { arTarget = .matArea } label: { Label("Measure mat area in AR", systemImage: "viewfinder") }
            Button("Use \(areaCount) bars (area ÷ length ÷ spacing + 1)") {
                item.barCount = areaCount
                item.countMethod = .area
            }
            .disabled(areaCount == 0)
        }
    }

    var lengthSection: some View {
        Section("Bar length & laps") {
            NumberField(label: "Length of each bar", unit: "m", value: $item.barLength)
            Button { arTarget = .length } label: { Label("Measure bar length in AR", systemImage: "ruler") }
            Stepper(value: $item.lapMultiplier, in: 20...100, step: 5) {
                HStack { Text("Lap"); Spacer(); Text("\(Int(item.lapMultiplier)) d = \(Fmt.n(item.lapLength)) m").foregroundColor(Brand.teal) }
            }
            NumberField(label: "Stock bar length", unit: "m", value: $item.stockLength)
            ResultRow(label: "Laps per bar", value: "\(item.lapsPerBar)")
        }
    }

    func apply(_ t: MeasureTarget, _ r: MeasureResult) {
        switch t {
        case .length: item.barLength = r.value
        case .span: span = r.value
        case .spacing: spacingMM = (r.value * 1000).rounded()
        case .matArea, .area: matArea = r.value
        case .depth: break
        }
        if item.photo == nil, let p = store.savePhoto(r.snapshot) { item.photo = p }
    }
}
