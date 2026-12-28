import Foundation
import Testing
@testable import Unstuck

@Test func otherWaysOfSayingStop() {
  for said in ["stop", "Stop it.", "stop now", "Stop, stop!", "Cancel."] { #expect(Model.isStop(said), "\(said)") }
  for said in ["stop the render after this", "cancel my meeting", "do not stop"] { #expect(!Model.isStop(said), "\(said)") }
}

@Test func captionsOnlyWhenThePersonSpokeOfThem() {
  for said in ["add captions", "put subtitles on it", "Caption this", "show the words on screen", "add the text on screen"] {
    #expect(Model.asksForCaptions(said), "\(said)")
  }
  for said in ["cut the silences and make it vertical", "clean this up for a reel"] { #expect(!Model.asksForCaptions(said), "\(said)") }
}

@Test func writingInTextEditStartsANewDocument() {
  #expect(AppTools.wantsNewDocument("TextEdit", goal: "Open TextEdit and write a leave letter"))
  #expect(AppTools.wantsNewDocument("TextEdit", goal: "type hello in TextEdit"))
  #expect(!AppTools.wantsNewDocument("TextEdit", goal: "Open TextEdit"))
  #expect(!AppTools.wantsNewDocument("Notes", goal: "write hello in Notes"))
}
