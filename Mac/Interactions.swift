import SwiftUI

// Observe only trackpad events inside this reader. Leave vertical scrolling to NSScrollView.
struct ReadingGestures: NSViewRepresentable {
  var turn: (Int) -> Void
  @Binding var scrolling: Bool
  func makeNSView(context: Context) -> Observer { Observer() }
  func updateNSView(_ v: Observer, context: Context) {
    v.turn = turn
    if !scrolling { v.cancelScroll() }
    v.scrolling = { if scrolling != $0 { scrolling = $0 } }
  }
  final class Observer: NSView {
    var turn: ((Int) -> Void)?
    var scrolling: ((Bool) -> Void)?
    private var scrollEnd: Task<Void, Never>?
    private var monitor: Any?
    private var swipe = Swipe()
    private var lastScroll = ContinuousClock.now
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewWillMove(toWindow window: NSWindow?) {
      if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
      scrollEnd?.cancel()
      scrollEnd = nil
      super.viewWillMove(toWindow: window)
      guard window != nil else { return }
      monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .keyDown]) { [weak self] e in
        guard let self, let window = self.window, e.window === window, window.attachedSheet == nil else { return e }
        if e.type == .keyDown {
          self.cancelScroll()
          self.scrolling?(false)
          return e
        }
        guard self.visibleRect.contains(self.convert(e.locationInWindow, from: nil)),
              e.modifierFlags.intersection([.command,.option,.shift,.control]).isEmpty else { return e }
        if abs(e.scrollingDeltaY) > abs(e.scrollingDeltaX) {
          self.trackScroll()
        }
        guard e.hasPreciseScrollingDeltas, e.momentumPhase.isEmpty else { return e }
        if e.phase.contains(.began) { self.swipe = Swipe(active: true) }
        if e.phase.contains(.cancelled) { self.swipe = Swipe() }
        if let step = self.swipe.move(x: e.scrollingDeltaX, y: e.scrollingDeltaY) {
          self.turn?(step)
        }
        if e.phase.contains(.ended) { self.swipe = Swipe() }
        return e
      }
    }
    func cancelScroll() {
      scrollEnd?.cancel()
      scrollEnd = nil
    }
    private func trackScroll() {
      lastScroll = .now
      guard scrollEnd == nil else { return }
      scrolling?(true)
      scrollEnd = Task { @MainActor [weak self] in
        while let last = self?.lastScroll {
          let deadline = last.advanced(by: .milliseconds(Motion.scrollWaitMS))
          do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
          guard !Task.isCancelled else { return }
          if self?.lastScroll == last {
            self?.scrollEnd = nil
            self?.scrolling?(false)
            return
          }
        }
      }
    }
  }
}

struct ReadingButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    HoverLabel(label: configuration.label, pressed: configuration.isPressed)
  }
  private struct HoverLabel: View {
    let label: ButtonStyleConfiguration.Label
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var over = false
    var body: some View {
      label.padding(.horizontal, 6).padding(.vertical, 4)
        .background(Color.primary.opacity(pressed ? 0.13 : over ? 0.07 : 0),
                    in: RoundedRectangle(cornerRadius: 6))
        .animation(reduced || pressed ? nil : Motion.micro, value: over)
        .contentShape(Rectangle()).onHover { over = $0 }
    }
  }
}

extension Home {
  var studying: Bool { tab == 0 && reviewPlace == nil }
  var nextArticle: Article? {
    let items = articles(exam)
    guard let i = items.firstIndex(where: { $0.id == a.id }), items.indices.contains(i+1) else { return nil }
    return items[i+1]
  }
  func removeNote(_ n: Note) {
    let deleted = DeletedNote(n, book: book)
    change { b in
      b.notes.removeAll { $0.id == n.id }
      b.recallRatings?[n.id] = nil
      b.cleanReviewReferences()
    }
    guard !book.notes.contains(where: { $0.id == n.id }) else { return }
    clear()
    guard studying else { return }
    undoHistory.append(deleted)
    undoManager?.registerUndo(withTarget: deleted) { item in restoreNote(item) }
    undoManager?.setActionName("删除批注")
    toast = deleted
  }
  func restoreNote(_ item: DeletedNote) {
    guard !book.notes.contains(where: { $0.id == item.note.id }) else { return }
    change { b in
      item.restore(in: &b)
    }
    undoHistory.removeAll { $0 === item }
    if toast === item { toast = nil }
  }
  @ViewBuilder var undoToast: some View {
    if let toast {
      HStack {
        Text("已删除批注")
        Button("撤销") {
          undoManager?.removeAllActions(withTarget: toast)
          restoreNote(toast)
        }
      }.padding(10).background(.regularMaterial, in: Capsule()).shadow(radius: 3)
        .padding(.bottom, 66)
        .revealOnAppear()
        .task(id: toast.id) {
          try? await Task.sleep(for: .seconds(5))
          if !Task.isCancelled, self.toast === toast { self.toast = nil }
        }
    }
  }
  func dropText(_ urls: [URL]) -> Bool {
    guard studying, !importing, editing == nil, viewing == nil else { return false }
    guard urls.count == 1, let url = urls.first, url.isFileURL,
          ["txt","md","text"].contains(url.pathExtension.lowercased()) else {
      error = "请一次拖入一个 TXT 或 Markdown 文本文件。"
      return false
    }
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    do {
      let info = try url.resourceValues(forKeys: [.isRegularFileKey,.fileSizeKey])
      guard info.isRegularFile == true, let size = info.fileSize, size <= 2_000_000 else {
        error = "请使用 2 MB 以内的普通文本文件。"
        return false
      }
      var encoding = String.Encoding.utf8
      let text = try String(contentsOf: url, usedEncoding: &encoding)
      guard !text.contains("\0"), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        error = "文件没有可导入的正文。"
        return false
      }
      droppedTitle = url.deletingPathExtension().lastPathComponent
      droppedText = text
      importing = true
      return true
    } catch { self.error = error.localizedDescription; return false }
  }
}

extension Home {
  func progressLabel(_ item: Article) -> String {
    let count = book.seen(item).count
    if book.completed?.contains(item.id) == true { return "✓ 已完成" }
    if count == 0 { return "未阅读" }
    return "阅读中 · 浏览 \(count) / \(item.paragraphs.count) 段"
  }
  func resize(_ step: Int) {
    let amount = step == 0 ? 24 : Int(pref.size) + step
    binding(\.points).wrappedValue = String(min(40,max(14,amount)))
  }
  var fontKeys: some View {
    Group {
      Button("放大字号") { resize(1) }.keyboardShortcut("=")
      Button("放大字号") { resize(1) }.keyboardShortcut("+")
      Button("缩小字号") { resize(-1) }.keyboardShortcut("-")
      Button("默认字号") { resize(0) }.keyboardShortcut("0")
    }.frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
  }
  var readingFooter: some View {
    VStack(spacing: 9) {
      if studying && index == a.paragraphs.count - 1 {
        HStack {
          let done = book.completed?.contains(a.id) == true
          Button(done ? "✓ 已完成" : "标记读完") {
            change { b in
              if done { b.completed?.remove(a.id) }
              else { b.completed = (b.completed ?? []).union([a.id]) }
            }
          }.help(done ? "取消完成标记" : "将本篇标记为已完成")
          Button("复习本篇") {
            navigate(.library)
            filters.articles = [a.id]
            sectionForReview()
            start(book.originalOrder(book.notes.filter { $0.articleId == a.id }))
          }.disabled(!book.notes.contains { $0.articleId == a.id })
        }.buttonStyle(ReadingButtonStyle()).font(.callout)
      }
      HStack {
        Button {
          if let p = neighbor(-1) { go(p) }
        } label: {
          Label("上一段", systemImage: "chevron.left")
        }.readingAction().disabled(neighbor(-1) == nil)
          .keyboardShortcut(.leftArrow, modifiers: [])
        Spacer()
        VStack(spacing: 4) {
          Text("第 \(index+1) / \(a.paragraphs.count) 段").monospacedDigit().foregroundStyle(.secondary)
          if studying {
            let seen = book.seen(a)
            let marked = Set(book.notes.filter { $0.articleId == a.id }.map(\.index))
            let dots = LazyHStack(spacing: 5) {
              ForEach(a.paragraphs.indices, id: \.self) { i in
                Circle().fill(i == index ? Color.sixBlue : .secondary.opacity(seen.contains(i) ? 0.8 : 0.22))
                  .animation(reduceMotion ? nil : Motion.micro, value: i == index)
                  .frame(width: 5, height: 5)
                  .overlay { if marked.contains(i) { Circle().stroke(Color.orange).padding(-1.5) } }
              }
            }.padding(2).accessibilityHidden(true)
            if a.paragraphs.count <= 24 {
              dots.fixedSize().frame(height: 10)
            } else {
              ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) { dots }
                  .frame(width: 240, height: 10)
                  .allowsHitTesting(false)
                  .onChange(of: index, initial: true) { _, i in proxy.scrollTo(i, anchor: .center) }
              }.id(a.id)
            }
          }
        }
        Spacer()
        if studying, index == a.paragraphs.count - 1, let nextArticle {
          Button("下一篇 ›") { choose(nextArticle, exam) }.readingAction()
        } else {
          Button {
            if let p = neighbor(1) { go(p) }
          } label: {
            HStack { Text("下一段"); Image(systemName: "chevron.right") }
          }.disabled(neighbor(1) == nil)
            .keyboardShortcut(.rightArrow, modifiers: []).readingAction()
        }
      }
    }
  }
  func sectionForReview() {
    clear()
    tab = 1
  }
}
