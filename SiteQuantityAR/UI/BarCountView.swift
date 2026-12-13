import SwiftUI
import PhotosUI

enum CountKind: String, CaseIterable, Identifiable {
    case bundle = "Bundle end-faces"
    case mat = "Mat (line across bars)"
    var id: String { rawValue }
}

/// Photo bar counter. Shows a still photo (not the live camera), so the banner is allowed here.
/// The automatic count is only a suggestion: the user taps to add/remove markers and must confirm.
struct BarCountView: View {
    let onConfirm: (Int, UIImage) -> Void
    @Environment(\.dismiss) var dismiss
    @State var image: UIImage?
    @State var markers: [CGPoint] = []
    @State var kind: CountKind = .bundle
    @State var drawLine = false
    @State var lineA: CGPoint?
    @State var lineB: CGPoint?
    @State var sensitivity: Double = 0.5
    @State var darkBars = false
    @State var pickerItem: PhotosPickerItem?
    @State var showCamera = false
    @State var askConfirm = false
    @State var busy = false

    var body: some View {
        NavigationStack {
            BannerScaffold {
                VStack(spacing: 8) {
                    if let img = image {
                        Text("\(markers.count) bars marked")
                            .font(.title3.bold()).foregroundColor(Brand.ink)
                        photoCanvas(img)
                        controls
                    } else {
                        sourceButtons
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .navigationTitle("Count bars")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if image != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Confirm \(markers.count)") { askConfirm = true }.disabled(markers.isEmpty)
                    }
                }
            }
            .alert("Confirm \(markers.count) bars?", isPresented: $askConfirm) {
                Button("Confirm") {
                    if let img = image { onConfirm(markers.count, img) }
                    dismiss()
                }
                Button("Keep checking", role: .cancel) {}
            } message: {
                Text("Only confirm after checking every marker. Automatic counting can miss or double-count bars.")
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { img in setImage(img) }.ignoresSafeArea()
        }
        .onChange(of: pickerItem) { item in
            guard let item = item else { return }
            item.loadTransferable(type: Data.self) { result in
                if case .success(let data?) = result, let img = UIImage(data: data) {
                    DispatchQueue.main.async { setImage(img) }
                }
            }
        }
    }

    var sourceButtons: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "camera.viewfinder").font(.system(size: 60)).foregroundColor(Brand.teal)
            Text("Take or pick a sharp, straight-on photo of the bundle end-faces or of the rebar mat from above.")
                .multilineTextAlignment(.center).foregroundColor(Brand.muted)
            Button { showCamera = true } label: { Label("Take photo", systemImage: "camera.fill") }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Choose from Photos", systemImage: "photo.on.rectangle").font(.headline).foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 48).background(Brand.ink).clipShape(RoundedRectangle(cornerRadius: 10))
            }
            Spacer()
        }
    }

    func photoCanvas(_ img: UIImage) -> some View {
        GeometryReader { geo in
            let fit = fitRect(img.size, in: geo.size)
            ZStack(alignment: .topLeading) {
                Image(uiImage: img).resizable().scaledToFit().frame(width: geo.size.width, height: geo.size.height)
                ForEach(Array(markers.enumerated()), id: \.offset) { _, m in
                    Circle()
                        .fill(Color.red.opacity(0.35))
                        .overlay(Circle().stroke(Color.yellow, lineWidth: 2))
                        .frame(width: 16, height: 16)
                        .position(x: fit.minX + m.x * fit.width, y: fit.minY + m.y * fit.height)
                }
                if let a = lineA {
                    Path { p in
                        p.move(to: CGPoint(x: fit.minX + a.x * fit.width, y: fit.minY + a.y * fit.height))
                        if let b = lineB { p.addLine(to: CGPoint(x: fit.minX + b.x * fit.width, y: fit.minY + b.y * fit.height)) }
                    }
                    .stroke(Color.cyan, lineWidth: 3)
                    Circle().fill(Color.cyan).frame(width: 10, height: 10)
                        .position(x: fit.minX + a.x * fit.width, y: fit.minY + a.y * fit.height)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onEnded { v in tap(v.location, fit) })
        }
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    var controls: some View {
        VStack(spacing: 8) {
            Picker("Photo type", selection: $kind) { ForEach(CountKind.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
            HStack {
                Text("Sensitivity").font(.caption)
                Slider(value: $sensitivity, in: 0...1)
                Toggle("Dark bars", isOn: $darkBars).font(.caption).fixedSize()
            }
            if kind == .mat {
                Toggle(drawLine ? "Drawing line: tap start, then end" : "Draw a line across the bars", isOn: $drawLine).font(.subheadline)
            }
            HStack(spacing: 8) {
                Button { autoCount() } label: { Label(busy ? "Counting…" : "Auto count", systemImage: "wand.and.stars") }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(busy || (kind == .mat && (lineA == nil || lineB == nil)))
                Button { markers.removeAll() } label: { Label("Clear", systemImage: "trash") }
                    .buttonStyle(PrimaryButtonStyle(color: Brand.ink))
                Button { image = nil; markers = []; lineA = nil; lineB = nil; pickerItem = nil } label: { Label("New", systemImage: "photo") }
                    .buttonStyle(PrimaryButtonStyle(color: Brand.steel))
            }
            Text("Tap a bar to add a marker, tap a marker to remove it. Check every bar before you confirm.")
                .font(.caption).foregroundColor(Brand.muted)
        }
    }

    func setImage(_ img: UIImage) {
        image = img.upright(maxSide: 1600)
        markers = []
        lineA = nil
        lineB = nil
    }

    func fitRect(_ s: CGSize, in box: CGSize) -> CGRect {
        guard s.width > 0, s.height > 0 else { return .zero }
        let k = min(box.width / s.width, box.height / s.height)
        let w = s.width * k, h = s.height * k
        return CGRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h)
    }

    func tap(_ p: CGPoint, _ fit: CGRect) {
        guard fit.width > 0, fit.contains(p) else { return }
        let n = CGPoint(x: (p.x - fit.minX) / fit.width, y: (p.y - fit.minY) / fit.height)
        if kind == .mat && drawLine {
            if lineA == nil || lineB != nil { lineA = n; lineB = nil } else { lineB = n; drawLine = false }
            return
        }
        let r: CGFloat = 12
        if let i = markers.firstIndex(where: { hypot(($0.x - n.x) * fit.width, ($0.y - n.y) * fit.height) < r }) {
            markers.remove(at: i)
        } else {
            markers.append(n)
        }
    }

    func autoCount() {
        guard let img = image else { return }
        busy = true
        let k = kind, s = sensitivity, d = darkBars, a = lineA, b = lineB
        DispatchQueue.global(qos: .userInitiated).async {
            let pts: [CGPoint]
            if k == .mat, let a = a, let b = b {
                pts = BarDetector.countAlongLine(img, from: a, to: b, sensitivity: s, darkBars: d)
            } else {
                pts = BarDetector.detectEndFaces(img, sensitivity: s, darkBars: d)
            }
            DispatchQueue.main.async {
                markers = pts
                busy = false
            }
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
