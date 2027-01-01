import Testing
@testable import Unstuck

@Test func readsFinalAndOpenWordsFromTinyASR() {
  let words = TinySpotter.words(#"[{"type":"commit","words":[{"text":"Hey"}]},{"type":"partial","open":[{"text":"Unstuck,"}],"tail":[{"text":"open"}]},{"type":"eou","p":0.9}]"#)
  #expect(words.final == ["Hey"] && words.open == ["Unstuck,", "open"])
  #expect(WakePhrase.after((words.final + words.open).joined(separator: " ")) == "open")
  #expect(TinySpotter.words("not json").final.isEmpty)
}
