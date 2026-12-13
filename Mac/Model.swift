import Foundation

var now: Double { Date().timeIntervalSince1970 * 1000 }
let kinds = ["word": "单词", "phrase": "短语", "paragraph": "段落"]
func label(_ exam: String) -> String {
  let p = exam.split(separator: "-")
  guard p.count == 3 else { return "示例与自选文章" }
  return "\(p[0]) 年 \(Int(p[1]) ?? 0) 月 · 第 \(p[2]) 套"
}
struct Article: Codable, Identifiable {
  var id = UUID().uuidString
  var title: String, source: String, paragraphs: [String], alsoIn: [String]?, pdf: String?,
    pages: [Int]?
  var exams: [String] {
    guard
      id.range(of: "^cet6-[0-9]{4}-[0-9]{2}-[123]-reading-[12]$", options: .regularExpression)
        != nil
    else { return [""] }
    return [String(id.dropFirst(5).prefix(9))] + (alsoIn ?? [])
  }
}
struct Note: Codable, Identifiable {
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
struct Book: Codable {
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
    let b = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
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
    return b
  }
  mutating func merge(_ other: Book) throws {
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
  }
}
