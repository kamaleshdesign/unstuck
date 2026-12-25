import SwiftUI

/// The approved look, ported from app/globals.css.
enum Theme {
  static let ink = Color(hex: 0x1D1D2F)
  static let soft = Color(hex: 0x55586F)
  static let indigo = Color(hex: 0x2A2CA3)
  static let periwinkle = Color(hex: 0xA9B7F7)
  static let haze = Color(hex: 0xDFE6FF)
  static let mist = Color(hex: 0xF1F4FF)
  static let orange = Color(hex: 0xEE7944)
  static let stop = Color(hex: 0xA8321F)

  static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .custom("Onest", size: size).weight(weight) }
  /// Newsreader light, for questions and results.
  static func serif(_ size: CGFloat) -> Font { Font(serifFont(size)) }

  static func serifFont(_ size: CGFloat) -> CTFont {
    let weightAxis = 0x7767_6874 // "wght"
    let descriptor = CTFontDescriptorCreateWithAttributes([
      kCTFontFamilyNameAttribute: "Newsreader 16pt 16pt", // The name inside the bundled file.
      kCTFontVariationAttribute: [weightAxis: 300],
    ] as CFDictionary)
    return CTFontCreateWithFontDescriptor(descriptor, size, nil)
  }

  /// Makes the two bundled fonts usable by name. Both are under the Open Font License.
  static func registerFonts(in folder: URL) {
    for name in ["Onest", "Newsreader"] {
      CTFontManagerRegisterFontsForURL(folder.appendingPathComponent("\(name).woff2") as CFURL, .process, nil)
    }
  }
}

extension Color {
  init(hex: Int) {
    self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
  }
}
