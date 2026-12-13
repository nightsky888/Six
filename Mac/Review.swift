import SwiftUI

extension Home {
  func card(_ n: Note, _ list: Bool, locate: (() -> Void)? = nil) -> some View {
    let item = book.article(n.articleId)
    let hidden = !list && paper != nil && !shown.contains(n.id)
    let reveal: (() -> Void)? = !list && paper != nil ? {
      if hidden { shown.insert(n.id) } else { shown.remove(n.id) }
    } : nil
    let openArticle = {
      tab = 0
      go(Place(articleId: item.id, index: n.index, exam: item.exams[0]), track: false)
      active = n.id
    }
    return NoteCard(
      quote: n.quote ?? (list ? item.paragraphs[n.index] : nil),
      comment: hidden ? nil : n.body,
      source: list ? item.source + " · " + item.title + " · 第 \(n.index+1) 段" : nil,
      locate: locate ?? openArticle, reveal: reveal,
      expand: { viewing = n }
    ) {
      if list { Button("回到原文", action: openArticle) }
      if let reveal { Button(hidden ? "显示批注" : "隐藏批注", action: reveal) }
      Button("编辑") { editing = n }
      Divider()
      Button("删除", role: .destructive) { deleting = n }
    }
  }
  var filtered: [Note] {
    let terms = query.lowercased().split(whereSeparator: { $0.isWhitespace })
    return book.notes.filter { n in
      guard type.isEmpty || n.type == type, source.isEmpty || source == n.articleId
      else { return false }
      let item = book.article(n.articleId)
      let s =
        ([n.body, n.quote ?? item.paragraphs[n.index], item.title, item.source]
        + item.exams.map(label)).joined(separator: " ").lowercased()
      return terms.allSatisfy { s.contains($0) }
    }.sorted { $0.updated > $1.updated }
  }
  var review: some View {
    let papers = Set(book.notes.flatMap { book.article($0.articleId).exams }).filter { !$0.isEmpty }
      .sorted(by: >)
    let matches = filtered
    let shouldReduceMotion = reduceMotion
    let selected = matches.first { $0.id == reviewSelection } ?? matches.first
    let hasFilters = !query.isEmpty || !type.isEmpty || !source.isEmpty
    let annotatedArticles = Set(book.notes.map(\.articleId))
    return VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 13) {
        HStack(alignment: .center, spacing: 12) {
          VStack(alignment: .leading, spacing: 4) {
            Text("复习").font(.system(size: 27, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Text("查找精读时留下的批注").font(.callout).foregroundStyle(.secondary)
          }
          Spacer()
          Menu {
            Button {
              exportPDF(matches)
            } label: {
              Label("导出 PDF", systemImage: "square.and.arrow.up")
            }.disabled(matches.isEmpty)
            if !papers.isEmpty {
              Menu("按卷复习") {
                ForEach(papers, id: \.self) { e in
                  Button(label(e)) {
                    clear()
                    shown = []
                    all = false
                    paper = stops(e, false).first
                  }
                }
              }
            }
          } label: {
            Label("更多", systemImage: "ellipsis.circle")
          }
          .menuStyle(.borderlessButton).fixedSize()
          .accessibilityLabel("更多复习操作")
          .help("导出当前筛选的批注，或按卷复习")
        }
        HStack(spacing: 10) {
          HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("搜索原文、批注或来源", text: $query)
              .textFieldStyle(.plain)
            if !query.isEmpty {
              Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("清除搜索")
            }
          }
          .padding(.horizontal, 10).frame(minWidth: 140, minHeight: 32)
          .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
          .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.075)))
          ReviewPopup(
            title: "批注类型", selection: $type,
            options: [
              .init("", "全部类型"), .init("word", "单词"),
              .init("phrase", "短语和句子"), .init("paragraph", "段落"),
            ]
          ).frame(width: 108, height: 27)
          ReviewPopup(
            title: "文章来源", selection: $source,
            options: [.init("", "全部文章")] + book.articles
              .filter { annotatedArticles.contains($0.id) }
              .map { .init($0.id, $0.source + " · " + $0.title) }
          ).frame(minWidth: 120, idealWidth: 175, maxWidth: 220)
            .frame(height: 27)
        }.labelsHidden()
      }.padding(.horizontal, 26).padding(.top, 22).padding(.bottom, 16)
      Divider()
      if let selected {
        GeometryReader { area in
          HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
              Text("\(matches.count) 条批注").font(.caption.weight(.medium))
                .monospacedDigit().foregroundStyle(.secondary)
                .padding(.horizontal, 16).padding(.vertical, 11)
              ScrollViewReader { proxy in
                ScrollView {
                  LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(matches) { n in reviewRow(n, selected: n.id == selected.id) }
                  }.padding(.horizontal, 8).padding(.bottom, 12)
                }.accessibilityLabel("批注列表")
                  .onAppear {
                    if !reviewSelection.isEmpty, selected.id == reviewSelection {
                      proxy.scrollTo(selected.id, anchor: .center)
                    }
                  }
              }
            }.frame(width: min(300, max(190, area.size.width * 0.34)))
              .frame(maxHeight: .infinity, alignment: .topLeading)
              .background(Color.primary.opacity(0.022))
            Divider()
            reviewDetail(selected)
              .keyframeAnimator(initialValue: 1.0, trigger: reviewMotion) { detail, opacity in
                detail.opacity(shouldReduceMotion ? 1 : opacity)
              } keyframes: { _ in
                KeyframeTrack(\.self) {
                  MoveKeyframe(0.78)
                  CubicKeyframe(1.0, duration: 0.15)
                }
              }
          }
        }
      } else if book.notes.isEmpty {
        ContentUnavailableView {
          Label("还没有批注", systemImage: "text.bubble")
        } description: {
          Text("在精读里添加批注后，就能在这里找到它。")
        } actions: {
          Button("去精读") { tab = 0; clear() }.readingAction(primary: true)
        }
      } else {
        ContentUnavailableView {
          Label("没有符合条件的批注", systemImage: "magnifyingglass")
        } description: {
          Text("换个关键词，或清除筛选后再看看。")
        } actions: {
          Button("清除筛选") { query = ""; type = ""; source = "" }
            .readingAction().disabled(!hasFilters)
        }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func reviewRow(_ n: Note, selected: Bool) -> some View {
    let item = book.article(n.articleId)
    return Button {
      if !selected, !reduceMotion { reviewMotion &+= 1 }
      reviewSelection = n.id
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 6) {
          Text(n.kindLabel)
            .foregroundStyle(selected ? Color.sixBlue : .secondary)
          Text("·  第 \(n.index + 1) 段").foregroundStyle(.secondary)
          Spacer(minLength: 4)
          if let exam = item.exams.first, !exam.isEmpty {
            Text(String(exam.prefix(4))).monospacedDigit().foregroundStyle(.secondary)
          }
        }.font(.caption)
        Text(n.quote ?? n.body).font(.callout.weight(.semibold)).lineLimit(2)
        Text(item.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
      .padding(.horizontal, 10).padding(.vertical, 9)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background {
        RoundedRectangle(cornerRadius: 7)
          .fill(selected ? Color.sixBlue.opacity(0.12) : .clear)
          .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: selected)
      }
      .contentShape(Rectangle())
    }.buttonStyle(.plain)
      .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func reviewDetail(_ n: Note) -> some View {
    let item = book.article(n.articleId)
    return VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .center, spacing: 12) {
        VStack(alignment: .leading, spacing: 5) {
          Text(item.title).font(.headline).lineLimit(2).accessibilityAddTraits(.isHeader)
          Text(item.source + " · 第 \(n.index + 1) 段")
            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        Spacer(minLength: 0)
        Menu {
          Button("编辑批注") { editing = n }
          Divider()
          Button("删除批注", role: .destructive) { deleting = n }
        } label: {
          Image(systemName: "ellipsis.circle")
        }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("批注操作")
        Button {
          tab = 0
          clear()
          reviewPlace = Place(articleId: item.id, index: n.index, exam: item.exams[0])
          active = n.id
          jumpPulse = n.id
        } label: {
          Label("回到原文", systemImage: "arrow.up.right")
        }.fixedSize().readingAction(primary: true)
      }.padding(.horizontal, 22).padding(.vertical, 14)
      Divider().padding(.horizontal, 22)
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          VStack(alignment: .leading, spacing: 8) {
            Text(n.quote == nil ? "原文段落" : (n.kindLabel + "原文"))
              .font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            Text(n.quote ?? item.paragraphs[n.index])
              .font(.custom("Georgia", size: n.quote == nil ? 19 : 24))
              .lineSpacing(5).textSelection(.enabled)
          }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
          VStack(alignment: .leading, spacing: 8) {
            Text("批注").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            Text(n.body).font(.system(size: 16)).lineSpacing(6).textSelection(.enabled)
          }
        }.frame(maxWidth: 680, alignment: .leading)
          .padding(.horizontal, 22).padding(.vertical, 19)
          .frame(maxWidth: .infinity, alignment: .leading)
      }.id(n.id)
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
  func exportPDF(_ matches: [Note]) {
    guard !matches.isEmpty else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = "Six-批注-\(matches.count)条.pdf"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try ReviewPDF.render(matches, book: book).write(to: url, options: .atomic)
    } catch {
      self.error = "PDF 导出失败，" + error.localizedDescription
    }
  }

  func restore() {
    let p = NSOpenPanel()
    p.allowedContentTypes = [.json]
    guard p.runModal() == .OK, let url = p.url else { return }
    do {
      let b = try Book.read(url)
      var merged = book
      try merged.merge(b)
      commit(merged)
      clear()
      source = ""
      query = ""
      type = ""
    } catch { self.error = "备份格式错误或同编号文章内容冲突，未合并。" }
  }
  func export() {
    let p = NSSavePanel()
    p.allowedContentTypes = [.json]
    p.nameFieldStringValue = "six-reading-" + String(Date().ISO8601Format().prefix(10)) + ".json"
    guard p.runModal() == .OK, let url = p.url else { return }
    do { try JSONEncoder().encode(book).write(to: url, options: .atomic) } catch {
      self.error = error.localizedDescription
    }
  }
  func binding(_ k: WritableKeyPath<Pref, String>) -> Binding<String> {
    Binding(
      get: { pref[keyPath: k] },
      set: { value in
        var next = pref
        next[keyPath: k] = value
        change { $0.preferences = next }
      })
  }
  var settings: some View {
    Form {
      Section("阅读偏好") {
        Picker("主题", selection: binding(\.theme)) {
          Text("浅色").tag("light")
          Text("深色").tag("dark")
          Text("跟随系统").tag("system")
        }
        Picker("正文字号", selection: binding(\.points)) {
          ForEach(Pref.sizes, id: \.self) { size in
            Text("\(size)").tag(String(size))
          }
        }
        Picker("正文行距", selection: binding(\.lineHeight)) {
          Text("紧凑").tag("compact")
          Text("标准").tag("standard")
          Text("宽松").tag("relaxed")
        }
        Button("恢复默认") { change { $0.preferences = Pref() } }
      }
      Section("阅读预览") {
        Text(
          "A short pause gives people time to notice what matters and connect it with what they already know."
        ).font(.custom("Georgia", size: pref.size)).lineSpacing(pref.spacing).padding()
          .textSelection(.enabled)
      }
      Section("本地数据") {
        HStack {
          Button {
            restore()
          } label: {
            Label("恢复备份", systemImage: "square.and.arrow.down")
          }
          Button {
            export()
          } label: {
            Label("导出备份", systemImage: "square.and.arrow.up")
          }
        }
      }
    }.formStyle(.grouped).scrollContentBackground(.hidden).frame(maxWidth: 740)
  }
}

struct NoteGrid<Content: View>: View {
  @ViewBuilder let content: () -> Content

  var body: some View {
    LazyVGrid(
      columns: [GridItem(.adaptive(minimum: 232, maximum: 352), spacing: 12, alignment: .topLeading)],
      alignment: .leading, spacing: 12
    ) { content() }
  }
}

private struct NoteCard<Actions: View>: View {
  let quote: String?
  let comment: String?
  let source: String?
  let locate: () -> Void
  let reveal: (() -> Void)?
  let expand: () -> Void
  @ViewBuilder let actions: () -> Actions

  private var preview: some View {
    VStack(alignment: .leading, spacing: 5) {
      if let quote {
        Text(quote).font(.custom("Georgia-Bold", size: 18))
          .lineLimit(comment == nil ? 2 : 1)
      }
      if let comment {
        Text(comment).font(.system(size: 14)).lineLimit(quote == nil ? 2 : 1)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .fixedSize(horizontal: false, vertical: true)
  }

  private var controls: some View {
    VStack(spacing: 2) {
      Menu {
        actions()
      } label: {
        Image(systemName: "ellipsis").font(.body.weight(.semibold))
          .frame(width: 24, height: 22).contentShape(Rectangle())
      }
      .menuStyle(.borderlessButton).menuIndicator(.hidden)
      .fixedSize().accessibilityLabel("批注操作").help("批注操作")

      if let reveal {
        let title = comment == nil ? "显示批注" : "隐藏批注"
        Button(action: reveal) {
          Image(systemName: comment == nil ? "eye" : "eye.slash")
            .frame(width: 24, height: 22).contentShape(Rectangle())
        }.accessibilityLabel(title).help(title)
      }
    }
    .buttonStyle(.plain).foregroundStyle(.secondary).font(.callout)
    .frame(width: 26)
  }

  var body: some View {
    HStack(alignment: .top, spacing: 6) {
      VStack(alignment: .leading, spacing: 5) {
        Group {
          if quote == nil && comment == nil {
            Text("段落批注").foregroundStyle(.secondary)
          } else {
            preview
          }
        }
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        if let source {
          Text(source).font(.caption).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle)
        }
      }
      .allowsHitTesting(false)
      controls
    }
    .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 10)
    .background {
      Color.clear.contentShape(Rectangle())
        .gesture(
          TapGesture(count: 2).exclusively(before: TapGesture())
            .onEnded { tap in
              switch tap {
              case .first: expand()
              case .second: locate()
              }
            }
        )
        .accessibilityElement()
        .accessibilityLabel(source == nil ? "定位到原文" : "回到原文")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { locate() }
        .accessibilityAction(named: "展开批注") { expand() }
        .help("双击查看完整批注")
    }
    .background(Color.primary.opacity(0.032), in: RoundedRectangle(cornerRadius: 9))
    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.secondary.opacity(0.15))
      .allowsHitTesting(false))
    .contextMenu { actions() }
  }
}
