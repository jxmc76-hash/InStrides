# TrainingLog (InStrides iOS) — handover notes

Written 20 Oct 2026 from a chat session. Read this first, then work from the code.

## About the owner
John is non-technical and relies on AI tooling to write and deploy code. Use plain language, give step-by-step instructions, avoid jargon, and give direct answers. Ask him to run things in Xcode only when you can't do it yourself (you can run builds from the Mac; the chat session could not).

## The app
- SwiftUI app for iPhone, iPad and Mac ("Designed for iPad"), iOS 17+. Uses SwiftData, HealthKit, EventKit, Swift Charts.
- Bundle ID `com.johnmccarthy.traininglog`. iCloud container `iCloud.com.johnmccarthy.traininglog` (CloudKit + key-value storage).
- Source folder: `/Users/johnmccarthy/InStrides/TrainingLog-iOS/TrainingLog`. The `.xcodeproj` is one level up, outside the folder the chat could see.
- Four tabs in `ContentView.swift`: Overview (`Views/Grid/GridView.swift`), Log, Plan (`Views/Plan/PlanView.swift`), Trends.

## Data and iCloud (important rules)
- SwiftData models: `TrainingPlan`, `PlanSession` (both in `Models/TrainingPlan.swift`) and `HealthDaySnapshot` (in `Models/HealthData.swift`). The store syncs through CloudKit (`TrainingLogApp.swift`). If CloudKit fails to load, the app silently falls back to a local store and prints `CloudKit container failed` in the console, so check for that line whenever sync seems broken.
- **CloudKit model rules:** every property needs a default value or must be optional; relationships must be optional and have an inverse; no unique constraints. `TrainingPlan.sessions` is a computed wrapper over the optional stored `sessionsStorage` (`originalName: "sessions"` preserves old data), so the rest of the code uses `plan.sessions` as normal.
- **After adding or changing any model field:** run the app from Xcode so the Development schema updates, then deploy it in the CloudKit Console (icloud.developer.apple.com > container > Schema > Deploy Schema Changes…). Without this, released/TestFlight builds don't sync the new field. CD_TrainingPlan, CD_PlanSession and CD_HealthDaySnapshot are all deployed to Production (confirmed 20 Oct 2026).
- `Services/UserStore.swift` keeps settings in UserDefaults. Energy ratings, daily notes, gym weights and effort ratings are also mirrored to iCloud key-value storage (union merge, iCloud wins on conflicts, deletions don't propagate, 1 MB total cap). Column choice, reminder times, session length and calendar event IDs are device-only.
- **Health data on Mac/iPad:** only the iPhone reads Apple Health. It saves the last 12 weeks (84 days) as `HealthDaySnapshot` records in the private CloudKit database. Devices with no local Health data (Mac, iPad without Health) show those snapshots. Logic is in `ContentView.swift` (`syncHealthSnapshots`, `writeSnapshots`, `applySnapshots`) with flags `hasLocalHealthData` and `lastFetch` in `Services/HealthKitManager.swift`. Trends on those devices therefore only cover about 3 months.

## Features built so far
- Plans and sessions: create, edit, delete (long-press a plan header > Delete Plan, or swipe; the alert is delayed 0.4 s so it appears after the context menu closes). Plan list uses `@Query`, so it updates live.
- Sessions auto-complete: `autoMatchSessions()` in PlanView links an unlinked session to a same-day, same-type Health workout and marks it complete.
- Overview shows a "Today / Next" card (`TodayPlanCard` at the bottom of `GridView.swift`).
- Morning reminders for days with incomplete sessions: `scheduleSessionReminders` in `TrainingLogApp.swift`, scheduled from `ContentView`; settings in `Views/Grid/SettingsSheet.swift`.
- Calendar sync (`Services/CalendarSyncManager.swift`): rebuilds the "InStrides Training" calendar from scratch each sync (stable session keys; removes leftovers), removes events when a session or plan is deleted, session length is a setting.
- Calendar file export: long-press a plan > Export Calendar File (`ICSExporter` is at the bottom of `Models/TrainingPlan.swift`). `Services/ICSExporter.swift` is now just a comment and can be deleted.
- Trends charts: month labels under every bar, newest month on the left, sleep chart shows one decimal place, the dotted average line has an explicit range, bars start at the bottom of each chart's own scale (needed for labels to show), empty-state message for the Energy chart.
- iPad/Mac layout: `contentWidth()` helper (bottom of `GridView.swift`) centres content; Trends uses an adaptive grid; iPad orientations enabled in `Info.plist`.

## Known quirks
- New Swift files were not added to the Xcode project during the chat (the project file was out of reach), so new code was placed in existing files. You can add real files properly now.
- A lot of recent code was written without being compiled by the assistant. John reported everything working on iPhone, iPad and Mac as of 19 Oct 2026.
- The monthly charts only show complete months (the current month is excluded by design).

## Ideas John liked
1. Home screen widget showing today's session.
2. TestFlight release: needs an app icon, store description, and a privacy policy that mentions the Health data copy stored in the user's private iCloud.
3. Possible later: back up the remaining device-only settings, delete-propagation for iCloud-synced notes.
