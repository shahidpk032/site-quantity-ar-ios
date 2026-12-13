import SwiftUI
import UIKit
import GoogleMobileAds

/// Reserved bottom row: always at least 50 pt tall (even before an ad loads), so the layout never jumps
/// and no button is ever hidden behind the banner.
struct AdBannerSlot: View {
    @ObservedObject var ads = AdService.shared

    var body: some View {
        let size = currentOrientationAnchoredAdaptiveBanner(width: max(1, UIScreen.main.bounds.width))
        ZStack {
            Color.white
            if ads.ready {
                BannerContainer(adSize: size).frame(width: size.size.width, height: size.size.height)
            }
        }
        .frame(height: max(50, size.size.height))
        .frame(maxWidth: .infinity)
        .overlay(Rectangle().fill(Brand.border).frame(height: 1), alignment: .top)
        .accessibilityLabel("Advertisement")
    }
}

private struct BannerContainer: UIViewRepresentable {
    let adSize: AdSize

    func makeUIView(context: Context) -> BannerView {
        let b = BannerView(adSize: adSize)
        b.adUnitID = AdConfig.bannerUnitID
        b.rootViewController = AdService.topViewController()
        b.load(Request())
        return b
    }

    func updateUIView(_ b: BannerView, context: Context) {
        if b.rootViewController == nil { b.rootViewController = AdService.topViewController() }
    }
}
