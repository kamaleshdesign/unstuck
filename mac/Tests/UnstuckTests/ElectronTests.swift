import Foundation
import Testing
@testable import Unstuck

@Test func knowsAnElectronAppByWhatIsInside() throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  let chat = root.appendingPathComponent("Chat.app"), plain = root.appendingPathComponent("Plain.app")
  try FileManager.default.createDirectory(at: chat.appendingPathComponent("Contents/Frameworks/Electron Framework.framework"), withIntermediateDirectories: true)
  try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
  #expect(Controls.isElectron(chat) && !Controls.isElectron(plain) && !Controls.isElectron(nil))
}

@Test func neverPressesInClaudeAndAsksBeforeRunningCode() {
  #expect(!Controls.canControl("Claude") && !Controls.canControl("Claude Duet"))
  #expect(Controls.canControl("Slack") && Controls.canControl("Visual Studio Code"))
  #expect(Controls.needsYes("Run Python File", inDialog: false) && Controls.needsYes("Start Debugging", inDialog: false) == false)
  #expect(Controls.needsYes("Debug Test", inDialog: false))
}
