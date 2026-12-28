import Foundation
import Testing
@testable import Unstuck

@Test func otherWaysOfSayingStop() {
  for said in ["stop", "Stop it.", "stop now", "Stop, stop!", "Cancel."] { #expect(Model.isStop(said), "\(said)") }
  for said in ["stop the render after this", "cancel my meeting", "do not stop"] { #expect(!Model.isStop(said), "\(said)") }
}
