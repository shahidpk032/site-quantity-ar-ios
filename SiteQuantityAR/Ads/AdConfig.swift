import Foundation

/// AdMob IDs live in ONE place: Config/Base.xcconfig
///   ADMOB_APP_ID         -> Info.plist GADApplicationIdentifier
///   ADMOB_BANNER_UNIT_ID -> Info.plist SQBannerUnitID
/// They are currently the official Google TEST IDs. Swap those two lines for the live
/// Site Quantity AR iOS IDs (publisher pub-7031239607366443) before the public App Store release.
enum AdConfig {
    static let googleTestAppID = "ca-app-pub-3940256099942544~1458002511"
    static let googleTestBannerID = "ca-app-pub-3940256099942544/2934735716"

    static var appID: String { Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String ?? "" }
    static var bannerUnitID: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "SQBannerUnitID") as? String ?? ""
        return v.isEmpty || v.contains("$(") ? googleTestBannerID : v
    }
    static var usingTestIDs: Bool { appID == googleTestAppID || bannerUnitID == googleTestBannerID }
}
