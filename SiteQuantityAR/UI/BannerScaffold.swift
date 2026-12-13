import SwiftUI

/// Every NON-home, non-camera screen is wrapped in this: content gets all the space above a dedicated,
/// reserved banner row, which sits above the bottom safe-area inset (home indicator). Nothing can be
/// drawn under the banner. Live camera / AR screens are NEVER wrapped (no ads over the camera).
struct BannerScaffold<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            AdBannerSlot()
        }
        .background(Brand.paper.ignoresSafeArea())
    }
}
