# Site Quantity AR (iOS) — Iron Axis

iPhone-only SwiftUI + ARKit/RealityKit app (iOS 16+). Bundle ID `com.ironaxis.sitequantityar`, version 1.0.0.
Repo: https://github.com/shahidpk032/site-quantity-ar-ios (private)

## Features
- **Concrete volume**: AR corners (tap corners on the slab/footing/column → polygon area, Newell's method), depth by AR or typed, quantity multiplier, L × W helper, wastage % (default 5%), several elements summed per pour, order volume and 8 m³ truck count.
- **LiDAR pit / excavation scan** (only shown when `ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)`): mark the rim → reference plane at mean rim height → scan → Σ(projected area of near-horizontal mesh triangles inside the rim × depth below the reference). Unscanned floor is gap-filled with the average depth and coverage % is shown.
- **Steel placed**: photo bar counting (bundle end-faces: adaptive threshold + connected components; mat: line across bars → intensity-peak count), always user-edited (tap to add/remove) and explicitly confirmed. AR measure of bar length, span, spacing and mat area. Diameter 8–32 mm, lap n×d (default 50d), stock length 12 m. Weight kg = 0.00617 × d² × total length; kg and tonnes, by diameter. Manual fallbacks: span ÷ spacing + 1, area ÷ length ÷ spacing + 1.
- **Quantity sheet**: saved reports (on-device JSON + photos), A4 PDF export, share sheet (WhatsApp, email…).
- **Ads**: Google Mobile Ads 13 + UMP 3. Bottom banner on all internal list/form/report screens (BannerScaffold reserves the row), **none on Home and never on the live AR/camera screens**. maxAdContentRating = .general. UMP consent → ATT → SDK start. IDs are Google TEST IDs, one line each in `Config/Base.xcconfig` (ADMOB_APP_ID, ADMOB_BANNER_UNIT_ID).

## Build
CI (no Mac needed): GitHub → Actions → "iOS build" → Run workflow
- `check` – unsigned compile for device
- `ipa` – signed App Store IPA kept as an artifact (no upload)
- `testflight` – signed upload to TestFlight (internal only, never submits for review). Needs the App Store Connect app record for `com.ironaxis.sitequantityar` (create once in App Store Connect → Apps → + New App: name "Site Quantity AR", bundle ID com.ironaxis.sitequantityar, SKU SITEQUANTITYAR001). Bump `build_number` each upload.

```
gh workflow run ios-build.yml -R shahidpk032/site-quantity-ar-ios -f mode=testflight -f build_number=1
```
Secrets: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_B64, DIST_CERT_P12_B64, DIST_CERT_P12_PASSWORD, SQ_PROFILE_B64 (profile "SiteQuantityAR AppStore", made via the ASC API).

On a Mac: `brew install xcodegen && xcodegen generate && open SiteQuantityAR.xcodeproj`.

## Before App Store release
Swap the two AdMob test IDs in Config/Base.xcconfig for live iOS IDs, add a privacy policy URL, screenshots and review notes. Note the accuracy disclaimer (±2–5%, ordering not billing) is shown in the app and on the PDF.
