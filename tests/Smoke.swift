import Foundation
import PDFKit

var book = try Book.read(URL(fileURLWithPath: "examples/library.json"))
precondition(book.notes.isEmpty && book.articles.count == 1)
let article = book.article(book.current)
let text = article.paragraphs[0] as NSString
var note = selection(article, 0, text.range(of: "morning"))!
precondition(note.type == "word" && note.quote == "morning")
note.body = "English 中文 " + (1...200).map { "Line \($0) 跨页测试" }.joined(separator: "\n")
  + "\nEndOfNote"
book.notes = [note]
let document = PDFDocument(data: try ReviewPDF.render(book.notes, book: book))!
let exported = (0..<document.pageCount).compactMap { document.page(at: $0)?.string }.joined()
precondition(document.pageCount > 1 && exported.contains("morning") && exported.contains("EndOfNote"))
print("PASS: sample library, word annotation, multipage PDF")
