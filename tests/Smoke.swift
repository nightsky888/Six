import Foundation
import PDFKit

var book = try Book.read(URL(fileURLWithPath: "examples/library.json"))
precondition(book.notes.isEmpty && book.articles.count == 4)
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

var second = selection(article, 0, text.range(of: "garden"))!
second.body = "花园"
let paragraph = Note(articleId: article.id, index: 1, type: "paragraph", start: nil, end: nil, quote: nil, body: "第二段")
book.notes += [second, paragraph]
let group = ReviewSet(name: "Words", ids: [second.id, note.id])
book.collections = [group]
book.setStar(second.id, true)
var filter = NoteFilters()
filter.starsOnly = true
precondition(filter.matches(book) == [second])
var cards = PracticeRound(notes: book.members(of: group), mode: .card, random: false)
precondition(cards.current == [second.id])
cards.move(1)
precondition(cards.current == [note.id])
cards.move(-1)
precondition(cards.cursor == 0)
let passage = PracticeRound(notes: book.notes, mode: .passage, random: false)
precondition(passage.steps == [[note.id, second.id], [paragraph.id]])
let backup = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: backup) }
try JSONEncoder().encode(book).write(to: backup)
var restored = try Book.read(backup)
precondition(restored.stars == [second.id] && restored.sets == [group])
let deleted = DeletedNote(second, book: restored)
restored.notes.removeAll { $0.id == second.id }
restored.cleanReviewReferences()
precondition(restored.sets.first?.ids == [note.id])
deleted.restore(in: &restored)
precondition(restored.sets.map(\.id) == [group.id] && restored.sets.first?.ids == group.ids)
precondition(restored.sets.first?.name == group.name && restored.stars == [second.id])
restored.collections = []
precondition(restored.notes.count == 3)
print("PASS: review sets, stars, filters, card and passage practice, backup and undo")

var previous = book
previous.articles = [article]
previous.addBundledArticles(book)
previous.addBundledArticles(book)
precondition(previous.articles.map(\.id) == book.articles.map(\.id))
precondition(previous.notes == book.notes)
precondition(previous.articles.map(\.category) == ["reading", "long", "cloze", "translation"])
let cloze = previous.article("sample-cloze")
let answers = cloze.answerRanges(0).map { selection(cloze, 0, $0)?.quote }
precondition(answers == ["dusk", "reflect"])
precondition(previous.article("sample-translation").chinese?.isEmpty == false)
precondition([note, paragraph, second].readerCardOrder == [paragraph, note, second])
print("PASS: article upgrade, category filters, restored words, translation and note order")
