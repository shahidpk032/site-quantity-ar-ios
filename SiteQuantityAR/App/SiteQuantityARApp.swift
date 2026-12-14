import SwiftUI

@main
struct SiteQuantityARApp: App {
    @StateObject var store = ReportStore()

    init() {
        AdService.configure()   // family-safe (.general) ad rating set before any request
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}

enum Route: Hashable {
    case concrete(UUID)
    case steel(UUID)
    case reports
    case report(UUID)
}

struct RootView: View {
    @EnvironmentObject var store: ReportStore
    @State var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(path: $path)              // Home: NO ads
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .concrete(let id): ConcreteView(reportID: id)
                    case .steel(let id): SteelView(reportID: id)
                    case .reports: ReportsListView(path: $path)
                    case .report(let id): ReportDetailView(reportID: id, path: $path)
                    }
                }
        }
        .tint(Brand.teal)
        .onAppear {
            #if SCREENSHOTS
            ScreenshotDemo.apply(store: store, path: &path)
            #endif
        }
        .task {
            #if SCREENSHOTS
            return   // screenshot builds (simulator only): no consent / tracking prompts, no ads
            #else
            try? await Task.sleep(nanoseconds: 800_000_000)
            AdService.requestConsentThenStart()   // UMP consent -> ATT -> Mobile Ads SDK
            #endif
        }
    }
}
