import Testing
@testable import Unstuck

@Test func readsFinalAndOpenWordsFromTinyASR() {
  let words = TinySpotter.words(#"[{"type":"commit","words":[{"text":"Hey"}]},{"type":"partial","open":[{"text":"Unstuck,"}],"tail":[{"text":"open"}]},{"type":"eou","p":0.9}]"#)
  #expect(words.final == ["Hey"] && words.open == ["Unstuck,", "open"])
  #expect(WakePhrase.after((words.final + words.open).joined(separator: " ")) == "open")
  #expect(TinySpotter.words("not json").final.isEmpty)
}

@Test func hearsThePhraseAsTheTamilModelWritesIt() {
  #expect(WakePhrase.after("ஹலோ அன்ஸ்டர்.") == "")
  #expect(WakePhrase.after("வணக்கம் அன்ஸ்டக் செஸ் ஓப்பன் பண்ணு") == "செஸ் ஓப்பன் பண்ணு")
  #expect(WakePhrase.after("ஏய் அன்ஸ்டக், செஸ்") == "செஸ்")
  // Said without a greeting, only at the very start.
  #expect(WakePhrase.after("அன்ஸ்டக் செஸ் ஓப்பன் பண்ணு.") == "செஸ் ஓப்பன் பண்ணு.")
  for other in ["நான் நேத்து கடைக்கு போனேன்", "ஏய் இங்க வா சாப்பிடலாம்", "அந்த அன்ஸ்டக் பத்தி பேசினோம்", "Unstuck, chase open"] {
    #expect(WakePhrase.after(other) == nil, "\(other)")
  }
}

@Test func theTamilListenerTrustsOnlyTamilWriting() {
  #expect(TinySpotter.trusted(["Hey,", "unstuck", "game"], language: "ta") == ["-", "-", "-"])
  #expect(TinySpotter.trusted(["ஹலோ", "அன்ஸ்டக்", "chess"], language: "ta") == ["ஹலோ", "அன்ஸ்டக்", "-"])
  #expect(TinySpotter.trusted(["Hey,", "unstuck"], language: "en") == ["Hey,", "unstuck"])
}
