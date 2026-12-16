import SwiftUI

struct ShortcutHelp: View {
  @Environment(\.dismiss) var dismiss
  private let groups = [
    ("导航", [("精读 / 复习 / 设置", "⌘1 / ⌘2 / ⌘3"), ("导入文章", "⌘I")]),
    ("精读", [("上一段 / 下一段", "← / →"), ("放大 / 缩小字号", "⌘+ 或 ⌘= / ⌘−"),
            ("恢复默认字号", "⌘0"), ("选中文字后添加批注", "回车"), ("撤销删除批注", "⌘Z")]),
    ("批注与导入", [("保存批注", "回车"), ("批注内换行", "⌘回车"),
                  ("确认导入（正文输入框外）", "回车"), ("关闭或取消，精读批注保留草稿", "Esc")]),
    ("复习中", [("上一段或上一条 / 下一段或下一条", "← / →"),
              ("原文模式下切换蓝框选中的批注", "↑ / ↓"),
              ("显示或隐藏本段全部批注或当前卡片答案", "空格"),
              ("切换当前批注的星标", "S"), ("直接取消当前星标", "⇧S"),
              ("退出本次复习", "Esc")])
  ]
  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Label("快捷键说明", systemImage: "keyboard").font(.title2.bold())
        Spacer()
        Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      ScrollView {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
          GridRow {
            Text("操作").frame(maxWidth: .infinity, alignment: .leading)
            Text("快捷键").gridColumnAlignment(.trailing)
          }.foregroundStyle(.secondary)
          ForEach(groups, id: \.0) { group in
            Text(group.0).font(.headline).foregroundStyle(Color.sixBlue)
              .gridCellColumns(2).frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            ForEach(group.1, id: \.0) { row in
              GridRow {
                Text(row.0)
                Text(row.1).font(.system(.body, design: .rounded).weight(.medium))
                  .padding(.horizontal, 8).padding(.vertical, 3)
                  .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
              }
            }
          }
        }.padding(.trailing, 12)
      }
      Text("⌘ Command　　⇧ Shift").font(.caption).foregroundStyle(.secondary)
    }.padding(22).frame(width: 560, height: 510)
  }
}
