import Testing
@testable import Unstuck

@Test func findsWhatToClose() {
  let running = ["Notes", "Finder", "Unstuck", "Claude", "DaVinci Resolve", "Google Chrome", "1Password", "System Settings"]
  #expect(CloseApp.targets("Notes", running: running) == ["Notes"])
  #expect(CloseApp.targets("chrome", running: running) == ["Google Chrome"])
  #expect(CloseApp.targets("all", running: running) == ["DaVinci Resolve", "Google Chrome", "Notes"])
  for never in ["Finder", "Unstuck", "Claude", "1Password", "System Settings", "Chess", ""] {
    #expect(CloseApp.targets(never, running: running).isEmpty, "\(never)")
  }
}

@Test func closingIsAskedAboutUnlessThePersonNamedIt() {
  #expect(CloseApp.question(["Notes"], value: "Notes", goal: "close Notes") == nil)
  #expect(CloseApp.question(["Notes"], value: "Notes", goal: "can you quit the notes app") == nil)
  #expect(CloseApp.question(["Notes"], value: "Notes", goal: "so I told him") == "Close Notes?")
  #expect(CloseApp.question(["Notes"], value: "Notes", goal: "open notes") == "Close Notes?")
  #expect(CloseApp.question(["Chess", "Notes"], value: "all", goal: "close all apps") == "Close Chess and Notes?")
}
