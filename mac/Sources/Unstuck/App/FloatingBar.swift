import AppKit
import SwiftUI

/// A panel that floats over every app and does not take focus, unless the person wants to type.
final class BarPanel: NSPanel {
  var wantsKeys = false
  override var canBecomeKey: Bool { wantsKeys }
  override var canBecomeMain: Bool { false }
}

/// Lets the first click work even though Unstuck is not the active app.
private final class FirstClickHost<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class FloatingBar {
  private let panel: BarPanel
  private let model: Model
  static let size = NSSize(width: 560, height: 116)
  /// Room above the bar for a question and the steps. Empty parts let clicks through.
  static let window = NSSize(width: 560, height: 300)

  init(model: Model) {
    self.model = model
    panel = BarPanel(contentRect: NSRect(origin: .zero, size: Self.window),
                     styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.isFloatingPanel = true
    panel.hidesOnDeactivate = false
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.isMovableByWindowBackground = true
    panel.appearance = NSAppearance(named: .aqua)
    panel.title = "Unstuck voice bar"
    let host = FirstClickHost(rootView: BarView(model: model).frame(width: Self.window.width, height: Self.window.height, alignment: .bottom))
    host.sizingOptions = []
    panel.contentView = host
    if let screen = NSScreen.main?.visibleFrame {
      panel.setFrameOrigin(NSPoint(x: screen.midX - Self.size.width / 2, y: screen.minY + 16))
    }
  }

  func show(typing: Bool) {
    model.barVisible = true
    panel.wantsKeys = typing
    if typing {
      panel.makeKeyAndOrderFront(nil)
    } else {
      if panel.isKeyWindow { panel.orderOut(nil) } // Hand the keys back to the app in use.
      panel.orderFrontRegardless()
    }
  }

  func hide() {
    panel.wantsKeys = false
    panel.orderOut(nil)
  }
}

struct BarView: View {
  @Bindable var model: Model
  @FocusState private var typing: Bool

  var body: some View {
    VStack(spacing: 8) {
      if let question = model.question { card(question) }
      if !model.steps.isEmpty && model.phase != .idle { stepList }
      bar
    }
    .padding(16)
    .onExitCommand(perform: model.close)
  }

  private func card(_ question: String) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(question).font(Theme.serif(19)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 8) {
        answer("Yes", "yes", .white, Theme.ink)
        answer("No", "no", Theme.ink, Theme.mist)
        Text("Say it, or press Return or Esc.").font(Theme.sans(12)).foregroundStyle(Theme.soft)
      }
    }
    .padding(16)
    .frame(width: FloatingBar.size.width - 64, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: 22).fill(.white).shadow(color: Theme.indigo.opacity(0.24), radius: 12, y: 5))
  }

  private func answer(_ title: String, _ reply: String, _ text: Color, _ fill: Color) -> some View {
    Button { model.reply(reply) } label: {
      Text(title).font(Theme.sans(13, weight: .medium)).foregroundStyle(text)
        .frame(width: 60, height: 34).background(Capsule().fill(fill))
    }
    .buttonStyle(.plain)
  }

  private var stepList: some View {
    HStack(alignment: .top, spacing: 8) {
      ForEach(Array(model.steps.enumerated()), id: \.offset) { _, step in
        Text(step.title)
          .font(Theme.sans(12, weight: step.done ? .regular : .medium))
          .foregroundStyle(step.done ? Theme.soft : Theme.ink)
          .strikethrough(step.done)
          .multilineTextAlignment(.center)
          .frame(maxWidth: .infinity)
          .accessibilityLabel(step.done ? "Done: \(step.title)" : step.title)
      }
    }
    .padding(.horizontal, 16).padding(.vertical, 8)
    .frame(width: FloatingBar.size.width - 64)
    .background(Capsule().fill(Theme.mist))
  }

  private var bar: some View {
    HStack(spacing: 12) {
      Button(action: model.micButton) {
        Image(systemName: "mic.fill")
          .font(.system(size: 19))
          .foregroundStyle(model.phase == .listening ? .white : Theme.ink)
          .frame(width: 48, height: 48)
          .background(Circle().fill(model.phase == .listening ? Theme.orange : Theme.mist))
      }
      .buttonStyle(.plain)
      .accessibilityLabel(model.phase == .listening ? "Send what you said" : "Talk")

      VStack(spacing: 2) {
        ThreadView(loops: model.loops, busy: model.busy, level: model.level, paused: !model.barVisible)
          .frame(height: 46)
        if model.phase == .typing {
          TextField("Type a task and press Return, or hold the keys to talk", text: $model.typed)
            .textFieldStyle(.plain)
            .font(Theme.sans(15))
            .focused($typing)
            .onSubmit(model.submitTyped)
            .onAppear { typing = true }
            .accessibilityLabel("Type your task")
        } else {
          Text(model.line)
            .font(model.phase == .speaking ? Theme.serif(18) : Theme.sans(14))
            .foregroundStyle(model.isProblem ? Theme.stop : Theme.ink)
            .lineLimit(model.isProblem ? 2 : 1)
            .truncationMode(model.phase == .listening ? .head : .tail) // Keep the newest words in view.
            .frame(maxWidth: .infinity)
            .help(model.line)
        }
      }

      Button(model.busy ? "Stop" : "Close") { model.busy ? model.stopAll() : model.close() }
        .buttonStyle(.plain)
        .font(Theme.sans(13, weight: .medium))
        .foregroundStyle(model.busy ? .white : Theme.soft)
        .frame(width: 60, height: 34)
        .background(Capsule().fill(model.busy ? Theme.stop : Theme.mist))
    }
    .foregroundStyle(Theme.ink)
    .padding(.horizontal, 14)
    .frame(width: FloatingBar.size.width - 32, height: FloatingBar.size.height - 32)
    .background(
      RoundedRectangle(cornerRadius: 30)
        .fill(.white)
        .shadow(color: Theme.indigo.opacity(0.28), radius: 14, y: 6)
    )
    .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(Theme.indigo.opacity(0.1)))
  }
}
