import SwiftUI
struct StarControl: View {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var celebrated = false
  let on: Bool
  let update: (Bool) -> Void
  var body: some View {
    let disabled = reduced
    return Button { update(!on) } label: {
      Image(systemName: on ? "star.fill" : "star")
        .font(.system(size: 16)).foregroundStyle(on ? Color.orange : Color.secondary)
        .contentTransition(.opacity)
        .animation(reduced ? nil : Motion.micro, value: on)
        .keyframeAnimator(initialValue: CGFloat(1), trigger: on) { icon, scale in
          icon.scaleEffect(disabled ? 1 : scale)
        } keyframes: { _ in
          CubicKeyframe(on ? 1.16 : 0.95, duration: 0.09)
          CubicKeyframe(1, duration: on ? 0.16 : 0.10)
        }
        .overlay {
          if on && !disabled && celebrated { StarRays().transition(.identity) }
        }
        .onChange(of: on) { celebrated = $1 }
        .frame(width: 28, height: 28).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(on ? "取消星标" : "添加星标")
      .help(on ? "取消星标" : "添加星标")
  }
}

enum ReviewRoute: Equatable {
  case home, library, collection(String), adding(String)
}
struct SetDraft: Identifiable {
  let id = UUID()
  var original: ReviewSet?
  var ids: [String] = []
}

struct SetNameSheet: View {
  @Environment(\.dismiss) private var dismiss
  let draft: SetDraft
  let save: (SetDraft, String) -> Bool
  @State private var name = ""
  @State private var failed = false
  @FocusState private var focused: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(draft.original == nil ? "新建复习集" : "重命名复习集").font(.title2.bold())
      TextField("复习集名称", text: $name).focused($focused)
      if failed { Text("无法保存，请检查本地文件。").foregroundStyle(.red) }
      HStack {
        if !draft.ids.isEmpty { Text("包含 \(draft.ids.count) 条批注").foregroundStyle(.secondary) }
        Spacer()
        Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        Button(draft.original == nil ? "创建" : "保存") {
          if save(draft, title) { dismiss() } else { failed = true }
        }.keyboardShortcut(.defaultAction).disabled(title.isEmpty)
      }
    }.padding(24).frame(width: 390)
      .onAppear { name = draft.original?.name ?? ""; focused = true }
  }
}

struct FilterPanel: View {
  @Binding var filter: NoteFilters
  let book: Book
  @Environment(\.dismiss) private var dismiss
  @State private var expanded = ""
  private func options(_ name: String, _ ids: [String], _ selected: Binding<Set<String>>,
                       title: @escaping (String) -> String) -> some View {
    let values = ids.filter { selected.wrappedValue.contains($0) }
    return DisclosureGroup(isExpanded: Binding(get: { expanded == name }, set: { expanded = $0 ? name : "" })) {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 7) {
          Button("不限") { selected.wrappedValue = [] }.buttonStyle(.plain).foregroundStyle(Color.sixBlue)
          ForEach(ids, id: \.self) { id in
            Toggle(title(id), isOn: Binding(get: { selected.wrappedValue.contains(id) }, set: { on in
              if on { selected.wrappedValue.insert(id) } else { selected.wrappedValue.remove(id) }
            })).lineLimit(2)
          }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
      }.frame(height: 116)
    } label: {
      HStack {
        Text(name).fixedSize()
        Spacer()
        Text(values.isEmpty ? "不限" : values.count == 1 ? title(values[0]) : "已选 \(values.count) 项")
          .foregroundStyle(.secondary).lineLimit(1)
      }
    }
  }
  var body: some View {
    let annotated = Set(book.notes.map(\.articleId))
    let items = book.articles.filter { annotated.contains($0.id) }
    let papers = Set(items.flatMap(\.exams)).filter { !$0.isEmpty }.sorted(by: >)
    let available = papers.filter { filter.years.isEmpty || filter.years.contains(String($0.prefix(4))) }
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("筛选批注").font(.headline)
        Spacer()
        Button("重置") { let q = filter.query; filter = NoteFilters(); filter.query = q }.buttonStyle(.plain)
      }
      options("类型", ["word","phrase","sentence","paragraph"], $filter.types) { kinds[$0] ?? "句子" }
      options("年份", Set(papers.map { String($0.prefix(4)) }).sorted(by: >), $filter.years) { $0 }
        .onChange(of: filter.years) { filter.exams.formIntersection(available) }
      options("试卷", available, $filter.exams, title: label)
      options("文章", items.map(\.id), $filter.articles) { id in
        let a = book.article(id)
        return a.source + " · " + a.title
      }
      Picker("添加时间", selection: $filter.period) {
        Text("不限").tag(0); Text("今天").tag(1); Text("最近七天").tag(2); Text("自定义").tag(3)
      }
      if filter.period == 3 {
        DatePicker("从", selection: $filter.start, in: ...filter.end, displayedComponents: .date)
        DatePicker("至", selection: $filter.end, in: filter.start..., displayedComponents: .date)
      }
      Toggle("仅星标", isOn: $filter.starsOnly)
      Divider()
      Picker("排序", selection: $filter.sorting) {
        Text("最近添加").tag(0); Text("最近更新").tag(1); Text("原文顺序").tag(2)
      }
      HStack {
        Text("\(filter.matches(book).count) 条批注").foregroundStyle(.secondary)
        Spacer()
        Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
      }
    }.padding(18).frame(width: 300)
  }
}

extension Home {
  func navigate(_ destination: ReviewRoute) {
    route = destination
    multi = false
    checked = []
    filters = NoteFilters()
    showFilters = false
  }
  func setStar(_ id: String, _ on: Bool) {
    if book.stars.contains(id) != on { change { $0.setStar(id, on) } }
  }
  func saveSet(_ draft: SetDraft, _ title: String) -> Bool {
    var group = draft.original ?? ReviewSet(name: title)
    group.name = title
    group.add(draft.ids)
    group.updated = now
    change { b in
      var all = b.sets
      if let i = all.firstIndex(where: { $0.id == group.id }) { all[i] = group }
      else { all.append(group) }
      b.collections = all
    }
    guard book.sets.contains(group) else { return false }
    if tab == 1 && draft.original == nil { navigate(.collection(group.id)) }
    return true
  }
  func add(_ ids: [String], to group: ReviewSet) {
    change { b in b.editSet(group.id) { $0.add(ids) } }
    if tab == 1, let saved = book.sets.first(where: { $0.id == group.id }),
       Set(ids).isSubset(of: saved.ids) { navigate(.collection(group.id)) }
  }
  @ViewBuilder func destinations(_ ids: [String]) -> some View {
    ForEach(book.sets) { group in
      let included = Set(ids).isSubset(of: group.ids)
      Button { add(ids, to: group) } label: {
        if included { Label(group.name, systemImage: "checkmark") } else { Text(group.name) }
      }.disabled(included)
    }
    if !book.sets.isEmpty { Divider() }
    Button("新建复习集…") { naming = SetDraft(ids: ids) }
  }
  @ViewBuilder func noteMenu(_ note: Note) -> some View {
    let on = book.stars.contains(note.id)
    Button(on ? "取消星标" : "添加星标") { setStar(note.id, !on) }
    Menu("加入复习集") { destinations([note.id]) }
  }
  func start(_ notes: [Note]) {
    guard !notes.isEmpty else { return }
    round = PracticeRound(notes: notes, mode: book.reviewMode ?? .card, random: book.shuffled ?? false)
  }
  func play(_ notes: [Note], caption: String = "开始复习") -> some View {
    Menu(caption) {
      Picker("复习方式", selection: Binding(get: { book.reviewMode ?? .card }, set: { mode in
        change { $0.reviewMode = mode }
      })) {
        Text("卡片").tag(PracticeMode.card)
        Text("原文").tag(PracticeMode.passage)
      }.pickerStyle(.inline)
      Divider()
      Picker("复习顺序", selection: Binding(get: { book.shuffled ?? false }, set: { flag in
        change { $0.shuffled = flag }
      })) {
        Text("顺序").tag(false); Text("随机").tag(true)
      }.pickerStyle(.inline)
    } primaryAction: {
      start(notes)
    }
    .fixedSize()
    .disabled(notes.isEmpty)
    .help("点击文字开始复习，点击箭头选择复习方式与顺序")
  }
}
