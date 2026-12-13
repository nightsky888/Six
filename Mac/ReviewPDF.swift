import AppKit
import CoreText

enum ReviewPDF {
  static func render(_ notes: [Note], book: Book) throws -> Data {
    let data = NSMutableData()
    var page = CGRect(x: 0, y: 0, width: 595, height: 842)
    guard !notes.isEmpty, let sink = CGDataConsumer(data: data),
          let pdf = CGContext(consumer: sink, mediaBox: &page, nil)
    else { throw CocoaError(.fileWriteUnknown) }

    let width = page.width - 96
    let top: CGFloat = 752, bottom: CGFloat = 55
    let blue = NSColor(srgbRed: 1/255, green: 113/255, blue: 227/255, alpha: 1)
    let gray = NSColor(white: 0.36, alpha: 1)
    var y = top
    var number = 0

    func beginPage() {
      if number > 0 { pdf.endPDFPage() }
      number += 1
      pdf.beginPDFPage(nil)
      pdf.textMatrix = .identity
      y = top
      func caption(_ text: String, _ x: CGFloat, _ baseline: CGFloat, size: CGFloat) {
        let line = NSAttributedString(string: text, attributes: [
          .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: gray])
        pdf.textPosition = CGPoint(x: x, y: baseline)
        CTLineDraw(CTLineCreateWithAttributedString(line), pdf)
      }
      caption("Six    /    批注复习", 48, 790, size: 16)
      caption("共 \(notes.count) 条", 464, 790, size: 11)
      caption("第 \(number) 页", 48, 30, size: 10)
      pdf.setFillColor(blue.cgColor)
      pdf.fill(CGRect(x: 48, y: 773, width: width, height: 1))
    }

    beginPage()
    for (index, note) in notes.enumerated() {
      let item = book.article(note.articleId)
      let entry = NSMutableAttributedString()
      func append(_ text: String, _ font: NSFont, color: NSColor = .black) {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 6
        entry.append(NSAttributedString(string: text, attributes: [
          .font: font, .foregroundColor: color, .paragraphStyle: style]))
      }
      append("\(index + 1)    \(item.source) · \(item.title) · 第 \(note.index + 1) 段\n",
             .systemFont(ofSize: 10, weight: .medium), color: blue)
      append((note.quote ?? item.paragraphs[note.index]) + "\n",
             NSFont(name: "Georgia-Bold", size: 14) ?? .boldSystemFont(ofSize: 14))
      append(note.body, .systemFont(ofSize: 12))
      let setter = CTFramesetterCreateWithAttributedString(entry)
      var start = 0
      while start < entry.length {
        let range = CFRange(location: start, length: entry.length - start)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(
          setter, range, nil, CGSize(width: width, height: CGFloat.greatestFiniteMagnitude), nil)
        let height = ceil(size.height) + 2
        // Keep a complete entry together when it fits on a fresh page.
        if height > y - bottom && (height <= top - bottom || y - bottom < 110) { beginPage() }
        let box = CGRect(x: 48, y: bottom, width: width, height: y - bottom)
        let frame = CTFramesetterCreateFrame(setter, range, CGPath(rect: box, transform: nil), nil)
        let count = CTFrameGetVisibleStringRange(frame).length
        guard count > 0 else { throw CocoaError(.fileWriteUnknown) }
        pdf.saveGState()
        CTFrameDraw(frame, pdf)
        pdf.restoreGState()
        start += count
        if start < entry.length { beginPage() } else { y -= height + 18 }
      }
    }
    pdf.endPDFPage()
    pdf.closePDF()
    return data as Data
  }
}
