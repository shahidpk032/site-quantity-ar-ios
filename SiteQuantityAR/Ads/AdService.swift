import Foundation
import UIKit
import AppTrackingTransparency
import GoogleMobileAds
import UserMessagingPlatform

/// Google UMP consent first, then App Tracking Transparency, then the Mobile Ads SDK.
/// Failures never affect measuring, reports or PDF export: the banner slot just stays empty.
/// Halal / family-safe: max ad content rating .general here; sensitive categories (gambling, alcohol,
/// dating, sexual/suggestive, interest-based lending, ...) are blocked account-wide in the AdMob console.
final class AdService: ObservableObject {
    static let shared = AdService()
    @Published private(set) var ready = false
    private var flowStarted = false
    private var sdkStarted = false

    static func configure() {
        MobileAds.shared.requestConfiguration.maxAdContentRating = .general
    }

    static func requestConsentThenStart() { shared.begin() }

    private func begin() {
        if flowStarted { return }
        flowStarted = true
        ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()) { [weak self] _ in
            DispatchQueue.main.async {
                ConsentForm.loadAndPresentIfRequired(from: AdService.topViewController()) { _ in
                    DispatchQueue.main.async { self?.askTracking() }
                }
            }
        }
    }

    private func askTracking() {
        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
            ATTrackingManager.requestTrackingAuthorization { _ in
                DispatchQueue.main.async { self.startSDK() }
            }
        } else {
            startSDK()
        }
    }

    private func startSDK() {
        guard !sdkStarted, ConsentInformation.shared.canRequestAds else { return }
        sdkStarted = true
        AdService.configure()
        MobileAds.shared.start { [weak self] _ in
            DispatchQueue.main.async { self?.ready = true }
        }
    }

    static var privacyOptionsRequired: Bool {
        ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }

    static func showPrivacyOptions() {
        ConsentForm.presentPrivacyOptionsForm(from: topViewController()) { _ in }
    }

    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let win = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var vc = win?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }
}
