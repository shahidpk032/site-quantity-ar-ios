import SwiftUI

struct ReportsListView: View {
    @EnvironmentObject var store: ReportStore
    @Binding var path: [Route]

    var body: some View {
        BannerScaffold {
            List {
                if store.reports.isEmpty {
                    Text("No reports yet. Start from Concrete or Steel on the Home screen.").foregroundColor(Brand.muted)
                }
                ForEach(store.reports) { r in
                    Button { path.append(.report(r.id)) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(r.project).font(.headline).foregroundColor(Brand.ink)
                                if r.id == store.currentID {
                                    Text("CURRENT").font(.caption2.bold()).foregroundColor(.white)
                                        .padding(.horizontal, 6).padding(.vertical, 2).background(Brand.teal).clipShape(Capsule())
                                }
                            }
                            Text("\(Fmt.n(r.orderConcrete)) m³ concrete · \(Fmt.n(r.steelKg / 1000, 3)) t steel")
                                .font(.subheadline).foregroundColor(Brand.teal)
                            Text("Updated \(Fmt.date(r.updatedAt))").font(.caption).foregroundColor(Brand.muted)
                        }
                    }
                }
                .onDelete { idx in
                    let ids = idx.map { store.reports[$0].id }
                    ids.forEach { store.delete($0) }
                }
            }
            .listStyle(.insetGrouped)
        }
        .navigationTitle("Saved Reports")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { let id = store.create(); path.append(.report(id)) } label: { Image(systemName: "plus") }
            }
        }
    }
}

struct ReportDetailView: View {
    @EnvironmentObject var store: ReportStore
    let reportID: UUID
    @Binding var path: [Route]
    @State var share: ShareItem?
    @State var exportFailed = false

    var report: Report { store.report(reportID) ?? Report() }

    var body: some View {
        BannerScaffold {
            List {
                Section("Project") {
                    TextField("Project name", text: store.binding(reportID).project)
                    TextField("Location", text: store.binding(reportID).location)
                    TextField("Notes", text: store.binding(reportID).notes)
                    if reportID != store.currentID {
                        Button("Set as current project") { store.setCurrent(reportID) }
                    }
                }
                Section("Concrete") {
                    ForEach(report.concrete) { e in
                        ResultRow(label: "\(e.name) (\(e.kind.rawValue))", value: "\(Fmt.n(e.volume, 3)) m³")
                    }
                    ResultRow(label: "Order volume (+\(Fmt.n(report.wastagePercent, 1))%)", value: "\(Fmt.n(report.orderConcrete)) m³", bold: true)
                    Button("Edit concrete") { path.append(.concrete(reportID)) }
                }
                Section("Steel") {
                    ForEach(report.steel) { s in
                        ResultRow(label: "\(s.name) · \(s.barCount)×Ø\(s.diameter)", value: "\(Fmt.n(s.weightKg, 1)) kg")
                    }
                    ResultRow(label: "Total steel", value: "\(Fmt.n(report.steelKg, 1)) kg · \(Fmt.n(report.steelKg / 1000, 3)) t", bold: true)
                    Button("Edit steel") { path.append(.steel(reportID)) }
                }
                if !report.photos.isEmpty {
                    Section("Photos") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96))], spacing: 8) {
                            ForEach(report.photos, id: \.self) { p in
                                if let img = store.image(p) {
                                    Image(uiImage: img).resizable().scaledToFill().frame(width: 96, height: 96).clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                    }
                }
                Section {
                    Button {
                        if let url = PDFExporter.make(report, store: store) { share = ShareItem(url: url) } else { exportFailed = true }
                    } label: { Label("Export PDF & share (WhatsApp, email…)", systemImage: "square.and.arrow.up") }
                        .buttonStyle(PrimaryButtonStyle())
                        .listRowInsets(EdgeInsets())
                }
            }
            .listStyle(.insetGrouped)
        }
        .navigationTitle("Quantity sheet")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $share) { s in ShareSheet(items: [s.url]) }
        .alert("Could not create the PDF", isPresented: $exportFailed) { Button("OK", role: .cancel) {} }
    }
}
