import SwiftUI
import SwiftData
import CoreData
import CloudKit
import UserNotifications

@main
struct TrainingLogApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    let container: ModelContainer = {
        let schema = Schema([TrainingPlan.self, PlanSession.self, Injury.self, HealthDaySnapshot.self])
        do {
            let config = ModelConfiguration(
                schema: schema,
                cloudKitDatabase: .private("iCloud.com.johnmccarthy.traininglog")
            )
            return try ModelContainer(for: schema, configurations: config)
        } catch {
            print("CloudKit container failed, falling back to local store: \(error)")
            do {
                let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
                return try ModelContainer(for: schema, configurations: local)
            } catch {
                fatalError("Container error: \(error)")
            }
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    if url.scheme == "traininglog", url.host == "energy" {
                        NotificationCenter.default.post(name: .openEnergyPicker, object: nil)
                    }
                }
        }
        .modelContainer(container)
    }
}

extension Notification.Name {
    static let openEnergyPicker = Notification.Name("openEnergyPicker")
    /// The app colour changed in Settings; redraw everything.
    static let appAccentChanged = Notification.Name("appAccentChanged")
    /// Energy was logged from a notification button; the open app should reload it.
    static let energyLoggedExternally = Notification.Name("energyLoggedExternally")
}

/// Buttons on the energy reminder, so a score can be logged without opening the app.
enum EnergyNotification {
    static let category = "ENERGY"
    static let choices: [(id: String, title: String, score: Int)] = [
        ("energy-3", "😩 Low (3)", 3),
        ("energy-6", "🙂 Okay (6)", 6),
        ("energy-8", "💪 Good (8)", 8),
    ]

    static let typedID = "energy-typed"

    static func register() {
        var actions = choices.map { UNNotificationAction(identifier: $0.id, title: $0.title, options: []) }
        // Any score 1–10, typed straight into the notification.
        actions.append(UNTextInputNotificationAction(
            identifier: typedID, title: "✏️ Another score…", options: [],
            textInputButtonTitle: "Log", textInputPlaceholder: "Energy 1–10"))
        let category = UNNotificationCategory(identifier: category, actions: actions, intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }
}

class AppDelegate: NSObject, UIApplicationDelegate, @preconcurrency UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        EnergyNotification.register()
        SyncMonitor.shared.start()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        guard response.notification.request.identifier.hasPrefix("energy-reminder") else {
            completionHandler()
            return
        }
        var score = EnergyNotification.choices.first(where: { $0.id == response.actionIdentifier })?.score
        if response.actionIdentifier == EnergyNotification.typedID,
           let typed = (response as? UNTextInputNotificationResponse)?.userText,
           let n = Int(typed.trimmingCharacters(in: .whitespacesAndNewlines)) {
            score = (1...10).contains(n) ? n : nil
        }
        if let score {
            // Logged straight from the notification: save it without opening the picker.
            Task { @MainActor in
                UserStore().setEnergy(score, for: Calendar.current.startOfDay(for: .now))
                NotificationCenter.default.post(name: .energyLoggedExternally, object: nil)
                completionHandler()
            }
            return
        }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .openEnergyPicker, object: nil)
        }
        completionHandler()
    }
}

/// Schedules the morning energy reminder for the next 12 days, one notification per day,
/// leaving out today if energy is already logged. (A single repeating notification can't
/// skip a day.) Rescheduled each time the app opens or today's energy is logged.
func scheduleEnergyReminder(time: Date, loggedToday: Bool) async {
    let center = UNUserNotificationCenter.current()
    let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    guard granted else { return }

    let pending = await center.pendingNotificationRequests()
    center.removePendingNotificationRequests(
        withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("energy-reminder") })

    let cal = Calendar.current
    let hour = cal.component(.hour, from: time)
    let minute = cal.component(.minute, from: time)
    let idFormatter = DateFormatter()
    idFormatter.dateFormat = "yyyy-MM-dd"
    let today = cal.startOfDay(for: .now)

    for offset in 0..<12 {
        guard let day = cal.date(byAdding: .day, value: offset, to: today),
              let fire = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day),
              fire > Date(), !(offset == 0 && loggedToday) else { continue }

        let content = UNMutableNotificationContent()
        content.title = "Training Log"
        content.body = "How's your energy today? Press and hold to answer without opening the app."
        content.sound = .default
        content.categoryIdentifier = EnergyNotification.category
        content.userInfo = ["url": "traininglog://energy"]

        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let request = UNNotificationRequest(
            identifier: "energy-reminder-\(idFormatter.string(from: day))",
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
        try? await center.add(request)
    }
}

struct SessionReminderItem: Sendable {
    let date: Date
    let type: String
    let target: String
}

/// Schedules a morning notification for each upcoming day that has planned sessions.
func scheduleSessionReminders(items: [SessionReminderItem], enabled: Bool, time: Date) async {
    let center = UNUserNotificationCenter.current()

    let pending = await center.pendingNotificationRequests()
    let oldIDs = pending.map(\.identifier).filter { $0.hasPrefix("session-reminder-") }
    center.removePendingNotificationRequests(withIdentifiers: oldIDs)

    guard enabled, !items.isEmpty else { return }
    let settings = await center.notificationSettings()
    guard settings.authorizationStatus == .authorized else { return }

    let cal = Calendar.current
    let hour = cal.component(.hour, from: time)
    let minute = cal.component(.minute, from: time)
    let idFormatter = DateFormatter()
    idFormatter.dateFormat = "yyyy-MM-dd"

    let byDay = Dictionary(grouping: items) { cal.startOfDay(for: $0.date) }
    // iOS allows 64 pending notifications; keep room for 12 energy reminders.
    for day in byDay.keys.sorted().prefix(50) {
        guard let fireDate = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day),
              fireDate > Date() else { continue }
        let sessions = (byDay[day] ?? []).sorted { $0.date < $1.date }

        let content = UNMutableNotificationContent()
        content.title = sessions.count == 1 ? "Today's session" : "Today's sessions"
        content.body = sessions
            .map { $0.target.isEmpty ? $0.type : "\($0.type): \($0.target)" }
            .joined(separator: "\n")
        content.sound = .default

        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(
            identifier: "session-reminder-\(idFormatter.string(from: day))",
            content: content, trigger: trigger)
        try? await center.add(request)
    }
}

// MARK: - iCloud sync status

/// Watches iCloud sync for plans, injuries and Health copies, so problems are visible
/// rather than silent (Settings, and a warning on Overview).
@Observable
@MainActor
final class SyncMonitor {
    static let shared = SyncMonitor()

    private(set) var lastSuccess: Date? = nil
    private(set) var problem: String? = nil
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { note in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event, event.endDate != nil else { return }
            let succeeded = event.succeeded
            let message = event.error.map(Self.describe)
            let end = event.endDate
            Task { @MainActor in
                let monitor = SyncMonitor.shared
                if succeeded {
                    monitor.lastSuccess = end
                    monitor.problem = nil
                } else if let message {
                    monitor.problem = message
                }
            }
        }
    }

    /// A plain-English version of a sync error.
    nonisolated static func describe(_ error: Error) -> String {
        var detail = error.localizedDescription
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain, ns.code == 134400 {
            return "iCloud isn't signed in on this device, so changes aren't syncing. Check Settings → your name → iCloud."
        }
        if let ck = error as? CKError {
            if let first = ck.partialErrorsByItemID?.values.first {
                detail = first.localizedDescription
            }
            switch ck.code {
            case .notAuthenticated: return "Not signed in to iCloud on this device."
            case .quotaExceeded: return "Your iCloud storage is full."
            case .networkUnavailable, .networkFailure: return "No internet connection, so changes are waiting to sync."
            default: break
            }
        }
        let all = "\(error)"
        if all.contains("production schema") || detail.contains("schema") {
            return "iCloud is rejecting a new kind of data. A field needs adding in the CloudKit Console."
        }
        return "iCloud sync hit a problem: \(detail)"
    }
}
