import SwiftUI
import UniformTypeIdentifiers

extension Color {
  // #0171E3
  static let sixBlue = Color(.sRGB, red: 1.0 / 255, green: 113.0 / 255, blue: 227.0 / 255)
}

@main struct Six: App {
  var body: some Scene {
    Window("Six", id: "main") { Home().scrollIndicators(.never).tint(.sixBlue).frame(minWidth: 900, minHeight: 600) }.defaultSize(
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
  @Environment(\.undoManager) var undoManager
  @State var undoHistory: [DeletedNote] = []
  @State private var completionID: UUID?
  @State private var locateEvent: UUID?
  @State var toast: DeletedNote?
  @State var columns = NavigationSplitViewVisibility.all
  @State var droppedTitle = ""
  @State var droppedText = ""
  @State var hovered = ""
  @State var scrolling = false
  @State private var didEnter = false
  @State private var highlightEvent: UUID?
  @State private(set) var highlightFading = false
  @State var round: PracticeRound?
  @State private var sourceNote: Note?
  private static let coverDuration = 0.38
  @State var route = ReviewRoute.home
  @State var naming: SetDraft?
  @State var removingSet: ReviewSet?
  @State var filters = NoteFilters()
  @State var showFilters = false
  @State var shortcutHelp = false
  @State var multi = false
  @State var checked = Set<String>()
  @State var book = try! Book.read(Bundle.main.url(forResource: "library", withExtension: "json")!)
  @State var tab = 0
  private var section: Binding<Int> {
    Binding(
      get: { tab },
      set: { next in
        round = nil
        if next == 1 { navigate(.home) }
        toast = nil
        choosing = false
        reviewPlace = nil
        tab = next
        clear()
      })
  }
  @State var active = ""
  @State var picked: Note?
  @State var viewing: Note?
  @State private var openingClick: OpeningClick?
  func openNote(_ note: Note) {
    guard viewing == nil else { return }
    openingClick = studying ? OpeningClick() : nil
    viewing = note
  }
  @State var editing: Note?
  @State var deleting: Note?
  @State var importing = false
  @State var error = ""
  @State var locked = false
  @State var loaded = false
  @State private var paragraphChange = Motion.Burst()
  @State var reviewPlace: Place?
  @State var choosing = false
  @State private var category = "all"
  @State private var showChinese = false
  var pref: Pref { book.preferences ?? Pref() }
  var a: Article { book.article(reviewPlace?.articleId ?? book.current) }
  var exam: String {
    let e = reviewPlace?.exam ?? book.exam ?? ""
    return a.exams.contains(e) ? e : a.exams[0]
  }
  var index: Int {
    let i = reviewPlace?.index ?? book.positions[a.id] ?? 0
    return a.paragraphs.indices.contains(i) ? i : 0
  }
  var notes: [Note] {
    let id = a.id, paragraph = index
    return book.notes.filter { $0.articleId == id && $0.index == paragraph }.readerCardOrder
  }
  var exams: [String] { Array(Set(book.articles.flatMap(\.exams))).sorted(by: >) }
  func articles(_ e: String) -> [Article] {
    let items = book.articles.filter { $0.exams.contains(e) }
    return e.isEmpty ? items : items.sorted { ($0.rank, $0.id) < ($1.rank, $1.id) }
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
      checked.formIntersection(next.notes.map(\.id))

    } catch { self.error = error.localizedDescription }
  }
  func change(_ f: (inout Book) -> Void) {
    var b = book
    f(&b)
    commit(b)
  }
  func highlight(_ note: Note) {
    highlightFading = false
    active = note.id
    highlightEvent = UUID()
  }
  func dismissHighlight() {
    highlightFading = false
    active = ""
    highlightEvent = nil
  }
  func clear() {
    hovered = ""
    scrolling = false
    picked = nil
    dismissHighlight()
  }
  private var highlightDismissArea: some View {
    Color.clear.contentShape(Rectangle()).onTapGesture(perform: dismissHighlight)
  }
  func go(_ p: Place, track: Bool = true) {
    let previous = (a.id, index)
    clear()
    if reviewPlace != nil {
      reviewPlace = p
    } else {
      change { $0.visit(p, track: track) }
    }
    if previous != (a.id, index) { paragraphChange.advance() }
  }
  func choose(_ item: Article, _ e: String) {
    go(Place(articleId: item.id, index: book.positions[item.id] ?? 0, exam: e))
  }
  func neighbor(_ d: Int) -> Place? {
    a.paragraphs.indices.contains(index + d)
      ? Place(articleId: a.id, index: index + d, exam: exam) : nil
  }

  var body: some View {
    NavigationSplitView(columnVisibility: $columns) {
      PageNavigation(selection: section, articles: book.articles.count, notes: book.notes.count)
        .opacity(didEnter || reduceMotion ? 1 : 0)
        .animation(reduceMotion ? nil : Motion.Fade.page.animation, value: didEnter)
        .navigationSplitViewColumnWidth(min: 190, ideal: 228, max: 280)
        .disabled(round != nil)
        .accessibilityHidden(round != nil)
        .toolbar(removing: round == nil ? nil : .sidebarToggle)
        .toolbar {
          if round == nil {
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
          } else {
            ToolbarItem(placement: columns == .detailOnly ? .navigation : .primaryAction) {
              Button { round = nil } label: { Image(systemName: "xmark") }
                .help("退出复习 (Esc)").accessibilityLabel("退出复习")
            }
          }
        }
    } detail: {
      ZStack {
        Color(nsColor: .textBackgroundColor).ignoresSafeArea()
        // Do not keep hidden AppKit text views in the window. Their cursor
        // rectangles can otherwise overlap the controls on the visible page.
        ZStack {
          switch tab {
          case 1: review
          case 2: settings
          default: reader
          }
        }
        .opacity(didEnter || reduceMotion ? 1 : 0)
        .contentFade(on: tab, style: .page)
        .animation(reduceMotion ? nil : Motion.Fade.page.animation, value: didEnter)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .disabled(round != nil)
      .accessibilityHidden(round != nil)
      .toolbar {
        if let round, round.mode == .card, let id = round.current.first,
           let note = book.notes.first(where: { $0.id == id }) {
          if #available(macOS 26, *) {
            ToolbarSpacer(.flexible, placement: .primaryAction)
          }
          ToolbarItem(placement: .primaryAction) {
            Button { sourceNote = note } label: { Image(systemName: "doc.text") }
              .help("查看原文").accessibilityLabel("查看原文")
          }
          if #available(macOS 26, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
          }
          ToolbarItem(placement: .primaryAction) {
            StarControl(on: book.stars.contains(id)) { setStar(id, $0) }.id(id)
          }
        }
      }
    }
    .navigationSplitViewStyle(.balanced)
    .practiceWindowTitle(hidden: round != nil)
    .overlay {
      ZStack {
        if let round {
          PracticeView(book: book, round: round, update: { self.round = $0 }, star: setStar,
                       leave: { self.round = nil }, complete: { self.round = nil; completionID = UUID() })
            .padding(.top, 48)
            .background(Color(nsColor: .textBackgroundColor))
            .transition(reduceMotion ? .opacity : .move(edge: .bottom))
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .ignoresSafeArea()
      // Let the native toolbar appear first. Only delay the incoming page.
      .animation(
        reduceMotion ? Motion.Fade.local.animation
          : .smooth(duration: Self.coverDuration).delay(round == nil ? 0 : 0.05),
        value: round != nil)
    }
    .overlay(alignment: .bottom) {
      if let completionID, round == nil {
        Label { Text("本轮复习完成") } icon: { CompletionMark() }
          .padding(.horizontal, 16).padding(.vertical, 10).background(.regularMaterial, in: Capsule())
          .padding(.bottom, 26).allowsHitTesting(false)
          .transition(reduceMotion ? .identity : .asymmetric(
            insertion: .scale(scale: 0.94).combined(with: .offset(y: 7)).combined(with: .opacity)
              .animation(Motion.rebound), removal: .opacity))
          .task(id: completionID) {
            do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
            self.completionID = nil
          }
      }
    }
    .animation(reduceMotion ? nil : Motion.Fade.local.animation, value: completionID)
    .onChange(of: a.id) { showChinese = false }
    .onChange(of: tab) { completionID = nil }
    .onChange(of: round != nil) { if round != nil { completionID = nil } }
    .overlay(alignment: .bottom) { if studying { undoToast } }
    .task {
      guard !didEnter else { return }
      await Task.yield()
      if !Task.isCancelled { didEnter = true }
    }
    .onChange(of: reduceMotion) {
      if reduceMotion && highlightFading { dismissHighlight() }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
      scrolling = false
    }
    .task(id: highlightEvent) {
      guard let event = highlightEvent, pref.highlightStyle == .glass else { return }
      do {
        try await Task.sleep(for: .milliseconds(pref.highlightTenths * 100))
        guard highlightEvent == event else { return }
        if !reduceMotion {
          highlightFading = true
          try await Task.sleep(for: .milliseconds(Passage.exitMilliseconds))
        }
      } catch { return }
      if highlightEvent == event { dismissHighlight() }
    }
    .focusedSceneValue(\.readingSection, round == nil ? section : nil)
    .preferredColorScheme(pref.theme == "system" ? nil : pref.theme == "dark" ? .dark : .light)
    .onAppear {
      guard !loaded else { return }
      loaded = true
      if FileManager.default.fileExists(atPath: local.path) {
        do {
          var saved = try Book.read(local)
          saved.addBundledArticles(book)
          book = saved
        } catch {
          locked = true
          self.error = "无法读取 \(local.path)，已保护原文件。"
        }
      }
    }
    .sheet(item: $sourceNote) { n in
      let article = book.article(n.articleId)
      VStack(alignment: .leading, spacing: 18) {
        Text(article.title).font(.title2.bold()).lineLimit(2)
        Text(article.source + " · 第 \(n.index+1) 段").foregroundStyle(.secondary)
        ScrollView {
          Text(article.paragraphs[n.index]).font(.custom("Georgia", size: 20)).lineSpacing(6)
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        HStack { Spacer(); Button("关闭") { sourceNote = nil }.keyboardShortcut(.cancelAction) }
      }.padding(24).frame(width: 560, height: 410)
    }
    .sheet(isPresented: $shortcutHelp) { ShortcutHelp() }
    .sheet(item: $naming) { draft in
      SetNameSheet(draft: draft, save: saveSet)
    }
    .alert("删除复习集？", isPresented: Binding(get: { removingSet != nil }, set: { if !$0 { removingSet = nil } }),
           presenting: removingSet) { group in
      Button("取消", role: .cancel) {}
      Button("删除", role: .destructive) {
        change { $0.collections?.removeAll { $0.id == group.id } }
        if !book.sets.contains(where: { $0.id == group.id }) { navigate(.home) }
      }
    } message: { group in Text("删除「" + group.name + "」不会删除任何批注。") }
    .sheet(item: $viewing) { note in
      Editor(note: note, original: book.article(note.articleId).paragraphs[note.index], save: nil)
        .background(OutsideSheetClick(opening: openingClick) { viewing = nil })
    }
    .sheet(item: $editing) { note in
      Editor(note: note, original: book.article(note.articleId).paragraphs[note.index], protect: studying) { n in
        change { b in
          b.notes.removeAll { $0.id == n.id }
          b.notes.append(n)
        }
        guard book.notes.contains(where: { $0.id == n.id && $0.updated == n.updated }) else { return false }
        picked = nil
        highlight(n)
        return true
      }
    }
    .sheet(isPresented: $importing, onDismiss: { droppedText = ""; droppedTitle = "" }) {
      Importer(source: droppedTitle, title: droppedTitle, text: droppedText) { item in
        round = nil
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
        removeNote(n)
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
            let options = articles(e)
            if let item = options.first(where: { category == "all" || $0.category == category }) ?? options.first {
              if category != "all" && item.category != category { category = "all" }
              choose(item, e)
            }
          })
      ) {
        ForEach(exams, id: \.self) { e in
          Text(label(e)).tag(e)
        }
      }.labelsHidden().frame(maxWidth: .infinity)
      Picker("题型", selection: $category) {
        Text("全部文章").tag("all")
        if !exam.isEmpty || articles(exam).contains(where: { $0.kind != nil }) {
          Text("仔细阅读").tag("reading")
          Text("长篇阅读").tag("long")
          Text("选词填空").tag("cloze")
          Text("翻译").tag("translation")
        }
      }
      ScrollView {
        VStack(spacing: 8) {
          ForEach(articles(exam).filter { category == "all" || $0.category == category }) { item in
            Button {
              tab = 0
              choose(item, exam)
              choosing = false
            } label: {
              Text(item.title).fontWeight(.medium).lineLimit(2)
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
                item.id == a.id ? Color.sixBlue.opacity(0.13) : .clear,
                in: RoundedRectangle(cornerRadius: 14)
              ).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }
      }.scrollIndicators(.never)
      if let p = book.resume, book.article(p.articleId).id == p.articleId {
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
  private func readerCard(_ n: Note) -> some View {
    card(n, false) {
      highlight(n)
      locateEvent = highlightEvent
    }.id(n.id)
    .onHover { over in
      guard studying else { return }
      if over { hovered = n.id }
      else if hovered == n.id { hovered = "" }
    }
    .onDisappear { if hovered == n.id { hovered = "" } }
    .transition(reduceMotion ? .identity : .opacity.animation(Motion.Fade.local.animation))
  }

  var reader: some View {
    let notes = self.notes
    let inline = notes.filter { $0.type != "paragraph" }
    return VStack(spacing: 16) {
      HStack(spacing: 12) {
        if reviewPlace != nil {
          Button {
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
          category = "all"
          choosing.toggle()
        } label: {
          VStack(alignment: .leading, spacing: 4) {
            Text(exam == a.exams[0] ? a.source : label(exam)).font(.caption).lineLimit(1)
            HStack(spacing: 6) {
              Text(a.title).font(.system(size: 17, weight: .medium)).foregroundStyle(Color.primary).lineLimit(1)
              Image(systemName: "chevron.down").font(.caption2)
                .rotationEffect(.degrees(choosing ? 180 : 0))
                .animation(reduceMotion ? nil : Motion.rebound, value: choosing)
            }
          }.contentFade(on: a.id)
        }
        .buttonStyle(ReadingButtonStyle())
        .help("选择试卷和文章")
        .accessibilityHint("打开试卷与文章列表")
        .popover(isPresented: $choosing, arrowEdge: .bottom) {
          sidebar.frame(width: 250, height: 470)
            .foregroundStyle(.primary).font(.body).controlSize(.regular)
        }
        Spacer()
        if a.kind == "cloze" {
          Label("下划线为原题答案", systemImage: "underline").font(.caption).fixedSize()
        }
        if a.kind == "translation" {
          Text("英文参考译文").font(.caption).fixedSize()
        }
      }.font(.callout).foregroundStyle(.secondary).controlSize(.small)
      .readerChrome(scrolling: scrolling)
      GeometryReader { area in
        ScrollViewReader { proxy in
          ScrollView {
            VStack(alignment: .leading, spacing: 12) {
              if let chinese = a.chinese {
                DisclosureGroup("中文原文", isExpanded: $showChinese) {
                  Text(verbatim: chinese).font(.system(size: min(22, max(15, pref.size * 0.75))))
                    .lineSpacing(6).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
                }.padding(.horizontal, Paragraph.gutter)
              }
              Paragraph(
                answerRanges: a.answerRanges(index), locateEvent: locateEvent, text: a.paragraphs[index], pref: pref, notes: notes, active: hovered.isEmpty ? active : hovered,
                preview: studying, hovering: !hovered.isEmpty,
                selecting: picked != nil && editing == nil,
                highlightEvent: highlightEvent, highlightFading: highlightFading,
                openNote: openNote,
                annotate: { range in
                  editing = selection(a, index, range)
                }
              ) {
                range in
                picked = selection(a, index, range)
                if range.length == 0 && !studying {
                  let hits = notes.filter {
                    $0.type != "paragraph" && NSLocationInRange(range.location, $0.range!)
                  }
                  if let hit = hits.first(where: { $0.id != active }) ?? hits.first {
                    highlight(hit)
                    DispatchQueue.main.async {
                      guard active == hit.id else { return }
                      withAnimation(reduceMotion ? nil : Motion.locate) { proxy.scrollTo(hit.id) }
                    }
                  } else {
                    dismissHighlight()
                  }
                } else {
                  dismissHighlight()
                }
              }
              .frame(width: max(1, area.size.width))
              .padding(.bottom, 14).id("passage")
              HStack(spacing: 10) {
                if !notes.isEmpty {
                  Label("批注 · \(notes.count)", systemImage: "square.grid.2x2")
                }
                Spacer(minLength: 4)
                Button {
                  editing = Note(
                    articleId: a.id, index: index, type: "paragraph", start: nil, end: nil,
                    quote: nil)
                } label: {
                  Label("段落批注", systemImage: "plus").fixedSize()
                }
                if let n = picked {
                  Divider().frame(height: 13)
                  Text(n.quote ?? "").lineLimit(1)
                  Button("添加" + n.kindLabel + "批注") { editing = n }.foregroundStyle(
                    Color.sixBlue
                  ).fixedSize()
                }
              }.font(.callout).buttonStyle(ReadingButtonStyle()).foregroundStyle(.secondary)
                .padding(.horizontal, Paragraph.gutter)
              if !notes.isEmpty {
                VStack(spacing: 12) {
                  ForEach(notes.filter { $0.type == "paragraph" }) { readerCard($0) }
                  if !inline.isEmpty {
                    NoteGrid { ForEach(inline) { readerCard($0) } }
                  }
                }
                .transition(reduceMotion ? .identity : .opacity.animation(Motion.Fade.local.animation))
                .padding(.horizontal, Paragraph.gutter)
              }
            }
            .frame(width: max(1, area.size.width), alignment: .leading)
            .animation(reduceMotion || !studying ? nil : Motion.layout, value: notes.map(\.id))
            .padding(.top, 18).padding(.bottom, 20)
            .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .topLeading)
            .background { highlightDismissArea }
          }.scrollIndicators(.never)
        }
      }.id("\(a.id)-\(index)-\(studying)")
      .contentFade(on: paragraphChange.pulse)
      readingFooter.readerChrome(scrolling: scrolling)
    }.frame(maxWidth: min(900, max(620, pref.size * 34))).padding(.horizontal, 36).padding(.vertical, 24)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background { highlightDismissArea }
      .background {
        if studying {
          ReadingGestures(turn: { step in
            if !choosing, let p = neighbor(step) { go(p) }
          }, scrolling: $scrolling)
          fontKeys
        }
      }
      .dropDestination(for: URL.self) { urls, _ in dropText(urls) }
  }
}
