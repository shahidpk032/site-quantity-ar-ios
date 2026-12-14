import SwiftUI
import UIKit

/// Iron Axis palette (same as Tendon AR iOS): ink, paper, teal, muted, border.
enum Brand {
    static let ink = Color(red: 24 / 255, green: 41 / 255, blue: 45 / 255)
    static let paper = Color(red: 247 / 255, green: 248 / 255, blue: 245 / 255)
    static let teal = Color(red: 10 / 255, green: 93 / 255, blue: 92 / 255)
    static let muted = Color(red: 75 / 255, green: 94 / 255, blue: 96 / 255)
    static let border = Color(red: 202 / 255, green: 214 / 255, blue: 212 / 255)
    static let steel = Color(red: 52 / 255, green: 70 / 255, blue: 92 / 255)
    static let amber = Color(red: 214 / 255, green: 140 / 255, blue: 32 / 255)
    static let uiTeal = UIColor(red: 10 / 255, green: 93 / 255, blue: 92 / 255, alpha: 1)
    static let uiInk = UIColor(red: 24 / 255, green: 41 / 255, blue: 45 / 255, alpha: 1)
    static let uiMuted = UIColor(red: 75 / 255, green: 94 / 255, blue: 96 / 255, alpha: 1)
}

struct Card<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Brand.teal
    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, color: color)
    }
}

/// Same look as before; disabled buttons are visibly faded.
private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let color: Color
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        configuration.label
            .font(.headline)
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(color.opacity(configuration.isPressed ? 0.8 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// Numeric row used in every form (decimal keypad, unit on the right).
struct NumberField: View {
    let label: String
    let unit: String
    @Binding var value: Double
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: $value, format: .number.precision(.fractionLength(0...3)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
            Text(unit).foregroundColor(Brand.muted).frame(width: 36, alignment: .leading)
        }
    }
}

struct IntField: View {
    let label: String
    let unit: String
    @Binding var value: Int
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: $value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
            Text(unit).foregroundColor(Brand.muted).frame(width: 36, alignment: .leading)
        }
    }
}

struct ResultRow: View {
    let label: String
    let value: String
    var bold = false
    var body: some View {
        HStack {
            Text(label).foregroundColor(bold ? Brand.ink : Brand.muted)
            Spacer()
            Text(value).font(bold ? .headline : .body).foregroundColor(Brand.ink)
        }
    }
}

enum Fmt {
    static func n(_ v: Double, _ d: Int = 2) -> String { String(format: "%.\(d)f", v) }
    static func date(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: d)
    }
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

let accuracyNote = "AR and LiDAR measurements are estimates (typically ±2–5%). Use them for ordering and planning, not for final billing or certified quantities."

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

extension UIImage {
    /// Upright (orientation applied), scale 1, longest side <= maxSide.
    func upright(maxSide: CGFloat = 1600) -> UIImage {
        let s = min(1, maxSide / max(size.width, size.height, 1))
        let ns = CGSize(width: max(1, (size.width * s).rounded()), height: max(1, (size.height * s).rounded()))
        let f = UIGraphicsImageRendererFormat.default()
        f.scale = 1
        return UIGraphicsImageRenderer(size: ns, format: f).image { _ in
            self.draw(in: CGRect(origin: .zero, size: ns))
        }
    }
}
