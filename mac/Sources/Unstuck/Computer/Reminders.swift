import EventKit

/// Reminders, in the Mac's own Reminders app. Code reads the time and says it back before saving.
enum Reminders {
  private static func formatter(_ format: String) -> DateFormatter {
    let made = DateFormatter()
    made.locale = Locale(identifier: "en_US_POSIX")
    made.dateFormat = format
    made.isLenient = false
    return made
  }

  /// "Call Ravi | 2026-12-29 09:00". Nil unless there is a title and a time still to come.
  static func read(_ value: String?, now: Date) -> (title: String, date: Date)? {
    let parts = (value ?? "").split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    guard parts.count == 2, !parts[0].isEmpty, let date = formatter("yyyy-MM-dd HH:mm").date(from: parts[1]), date > now else { return nil }
    return (parts[0], date)
  }

  /// The model picks a day when none was said.
  static func saidWhen(_ words: String) -> Bool {
    words.range(of: #"\b(today|tonight|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday|morning|afternoon|evening|night|noon|midnight|week|month|year|hours?|minutes?|days?|january|february|april|june|july|august|september|october|november|december|\d+(st|nd|rd|th)|\d{1,2}\s*(am|pm|a\.m|p\.m)|\d{1,2}:\d{2}|at \d{1,2}|march \d|\d march|may \d|\d may)\b|\d{1,4}[/-]\d{1,2}"#,
                options: [.regularExpression, .caseInsensitive]) != nil
  }

  /// "Tomorrow, 9 AM"
  static func spoken(_ date: Date, now: Date) -> String {
    let calendar = Calendar.current
    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 2
    let day = days == 0 ? "Today" : days == 1 ? "Tomorrow" : formatter("EEEE d MMMM yyyy").string(from: date)
    let time = formatter(calendar.component(.minute, from: date) == 0 ? "h a" : "h:mm a").string(from: date)
    return "\(day), \(time)"
  }

  @MainActor static func tool(
    now: @escaping @MainActor @Sendable () -> Date = { Date() },
    save: @escaping @MainActor @Sendable (String, Date) async throws -> Void = { try await Reminders.save($0, at: $1) },
    announce: @escaping @MainActor @Sendable (String) async throws -> Void
  ) -> Tool {
    Tool(
      name: "set_reminder",
      help: "value is the title, a vertical bar, then the day and time as YYYY-MM-DD HH:MM worked out from NOW, such as Call Ravi | 2026-12-29 09:00. Use 09:00 when only a day was said. When no day was said, ask for it first. It needs no app: open nothing.",
      run: { value, _ in
        guard let made = read(value, now: now()) else { throw Sarvam.Failure("I need what to remind you of, and a day and time still to come.") }
        let when = spoken(made.date, now: now())
        try await announce("Reminder: \(made.title). \(when).")
        try await save(made.title, made.date)
        return "Set the reminder for \(when)."
      })
  }

  @MainActor static func save(_ title: String, at date: Date) async throws {
    let store = EKEventStore()
    guard try await store.requestFullAccessToReminders() else {
      throw Sarvam.Failure("Allow Reminders for Unstuck in System Settings, Privacy and Security.")
    }
    let reminder = EKReminder(eventStore: store)
    reminder.title = title
    guard let list = store.defaultCalendarForNewReminders() else { throw Sarvam.Failure("The Reminders app has no list to put it in.") }
    reminder.calendar = list
    reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    reminder.addAlarm(EKAlarm(absoluteDate: date))
    try store.save(reminder, commit: true)
  }

  /// "Lunch with Ravi | 2027-01-02 13:00 | 60". An hour when no length was said, a day at most.
  static func readEvent(_ value: String?, now: Date) -> (title: String, date: Date, minutes: Int)? {
    var parts = (value ?? "").split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    var minutes = 60
    if parts.count == 3 {
      guard let said = Int(parts.removeLast()), (1...1440).contains(said) else { return nil }
      minutes = said
    }
    return read(parts.joined(separator: "|"), now: now).map { ($0.title, $0.date, minutes) }
  }

  /// Nobody is invited, so nothing is sent to anyone.
  @MainActor static func eventTool(
    now: @escaping @MainActor @Sendable () -> Date = { Date() },
    save: @escaping @MainActor @Sendable (String, Date, Int) async throws -> Void = { try await saveEvent($0, at: $1, minutes: $2) },
    announce: @escaping @MainActor @Sendable (String) async throws -> Void
  ) -> Tool {
    Tool(
      name: "add_event",
      help: "puts a meeting or event in the calendar. value is the title, a vertical bar, the day and time as YYYY-MM-DD HH:MM worked out from NOW, and if a length was said, a bar and the minutes, such as Lunch with Ravi | 2027-01-02 13:00 | 60. When no day was said, ask for it first. It needs no app: open nothing.",
      run: { value, _ in
        guard let made = readEvent(value, now: now()) else { throw Sarvam.Failure("I need a title, and a day and time still to come.") }
        let when = spoken(made.date, now: now())
        try await announce("Calendar: \(made.title). \(when), \(made.minutes) minutes.")
        try await save(made.title, made.date, made.minutes)
        return "Added it to your calendar for \(when)."
      })
  }

  @MainActor static func saveEvent(_ title: String, at date: Date, minutes: Int) async throws {
    let store = EKEventStore()
    guard try await store.requestFullAccessToEvents() else {
      throw Sarvam.Failure("Allow Calendars for Unstuck in System Settings, Privacy and Security.")
    }
    let event = EKEvent(eventStore: store)
    event.title = title
    event.startDate = date
    event.endDate = date.addingTimeInterval(Double(minutes) * 60)
    guard let calendar = store.defaultCalendarForNewEvents else { throw Sarvam.Failure("The Calendar app has no calendar to put it in.") }
    event.calendar = calendar
    try store.save(event, span: .thisEvent)
  }
}
