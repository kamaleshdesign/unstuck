import CoreGraphics
import Foundation
import Testing
@testable import Unstuck

@Test func knowsWhenThePersonWantsToBeShownNotDoneFor() {
  for asked in ["Show me how to multiply", "Where do I click to export?", "How do I make text bold", "Guide me through adding a page", "Point at the share button", "Where is the bold button"] {
    #expect(Agent.wantsShowing(asked), "\(asked)")
  }
  for task in ["Multiply 25 by 4", "Show me my resume", "Open the guide file", "Make the title bigger"] {
    #expect(!Agent.wantsShowing(task), "\(task)")
  }
}

@Test func whenShowingNothingIsPressedOrTyped() {
  let all = ["open_app", "look", "press", "type", "scroll", "point", "open_file", "design", "take_dictation"].map { name in Tool(name: name, help: "") { _, _ in "" } }
  #expect(Agent.offered(all, for: "Show me how to multiply").map(\.name) == ["open_app", "look", "point", "open_file"])
  #expect(Agent.offered(all, for: "Multiply 25 by 4").map(\.name) == ["open_app", "look", "press", "type", "scroll", "open_file", "design", "take_dictation"])
}

@Test func theRingGoesWhereTheControlIs() {
  // Accessibility counts down from the top of the first screen; windows count up from its bottom.
  #expect(Pointer.frame(of: CGRect(x: 100, y: 200, width: 40, height: 20), screenHeight: 900) == CGRect(x: 92, y: 672, width: 56, height: 36))
}

@Test func saysWhereToGo() {
  #expect(Controls.directions("Multiply") == "Press “Multiply”. I circled it.")
  #expect(Controls.directions("Format > Font > Bold") == "Open the Format menu, then choose Font, then Bold.")
  #expect(Controls.directions("Text field: Search") == "Click in the circled box and type there.")
}
