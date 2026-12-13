import SwiftUI
import UniformTypeIdentifiers

extension Color {
  // #0171E3
  static let sixBlue = Color(.sRGB, red: 1.0 / 255, green: 113.0 / 255, blue: 227.0 / 255)
}

@main struct Six: App {
  var body: some Scene {
    Window("Six", id: "main") { Home().tint(.sixBlue).frame(minWidth: 900, minHeight: 600) }.defaultSize(
      width: 1210, height: 790
    ).windowToolbarStyle(.unified).commands {
      CommandGroup(replacing: .newItem) {}
      SectionCommands()
    }
  }
}
let local = URL.applicationSupportDirectory.appending(path: "Six Reader/reading.json")
struct Home: View {
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State private var didEnter = false
  @State var jumpPulse = ""
  @State var reviewMotion = 0
  @State var book = try! Book.read(Bundle.main.url(forResource: "library", withExtension: "json")!)
  @State var tab = 0
  private var section: Binding<Int> {
    Binding(
      get: { tab },
      set: { next in
        choosing = false
        reviewPlace = nil
        tab = next
        paper = nil
        clear()
      })
  }
  @State var paper: Place?
  @State var all = false
  @State var shown = Set<String>()
  @State var active = ""
  @State var picked: Note?
  @State var viewing: Note?
  @State var editing: Note?
  @State var deleting: Note?
  @State var importing = false
  @State var error = ""
  @State var locked = false
  @State var loaded = false
  @State var query = ""
  @State var type = ""
  @State var source = ""
  @State var reviewSelection = ""
  @State var reviewPlace: Place?
  @State var choosing = false
  var pref: Pref { book.preferences ?? Pref() }
  var a: Article { book.article(paper?.articleId ?? reviewPlace?.articleId ?? book.current) }
  var exam: String {
    let e = paper?.exam ?? reviewPlace?.exam ?? book.exam ?? ""
    return a.exams.contains(e) ? e : a.exams[0]
  }
  var index: Int {
    let i = paper?.index ?? reviewPlace?.index ?? book.positions[a.id] ?? 0
    return a.paragraphs.indices.contains(i) ? i : 0
  }
  var notes: [Note] { book.notes.filter { $0.articleId == a.id && $0.index == index } }
  var exams: [String] { Array(Set(book.articles.flatMap(\.exams))).sorted(by: >) }
  func articles(_ e: String) -> [Article] {
    let items = book.articles.filter { $0.exams.contains(e) }
    return e.isEmpty ? items : items.sorted { $0.id < $1.id }
  }
  func stops(_ e: String, _ full: Bool) -> [Place] {
    articles(e).flatMap { item in
      item.paragraphs.indices.compactMap { i in
        full || book.notes.contains(where: { $0.articleId == item.id && $0.index == i })
          ? Place(articleId: item.id, index: i, exam: e) : nil
      }
    }
  }
  func commit(_ next: Book) {
    guard !locked else {
      error = "本地文件读取失败，已暂停写入。请先检查 \(local.path)"
      return
    }
    do {
      try FileManager.default.createDirectory(
        at: local.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(next).write(to: local, options: .atomic)
      book = next
      if !source.isEmpty, !next.notes.contains(where: { $0.articleId == source }) {
        source = ""
      }
    } catch { self.error = error.localizedDescription }
  }
  func change(_ f: (inout Book) -> Void) {
    var b = book
    f(&b)
    commit(b)
  }
  func clear() {
    picked = nil
    active = ""
    jumpPulse = ""
  }
  func go(_ p: Place, track: Bool = true) {
    clear()
    if paper != nil {
      if p.exam != exam { shown = [] }
      paper = p
    } else if reviewPlace != nil {
      reviewPlace = p
    } else {
      change { $0.visit(p, track: track) }
    }
  }
  func choose(_ item: Article, _ e: String) {
    if paper != nil {
      go(
        stops(e, all).first { $0.articleId == item.id }
          ?? Place(articleId: item.id, index: 0, exam: e))
    } else {
      go(Place(articleId: item.id, index: book.positions[item.id] ?? 0, exam: e))
    }
  }
  func neighbor(_ d: Int) -> Place? {
    if paper == nil {
      return a.paragraphs.indices.contains(index + d)
        ? Place(articleId: a.id, index: index + d, exam: exam) : nil
    }
    let items = stops(exam, all)
    return d > 0
      ? items.first { ($0.articleId, $0.index) > (a.id, index) }
      : items.last { ($0.articleId, $0.index) < (a.id, index) }
  }
  private var visiblePage: Int { paper == nil ? tab : 0 }

  var body: some View {
    NavigationSplitView {
      PageNavigation(selection: section, articles: book.articles.count, notes: book.notes.count)
        .opacity(didEnter || reduceMotion ? 1 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: didEnter)
        .navigationSplitViewColumnWidth(min: 190, ideal: 228, max: 280)
        .toolbar {
          ToolbarItem(placement: .primaryAction) {
            Button {
              importing = true
            } label: {
              SixGlyph(kind: 3).stroke(style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round))
                .frame(width: 20, height: 20).accessibilityLabel("导入文章")
            }
            .help("导入文章")
            .keyboardShortcut("i")
          }
        }
    } detail: {
      ZStack {
        Color(nsColor: .textBackgroundColor).ignoresSafeArea()
        // Do not keep hidden AppKit text views in the window. Their cursor
        // rectangles can otherwise overlap the controls on the visible page.
        Group {
          switch visiblePage {
          case 1: review
          case 2: settings
          default: reader
          }
        }
        .opacity(didEnter || reduceMotion ? 1 : 0)
        .offset(y: didEnter || reduceMotion ? 0 : 8)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.20).delay(0.05), value: didEnter)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .navigationSplitViewStyle(.balanced)
    .task {
      guard !didEnter else { return }
      if !reduceMotion { try? await Task.sleep(for: .milliseconds(25)) }
      if !Task.isCancelled { didEnter = true }
    }
    .focusedSceneValue(\.readingSection, section)
    .preferredColorScheme(pref.theme == "system" ? nil : pref.theme == "dark" ? .dark : .light)
    .onAppear {
      guard !loaded else { return }
      loaded = true
      if FileManager.default.fileExists(atPath: local.path) {
        do { book = try Book.read(local) } catch {
          locked = true
          self.error = "无法读取 \(local.path)，已保护原文件。"
        }
      }
    }
    .sheet(item: $viewing) { note in
      Editor(note: note, original: book.article(note.articleId).paragraphs[note.index], save: nil)
        .background(OutsideSheetClick { viewing = nil })
    }
    .sheet(item: $editing) { note in
      Editor(note: note, original: book.article(note.articleId).paragraphs[note.index]) { n in
        change { b in
          b.notes.removeAll { $0.id == n.id }
          b.notes.append(n)
        }
        picked = nil
        active = n.id
        shown.insert(n.id)
      }
    }
    .sheet(isPresented: $importing) {
      Importer { item in
        paper = nil
        reviewPlace = nil
        tab = 0
        clear()
        change { b in
          b.articles.append(item)
          b.visit(Place(articleId: item.id, index: 0, exam: ""))
        }
      }
    }
    .alert(
      "删除这条批注？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
      presenting: deleting
    ) { n in
      Button("取消", role: .cancel) {}
      Button("删除", role: .destructive) {
        change { b in
          b.notes.removeAll { $0.id == n.id }
          b.recallRatings?[n.id] = nil
        }
        clear()
      }
    }
    .alert("Six", isPresented: Binding(get: { !error.isEmpty }, set: { _ in error = "" })) {
      Button("好") {}
    } message: {
      Text(error)
    }
  }
  var sidebar: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label("卷次", systemImage: "doc.on.doc").font(.headline)
      Picker(
        "",
        selection: Binding(
          get: { exam },
          set: { e in
            if paper != nil, let first = stops(e, all).first {
              go(first)
            } else if let item = articles(e).first {
              choose(item, e)
            }
          })
      ) {
        ForEach(exams.filter { paper == nil || !$0.isEmpty }, id: \.self) { e in
          Text(label(e)).tag(e)
        }
      }.labelsHidden().frame(maxWidth: .infinity)
      Label("文章", systemImage: "book").font(.headline)
      ScrollView {
        VStack(spacing: 8) {
          ForEach(articles(exam)) { item in
            Button {
              if paper == nil { tab = 0 }
              choose(item, exam)
              choosing = false
            } label: {
              VStack(alignment: .leading, spacing: 7) {
                Text(item.title).fontWeight(.medium).lineLimit(2)
                Text("已读 \(book.seen(item).count) / \(item.paragraphs.count) 段").font(.caption)
                  .foregroundStyle(.secondary)
              }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
                item.id == a.id ? Color.sixBlue.opacity(0.13) : .clear,
                in: RoundedRectangle(cornerRadius: 14)
              ).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }
      }
      if paper == nil, let p = book.resume, book.article(p.articleId).id == p.articleId {
        Button {
          tab = 0
          reviewPlace = nil
          go(p)
          choosing = false
        } label: {
          Label("继续上次阅读", systemImage: "bookmark")
        }.readingAction()
        Text(label(p.exam) + "\n" + book.article(p.articleId).title + " · 第 \(p.index+1) 段").font(
          .caption
        ).foregroundStyle(.secondary)
      }
    }.padding(18).frame(minWidth: 220, idealWidth: 230, maxWidth: 250, maxHeight: .infinity)
      .background(.thinMaterial)
  }
  var reader: some View {
    VStack(spacing: 20) {
      HStack(spacing: 12) {
        if paper != nil || reviewPlace != nil {
          Button {
            paper = nil
            reviewPlace = nil
            choosing = false
            tab = 1
            clear()
          } label: {
            Label("返回复习", systemImage: "chevron.left")
          }.buttonStyle(.plain)
          Divider().frame(height: 12)
        }
        Button {
          choosing.toggle()
        } label: {
          Text((exam == a.exams[0] ? a.source : label(exam)) + "  ·  " + a.title)
            .lineLimit(1).padding(.vertical, 5).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("选择试卷和文章")
        .accessibilityHint("打开试卷与文章列表")
        .popover(isPresented: $choosing, arrowEdge: .bottom) {
          sidebar.frame(width: 250, height: 410)
            .foregroundStyle(.primary).font(.body).controlSize(.regular)
        }
        Spacer()
        if paper != nil {
          Picker("浏览方式", selection: $all) {
            Text("按批注段落").tag(false)
            Text("逐段").tag(true)
          }.labelsHidden().fixedSize()
        }
      }.font(.callout).foregroundStyle(.secondary).controlSize(.small)
      GeometryReader { area in
        ScrollViewReader { proxy in
          ScrollView {
            VStack(alignment: .leading, spacing: 22) {
              Paragraph(
                text: a.paragraphs[index], pref: pref, notes: notes, active: active,
                pulseNote: reduceMotion ? "" : jumpPulse,
                annotate: { range in
                  editing = selection(a, index, range)
                }
              ) {
                range in
                picked = selection(a, index, range)
                if range.length == 0 {
                  let hits = notes.filter {
                    $0.type != "paragraph" && NSLocationInRange(range.location, $0.range!)
                  }
                  if let hit = hits.first(where: { $0.id != active }) ?? hits.first {
                    shown.formUnion(hits.map(\.id))
                    active = hit.id
                    DispatchQueue.main.async { proxy.scrollTo(hit.id, anchor: .center) }
                  }
                }
              }.frame(width: max(1, area.size.width - 16)).id("passage")
              HStack(spacing: 18) {
                if !notes.isEmpty {
                  Label("批注 · \(notes.count)", systemImage: "square.grid.2x2")
                }
                Button {
                  editing = Note(
                    articleId: a.id, index: index, type: "paragraph", start: nil, end: nil,
                    quote: nil)
                } label: {
                  Label("段落批注", systemImage: "plus")
                }
                if let n = picked {
                  Divider().frame(height: 13)
                  Text(n.quote ?? "").lineLimit(1)
                  Button("添加" + n.kindLabel + "批注") { editing = n }.foregroundStyle(
                    Color.sixBlue
                  ).fixedSize()
                }
              }.font(.callout).buttonStyle(.plain).foregroundStyle(.secondary)
              if !notes.isEmpty {
                NoteGrid {
                  ForEach(notes) { n in
                    card(n, false) {
                      active = n.id
                      proxy.scrollTo("passage")
                    }.id(n.id)
                  }
                }
              }
            }.frame(width: max(1, area.size.width - 16), alignment: .leading).padding(.top, 18)
              .padding(
                .bottom, 20)
          }.scrollIndicators(.hidden, axes: .vertical)
        }
      }.id("\(a.id)-\(index)")
      HStack {
        Button {
          if let p = neighbor(-1) { go(p) }
        } label: {
          Label("上一段", systemImage: "chevron.left")
        }.readingAction().disabled(neighbor(-1) == nil)
          .keyboardShortcut(.leftArrow, modifiers: [])
        Spacer()
        Text("第 \(index+1) / \(a.paragraphs.count) 段").monospacedDigit().foregroundStyle(.secondary)
        Spacer()
        Button {
          if let p = neighbor(1) { go(p) }
        } label: {
          HStack {
            Text("下一段")
            Image(systemName: "chevron.right")
          }
        }.disabled(neighbor(1) == nil)
          .keyboardShortcut(.rightArrow, modifiers: []).readingAction()
      }

    }.frame(maxWidth: 820).padding(.horizontal, 40).padding(.vertical, 30)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
