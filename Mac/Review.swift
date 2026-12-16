import SwiftUI

extension Home {
  func card(_ n: Note, _ list: Bool, locate: (() -> Void)? = nil) -> some View {
    let item = book.article(n.articleId)
    let openArticle = {
      tab = 0
      go(Place(articleId: item.id, index: n.index, exam: item.exams[0]), track: false)
      highlight(n)
    }
    return NoteCard(
      quote: n.quote ?? (list ? item.paragraphs[n.index] : nil),
      comment: n.body,
      source: list ? item.source + " · " + item.title + " · 第 \(n.index+1) 段" : nil,
      locate: studying && !list ? nil : (locate ?? openArticle),
      expand: { openNote(n) }
    ) {
      if list { Button("回到原文", action: openArticle) }
      noteMenu(n)
      Button("编辑") { editing = n }
      Divider()
      Button("删除", role: .destructive) { deleting = n }
    }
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
      navigate(.home)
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
  func binding<Value>(_ k: WritableKeyPath<Pref, Value>) -> Binding<Value> {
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
      Section("操作指南") {
        Button { shortcutHelp = true } label: {
          Label("快捷键说明", systemImage: "keyboard")
        }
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
  let locate: (() -> Void)?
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
      Group {
        if let locate {
          Color.clear.contentShape(Rectangle())
            .gesture(TapGesture(count: 2).exclusively(before: TapGesture()).onEnded { tap in
              switch tap {
              case .first: expand()
              case .second: locate()
              }
            })
        } else {
          Color.clear.contentShape(Rectangle()).onTapGesture(perform: expand)
        }
      }
        .accessibilityElement()
        .accessibilityLabel(locate == nil ? "查看完整批注" : (source == nil ? "定位到原文" : "回到原文"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { (locate ?? expand)() }
        .accessibilityActions {
          if locate != nil { Button("展开批注", action: expand) }
        }
        .help(locate == nil ? "单击查看完整批注" : "双击查看完整批注")
    }
    .background(Color.primary.opacity(0.032), in: RoundedRectangle(cornerRadius: 9))
    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.secondary.opacity(0.15))
      .allowsHitTesting(false))
    .contextMenu { actions() }
  }
}
