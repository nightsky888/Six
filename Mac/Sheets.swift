import SwiftUI

struct Editor: View {
  @Environment(\.dismiss) var dismiss
  @State var note: Note
  let original: String, save: ((Note) -> Bool)?
  let initial: String
  let draft: NoteDraft?
  @State private var warning = ""
  @State private var recovered = false
  init(note: Note, original: String, protect: Bool = false, save: ((Note) -> Bool)?) {
    self.original = original
    self.save = save
    initial = note.body
    var value = note
    if protect {
      let store = NoteDraft(note: note, original: original, local: local)
      draft = store
      if let saved = store.read() {
        value.body = saved
        _recovered = State(initialValue: true)
      }
    } else { draft = nil }
    _note = State(initialValue: value)
  }
  private func writeDraft(_ text: String) {
    guard let draft else { return }
    do {
      try draft.update(text)
      warning = ""
    } catch { warning = "草稿写入失败，请保留窗口" }
  }
  private var empty: Bool { note.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  private func submit() {
    guard let save, !empty else { return }
    if note.created == nil { note.created = initial.isEmpty ? now : note.updated }
    note.updated = now
    guard save(note) else { warning = "批注保存失败，请检查本地文件"; return }
    writeDraft(initial)
    dismiss()
  }
  private var excerpt: some View {
    Text(note.quote ?? original).font(.custom("Georgia", size: 23)).textSelection(.enabled)
      .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(note.kindLabel + "批注").font(.title.bold())
      ViewThatFits(in: .vertical) {
        excerpt
        ScrollView { excerpt }.frame(height: 132)
      }.frame(maxHeight: 132).fixedSize(horizontal: false, vertical: true)
      Group {
        if save != nil {
          NoteInput(text: $note.body, submit: submit)
        } else {
          ScrollView {
            Text(note.body).font(.system(size: 16)).textSelection(.enabled)
              .fixedSize(horizontal: false, vertical: true)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      }
        .frame(height: 174).padding(12)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.separator))
      HStack {
        if !warning.isEmpty { Text(warning).foregroundStyle(.red).font(.caption) }
        else if draft != nil && note.body != initial {
          Text(recovered ? "已恢复草稿" : "已暂存草稿").font(.caption).foregroundStyle(.secondary)
          Button("丢弃草稿") { writeDraft(initial); if warning.isEmpty { dismiss() } }
            .controlSize(.small)
        }
        Spacer()
        if save != nil {
          Button(draft != nil && note.body != initial ? "稍后继续" : "取消") {
            if warning.isEmpty { dismiss() }
          }.keyboardShortcut(.cancelAction)
          Button("保存批注", action: submit).buttonStyle(.borderedProminent).disabled(empty)
        } else {
          Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
        }
      }.controlSize(.large)
    }.padding(26).frame(width: 640)
      .onChange(of: note.body) { _, text in writeDraft(text) }
  }
}
struct Importer: View {
  @Environment(\.dismiss) var dismiss
  @State var source = ""
  @State var title = ""
  @State var text = ""
  let save: (Article) -> Void
  var paragraphs: [String] {
    text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(
      of: #"\n[ \t]*\n"#, with: "\n\n", options: .regularExpression
    ).components(separatedBy: "\n\n").map {
      $0.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }.filter { !$0.isEmpty }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("导入阅读文章").font(.title.bold())
      TextField("文章来源", text: $source)
      TextField("文章标题（可选）", text: $title)
      Text("文章原文（段间空一行）")
      TextEditor(text: $text).font(.body)
      HStack {
        Link("南大真题目录", destination: URL(string: "https://eol.nju.edu.cn/cet6/")!)
        Link("历年真题目录", destination: URL(string: "https://www.guojiya.cn/exam/cet6/downloads")!)
        Spacer()
        Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("导入并开始精读") {
          save(
            Article(
              title: title.isEmpty ? source : title, source: source, paragraphs: paragraphs,
              alsoIn: nil, pdf: nil, pages: nil))
          dismiss()
        }.keyboardShortcut(.defaultAction).disabled(
          source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || paragraphs.isEmpty)
      }
    }.padding(24).frame(width: 610, height: 500)
  }
}
// A sheet can receive the second click in a different window, resetting AppKit's clickCount.
struct OpeningClick {
  let time = ProcessInfo.processInfo.systemUptime
  let point = NSEvent.mouseLocation
  func repeats(_ event: NSEvent) -> Bool {
    let p = NSEvent.mouseLocation
    return event.type == .leftMouseDown && event.timestamp - time <= NSEvent.doubleClickInterval
      && hypot(p.x - point.x, p.y - point.y) <= 6
  }
}

// Keep the native editor sheet, but let a click on its parent dismiss a read-only note.
struct OutsideSheetClick: NSViewRepresentable {
  let opening: OpeningClick?
  let close: () -> Void

  final class Tracker: NSView {
    var monitor: Any?
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if window == nil { stop() }
    }
    func stop() {
      if let monitor { NSEvent.removeMonitor(monitor) }
      monitor = nil
    }
  }

  func makeNSView(context: Context) -> Tracker {
    let view = Tracker()
    view.monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak view] event in
      guard let sheet = view?.window, let parent = sheet.sheetParent,
            parent.attachedSheet === sheet else { return event }
      if (event.window === parent || event.window === sheet), opening?.repeats(event) == true {
        return nil
      }
      guard event.window === parent,
            !sheet.frame.contains(NSEvent.mouseLocation) else { return event }
      close()
      return nil
    }
    return view
  }

  func updateNSView(_ view: Tracker, context: Context) {}
  static func dismantleNSView(_ view: Tracker, coordinator: ()) { view.stop() }
}
