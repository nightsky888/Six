import CryptoKit
import Foundation

var now: Double { Date().timeIntervalSince1970 * 1000 }
let kinds = ["word": "单词", "phrase": "短语", "paragraph": "段落"]
func label(_ exam: String) -> String {
  let p = exam.split(separator: "-")
  guard p.count == 3 else { return "示例与自选文章" }
  return "\(p[0]) 年 \(Int(p[1]) ?? 0) 月 · 第 \(p[2]) 套"
}
struct RestoredWord: Codable, Equatable {
  let index: Int
  let start: Int
  let word: String
}

struct Article: Codable, Identifiable {
  var id = UUID().uuidString
  var title: String, source: String, paragraphs: [String], alsoIn: [String]?, pdf: String?,
    pages: [Int]?
  var kind: String?
  var answers: [RestoredWord]?
  var chinese: String?
  var category: String { kind ?? "reading" }
  var rank: Int { ["reading", "long", "cloze", "translation"].firstIndex(of: category) ?? 4 }

  func answerRanges(_ index: Int) -> [NSRange] {
    guard let answers, paragraphs.indices.contains(index) else { return [] }
    let text = paragraphs[index] as NSString
    return answers.compactMap { answer in
      let length = answer.word.utf16.count
      guard answer.index == index, answer.start >= 0, length > 0,
            answer.start <= text.length - length else { return nil }
      let range = NSRange(location: answer.start, length: length)
      return text.substring(with: range) == answer.word ? range : nil
    }
  }

  var exams: [String] {
    guard
      id.range(of: "^cet6-[0-9]{4}-[0-9]{2}-[123]-(reading-[12]|long|cloze|translation)$", options: .regularExpression)
        != nil
    else { return [""] }
    return [String(id.dropFirst(5).prefix(9))] + (alsoIn ?? [])
  }
}
struct Note: Codable, Identifiable, Equatable {
  var created: Double?
  var id = UUID().uuidString
  var articleId: String, index: Int, type: String, start: Int?, end: Int?, quote: String?
  var body = ""
  var updated = now
  // Keep sentence selections compatible with existing phrase records.
  var kindLabel: String {
    if type == "phrase", let last = quote?.last, ".!?。！？".contains(last) { return "句子" }
    return kinds[type] ?? "批注"
  }
  var range: NSRange? {
    guard let start, let end, start >= 0, end > start else { return nil }
    return NSRange(location: start, length: end - start)
  }
}
let words = try! NSRegularExpression(pattern: #"[\p{L}\p{M}\p{N}]+(?:['’‐‑-][\p{L}\p{M}\p{N}]+)*"#)
func selection(_ a: Article, _ i: Int, _ range: NSRange) -> Note? {
  let t = a.paragraphs[i] as NSString
  guard range.length > 0, NSMaxRange(range) <= t.length else { return nil }
  let trimmed = t.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
  guard !trimmed.isEmpty else { return nil }
  var r = t.range(of: trimmed, options: .literal, range: range)
  let matches = words.matches(in: t as String, range: NSRange(location: 0, length: t.length))
  for m in matches where NSIntersectionRange(m.range, r).length > 0 { r = NSUnionRange(r, m.range) }
  return Note(
    articleId: a.id, index: i, type: matches.contains { $0.range == r } ? "word" : "phrase",
    start: r.location, end: NSMaxRange(r), quote: t.substring(with: r))
}
struct Rating: Codable {
  var remembered: Bool
  var time = now
}
struct Place: Codable, Equatable {
  var articleId: String, index: Int, exam: String
  var time = now
}
struct Pref: Codable {
  var theme = "light", fontSize = "24", lineHeight = "standard"
  // Optional on disk so reading files and backups from earlier versions still open.
  var noteHighlightStyle: HighlightStyle?
  var noteHighlightTenths: Int?
  enum HighlightStyle: String, Codable { case glass, underline }
  static let highlightDurations = [20, 25, 30]
  var highlightStyle: HighlightStyle {
    get { noteHighlightStyle ?? .glass }
    set { noteHighlightStyle = newValue }
  }
  var highlightTenths: Int {
    get {
      guard let tenths = noteHighlightTenths, Self.highlightDurations.contains(tenths) else { return 25 }
      return tenths
    }
    set { noteHighlightTenths = newValue }
  }
  static let sizes = 14...40
  var points: String {
    get {
      switch fontSize {
      case "small": return "20"
      case "large": return "29"
      default: return Self.sizes.contains(Int(fontSize) ?? 0) ? fontSize : "24"
      }
    }
    set { fontSize = newValue }
  }
  var size: CGFloat { CGFloat(Int(points) ?? 24) }
  var spacing: CGFloat { lineHeight == "compact" ? 4 : lineHeight == "relaxed" ? 16 : 10 }
}
extension Array where Element == Note {
  var readerCardOrder: [Note] {
    filter { $0.type == "paragraph" } + filter { $0.type != "paragraph" }
  }
}

struct Book: Codable {
  var starred: Set<String>?
  var collections: [ReviewSet]?
  var reviewMode: PracticeMode?
  var shuffled: Bool?
  var completed: Set<String>?
  var version: Int, articles: [Article], notes: [Note], positions: [String: Int], current: String,
    exam: String?, resume: Place?, preferences: Pref?, readingProgress: [String: [Int]]?,
    recallRatings: [String: Rating]?
  func article(_ id: String) -> Article { articles.first { $0.id == id } ?? articles[0] }
  func seen(_ a: Article) -> Set<Int> {
    Set(readingProgress?[a.id] ?? [positions[a.id]].compactMap { $0 }).filter {
      a.paragraphs.indices.contains($0)
    }
  }
  mutating func visit(_ p: Place, track: Bool = true) {
    if track {
      var progress = readingProgress ?? [:]
      progress[p.articleId] = Array(seen(article(p.articleId)).union([p.index]))
      readingProgress = progress
      resume = p
    }
    current = p.articleId
    exam = p.exam
    positions[current] = p.index
  }
  static func read(_ url: URL) throws -> Book {
    var b = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    guard b.version == 1, !b.articles.isEmpty, Set(b.articles.map(\.id)).count == b.articles.count,
      Set(b.notes.map(\.id)).count == b.notes.count,
      b.articles.allSatisfy({
        !$0.paragraphs.isEmpty
          && $0.paragraphs.allSatisfy {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          }
      })
    else { throw CocoaError(.fileReadCorruptFile) }
    for n in b.notes {
      let a = b.article(n.articleId)
      guard a.id == n.articleId, a.paragraphs.indices.contains(n.index), kinds[n.type] != nil,
        !n.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else { throw CocoaError(.fileReadCorruptFile) }
      if n.type != "paragraph" {
        let t = a.paragraphs[n.index] as NSString
        guard let r = n.range, NSMaxRange(r) <= t.length, t.substring(with: r) == n.quote else {
          throw CocoaError(.fileReadCorruptFile)
        }
      }
    }
    guard Set(b.sets.map(\.id)).count == b.sets.count else { throw CocoaError(.fileReadCorruptFile) }
    b.cleanReviewReferences()
    return b
  }
  mutating func addBundledArticles(_ library: Book) {
    let known = Set(articles.map(\.id))
    articles.append(contentsOf: library.articles.filter { $0.kind != nil && !known.contains($0.id) })
  }

  mutating func merge(_ other: Book) throws {
    completed = (completed ?? []).union(other.completed ?? [])
    for a in other.articles {
      if let old = articles.first(where: { $0.id == a.id }) {
        guard old.paragraphs == a.paragraphs else { throw CocoaError(.fileWriteFileExists) }
      } else {
        articles.append(a)
      }
    }
    for n in other.notes {
      if let i = notes.firstIndex(where: { $0.id == n.id }) {
        if notes[i].updated < n.updated { notes[i] = n }
      } else {
        notes.append(n)
      }
    }
    recallRatings = (recallRatings ?? [:]).merging(other.recallRatings ?? [:]) {
      $0.time > $1.time ? $0 : $1
    }
    var progress = readingProgress ?? [:]
    for a in other.articles { progress[a.id] = Array(seen(a).union(other.seen(a))) }
    readingProgress = progress
    if (other.resume?.time ?? -1) > (resume?.time ?? -1) { resume = other.resume }
    positions.merge(other.positions) { _, v in v }
    current = other.current
    exam = other.exam
    preferences = other.preferences ?? preferences
    starred = stars.union(other.stars)
    reviewMode = other.reviewMode ?? reviewMode
    shuffled = other.shuffled ?? shuffled
    for incoming in other.sets {
      if let i = sets.firstIndex(where: { $0.id == incoming.id }) {
        if incoming.updated > sets[i].updated { collections?[i] = incoming }
      } else { collections = sets + [incoming] }
    }
    cleanReviewReferences()
  }
}

struct Swipe {
  var active = false
  private var dx = 0.0, dy = 0.0
  init(active: Bool = false) { self.active = active }
  mutating func move(x: Double, y: Double) -> Int? {
    guard active else { return nil }
    dx += x
    dy += abs(y)
    if dy > 16 && dy > abs(dx) { active = false }
    guard active, abs(dx) >= 85, abs(dx) > dy * 2 else { return nil }
    active = false
    return dx < 0 ? 1 : -1
  }
}

struct NoteDraft {
  let url: URL
  let initial: String
  init(note: Note, original: String, local: URL) {
    initial = note.body
    let key = [note.articleId, String(note.index), String(note.start ?? -1),
               String(note.end ?? -1), note.body.isEmpty ? "new" : note.id, original, note.body]
    let name = SHA256.hash(data: Data(key.joined(separator: "\0").utf8))
      .map { String(format: "%02x", $0) }.joined()
    url = local.deletingLastPathComponent().appending(path: "Drafts/\(name).txt")
  }
  func read() -> String? { try? String(contentsOf: url, encoding: .utf8) }
  func update(_ text: String) throws {
    let draft = url
    if text == initial {
      if FileManager.default.fileExists(atPath: draft.path) { try FileManager.default.removeItem(at: draft) }
    } else {
      try FileManager.default.createDirectory(at: draft.deletingLastPathComponent(), withIntermediateDirectories: true)
      try text.write(to: draft, atomically: true, encoding: .utf8)
    }
  }
}

final class DeletedNote: Identifiable {
  let note: Note
  let rating: Rating?
  let wasStarred: Bool
  let memberships: [(String, Int)]
  let position: Int
  init(_ note: Note, book: Book) {
    self.note = note
    memberships = book.sets.compactMap { group in
      group.ids.firstIndex(of: note.id).map { (group.id, $0) }
    }
    wasStarred = book.stars.contains(note.id)
    rating = book.recallRatings?[note.id]
    position = book.notes.firstIndex { $0.id == note.id } ?? book.notes.count
  }
  func restore(in b: inout Book) {
    guard !b.notes.contains(where: { $0.id == note.id }) else { return }
    b.notes.insert(note, at: min(position, b.notes.count))
    for (id, offset) in memberships {
      b.editSet(id) { $0.ids.insert(note.id, at: min(offset, $0.ids.count)) }
    }
    if wasStarred { b.setStar(note.id, true) }
    if let rating = rating {
      if b.recallRatings == nil { b.recallRatings = [:] }
      b.recallRatings?[note.id] = rating
    }
  }
}

extension Note {
  var practiceType: String { kindLabel == "句子" ? "sentence" : type }

  func context(in paragraph: String) -> String {
    String(contextSlice(in: paragraph)).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func contextSlice(in paragraph: String) -> Substring {
    guard let range, let selected = Range(range, in: paragraph) else { return paragraph[...] }
    var start = paragraph.startIndex
    var end = paragraph.endIndex
    paragraph.enumerateSubstrings(in: paragraph.startIndex..., options: [.bySentences, .substringNotRequired]) {
      _, sentence, _, stop in
      if sentence.lowerBound <= selected.lowerBound { start = sentence.lowerBound }
      if sentence.upperBound >= selected.upperBound { end = sentence.upperBound; stop = true }
    }
    return paragraph[start..<end]
  }
}

enum PracticeMode: String, Codable, CaseIterable {
  case passage, card
  var title: String { self == .passage ? "原文复习" : "卡片复习" }
  var unit: String { self == .passage ? "段" : "条" }
}

struct PracticeRound {
  let mode: PracticeMode
  let random: Bool
  var steps: [[String]]
  var cursor = 0
  var ids: [String] { steps.flatMap { $0 } }
  var finished: Bool { cursor >= steps.count }
  var current: [String] { steps.indices.contains(cursor) ? steps[cursor] : [] }

  init(notes: [Note], mode: PracticeMode, random: Bool) {
    self.mode = mode
    self.random = random
    var groups: [[String]] = []
    var groupsByArticle: [String: [Int: Int]] = [:]
    for n in notes {
      if mode == .passage, let index = groupsByArticle[n.articleId]?[n.index] {
        groups[index].append(n.id)
      } else {
        groupsByArticle[n.articleId, default: [:]][n.index] = groups.count
        groups.append([n.id])
      }
    }
    steps = random ? groups.shuffled() : groups
  }

  mutating func move(_ direction: Int) {
    cursor = min(steps.count, max(0, cursor + direction))
  }

}

extension Book {
  func originalOrder(_ input: [Note]) -> [Note] {
    let order = Dictionary(uniqueKeysWithValues: articles.enumerated().map { ($1.id, $0) })
    func key(_ n: Note) -> (Int, Int, Int, String) {
      (order[n.articleId] ?? Int.max, n.index, n.start ?? Int.max, n.id)
    }
    return input.sorted { key($0) < key($1) }
  }
  var stars: Set<String> { starred ?? [] }
  mutating func setStar(_ id: String, _ value: Bool) {
    var s = stars
    if value { s.insert(id) } else { s.remove(id) }
    starred = s
  }
  mutating func cleanReviewReferences() {
    starred = stars.intersection(notes.map(\.id))
    let valid = Set(notes.map(\.id))
    collections = sets.map { group in
      var clean = group
      var seen = Set<String>()
      clean.ids = group.ids.filter { valid.contains($0) && seen.insert($0).inserted }
      return clean
    }
  }
}

struct ReviewSet: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var name: String
  var ids: [String] = []
  var updated = now
  mutating func add(_ input: [String]) {
    var existing = Set(ids)
    ids += input.filter { existing.insert($0).inserted }
  }
}

extension Book {
  var sets: [ReviewSet] { collections ?? [] }
  mutating func editSet(_ id: String, _ action: (inout ReviewSet) -> Void) {
    guard let index = sets.firstIndex(where: { $0.id == id }) else { return }
    var group = sets[index]
    action(&group)
    group.updated = now
    collections?[index] = group
  }
  func members(of group: ReviewSet) -> [Note] {
    let lookup = Dictionary(uniqueKeysWithValues: notes.map { ($0.id, $0) })
    return group.ids.compactMap { lookup[$0] }
  }
}

struct NoteFilters {
  var query = ""
  var types = Set<String>(), years = Set<String>(), exams = Set<String>(), articles = Set<String>()
  var starsOnly = false
  var period = 0
  var start = Date(), end = Date()
  var sorting = 0
  var active: Bool {
    !types.isEmpty || !years.isEmpty || !exams.isEmpty || !articles.isEmpty || starsOnly || period != 0 || sorting != 0
  }
  func matches(_ book: Book, at date: Date = Date()) -> [Note] {
    let terms = query.lowercased().split(whereSeparator: { $0.isWhitespace })
    let calendar = Calendar.current
    let first = calendar.startOfDay(for: period == 3 ? min(start, end) : date)
    let low = calendar.date(byAdding: .day, value: period == 2 ? -6 : 0, to: first)!
    let high = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: period == 3 ? max(start, end) : date))!
    let lookup = Dictionary(uniqueKeysWithValues: book.articles.map { ($0.id, $0) })
    let results = book.notes.filter { n in
      guard types.isEmpty || types.contains(n.practiceType), !starsOnly || book.stars.contains(n.id),
            articles.isEmpty || articles.contains(n.articleId), let a = lookup[n.articleId] else { return false }
      if period != 0 && (low >= high || !(low..<high).contains(Date(timeIntervalSince1970: (n.created ?? n.updated)/1000))) { return false }
      if !years.isEmpty || !exams.isEmpty {
        guard a.exams.contains(where: { (years.isEmpty || years.contains(String($0.prefix(4)))) &&
          (exams.isEmpty || exams.contains($0)) }) else { return false }
      }
      if terms.isEmpty { return true }
      let text = ([n.body, n.quote ?? "", a.paragraphs[n.index], a.title, a.source] + a.exams.map(label))
        .joined(separator: " ").lowercased()
      return terms.allSatisfy { text.contains($0) }
    }
    if sorting == 2 { return book.originalOrder(results) }
    if sorting == 1 { return results.sorted { $0.updated > $1.updated } }
    return results.sorted { ($0.created ?? $0.updated) > ($1.created ?? $1.updated) }
  }
}
