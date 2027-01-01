import AppKit

/// Opens a website or a file. Only https, and never a program or a script.
enum Places {
  /// A site or a search, as https. Nil for any other kind of address.
  static func address(_ value: String?) -> URL? {
    var text = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }
    let scheme = text.range(of: #"^[a-zA-Z][a-zA-Z0-9+.-]*:"#, options: .regularExpression).map { text[$0].lowercased() }
    if scheme == "http:" { text = "https:" + text.dropFirst(5) }
    else if scheme == nil {
      if !isAddress(text) {
        var search = URLComponents(string: "https://www.google.com/search")!
        search.queryItems = [URLQueryItem(name: "q", value: text)]
        return search.url
      }
      text = "https://" + text
    } else if scheme != "https:" { return nil }
    guard let url = URL(string: text), url.scheme?.lowercased() == "https", url.host()?.contains(".") == true,
          url.user() == nil, url.password() == nil else { return nil }
    return url
  }

  private static func isAddress(_ text: String) -> Bool {
    text.range(of: #"^[^\s/]+\.[a-zA-Z]{2,}(/\S*)?$"#, options: .regularExpression) != nil
  }

  /// True when the person named it themselves: every word of a search, or a site's own name with
  /// a common ending and nothing after it. Anything else is asked about first.
  static func wasSaid(_ value: String, in said: String) -> Bool {
    func words(_ text: String) -> [String] { text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    let heard = words(said)
    let joined = Set(heard + zip(heard, heard.dropFirst()).map(+)) // "you tube" is youtube.
    let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
    if !text.contains(":") && !isAddress(text) { return !words(text).isEmpty && words(text).allSatisfy(joined.contains) }
    guard let url = address(text), ["", "/"].contains(url.path()), url.query() == nil, url.fragment() == nil, url.port == nil,
          var labels = url.host()?.lowercased().split(separator: ".").map(String.init) else { return false }
    if labels.first == "www" { labels.removeFirst() }
    if labels.suffix(2) == ["co", "in"] { labels.removeLast(2) }
    else if ["com", "org", "net", "in", "ai", "io"].contains(labels.last ?? "") { labels.removeLast() }
    else { return false }
    return !labels.isEmpty && labels.allSatisfy(joined.contains)
  }

  /// Things that are only looked at. No apps, scripts or installers.
  static let documents: Set = ["pdf", "png", "jpg", "jpeg", "heic", "gif", "doc", "docx", "txt", "md", "rtf", "csv", "xlsx",
                               "pptx", "pages", "numbers", "key", "mp4", "mov", "m4a", "mp3"]

  @MainActor static func website(
    said: @escaping @MainActor @Sendable () -> String,
    open: @escaping @MainActor @Sendable (URL) throws -> Void = { url in
      guard NSWorkspace.shared.open(url) else { throw Sarvam.Failure("The browser did not open.") }
    }
  ) -> Tool {
    Tool(
      name: "open_website",
      help: "opens a website in the browser. value is its address, such as youtube.com, or the words to search for. Use it for anything on the web.",
      confirm: { value in
        guard let value, let url = address(value), !wasSaid(value, in: said()) else { return nil }
        return "Open \(url.absoluteString)?"
      },
      run: { value, _ in
        guard let url = address(value) else { throw Sarvam.Failure("I only open https websites.") }
        try open(url)
        return "Opened \(url.host() ?? "the page") in the browser."
      })
  }

  @MainActor static func file(
    files: @escaping @Sendable () -> [URL] = { Documents.files(Places.documents) },
    open: @escaping @MainActor @Sendable (URL) throws -> Void = { url in
      guard NSWorkspace.shared.open(url) else { throw Sarvam.Failure("No app here could open that file.") }
    }
  ) -> Tool {
    Tool(
      name: "open_file",
      help: "opens a file from Downloads, Desktop or Documents on this Mac. value is the words that name it, such as resume.",
      run: { value, _ in
        // macOS may stop to ask about a folder, so not on the main thread.
        let all = await Task.detached { files() }.value
        guard let found = Documents.find(value, in: all, types: documents) else {
          throw Sarvam.Failure("I could not find a file with those words in Downloads, Desktop or Documents.")
        }
        try open(found)
        return "Opened \(found.lastPathComponent)."
      })
  }
}
