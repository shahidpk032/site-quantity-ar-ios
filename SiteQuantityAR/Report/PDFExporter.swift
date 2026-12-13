import UIKit

/// A4 quantity sheet: header, concrete table, steel table, totals, photos, accuracy footer.
enum PDFExporter {
    static func make(_ r: Report, store: ReportStore) -> URL? {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 40
        let width = page.width - 2 * margin
        let safe = r.project.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Quantity Sheet - \(safe.isEmpty ? "Project" : safe).pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let teal = Brand.uiTeal, ink = Brand.uiInk, muted = Brand.uiMuted
        do {
            try renderer.writePDF(to: url) { ctx in
                var y: CGFloat = 0
                var pageNo = 0

                func draw(_ s: String, x: CGFloat, w: CGFloat, font: UIFont, color: UIColor = Brand.uiInk, align: NSTextAlignment = .left) -> CGFloat {
                    let ps = NSMutableParagraphStyle()
                    ps.alignment = align
                    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: ps]
                    let ns = s as NSString
                    let rect = ns.boundingRect(with: CGSize(width: w, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
                    ns.draw(with: CGRect(x: x, y: y, width: w, height: ceil(rect.height)), options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
                    return ceil(rect.height)
                }
                func footer() {
                    let saveY = y
                    y = page.height - 30
                    _ = draw("Site Quantity AR · Iron Axis · \(accuracyNote)", x: margin, w: width - 40, font: .systemFont(ofSize: 7), color: muted)
                    _ = draw("\(pageNo)", x: page.width - margin - 30, w: 30, font: .systemFont(ofSize: 8), color: muted, align: .right)
                    y = saveY
                }
                func newPage() {
                    if pageNo > 0 { footer() }
                    ctx.beginPage()
                    pageNo += 1
                    y = margin
                    let bar = UIBezierPath(rect: CGRect(x: 0, y: 0, width: page.width, height: 6))
                    teal.setFill()
                    bar.fill()
                }
                func ensure(_ h: CGFloat) { if y + h > page.height - 50 { newPage() } }
                func row(_ cols: [(String, CGFloat, NSTextAlignment)], bold: Bool = false, shade: Bool = false) {
                    ensure(18)
                    if shade {
                        UIColor(white: 0.94, alpha: 1).setFill()
                        UIBezierPath(rect: CGRect(x: margin, y: y - 2, width: width, height: 16)).fill()
                    }
                    var x = margin + 2
                    var h: CGFloat = 12
                    for c in cols {
                        h = max(h, draw(c.0, x: x, w: c.1 - 4, font: bold ? .boldSystemFont(ofSize: 8.5) : .systemFont(ofSize: 8.5), align: c.2))
                        x += c.1
                    }
                    y += h + 4
                }

                newPage()
                if let logo = UIImage(named: "Logo") { logo.draw(in: CGRect(x: margin, y: y, width: 34, height: 34)) }
                _ = draw("QUANTITY SHEET", x: margin + 44, w: width - 44, font: .boldSystemFont(ofSize: 18), color: teal)
                y += 22
                _ = draw("Site Quantity AR by Iron Axis", x: margin + 44, w: width - 44, font: .systemFont(ofSize: 9), color: muted)
                y += 22
                y += draw("Project: \(r.project)", x: margin, w: width, font: .boldSystemFont(ofSize: 12))
                if !r.location.isEmpty { y += draw("Location / pour: \(r.location)", x: margin, w: width, font: .systemFont(ofSize: 10)) }
                y += draw("Date: \(Fmt.date(Date()))", x: margin, w: width, font: .systemFont(ofSize: 10), color: muted)
                if !r.notes.isEmpty { y += draw("Notes: \(r.notes)", x: margin, w: width, font: .systemFont(ofSize: 10)) }
                y += 12

                // Concrete
                ensure(60)
                y += draw("CONCRETE", x: margin, w: width, font: .boldSystemFont(ofSize: 12), color: teal) + 4
                let cw: [CGFloat] = [22, 130, 70, 70, 55, 55, 35, 78]
                row([("#", cw[0], .left), ("Element", cw[1], .left), ("Type", cw[2], .left), ("Method", cw[3], .left),
                     ("Area m²", cw[4], .right), ("Depth m", cw[5], .right), ("Qty", cw[6], .right), ("Volume m³", cw[7], .right)], bold: true, shade: true)
                for (i, e) in r.concrete.enumerated() {
                    row([("\(i + 1)", cw[0], .left), (e.name, cw[1], .left), (e.kind.rawValue, cw[2], .left), (e.method.rawValue, cw[3], .left),
                         (Fmt.n(e.area), cw[4], .right), (Fmt.n(e.depth, 3), cw[5], .right), ("\(e.quantity)", cw[6], .right), (Fmt.n(e.volume, 3), cw[7], .right)])
                }
                row([("", 330, .left), ("Net volume", 130, .right), (Fmt.n(r.netConcrete, 3), 55, .right)], bold: true)
                row([("", 330, .left), ("Wastage \(Fmt.n(r.wastagePercent, 1))%", 130, .right), (Fmt.n(r.orderConcrete - r.netConcrete, 3), 55, .right)])
                row([("", 330, .left), ("ORDER VOLUME m³", 130, .right), (Fmt.n(r.orderConcrete, 2), 55, .right)], bold: true, shade: true)
                y += 14

                // Steel
                ensure(60)
                y += draw("REINFORCEMENT STEEL", x: margin, w: width, font: .boldSystemFont(ofSize: 12), color: teal) + 4
                let sw: [CGFloat] = [22, 120, 40, 45, 60, 45, 55, 65, 63]
                row([("#", sw[0], .left), ("Item", sw[1], .left), ("Ø mm", sw[2], .right), ("Bars", sw[3], .right), ("Length m", sw[4], .right),
                     ("Laps", sw[5], .right), ("Total m", sw[6], .right), ("Weight kg", sw[7], .right), ("Count", sw[8], .left)], bold: true, shade: true)
                for (i, s) in r.steel.enumerated() {
                    row([("\(i + 1)", sw[0], .left), (s.name, sw[1], .left), ("\(s.diameter)", sw[2], .right), ("\(s.barCount)", sw[3], .right),
                         (Fmt.n(s.barLength), sw[4], .right), ("\(s.lapsPerBar)×\(Int(s.lapMultiplier))d", sw[5], .right),
                         (Fmt.n(s.totalLength, 1), sw[6], .right), (Fmt.n(s.weightKg, 1), sw[7], .right), (s.countMethod.rawValue, sw[8], .left)])
                }
                for d in r.steelByDiameter {
                    row([("", 330, .left), ("Ø\(d.diameter) mm", 120, .right), (Fmt.n(d.kg, 1), 65, .right)])
                }
                row([("", 330, .left), ("TOTAL STEEL", 120, .right), ("\(Fmt.n(r.steelKg, 1)) kg / \(Fmt.n(r.steelKg / 1000, 3)) t", 125, .right)], bold: true, shade: true)
                y += 6
                y += draw("Weight = 0.00617 × d² × total length. Laps added for bars longer than the stock length.", x: margin, w: width, font: .systemFont(ofSize: 8), color: muted)
                y += 14

                // Photos
                let photos = r.photos.compactMap { store.image($0) }
                if !photos.isEmpty {
                    ensure(220)
                    y += draw("PHOTOS", x: margin, w: width, font: .boldSystemFont(ofSize: 12), color: teal) + 6
                    let cellW = (width - 10) / 2, cellH: CGFloat = 190
                    var col = 0
                    for img in photos {
                        if col == 0 { ensure(cellH + 10) }
                        let k = min(cellW / img.size.width, cellH / img.size.height)
                        let w = img.size.width * k, h = img.size.height * k
                        let x = margin + CGFloat(col) * (cellW + 10) + (cellW - w) / 2
                        img.draw(in: CGRect(x: x, y: y + (cellH - h) / 2, width: w, height: h))
                        col += 1
                        if col == 2 { col = 0; y += cellH + 10 }
                    }
                    if col == 1 { y += cellH + 10 }
                }
                footer()
            }
            return url
        } catch {
            return nil
        }
    }
}
