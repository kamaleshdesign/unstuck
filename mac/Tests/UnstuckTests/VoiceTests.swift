import Foundation
import Network
import Testing
@testable import Unstuck

@Test func readsSaarasMessages() {
  #expect(Saaras.read(#"{"event":"transcript.partial","text":"cut the"}"#) == .partial("cut the"))
  #expect(Saaras.read(#"{"event":"transcript.final","text":"Cut the silences."}"#) == .final("Cut the silences."))
  #expect(Saaras.read(#"{"event":"error","is_fatal":true,"message":"bad key"}"#) == .failed("bad key"))
  #expect(Saaras.read(#"{"event":"error","is_fatal":false,"message":"chunk_too_large"}"#) == .other)
  #expect(Saaras.read(#"{"event":"session.begin"}"#) == .other)
  #expect(Saaras.read("not json") == .other)
}

@Test func asksSaarasForWhatWeNeed() {
  let items = URLComponents(url: Saaras.query(Saaras.socketURL), resolvingAgainstBaseURL: false)!.queryItems!
  let q = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
  #expect(q["model"] == "saaras:v4")
  #expect(q["language_code"] == "auto" && q["mode"] == "translate")
  #expect(q["endpointing"] == "manual")
  #expect(q["sample_rate"] == "16000")
  #expect(q["keyterms"]!.hasPrefix("[\""))
  #expect(Saaras.keyterms.count <= 50)
}

@Test func writesAWavHeader() {
  let wav = Saaras.wav(Data(repeating: 0, count: 320))
  #expect(wav.count == 44 + 320)
  #expect(String(data: wav.prefix(4), encoding: .ascii) == "RIFF")
  #expect(wav[24] == 0x80 && wav[25] == 0x3E) // 16000
}

@Test func asksBulbulForTheApprovedVoice() {
  let body = Bulbul.body("Hello")
  #expect(body["model"] as? String == "bulbul:v4-flash")
  #expect(body["speaker"] as? String == "simran_en_customer")
  #expect(body["language_code"] as? String == "en-IN")
}

@Test func keepsTheLanguageSaarasHeard() {
  #expect(Saaras.read(#"{"event":"transcript.final","text":"Open notes.","language":"ta-IN"}"#) == .final("Open notes.", language: "ta-IN"))
}

@Test func repliesInTheSpokenLanguageOrEnglish() {
  for code in ["ta-IN", "ml-IN", "hi-IN", "te-IN", "kn-IN", "bn-IN", "mr-IN", "gu-IN", "pa-IN", "od-IN"] {
    #expect(Language.reply(to: code) == code)
    let body = Bulbul.body("x", language: code)
    #expect(body["language_code"] as? String == code)
    let tag = code == "od-IN" ? "_or_" : "_\(code.prefix(2))_"
    #expect((body["speaker"] as! String).contains(tag))
    #expect(Language.otherSpeaker(code).contains(tag))
    #expect(Language.replySpeaker(code) != Language.otherSpeaker(code))
  }
  #expect(Language.reply(to: nil) == "en-IN")
  #expect(Language.reply(to: "as-IN") == "en-IN")
}

@Test func callsOdiaByItsSpeakingCode() {
  #expect(Language.reply(to: "or-IN") == "od-IN")
  #expect(Language.reply(to: "od-IN") == "od-IN")
  #expect(Bulbul.body("x", language: Language.reply(to: "or-IN"))["language_code"] as? String == "od-IN")
  #expect(Language.translation("x", to: Language.reply(to: "or-IN"))["target_language_code"] as? String == "od-IN")
}

@Test func waitsForWordsAfterTheWakePhraseInAnyScript() {
  #expect(Model.heardAfterWaking("Hey Unstuck open Notes") == "open Notes")
  #expect(Model.heardAfterWaking("hey onsta please") == "")
  #expect(Model.heardAfterWaking("ஹே அன்ஸ்டக்") == "")
  #expect(!Model.heardAfterWaking("ஹே அன்ஸ்டக் நோட்ஸ்").isEmpty)
}

@Test func onlyAClearYesStillCounts() {
  #expect(Safety.isYes("Yes."))
  #expect(!Safety.isYes("Yes, but not now."))
  #expect(!Safety.isYes("ஆமா"))
}

@Test func neverOffersPasswordOrPaymentApps() {
  #expect(!Apps.allowed("Passwords"))
  #expect(!Apps.allowed("Keychain Access"))
  #expect(!Apps.allowed("1Password"))
  #expect(Apps.allowed("Figma"))
  #expect(Apps.installed()["Passwords"] == nil)
}

@Test func namesShortcutKeys() {
  #expect(Shortcut.name(49, " ") == "Space")
  #expect(Shortcut.name(122, "\u{F704}") == "F1")
  #expect(Shortcut.name(0, "a") == "A")
  #expect(Shortcut.name(105, "") == "Key 105")
}

@Test func pressesOnlyANewItem() {
  let textEdit: [Menus.Item] = [.init(title: "New", key: "N"), .init(title: "Open…", key: "O")]
  #expect(Menus.pick(textEdit) == 0)
  let browser: [Menus.Item] = [.init(title: "New Tab", key: "T"), .init(title: "New Window", key: "N")]
  #expect(Menus.pick(browser) == 1)
  let none: [Menus.Item] = [.init(title: "Delete", key: "N"), .init(title: "New", enabled: false), .init(title: "New From", hasSubmenu: true)]
  #expect(Menus.pick(none) == nil)
  #expect(!Menus.canMakeNew(in: "DaVinci Resolve"))
}

@Test func wakesOnlyWhenCalled() {
  #expect(WakePhrase.after("Hey Unstuck open Notes") == "open Notes")
  #expect(WakePhrase.after("so then. Okay, Unstuck. Stop.") == "Stop.")
  #expect(WakePhrase.after("hey and stuck") == "")
  #expect(WakePhrase.after("I feel unstuck today") == nil)
  #expect(WakePhrase.after("hey open notes") == nil)
}

@Test func givesTheRecognizerTheSameAudio() {
  let buffer = OnDevice.buffer(Data([0x00, 0x40, 0x00, 0xC0]))!
  #expect(buffer.frameLength == 2)
  #expect(buffer.floatChannelData![0][0] == 0.5 && buffer.floatChannelData![0][1] == -0.5)
}

@Test func hearsStop() {
  #expect(Model.isStop("Stop."))
  #expect(!Model.isStop("Stop the render after this"))
}

@Test func threadIsStraightWithNoKnots() {
  let flat = ThreadShape.points(width: 300, height: 40, knots: [], size: 0.3, voice: 0, time: 0)
  #expect(flat.allSatisfy { $0.y == 20 })
}

@Test func measuresHowLoudTheVoiceIs() {
  let quiet: [Int16] = [0, 0, 0], loud: [Int16] = [32000, -32000]
  #expect(quiet.withUnsafeBufferPointer(Microphone.level) == 0)
  #expect(loud.withUnsafeBufferPointer(Microphone.level) == 1)
}

/// A stand-in Saaras on this Mac, so the socket code is proven without credits.
@Test func talksToASocketAndGetsWordsBack() async throws {
  let server = try FakeSaaras()
  let port = try await server.start()
  defer { server.stop() }

  let partials = Partials()
  // The socket calls everything English. The language comes from the other endpoint.
  let session = Saaras(key: "test", url: URL(string: "ws://127.0.0.1:\(port)/")!,
                       rest: { _, _ in ("Cut it.", "ta-IN") }) { partials.all.append($0) }
  session.send(Data(repeating: 0, count: 20_000))
  let final = try await session.finish()

  #expect(final == "Cut the silences.")
  await session.settled()
  #expect(session.language == "ta-IN")
  #expect(await partials.all == ["Cut the"])
  #expect(server.events == ["speech_start", "audio_input", "audio_input", "audio_input", "audio_input", "speech_end"])
  #expect(server.biggestFrame < 16_000)
}

@MainActor final class Partials { var all: [String] = []; nonisolated init() {} }

final class FakeSaaras: @unchecked Sendable {
  private let listener: NWListener
  private let queue = DispatchQueue(label: "fake-saaras")
  private var seen: [String] = []
  private var biggest = 0
  var events: [String] { queue.sync { seen } }
  var biggestFrame: Int { queue.sync { biggest } }

  init() throws {
    let parameters = NWParameters.tcp
    parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolWebSocket.Options(), at: 0)
    listener = try NWListener(using: parameters, on: .any)
  }

  func start() async throws -> UInt16 {
    listener.newConnectionHandler = { [weak self] connection in
      guard let self else { return }
      connection.start(queue: queue)
      receive(connection)
    }
    return await withCheckedContinuation { ready in
      listener.stateUpdateHandler = { [listener] state in
        if case .ready = state { ready.resume(returning: listener.port!.rawValue) }
      }
      listener.start(queue: queue)
    }
  }

  func stop() { listener.cancel() }

  private func receive(_ connection: NWConnection) {
    connection.receiveMessage { [weak self] data, _, _, error in
      guard let self, let data, error == nil,
            let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let event = o["event"] as? String else { return }
      seen.append(event)
      biggest = max(biggest, data.count)
      if event == "speech_start" { send(connection, #"{"event":"transcript.partial","text":"Cut the"}"#) }
      if event == "speech_end" { send(connection, #"{"event":"transcript.final","text":"Cut the silences."}"#) }
      receive(connection)
    }
  }

  private func send(_ connection: NWConnection, _ text: String) {
    let meta = NWProtocolWebSocket.Metadata(opcode: .text)
    let context = NWConnection.ContentContext(identifier: "text", metadata: [meta])
    connection.send(content: Data(text.utf8), contentContext: context, completion: .idempotent)
  }
}

@Test func appNamesAreMatchedOnlyWhenClear() {
  let apps = ["Adobe Photoshop 2027", "Adobe Creative Cloud", "Google Chrome", "Notes"]
  #expect(Apps.match("photoshop", in: apps) == "Adobe Photoshop 2027")
  #expect(Apps.match("Chrome", in: apps) == "Google Chrome")
  #expect(Apps.match("notes", in: apps) == "Notes")
  #expect(Apps.match("Adobe", in: apps) == nil)
  #expect(Apps.match("open_app", in: apps) == nil)
  #expect(Apps.match("", in: apps) == nil)
  #expect(!Apps.allowed("Uninstall Adobe Photoshop 2027"))
}

@Test func riskyControlsAreAskedFirst() {
  for label in ["File > Delete", "Mail > Send", "File > Save As…", "Edit > Move to Trash", "File > Export as PDF…", "Close", "Empty Trash", "TextEdit > Quit TextEdit", "OK"] {
    #expect(Controls.needsYes(label, inDialog: false), "\(label)")
  }
  for label in ["File > New Note", "View > Zoom In", "Format > Font > Bold", "Play", "Share screen > Next"] {
    #expect(!Controls.needsYes(label, inDialog: false), "\(label)")
  }
  #expect(Controls.needsYes("Done", inDialog: true))
}

@Test func someAppsAreNeverPressed() {
  for name in ["System Settings", "Keychain Access", "Passwords", "Terminal", "DaVinci Resolve", "Installer", "My Bank", "Unstuck"] {
    #expect(!Controls.canControl(name), "\(name)")
  }
  #expect(Controls.canControl("Notes"))
  #expect(Controls.canControl("Figma"))
}

@Test func onlyAListedControlCanBePressed() {
  let labels = ["File > New", "View > Zoom In", "Play", "Play"]
  #expect(Controls.index("#2", in: labels) == 1)
  #expect(Controls.index("2", in: labels) == nil)
  #expect(Controls.index("7", in: ["Delete", "7"]) == 1)
  #expect(Controls.named(["7", "Play", "Play"]) == ["7", "Play (use #2)", "Play (use #3)"])
  #expect(Controls.index("file > new", in: labels) == 0)
  #expect(Controls.index("5", in: labels) == nil)
  #expect(Controls.index("0", in: labels) == nil)
  #expect(Controls.index("Play", in: labels) == nil)
  #expect(Controls.index(nil, in: labels) == nil)
  #expect(Controls.index("e2", in: ["white pawn, e2", "e4"]) == 0)
}

@Test func passwordFieldsAreNeverTypedInto() {
  #expect(!Controls.canType(role: "AXTextField", subrole: "AXSecureTextField"))
  #expect(!Controls.canType(role: "AXButton", subrole: ""))
  #expect(Controls.canType(role: "AXTextArea", subrole: ""))
  #expect(Controls.canType(role: "AXTextField", subrole: "AXSearchField"))
}

@Test @MainActor func anUnfinishedSentenceIsGivenLonger() {
  let done = Model.pause(after: "Cut the silences and add captions")
  #expect(Model.pause(after: "Cut the silences from this clip,") > done)
  #expect(Model.pause(after: "Cut the silences and") > done)
}

@Test func exportIsOfferedOnlyWhenSpokenOf() {
  #expect(Model.asksToExport("Export this timeline"))
  #expect(Model.asksToExport("save it as an MP4"))
  #expect(!Model.asksToExport("Cut the silences from this clip, add captions and make it vertical."))
}

@Test func takesTheWakePhraseOutOfATranslation() {
  #expect(WakePhrase.removed(from: "Hey, open the Unstuck calculator.") == "open the calculator.")
  #expect(WakePhrase.removed(from: "Hey Unstuck, open notes.") == "open notes.")
  #expect(WakePhrase.removed(from: "open the calculator") == "open the calculator")
  #expect(WakePhrase.removed(from: "I feel unstuck today") == "I feel unstuck today")
}

@Test @MainActor func stopsWhenOnlyAskedToOpenTheSameAppAgain() async throws {
  final class Silent: AgentUI {
    func steps(_ steps: [Step]) {}
    func status(_ text: String) {}
    func ask(_ question: String) async throws -> String { "no" }
  }
  var opened: [String] = []
  let agent = Agent(
    ui: Silent(),
    world: { ([Tool(name: "open_app", help: "") { value, _ in opened.append(value ?? ""); return "Opened." }], "") },
    decide: { _, done, _, _ in Move(steps: [], actions: [Action(tool: "open_app", value: done.count < 2 ? "Calculator" : "Figma")]) })
  let result = try await agent.run("open Calculator and tidy up")
  #expect(result == Agent.Result(finished: false, reply: "I opened Calculator, but I am not sure the rest is done."))
  #expect(opened == ["Calculator"])
}

@Test func knowsATaskThatOnlyOpensAnApp() {
  #expect(Agent.onlyOpens("open the calculator."))
  #expect(Agent.onlyOpens("Open notes"))
  #expect(Agent.onlyOpens("open the clock app."))
  #expect(!Agent.onlyOpens("Open Notes and type hello"))
  #expect(!Agent.onlyOpens("open a new note"))
  #expect(!Agent.onlyOpens("I have been avoiding my portfolio. Help me start."))
}

@Test func pressesOnlyWhatIsStillThere() {
  #expect(Controls.sameName("white pawn, e2", "white pawn, e2"))
  #expect(Controls.sameName("New Note", "File > New Note"))
  #expect(!Controls.sameName("e2", "white pawn, e2"))
  #expect(!Controls.sameName("Delete", "All Clear"))
  #expect(!Controls.sameName("", "Equals"))
}

@Test func aSumEndsAtEquals() {
  let press = { Action(tool: "press", value: $0, flag: nil) }
  #expect(Agent.finishesASum([press("7"), press("Equals")]))
  #expect(!Agent.finishesASum([press("Equals"), press("7")]))
  #expect(!Agent.finishesASum([]))
}

@Test func figmaIsOfferedOnlyForDesign() {
  #expect(Figma.asksForDesign("Design an Instagram poster for our Pongal event"))
  #expect(Figma.asksForDesign("open pigma and make two posters"))
  #expect(!Figma.asksForDesign("Open Chess and play. Move the pawn to e4."))
  #expect(!Figma.asksForDesign("Open the calculator and calculate 25 times 4"))
}

@Test func asksBeforeTypingIntoWriting() {
  #expect(Controls.question(app: "Notes", selected: false, holds: 0, mine: false) == nil)
  #expect(Controls.question(app: "Notes", selected: false, holds: 40, mine: false) != nil)
  #expect(Controls.question(app: "Notes", selected: false, holds: 40, mine: true) == nil)
  #expect(Controls.question(app: "Notes", selected: true, holds: 40, mine: true) != nil)
}

@Test func aPieceOfWritingEndsTheTask() {
  #expect(Agent.finishesAPiece([Action(tool: "type", value: "One line,\nand another.", flag: nil)]))
  #expect(!Agent.finishesAPiece([Action(tool: "type", value: "hello", flag: nil)]))
  #expect(!Agent.finishesAPiece([]))
}
