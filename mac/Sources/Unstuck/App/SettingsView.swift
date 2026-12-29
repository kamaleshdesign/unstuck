import AVFoundation
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

/// Settings, and the first-run screen: the same three things are needed for both.
struct SettingsView: View {
  @Bindable var model: Model
  let firstRun: Bool
  @State private var key = ""
  @AppStorage("voiceAgentApp") private var voiceApp = ""
  @AppStorage("voiceAgentOrg") private var voiceOrg = ""
  @AppStorage("voiceAgentWorkspace") private var voiceWorkspace = ""
  @State private var voiceKey = ""
  @State private var voiceNote = ""
  @State private var keyNote = ""
  @State private var microphone = AVCaptureDevice.authorizationStatus(for: .audio)
  @State private var atLogin = SMAppService.mainApp.status == .enabled
  @State private var loginNote = ""
  private let refresh = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
  private var saved: Bool { model.key?.isEmpty == false }
  @State private var modelName = Provider.saved.chosenModel ?? ""
  @State private var height: CGFloat = 900

  /// Scrolls only when the screen is too short for everything.
  var body: some View {
    ScrollView {
      content.onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
    }
    .scrollBounceBehavior(.basedOnSize)
    .frame(width: 480, height: min(height, (NSScreen.main?.visibleFrame.height ?? 900) - 40))
    .background(.white)
    .onReceive(refresh) { _ in microphone = AVCaptureDevice.authorizationStatus(for: .audio) }
  }

  /// Where the words go, said plainly.
  private var whatLeaves: String {
    let start = "\(model.provider.name) thinks and designs. Your Mac hears and speaks, which is less accurate."
    if model.provider == .ollama && !saved { return "\(start) With no key nothing leaves this Mac, unless you name a cloud model." }
    return "\(start) Your task as text, app, file and layer names and a picture of your design are sent to \(model.provider.company)."
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 20) {
      Text(firstRun ? "Say the task you keep avoiding" : "Unstuck settings")
        .font(Theme.serif(30))
      if firstRun {
        Text("Unstuck starts it with you, by voice. Say \"Hey Unstuck\" and your task.")
          .foregroundStyle(Theme.soft)
      }

      section("AI provider") {
        Picker("AI provider", selection: Binding(get: { model.provider }, set: { new in model.setProvider(new); key = ""; keyNote = ""; modelName = new.chosenModel ?? "" })) {
          ForEach(Provider.allCases) { Text($0.name).tag($0) }
        }
        .pickerStyle(.menu)
        .fixedSize()
        .labelsHidden()
        note(model.provider == .sarvam ? "Sarvam thinks, hears and speaks." : whatLeaves)
        if !model.provider.terms.isEmpty { note(model.provider.terms) }
      }

      section("Your \(model.provider.name) key\(model.provider.needsKey ? "" : " (not needed)")") {
        HStack {
          SecureField(saved ? "A key is saved. Paste to replace it" : model.provider.needsKey ? "Paste your key" : "Only for Ollama Cloud", text: $key)
            .textFieldStyle(.roundedBorder)
            .onSubmit(save)
            .accessibilityLabel("\(model.provider.name) key")
          Button("Save", action: save).disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
          if saved { Button("Remove") { if model.saveKey("") { keyNote = "Key removed." } } }
        }
        note(keyNote.isEmpty ? "Kept in your macOS Keychain and nowhere else." : keyNote)
        Link(model.provider.needsKey ? "Get a \(model.provider.name) key" : "Download Ollama", destination: model.provider.keyPage).font(Theme.sans(12))
      }

      if model.provider != .sarvam {
        section("Model") {
          TextField(LLM.model(model.provider, .move), text: $modelName)
            .textFieldStyle(.roundedBorder)
            .accessibilityLabel("\(model.provider.name) model name")
            .onChange(of: modelName) { _, new in model.provider.chosenModel = new }
          note("Leave empty to use \(LLM.model(model.provider, .move)).")
        }
      }

      section("Microphone") {
        switch microphone {
        case .authorized: note("Allowed.")
        case .notDetermined:
          Button("Allow the microphone") { Task { _ = await AVCaptureDevice.requestAccess(for: .audio) } }
        default:
          Button("Open microphone settings") {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
          }
          note("Turn Unstuck on there.")
        }
      }

      section("Hands free") {
        Toggle("Listen for \"Hey Unstuck\"", isOn: Binding(get: { model.handsFree }, set: { on in model.setHandsFree(on) }))
        note("Say \"Hey Unstuck\" and your task, then stop talking. The microphone stays on while this is ticked. Those words are recognized on your Mac, and nothing goes to \(model.provider.company) until you have said them.")
      }

      section("Talk keys") {
        ShortcutField(model: model)
        note(model.shortcutTaken ? "Another app owns those keys. Choose others."
             : "Hold to talk, release to send. A quick tap lets you type. Press Esc twice to stop.")
      }

      section("DaVinci Resolve") {
        note("For video editing you need DaVinci Resolve Studio. In Resolve, open Preferences, System, General, set \"External scripting using\" to Local, then open a project.")
      }

      section("Figma") {
        note("Once: in the Figma desktop app, choose Plugins, Development, Import plugin from manifest, and pick the file below. Then run Unstuck from that menu and type this code.")
        HStack {
          Text(model.pairingCode).font(.system(size: 18, weight: .semibold, design: .monospaced)).textSelection(.enabled)
            .accessibilityLabel("Pairing code \(model.pairingCode.map(String.init).joined(separator: " "))")
          Spacer()
          Button("Show the plugin file") {
            if let file = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "figma-plugin") {
              NSWorkspace.shared.activateFileViewerSelecting([file])
            }
          }
        }
      }

      section("Voice agent, for \"Talk it through with me\"") {
        note("A two minute spoken chat with a Sarvam voice agent, which costs credits. Paste its ids from the Sarvam dashboard.")
        TextField("App id", text: $voiceApp).textFieldStyle(.roundedBorder).accessibilityLabel("Voice agent app id")
        TextField("Organisation id", text: $voiceOrg).textFieldStyle(.roundedBorder).accessibilityLabel("Sarvam organisation id")
        TextField("Workspace id", text: $voiceWorkspace).textFieldStyle(.roundedBorder).accessibilityLabel("Sarvam workspace id")
        HStack {
          SecureField("Voice Agents API key, if it is not your Sarvam key", text: $voiceKey)
            .textFieldStyle(.roundedBorder)
            .accessibilityLabel("Voice Agents API key")
          Button("Save key") {
            let characters = voiceKey.trimmingCharacters(in: .whitespacesAndNewlines).count
            if Keychain.saveVoiceKey(voiceKey) { voiceKey = ""; voiceNote = "Key saved, \(characters) characters." }
            else { voiceNote = "The key could not be saved." }
          }
          .disabled(voiceKey.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        if !voiceNote.isEmpty { note(voiceNote) }
      }

      section("Start up") {
        Toggle("Open Unstuck when you log in", isOn: Binding(get: { atLogin }, set: { on in setAtLogin(on) }))
        if !loginNote.isEmpty { note(loginNote) }
      }

      Text("Not an official Sarvam product.").font(Theme.sans(12)).foregroundStyle(Theme.soft)
    }
    .font(Theme.sans(14))
    .foregroundStyle(Theme.ink)
    .tint(Theme.indigo)
    .padding(28)
    .frame(width: 480, alignment: .leading)
  }

  private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(Theme.sans(14, weight: .semibold)).accessibilityAddTraits(.isHeader)
      content()
    }
  }

  private func note(_ text: String) -> some View {
    Text(text).font(Theme.sans(12)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
  }

  private func save() {
    guard !key.trimmingCharacters(in: .whitespaces).isEmpty else { return }
    keyNote = model.saveKey(key) ? "Saved." : "The Keychain did not accept it."
    key = ""
  }

  private func setAtLogin(_ on: Bool) {
    do {
      if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
      loginNote = ""
      log.notice("open at login set to \(on)")
    } catch {
      log.error("open at login failed: \(error.localizedDescription, privacy: .public)")
      loginNote = "macOS did not allow that. Check System Settings, General, Login Items."
    }
    atLogin = SMAppService.mainApp.status == .enabled
  }
}

/// Click, then press the new keys. Needs at least one of Control, Option or Command.
private struct ShortcutField: View {
  let model: Model
  @State private var monitor: Any?

  var body: some View {
    Button(monitor == nil ? model.shortcut.label : "Press the new keys, or Esc") {
      monitor == nil ? start() : finish()
    }
    .accessibilityLabel("Change talk keys, now \(model.shortcut.label)")
    .onDisappear(perform: finish)
  }

  private func start() {
    model.pauseShortcut(true)
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      let code = Int(event.keyCode), flags = event.modifierFlags
      if code == kVK_Escape { finish(); return nil }
      var carbon = 0
      if flags.contains(.control) { carbon |= controlKey }
      if flags.contains(.option) { carbon |= optionKey }
      if flags.contains(.command) { carbon |= cmdKey }
      guard carbon != 0 else { return event }
      if flags.contains(.shift) { carbon |= shiftKey }
      let name = Shortcut.name(code, event.charactersIgnoringModifiers)
      finish()
      model.setShortcut(Shortcut(keyCode: UInt32(code), modifiers: UInt32(carbon), key: name))
      return nil
    }
  }

  private func finish() {
    guard let monitor else { return }
    NSEvent.removeMonitor(monitor)
    self.monitor = nil
    model.pauseShortcut(false)
  }
}
