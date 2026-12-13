// Usage: swift pdftable.swift <file.pdf>
// Prints one TSV line per table row: page, name, allergens, serving, 15 numbers.
// Column bands come from the shared Sodexo/WashU nutrition-sheet template,
// measured on a 1235-px-wide render and scaled to the page.
import Foundation
import PDFKit

let edgesPx: [CGFloat] = [30, 195, 352, 423] + (1...15).map { 423 + CGFloat($0) * 51.75 }
let path = CommandLine.arguments[1]
guard let doc = PDFDocument(url: URL(fileURLWithPath: path)) else { fatalError("cannot open") }
for p in 0..<doc.pageCount {
    guard let page = doc.page(at: p) else { continue }
    let box = page.bounds(for: .mediaBox)
    let s = box.width / 1235
    let edges = edgesPx.map { $0 * s + box.minX }
    // Rows: lines found in the name column.
    let nameRect = CGRect(x: edges[0], y: box.minY, width: edges[1] - edges[0], height: box.height)
    guard let lines = page.selection(for: nameRect)?.selectionsByLine() else { continue }
    var rows: [(top: CGFloat, text: String)] = []
    for l in lines {
        let b = l.bounds(for: page)
        let t = (l.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { continue }
        rows.append((b.maxY, t))
    }
    rows.sort { $0.top > $1.top }   // PDF y grows upward
    for (i, r) in rows.enumerated() {
        let bottom = i + 1 < rows.count ? rows[i + 1].top : box.minY
        // Name, allergens and serving overflow into each other, so take them
        // as one band and let the caller split on the allergen vocabulary.
        let lead = CGRect(x: edges[0], y: bottom + 0.5, width: edges[3] - edges[0] + 2, height: r.top - bottom - 0.5)
        let leadText = (page.selection(for: lead)?.string ?? r.text)
            .replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
        var cells: [String] = [r.text, leadText.trimmingCharacters(in: .whitespaces)]
        for c in 3..<(edges.count - 1) {
            // Numbers are right-aligned and overhang the measured edge by ~1-2 pt.
            let shift: CGFloat = c >= 3 ? 3 : 0
            let rect = CGRect(x: edges[c] + 1 + shift, y: bottom + 0.5, width: edges[c + 1] - edges[c] - 2, height: r.top - bottom - 0.5)
            let t = page.selection(for: rect)?.string ?? ""
            cells.append(t.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
                .trimmingCharacters(in: .whitespaces))
        }
        print(([String(p + 1)] + cells).joined(separator: "\t"))
    }
}
