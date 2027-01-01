import Testing
@testable import Unstuck

@Test func readsFinalAndOpenWordsFromTinyASR() {
  let words = TinySpotter.words(#"[{"type":"commit","words":[{"text":"Hey"}]},{"type":"partial","open":[{"text":"Unstuck,"}],"tail":[{"text":"open"}]},{"type":"eou","p":0.9}]"#)
  #expect(words.final == ["Hey"] && words.open == ["Unstuck,", "open"])
  #expect(WakePhrase.after((words.final + words.open).joined(separator: " ")) == "open")
  #expect(TinySpotter.words("not json").final.isEmpty)
}

@Test func theNameAloneWakesAtTheStartOfASentence() {
  #expect(WakePhrase.after("Unstuck") == "")
  #expect(WakePhrase.after("Unstuck, open chess.") == "open chess.")
  #expect(WakePhrase.after("so that is done. Unstuck open notes") == "open notes")
  // In the middle of talk it is just a word.
  for other in ["I feel unstuck today", "we got the car unstuck", "Unstick the lid", "I am stuck"] {
    #expect(WakePhrase.after(other) == nil, "\(other)")
  }
}

@Test func theBareNameWakesOnlyWhenNothingFollowsIt() {
  for called in ["Unstuck", "Unstuck!", "so that is done. Unstuck", "Hey Unstuck open chess", "Okay, Unstuck. Stop."] {
    #expect(WakePhrase.wakes(called), "\(called)")
  }
  for talk in ["Unstuck the boxes before lunch", "I feel unstuck today", "we got it unstuck"] {
    #expect(!WakePhrase.wakes(talk), "\(talk)")
  }
}
