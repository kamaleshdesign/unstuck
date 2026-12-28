import Foundation
import Testing
@testable import Unstuck

private func at(_ text: String) -> Date {
  let format = DateFormatter()
  format.locale = Locale(identifier: "en_US_POSIX")
  format.dateFormat = "yyyy-MM-dd HH:mm"
  return format.date(from: text)!
}
private let now = at("2026-12-28 14:00")

@Test func codeReadsTheReminderAndSaysItBack() throws {
  let made = try #require(Reminders.read("Call Ravi | 2026-12-29 09:00", now: now))
  #expect(made.title == "Call Ravi" && made.date == at("2026-12-29 09:00"))
  #expect(Reminders.spoken(made.date, now: now) == "Tomorrow, 9 AM")
  #expect(Reminders.spoken(at("2026-12-28 18:30"), now: now) == "Today, 6:30 PM")
  #expect(Reminders.spoken(at("2027-01-05 09:00"), now: now) == "Tuesday 5 January 2027, 9 AM")
  // Past, no time, no title or nonsense: nothing is saved.
  for wrong in ["Call | 2026-12-27 09:00", "Call | tomorrow", "Call", "| 2026-12-29 09:00", "Call | 2026-13-40 09:00"] {
    #expect(Reminders.read(wrong, now: now) == nil, "\(wrong)")
  }
}

@Test func readsTheDateAsItIsPrinted() {
  for printed in ["5 January 2027", "05/01/2027", "05-01-2027", "5 Jan 2027", "5-Jan-2027", "January 5, 2027", "2027-01-05", "05.01.2027"] {
    #expect(Documents.date(printed) == at("2027-01-05 00:00"), "\(printed)")
  }
  #expect(Documents.date("as soon as possible") == nil)
}

@Test func remindsTheDayBeforeOrOnTheDay() {
  #expect(Documents.remindAt(at("2027-01-05 00:00"), now: now) == at("2027-01-04 09:00"))
  #expect(Documents.remindAt(at("2026-12-29 00:00"), now: now) == at("2026-12-29 09:00"))
  #expect(Documents.remindAt(at("2026-12-28 00:00"), now: now) == nil)
  #expect(Documents.remindAt(at("2026-12-01 00:00"), now: now) == nil)
}

@Test @MainActor func aReminderIsSaidBeforeItIsSaved() async throws {
  var order: [String] = []
  let tool = Reminders.tool(now: { now }, save: { title, _ in order.append("saved \(title)") }, announce: { order.append($0) })
  _ = try await tool.run("Call Ravi | 2026-12-29 09:00", nil)
  #expect(order == ["Reminder: Call Ravi. Tomorrow, 9 AM.", "saved Call Ravi"])
  #expect(tool.confirm("Call Ravi | 2026-12-29 09:00") == nil) // Setting a reminder is free.
  await #expect(throws: Sarvam.Failure.self) { _ = try await tool.run("Call Ravi | yesterday", nil) }
  #expect(order.count == 2)
}
