import AppKit
import SwiftUI

// AppKit draws the title and chevrons in the control's cell, rather than as
// separately hit-tested SwiftUI text. The whole control has one cursor.
final class ReviewPopupButton: NSPopUpButton {
  private var cursorArea: NSTrackingArea?
  static let hoverCursor = NSCursor.arrow

  override func resetCursorRects() {
    super.resetCursorRects()
    addCursorRect(bounds, cursor: Self.hoverCursor)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let cursorArea { removeTrackingArea(cursorArea) }
    let area = NSTrackingArea(
      rect: .zero, options: [.inVisibleRect, .activeInKeyWindow, .cursorUpdate, .mouseEnteredAndExited],
      owner: self, userInfo: nil)
    addTrackingArea(area)
    cursorArea = area
  }

  override func cursorUpdate(with event: NSEvent) { Self.hoverCursor.set() }
  override func mouseEntered(with event: NSEvent) {
    super.mouseEntered(with: event)
    Self.hoverCursor.set()
  }
}

struct ReviewPopup: NSViewRepresentable {
  struct Option: Equatable {
    let id: String
    let label: String
    init(_ id: String, _ label: String) {
      self.id = id
      self.label = label
    }
  }

  let title: String
  @Binding var selection: String
  let options: [Option]

  final class Coordinator: NSObject {
    var options: [Option] = []
    var selection: Binding<String>

    init(_ selection: Binding<String>) { self.selection = selection }

    @objc func select(_ sender: NSPopUpButton) {
      let index = sender.indexOfSelectedItem
      guard options.indices.contains(index) else { return }
      selection.wrappedValue = options[index].id
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator($selection) }

  func makeNSView(context: Context) -> ReviewPopupButton {
    let button = ReviewPopupButton(frame: .zero, pullsDown: false)
    button.bezelStyle = .rounded
    button.controlSize = .regular
    button.cell?.lineBreakMode = .byTruncatingTail
    button.setAccessibilityLabel(title)
    button.target = context.coordinator
    button.action = #selector(Coordinator.select(_:))
    button.setContentHuggingPriority(.defaultLow, for: .horizontal)
    button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return button
  }

  func updateNSView(_ button: ReviewPopupButton, context: Context) {
    let coordinator = context.coordinator
    coordinator.selection = $selection
    if coordinator.options != options {
      coordinator.options = options
      button.removeAllItems()
      // Keep separate menu items even if two articles share a display title.
      for option in options {
        button.menu?.addItem(NSMenuItem(title: option.label, action: nil, keyEquivalent: ""))
      }
    }
    let index = options.firstIndex { $0.id == selection } ?? 0
    if button.indexOfSelectedItem != index { button.selectItem(at: index) }
  }
}
