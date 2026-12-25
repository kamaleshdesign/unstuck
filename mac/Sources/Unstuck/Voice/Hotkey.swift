import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
  var keyCode: UInt32
  var modifiers: UInt32 // Carbon flags
  var key: String

  static let talk = Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey), key: "Space")
  static let escape = Shortcut(keyCode: UInt32(kVK_Escape), modifiers: 0, key: "Esc")

  /// What to call a key on screen. Many keys type nothing that can be shown.
  static func name(_ keyCode: Int, _ characters: String?) -> String {
    let named = [
      kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab", kVK_Delete: "Delete",
      kVK_LeftArrow: "Left arrow", kVK_RightArrow: "Right arrow", kVK_UpArrow: "Up arrow", kVK_DownArrow: "Down arrow",
      kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
      kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]
    if let name = named[keyCode] { return name }
    let typed = (characters ?? "").trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
    return typed.isEmpty ? "Key \(keyCode)" : typed.uppercased()
  }

  static let confirm = Shortcut(keyCode: UInt32(kVK_Return), modifiers: 0, key: "Return")

  var label: String {
    var s = ""
    if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
    if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
    if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
    if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
    return s + key
  }
}

/// Global hotkeys through Carbon. Reports press and release and needs no permission.
@MainActor
final class Hotkeys {
  enum ID: UInt32 { case talk = 1, escape = 2, confirm = 3 }

  var onPress: (ID) -> Void = { _ in }
  var onRelease: (ID) -> Void = { _ in }
  private var registered: [ID: EventHotKeyRef] = [:]

  init() {
    var events = [
      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
    ]
    let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
      var id = EventHotKeyID()
      GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                        nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
      let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
      let raw = id.id
      let address = UInt(bitPattern: context)
      // Carbon delivers these on the main thread.
      MainActor.assumeIsolated {
        guard let pointer = UnsafeRawPointer(bitPattern: address), let id = ID(rawValue: raw) else { return }
        let me = Unmanaged<Hotkeys>.fromOpaque(pointer).takeUnretainedValue()
        if pressed { me.onPress(id) } else { me.onRelease(id) }
      }
      return noErr
    }, events.count, &events, Unmanaged.passUnretained(self).toOpaque(), nil)
    log.notice("hotkey handler installed, status \(installed)")
  }

  /// False when another app already owns the keys.
  @discardableResult
  func register(_ id: ID, _ shortcut: Shortcut) -> Bool {
    unregister(id)
    var ref: EventHotKeyRef?
    let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers,
                                     EventHotKeyID(signature: OSType(0x554E_5354), id: id.rawValue),
                                     GetApplicationEventTarget(), 0, &ref)
    if let ref, status == noErr { registered[id] = ref }
    if id == .talk || status != noErr { log.notice("registered \(shortcut.label, privacy: .public), status \(status)") }
    return status == noErr
  }

  func unregister(_ id: ID) {
    if let ref = registered.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
  }
}
