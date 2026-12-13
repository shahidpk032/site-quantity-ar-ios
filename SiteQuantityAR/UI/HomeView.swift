import SwiftUI

/// Home: two big tiles + Saved Reports. NO ad banner on Home.
struct HomeView: View {
    @EnvironmentObject var store: ReportStore
    @Binding var path: [Route]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Image("Logo").resizable().scaledToFit().frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Site Quantity AR").font(.title2.bold()).foregroundColor(Brand.ink)
                        Text("Iron Axis · concrete & steel quantities").font(.subheadline).foregroundColor(Brand.muted)
                    }
                    Spacer()
                }
                .padding(.top, 10)

                currentCard

                HStack(spacing: 14) {
                    Tile(title: "Concrete", subtitle: "Volume in m³", icon: "cube.fill", color: Brand.teal) {
                        path.append(.concrete(store.currentOrNew()))
                    }
                    Tile(title: "Steel", subtitle: "Bars, kg & tonnes", icon: "square.grid.3x3", color: Brand.steel) {
                        path.append(.steel(store.currentOrNew()))
                    }
                }

                Button { path.append(.reports) } label: {
                    HStack {
                        Image(systemName: "doc.text.fill").font(.title2).foregroundColor(Brand.teal)
                        VStack(alignment: .leading) {
                            Text("Saved Reports").font(.headline).foregroundColor(Brand.ink)
                            Text("Quantity sheets, photos, PDF export").font(.caption).foregroundColor(Brand.muted)
                        }
                        Spacer()
                        Text("\(store.reports.count)").font(.headline).foregroundColor(Brand.muted)
                        Image(systemName: "chevron.right").foregroundColor(Brand.muted)
                    }
                    .padding(16)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.border, lineWidth: 1))
                }

                Text(accuracyNote).font(.footnote).foregroundColor(Brand.muted)
                if AdService.privacyOptionsRequired {
                    Button("Privacy & ad choices") { AdService.showPrivacyOptions() }.font(.footnote)
                }
            }
            .padding()
        }
        .background(Brand.paper.ignoresSafeArea())
        .navigationBarHidden(true)
    }

    @ViewBuilder var currentCard: some View {
        if let id = store.currentID, let r = store.report(id) {
            Card {
                HStack {
                    Text("Current project").font(.caption).foregroundColor(Brand.muted)
                    Spacer()
                    Button("New project") { store.create() }.font(.caption.bold())
                }
                Text(r.project).font(.headline).foregroundColor(Brand.ink)
                HStack(spacing: 16) {
                    Label("\(Fmt.n(r.orderConcrete)) m³", systemImage: "cube")
                    Label("\(Fmt.n(r.steelKg / 1000, 3)) t", systemImage: "square.grid.3x3")
                }
                .font(.subheadline)
                .foregroundColor(Brand.teal)
            }
        }
    }
}

struct Tile: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.system(size: 40, weight: .semibold))
                Spacer()
                Text(title).font(.title2.bold())
                Text(subtitle).font(.footnote).opacity(0.9)
            }
            .foregroundColor(.white)
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 190, alignment: .leading)
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: 18))
        }
    }
}
