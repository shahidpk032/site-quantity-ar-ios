# Claude prompt — Site Quantity AR (iPhone)

Paste everything below into Claude.

---

Build a complete, compiling iPhone app called **Site Quantity AR** (publisher: Iron Axis; owner: Mohamed Shahid, structural / post-tensioning engineer in Dubai). iPhone only, SwiftUI + ARKit (SceneKit ARSCNView for measuring) + RealityKit (ARView for LiDAR scanning), iOS 16.0 minimum, Swift 5, XcodeGen `project.yml`, bundle ID `com.ironaxis.sitequantityar`, team J35LR8WZ6W, portrait only, `UIRequiredDeviceCapabilities = arkit`.

## Look
Clean engineering look, Iron Axis palette: ink #18292D, paper #F7F8F5 (background), teal #0A5D5C (primary), muted #4B5E60, border #CAD6D4, steel blue #34465C, amber #D68C20 (AR markers / add point). White cards with 12 pt rounded corners and 1 pt border; full-width 48 pt buttons. Iron Axis "A" logo top-left on Home. Do not invent a different style.

## Screens
1. **Home (no ads)**: logo + "Site Quantity AR", current project card (name, m³, t, "New project"), two big tiles side by side — **Concrete** (teal, cube icon, "Volume in m³") and **Steel** (steel blue, grid icon, "Bars, kg & tonnes") — then a "Saved Reports" row with the count, and the accuracy note.
2. **Concrete** (per project/pour): project name, location, wastage stepper (default 5%, 0–30%). List of elements (name, type Slab/Footing/Column/Beam/Wall/Pit/Other, method, volume). Totals: net, wastage, **order volume**, ready-mix trucks (8 m³). Bottom buttons: "AR corners", "Manual", and only on LiDAR iPhones "Scan pit / excavation (LiDAR)".
   - Element editor: name, type, quantity; area m² (AR corners button, or length × width helper); depth m (AR measure button or typed); volume each and × quantity; photo (AR snapshot); note.
   - **AR measure screen** (full-screen camera, NO banner): centre crosshair, raycast from screen centre (existingPlaneGeometry then estimatedPlane, any alignment; enable sceneReconstruction .mesh when supported), "Add point", "Undo", "Use". Polygon mode draws orange spheres + yellow lines and live area (Newell's method for planar 3D polygon) and edge length; distance mode for depth/length/span/spacing.
   - **LiDAR scan** (only if `ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)`; full-screen, NO banner): Step 1 mark rim corners → reference plane at mean rim Y. Step 2 scan with `.showSceneUnderstanding`; every 1.5 s integrate ARMeshAnchor triangles: keep triangles with |n.y|/|n| > 0.5 whose centroid (x,z) is inside the rim polygon; volume += projected XZ area × (refY − centroid.y) when positive; coverage = covered area / rim area; gap-fill uncovered area with the average depth. Show volume, coverage %, average depth, and "keep scanning (aim 85%+)".
   - Always show: "AR and LiDAR measurements are estimates (typically ±2–5%). Use them for ordering and planning, not for final billing."
3. **Steel placed**: list of bar lines (name, count × Ød × length, method, kg). Totals per diameter, total kg and tonnes. Buttons: "Photo count", "AR", "Manual".
   - Editor: name; diameter picker 8, 10, 12, 16, 20, 25, 32 mm; unit weight 0.00617 × d² kg/m; bar count (typed, or "Count from photo"); manual fallback: span (AR) ÷ spacing mm (AR) + 1, and mat area (AR polygon) ÷ bar length ÷ spacing + 1; bar length (AR); lap n × d (default 50d, stepper 20–100); stock length (default 12 m) → laps per bar = ceil(L/stock) − 1 when L > stock; total length = count × (L + laps × lap); **weight kg = 0.00617 × d² × total length**, also in tonnes.
   - **Bar counter** (still photo, banner allowed): take photo (UIImagePickerController camera) or PhotosPicker. Mode "Bundle end-faces": grayscale ≤640 px, adaptive threshold vs local mean (integral image, window min(w,h)/14, offset from a sensitivity slider, "dark bars" toggle), one 3×3 erosion, connected components, keep blobs with aspect 0.4–2.5, fill > 0.45, area 0.3–3.5 × median; one marker per blob. Mode "Mat": user draws a line across the bars; sample the intensity profile (5 px wide), detrend with a moving average, count peaks above k·σ, merge peaks closer than half the median gap. User taps to add / taps a marker to remove. "Confirm N" requires an alert confirmation — never treat the automatic count as final.
4. **Saved Reports**: list (current badge, m³, t, updated date), swipe to delete, + new. **Report detail**: edit name/location/notes, set current, concrete and steel summaries, photo grid, "Export PDF & share" → A4 PDF via UIGraphicsPDFRenderer (teal top bar, logo, project info, concrete table, steel table with per-diameter totals, photos 2 per row, accuracy footer and page numbers) → UIActivityViewController (WhatsApp, email…).

Storage: on-device only — Documents/reports.json (Codable, ISO-8601 dates) and Documents/photos/*.jpg. No accounts, no network except ads.

## Ads (Google Mobile Ads SDK 13 + User Messaging Platform 3 via SPM, `-ObjC` linker flag)
- Fixed bottom anchored-adaptive banner on every internal screen (lists, editors, bar counter, reports) via a `BannerScaffold` that reserves a ≥50 pt row above the home indicator so nothing is hidden. **No ad on Home. Never over the live AR/camera screens.**
- `MobileAds.shared.requestConfiguration.maxAdContentRating = .general` (family-safe; halal sensitive categories blocked in the AdMob console).
- Flow: UMP `requestConsentInfoUpdate` → `ConsentForm.loadAndPresentIfRequired` → ATT prompt → `MobileAds.shared.start` only if `canRequestAds`. Privacy-options button on Home when required.
- IDs in ONE place each (Config/Base.xcconfig → Info.plist): ADMOB_APP_ID = ca-app-pub-3940256099942544~1458002511, ADMOB_BANNER_UNIT_ID = ca-app-pub-3940256099942544/2934735716 (Google test IDs; swap for live later).

## Info.plist
NSCameraUsageDescription, NSPhotoLibraryUsageDescription, NSUserTrackingUsageDescription, GADApplicationIdentifier, SQBannerUnitID, Google's SKAdNetworkItems list, ITSAppUsesNonExemptEncryption = NO, UILaunchScreen colour. PrivacyInfo.xcprivacy: no tracking, UserDefaults CA92.1, FileTimestamp C617.1.

## CI
GitHub Actions workflow `ios-build.yml` (macos-15, latest Xcode, xcodegen) with modes check (unsigned build), ipa (signed artifact) and testflight (export with method app-store-connect, destination upload, testFlightInternalTestingOnly, ASC API key). Manual signing in Release with "Apple Distribution" and profile "SiteQuantityAR AppStore".

Deliver every file in full.


## Update — build 3 (AR measure labels + auto Length/Width)
Add exactly these two things; keep every existing screen, colour, font and component unchanged (no new ad placement; still **no banner over the live AR/camera screens**).
1. **Auto Length / Width from AR corners.** `MeasureResult` also returns `points: [SIMD3<Float>]` (the tapped corners). On the Add/Edit element screen, after "Measure area in AR (tap corners)", when **exactly 4** corners were tapped, `Geo.quadSides(points)` sets Length = average of the longer pair of opposite sides and Width = average of the other pair (metres, rounded to 3 decimals; corners are tapped in order round the outline). `e.area` stays the true polygon area (Newell). For any other number of corners Length and Width are left unchanged. The same code path serves `.matArea`; the Steel editor has no Length/Width fields (its mat area is a single value), so nothing changes there.
2. **Live measurements inside the AR camera view** (`MeasureController.refreshTags()` in `AR/ARMeasureView.swift`). A `CADisplayLink` runs while the AR screen is open and projects 3D points to the screen (`sceneView.projectPoint`) every frame onto pooled `MeasureTag` UILabels (non-interactive subviews of the ARSCNView): white 13 pt semibold monospaced-digit text on a dark rounded (8 pt) background, e.g. "2.345 m". One label at the midpoint of every segment between tapped points, the closing segment once there are 3+ points, and the rubber-band segment from the last point to the crosshair hit (updates live). With 3+ points an "Area 1.23 m²" label (teal background) sits at the polygon centroid. Distance mode (depth / length / span / spacing) shows the live distance at the segment midpoint. Labels are hidden when behind the camera or off-screen, are moved above the crosshair if they would cover it, and are hidden inside the top instruction panel area and the bottom readout/button area so they never cover the action buttons.
Build number is `CURRENT_PROJECT_VERSION: "3"` in project.yml; marketing version stays 1.0.0.

## Update — build 4 (floor detection fix on the AR measure screen, App Store eligibility, screenshots)
Mohamed reported "Floor not detecting properly" on glossy floor tiles (first corner became a huge orange sphere near the camera with a 1.238 m label, i.e. it was placed on an unreliable estimated surface). Fix in `AR/ARMeasureView.swift` and `AR/ARHitTest.swift` (UI style unchanged, same components):
1. **Coaching + scan state:** `ARCoachingOverlayView` with goal `.horizontalPlane` for area / matArea and `.anyPlane` for the others (`MeasureController.configure`); while no plane is under the cross the hint reads "Move your phone slowly to scan the floor" (or "…the surface").
2. **Plane-only placement:** `ARHit.planeHit` raycasts `.existingPlaneGeometry` first, then `.existingPlaneInfinite`; never `.estimatedPlane` or feature points. Hits closer than 15 cm or farther than 10 m, or any hit while tracking is not `.normal`, are rejected. **Add point** is disabled and the crosshair is grey until a plane is hit (green when it is). Area / matArea look for horizontal planes first, then vertical.
3. **LiDAR devices:** `sceneReconstruction = .mesh` and `frameSemantics .sceneDepth` are enabled so plane detection on shiny floors is better; placement still uses detected planes only.
4. **Markers:** orange spheres are a fixed 1 cm radius in world space (never camera-relative).
5. **Flat polygons:** the first corner stores its plane (origin + normal); later corners and the rubber-band point are projected onto that plane, and later raycasts only look for planes of the same orientation. Undo back to empty resets the plane.
6. **Tracking hints:** limited tracking (insufficient features, excessive motion, initialising, relocalising) shows its reason, and placing is blocked until tracking is normal.
LiDAR pit scanning (`LiDARScanView`) keeps the old forgiving raycast and is unchanged.

Also in build 4: `ci/ExportOptions-testflight.plist` no longer sets `testFlightInternalTestingOnly` (so the build can be attached to the App Store version), and `.github/workflows/screenshots.yml` captures App Store screenshots on an iPhone 16 Pro Max simulator (1320x2868) from real non-AR screens, using the simulator-only `SCREENSHOTS` compile flag (`App/ScreenshotDemo.swift`; compiled out of the shipped app).
