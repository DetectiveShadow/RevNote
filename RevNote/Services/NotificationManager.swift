import Foundation
import SwiftData
import UserNotifications

/// Schedules local notifications for date-based maintenance and document expiry,
/// and fires immediate alerts when an odometer update makes mileage-based items due.
final class NotificationManager {
    static let shared = NotificationManager()
    private let center = UNUserNotificationCenter.current()

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    private struct Pending { var id: String; var title: String; var body: String; var at: Date }

    /// Rebuilds every scheduled reminder. Runs each time the app becomes active, so it must be safe to repeat:
    /// a reminder whose ideal time has already passed (for example maintenance due in 3 days, inside its 7-day
    /// window) goes out once, not again on every launch.
    func rescheduleAll(_ context: ModelContext) {
        let schedules = (try? context.fetch(FetchDescriptor<MaintenanceSchedule>())) ?? []
        let documents = (try? context.fetch(FetchDescriptor<VehicleDocument>())) ?? []
        let appointments = (try? context.fetch(FetchDescriptor<Appointment>())) ?? []
        let vehicles = (try? context.fetch(FetchDescriptor<Vehicle>())) ?? []
        let cal = Calendar.current
        let now = Date.now
        var list: [Pending] = []

        /// `ideal` is when the reminder should go out; `key` identifies one occurrence (it includes the due date).
        func add(id: String, title: String, body: String, ideal: Date, key: String) {
            if ideal > now.addingTimeInterval(30) {
                list.append(Pending(id: id, title: title, body: body, at: ideal))
            } else if !wasSent(key) {
                markSent(key)
                list.append(Pending(id: id, title: title, body: body, at: now.addingTimeInterval(60)))
            }
        }

        for a in appointments where a.notify && !a.isCompleted && a.date > now {
            let who = a.vehicle?.displayName ?? "Your vehicle"
            let place = a.shop.isEmpty ? "" : " at \(a.shop)"
            let time = a.date.formatted(date: .omitted, time: .shortened)
            // The evening before (skipped if that has already passed).
            if let prev = cal.date(byAdding: .day, value: -1, to: a.date),
               let eve = cal.date(bySettingHour: 18, minute: 0, second: 0, of: prev), eve > now {
                list.append(Pending(id: "appt-\(a.id)-eve", title: "Tomorrow: \(a.displayTitle)", body: "\(who)\(place) at \(time).", at: eve))
            }
            // Morning of, or N minutes before.
            let second = a.remindMinutesBefore < 0
                ? (cal.date(bySettingHour: 7, minute: 0, second: 0, of: a.date) ?? a.date)
                : a.date.addingTimeInterval(-Double(a.remindMinutesBefore) * 60)
            if second > now {
                list.append(Pending(id: "appt-\(a.id)-soon",
                                    title: a.remindMinutesBefore < 0 ? "Today: \(a.displayTitle)" : "\(a.displayTitle) at \(time)",
                                    body: "\(who)\(place).", at: second))
            }
        }
        // Warranty coverage ending by date: 60 days ahead.
        for v in vehicles where !v.isRetired {
            for term in v.warrantyTerms {
                let st = WarrantyStatus(term: term, vehicle: v)
                guard let end = st.endDate, end > now, !st.isExpired else { continue }
                let id = "warranty-\(v.id)-\(term.name)"
                add(id: id, title: "\(term.shortName) warranty ends soon",
                    body: "\(v.displayName): coverage ends \(Fmt.date(end))\(st.endMiles.map { " or at " + Fmt.number($0) + " mi" } ?? ""). Get any issues checked before then.",
                    ideal: cal.date(byAdding: .day, value: -60, to: end) ?? end, key: "\(id)-\(Int(end.timeIntervalSince1970))")
            }
        }
        for v in vehicles where !v.isRetired {
            guard let exp = v.registrationExpiry, exp > now else { continue }
            let id = "reg-\(v.id)"
            add(id: id, title: "Registration renewal due",
                body: "\(v.displayName)\(v.plate.isEmpty ? "" : " (" + v.plate.uppercased() + ")"): registration expires \(Fmt.date(exp)).",
                ideal: cal.date(byAdding: .day, value: -30, to: exp) ?? exp, key: "\(id)-\(Int(exp.timeIntervalSince1970))")
        }
        for s in schedules where s.notifyEnabled && !(s.vehicle?.isRetired ?? false) {
            // Already past due: the in-app warning lights show it; don't re-notify on every launch.
            guard let due = s.nextDate, due > now else { continue }
            let id = "schedule-\(s.id)"
            add(id: id, title: "\(s.title) due soon",
                body: "\(s.vehicle?.displayName ?? "Your vehicle") is due on \(Fmt.date(due)).",
                ideal: cal.date(byAdding: .day, value: -7, to: due) ?? due, key: "\(id)-\(Int(due.timeIntervalSince1970))")
        }
        for d in documents where d.remindBeforeExpiry && d.type != .registration && !d.isReplacedInsurance {
            guard let exp = d.expiryDate, exp > now else { continue }
            let name = d.type == .insurance ? (d.insurer.isEmpty ? "Insurance card" : "\(d.insurer) insurance card") : d.title
            let id = "doc-\(d.id)"
            add(id: id, title: "\(name) expires soon",
                body: "\(d.vehicle?.displayName ?? "Your vehicle"): expires \(Fmt.date(exp)).",
                ideal: cal.date(byAdding: .day, value: -14, to: exp) ?? exp, key: "\(id)-\(Int(exp.timeIntervalSince1970))")
        }

        // Mileage check-in: a nudge to enter the odometer when a vehicle hasn't had a reading for a while,
        // so mileage-based reminders and dashboard lights stay accurate. Repeats every N days until updated.
        let d = UserDefaults.standard
        if d.object(forKey: OdometerNudge.enabledKey) == nil || d.bool(forKey: OdometerNudge.enabledKey) {
            let days = max(1, d.integer(forKey: OdometerNudge.daysKey) == 0 ? OdometerNudge.defaultDays : d.integer(forKey: OdometerNudge.daysKey))
            let hour = d.object(forKey: OdometerNudge.hourKey) == nil ? OdometerNudge.defaultHour : d.integer(forKey: OdometerNudge.hourKey)
            for v in vehicles where !v.isRetired {
                let last = (v.odometerReadings ?? []).map(\.date).max() ?? v.createdAt
                if let next = OdometerNudge.nextDate(lastReading: last, everyDays: days, hour: hour, now: now) {
                    let reading = v.odometer > 0 ? " Last reading: \(Fmt.number(v.odometer)) \(v.distanceUnit.abbr) on \(Fmt.date(last))." : ""
                    list.append(Pending(id: "odo-\(v.id)", title: "Update \(v.displayName)'s Mileage",
                                        body: "Enter the current odometer so mileage reminders stay accurate.\(reading)", at: next))
                }
            }
        }

        // iOS keeps only 64 pending local notifications per app: keep the soonest.
        center.removeAllPendingNotificationRequests()
        for p in list.sorted(by: { $0.at < $1.at }).prefix(60) {
            schedule(id: p.id, title: p.title, body: p.body, at: p.at)
        }
    }

    private static let sentKey = "sentReminderKeys"
    private func wasSent(_ key: String) -> Bool {
        (UserDefaults.standard.stringArray(forKey: Self.sentKey) ?? []).contains(key)
    }
    private func markSent(_ key: String) {
        var keys = UserDefaults.standard.stringArray(forKey: Self.sentKey) ?? []
        keys.append(key)
        UserDefaults.standard.set(Array(keys.suffix(500)), forKey: Self.sentKey)
    }

    /// Fires a sample notification a few seconds from now so the user can confirm alerts work.
    func sendTest() async -> Bool {
        guard await requestAuthorization() else { return false }
        let content = UNMutableNotificationContent()
        content.title = "RevNote reminders are on"
        content.body = "This is how maintenance, appointment and warranty reminders will look."
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: "test-\(UUID())", content: content,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
        return true
    }

    /// Call after an odometer change. Alerts once per due mileage target.
    func checkMileage(for vehicle: Vehicle) {
        // Mileage-limited warranty coverage: one alert within 1,000 miles of the limit.
        for term in vehicle.warrantyTerms {
            let st = WarrantyStatus(term: term, vehicle: vehicle)
            guard let limit = st.endMiles, !st.isExpired else { continue }
            let key = "warrantyMileAlert-\(vehicle.id)-\(term.name)-\(Int(limit))"
            if vehicle.odometer >= limit - 1_000, !UserDefaults.standard.bool(forKey: key) {
                UserDefaults.standard.set(true, forKey: key)
                let content = UNMutableNotificationContent()
                content.title = "\(term.shortName) warranty: \(Fmt.number(limit - vehicle.odometer)) mi left"
                content.body = "\(vehicle.displayName) is at \(Fmt.distance(vehicle.odometer, vehicle.distanceUnit)). Coverage ends at \(Fmt.number(limit)) mi."
                content.sound = .default
                center.add(UNNotificationRequest(identifier: key, content: content,
                                                 trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
            }
        }
        for s in vehicle.allSchedules where s.notifyEnabled {
            guard let target = s.nextOdometer, s.mileageAlertSentFor != target else { continue }
            let warnAt = target - max(500, s.intervalDistance * 0.1)
            if vehicle.odometer >= warnAt {
                s.mileageAlertSentFor = target
                let content = UNMutableNotificationContent()
                content.title = vehicle.odometer >= target ? "\(s.title) overdue" : "\(s.title) due soon"
                content.body = "\(vehicle.displayName) is at \(Fmt.distance(vehicle.odometer, vehicle.distanceUnit)); due at \(Fmt.distance(target, vehicle.distanceUnit))."
                content.sound = .default
                center.add(UNNotificationRequest(identifier: "mileage-\(s.id)-\(Int(target))", content: content,
                                                 trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
            }
        }
    }

    private func schedule(id: String, title: String, body: String, at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        center.add(UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }
}

/// Settings and timing for the "update your mileage" reminder.
enum OdometerNudge {
    static let enabledKey = "odometerReminderEnabled"
    static let daysKey = "odometerReminderDays"
    static let hourKey = "odometerReminderHour"
    static let defaultDays = 10
    static let defaultHour = 18

    /// The first `hour`:00 that is a whole multiple of `everyDays` after the last reading and still ahead of `now`.
    static func nextDate(lastReading: Date, everyDays: Int, hour: Int, now: Date) -> Date? {
        let cal = Calendar.current
        var k = 1
        while k < 400 {
            guard let day = cal.date(byAdding: .day, value: everyDays * k, to: cal.startOfDay(for: lastReading)),
                  let at = cal.date(bySettingHour: hour, minute: 0, second: 0, of: day) else { return nil }
            if at > now.addingTimeInterval(60) { return at }
            k += 1
        }
        return nil
    }
}
