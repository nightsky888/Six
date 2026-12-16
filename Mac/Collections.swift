import SwiftUI

private struct ShelfTile<Actions: View>: View {
  let group: ReviewSet
  let open: () -> Void
  @ViewBuilder let actions: () -> Actions
  @State private var over = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    Button(action: open) {
      VStack(alignment: .leading, spacing: 8) {
        Text(group.name).font(.system(size: 17,weight: .medium)).lineLimit(2)
        Text("\(group.ids.count) 条").foregroundStyle(.secondary)
      }.padding(18).frame(maxWidth: .infinity, minHeight: 114, alignment: .bottomLeading)
        .background(Color.primary.opacity(over ? 0.07 : 0.035), in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
    }.buttonStyle(.plain)
      .overlay(alignment: .topTrailing) {
        Menu(content: actions) { Image(systemName: "ellipsis").frame(width: 24,height: 22) }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(7)
          .accessibilityLabel("复习集操作").opacity(over ? 1 : 0).allowsHitTesting(over)
      }
      .onHover { over = $0 }.animation(reduced ? nil : Motion.micro, value: over)
      .contextMenu(menuItems: actions)
  }
}

extension Home {
  @ViewBuilder var review: some View {
    ZStack {
      switch route {
      case .home: shelf
      case .library: library(nil)
      case .adding(let id): library(book.sets.first { $0.id == id })
      case .collection(let id):
        if let group = book.sets.first(where: { $0.id == id }) { collection(group) }
        else { shelf }
      }
    }.frame(maxWidth: 840, maxHeight: .infinity, alignment: .topLeading)
      .padding(.horizontal, 34).padding(.vertical, 28)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentFade(on: route)
  }

  @ViewBuilder private func setActions(_ group: ReviewSet) -> some View {
    Button("重命名…") { naming = SetDraft(original: group) }
    Button("导出 PDF…") { exportPDF(book.members(of: group)) }.disabled(group.ids.isEmpty)
    Divider()
    Button("删除复习集…", role: .destructive) { removingSet = group }
  }

  private var shelf: some View {
    VStack(alignment: .leading, spacing: 24) {
      HStack {
        Text("复习").font(.largeTitle.bold())
        Spacer()
        Button { naming = SetDraft() } label: { Label("新建", systemImage: "plus") }.readingAction()
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          Button { navigate(.library) } label: {
            HStack(spacing: 10) {
              Image(systemName: "text.alignleft").foregroundStyle(Color.sixBlue)
              Text("全部批注").font(.title3.weight(.medium))
              Spacer()
              Text("\(book.notes.count)").monospacedDigit().foregroundStyle(.secondary)
              Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }.padding(.vertical, 8).contentShape(Rectangle())
          }.buttonStyle(.plain)
          Divider()
          Text("我的复习集").font(.headline).foregroundStyle(.secondary).padding(.top, 10)
          if book.sets.isEmpty {
            VStack(spacing: 14) {
              Text("把想一起复习的批注放在这里。").foregroundStyle(.secondary)
              Button("从全部批注中挑选") { navigate(.library); multi = true }
                .readingAction().disabled(book.notes.isEmpty)
            }.frame(maxWidth: .infinity).padding(.top, 60)
          }
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 15)], spacing: 15) {
            ForEach(book.sets) { group in
              ShelfTile(group: group, open: { navigate(.collection(group.id)) }) { setActions(group) }
                .draggable("six-set:" + group.id)
                .dropDestination(for: String.self) { values, _ in
                  var all = book.sets
                  guard let from = all.firstIndex(where: { "six-set:" + $0.id == values.first }),
                        let to = all.firstIndex(of: group), from != to else { return false }
                  let moved = all.remove(at: from)
                  all.insert(moved, at: to)
                  change { $0.collections = all }
                  return true
                }
            }
          }
        }.padding(.horizontal, 3)
      }
    }
  }

  private func back(_ name: String, to destination: ReviewRoute) -> some View {
    Button { navigate(destination) } label: { Label(name, systemImage: "chevron.left").lineLimit(1) }
      .buttonStyle(ReadingButtonStyle()).foregroundStyle(.secondary)
  }

  private func collection(_ group: ReviewSet) -> some View {
    let notes = book.members(of: group)
    return VStack(alignment: .leading, spacing: 16) {
      HStack {
        back("复习", to: .home)
        Spacer()
        Menu { setActions(group) } label: { Image(systemName: "ellipsis.circle") }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("复习集操作")
      }
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        Text(group.name).font(.largeTitle.bold()).lineLimit(2)
        Text("\(notes.count) 条批注").foregroundStyle(.secondary).fixedSize()
      }
      HStack(spacing: 14) {
        play(notes)
        Button { navigate(.adding(group.id)); multi = true } label: {
          Label("添加批注", systemImage: "plus")
        }.buttonStyle(ReadingButtonStyle())
      }
      Divider()
      if notes.isEmpty {
        Text("还没有批注").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 50)
      }
      rows(notes, in: group)
    }
  }

  private func library(_ target: ReviewSet?) -> some View {
    let matches = filters.matches(book)
    let included = Set(target?.ids ?? [])
    let ids = matches.map(\.id).filter { !included.contains($0) }
    let selected = multi ? book.originalOrder(book.notes.filter { checked.contains($0.id) }) : []
    let all = Set(ids).isSubset(of: checked)
    return VStack(alignment: .leading, spacing: 15) {
      HStack {
        back(target?.name ?? "复习", to: target.map { .collection($0.id) } ?? .home)
        Spacer()
        if multi {
          Button(all ? "取消全选" : "全选") {
            if all { checked.subtract(ids) } else { checked.formUnion(ids) }
          }.disabled(ids.isEmpty)
        }
        if target == nil {
          Button(multi ? "取消" : "选择") { checked = []; multi.toggle() }
          Menu {
            Button("直接复习当前结果") { start(matches) }
            Button("将筛选结果新建为复习集…") { naming = SetDraft(ids: ids) }
            Button("导出 PDF…") { exportPDF(matches) }
          } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().disabled(matches.isEmpty).accessibilityLabel("批注操作")
        }
      }
      HStack(alignment: .firstTextBaseline) {
        Text(target == nil ? "全部批注" : "添加批注").font(.largeTitle.bold())
        Text("\(matches.count)").foregroundStyle(.secondary)
      }
      HStack(spacing: 10) {
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          TextField("搜索原文、批注或来源", text: $filters.query).textFieldStyle(.plain)
          if !filters.query.isEmpty {
            Button { filters.query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
          }
        }.padding(9).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
        Button { showFilters.toggle() } label: {
          Label(filters.active ? "已筛选" : "筛选", systemImage: "line.3.horizontal.decrease.circle")
        }.foregroundStyle(filters.active ? Color.sixBlue : Color.primary)
          .popover(isPresented: $showFilters) { FilterPanel(filter: $filters, book: book) }
      }
      if matches.isEmpty {
        Text(book.notes.isEmpty ? "在精读中选中文字，添加第一条批注。" : "没有符合条件的批注")
          .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 40)
      }
      rows(matches, in: nil, included: included)
      if multi {
        Divider()
        HStack(spacing: 16) {
          Text("已选 \(selected.count) 条").foregroundStyle(.secondary)
          Spacer()
          if let target {
            Button("添加到复习集") { add(selected.map(\.id), to: target) }.readingAction(primary: true)
          } else {
            Menu("加入复习集") { destinations(selected.map(\.id)) }.fixedSize()
            play(selected, caption: "直接复习")
          }
        }.disabled(selected.isEmpty)
      }
    }
  }

  @ViewBuilder private func rowActions(_ n: Note, _ group: ReviewSet?) -> some View {
    noteMenu(n)
    Button("查看原文") {
      let item = book.article(n.articleId)
      clear()
      reviewPlace = Place(articleId: item.id, index: n.index, exam: item.exams[0])
      tab = 0
      highlight(n)
    }
    Button("编辑批注") { editing = n }
    Divider()
    if let group {
      Button("从此复习集移除") { change { b in b.editSet(group.id) { $0.ids.removeAll { $0 == n.id } } } }
    } else {
      Button("删除批注…", role: .destructive) { deleting = n }
    }
  }

  private func rows(_ notes: [Note], in group: ReviewSet?, included: Set<String> = []) -> some View {
    ScrollView {
      LazyVStack(spacing: 0) {
        ForEach(notes) { n in
          HStack(spacing: 12) {
            Button {
              if multi {
                if !checked.insert(n.id).inserted { checked.remove(n.id) }
              } else { openNote(n) }
            } label: {
              HStack(spacing: 12) {
                if multi {
                  Image(systemName: included.contains(n.id) || checked.contains(n.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(included.contains(n.id) ? Color.secondary : Color.sixBlue)
                }
                VStack(alignment: .leading, spacing: 6) {
                  Text(n.quote ?? book.article(n.articleId).paragraphs[n.index])
                    .font(.custom("Georgia",size: 18)).lineLimit(2)
                  Text(n.body).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                if book.stars.contains(n.id) { Image(systemName: "star.fill").foregroundStyle(.orange) }
                Text(included.contains(n.id) ? "已添加" : n.kindLabel).font(.callout).foregroundStyle(.secondary)
              }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 15).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(included.contains(n.id))
            if !multi {
              Menu { rowActions(n, group) } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("批注操作")
            }
          }.contextMenu { if !multi { rowActions(n, group) } }
            .draggable(group.map { "six-note:" + $0.id + ":" + n.id } ?? (n.quote ?? n.body))
            .dropDestination(for: String.self) { values, _ in
              guard let group, let from = group.ids.firstIndex(where: { "six-note:" + group.id + ":" + $0 == values.first }),
                    let to = group.ids.firstIndex(of: n.id), from != to else { return false }
              change { b in b.editSet(group.id) { set in
                let id = set.ids.remove(at: from)
                set.ids.insert(id, at: to)
              } }
              return true
            }
          Divider()
        }
      }.padding(.horizontal, 3)
    }
  }
}
