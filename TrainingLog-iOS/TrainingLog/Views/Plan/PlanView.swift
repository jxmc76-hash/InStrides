import SwiftUI
import SwiftData
import UIKit

struct PlanView: View {
    @Environment(HealthKitManager.self) private var hk
    @Environment(\.modelContext) private var context
    @EnvironmentObject var userStore: UserStore
    @EnvironmentObject var todoStore: TodoStore
    @Query private var allPlans: [TrainingPlan]
    /// Active plans. Archived ones are listed separately and left out of matching and the calendar.
    private var plans: [TrainingPlan] { allPlans.filter { !$0.isArchived }.sorted { $0.startDate < $1.startDate } }
    private var archivedPlans: [TrainingPlan] {
        allPlans.filter(\.isArchived).sorted { ($0.archivedAt ?? .distantPast) > ($1.archivedAt ?? .distantPast) }
    }
    @Environment(UndoCenter.self) private var undoCenter
    @State private var showArchived = false
    @State private var showAddPlan = false
    /// Plans whose sessions are showing; the rest show just their summary. Kept on this device.
    @AppStorage("expandedPlans") private var expandedPlansRaw = ""
    /// Plans whose "archive it?" offer was turned down.
    @AppStorage("declinedArchiveOffers") private var declinedArchiveRaw = ""
    @State private var showDescribePlan = false
    @State private var textPlan: TrainingPlan? = nil
    @State private var isSyncingCalendar = false
    @State private var showAddSession: TrainingPlan? = nil
    @State private var linkSession: (plan: TrainingPlan, session: PlanSession)? = nil
    @State private var editPlan: TrainingPlan? = nil
    @State private var editSession: PlanSession? = nil
    @State private var tablePlan: TrainingPlan? = nil
    @State private var planToDelete: TrainingPlan? = nil
    @State private var showDeleteAlert = false
    private let haptic = UIImpactFeedbackGenerator(style: .medium)

    var body: some View {
        NavigationStack {
            if allPlans.isEmpty {
                emptyState
            } else {
                planList
                    .contentWidth(760)
                    .background(Color(.systemGroupedBackground))
            }
        }
        .sheet(isPresented: $showAddPlan) {
            AddPlanSheet { plan in
                context.insert(plan)
                try? context.save()
            }
        }
        .sheet(isPresented: $showDescribePlan) {
            NaturalLanguagePlanSheet(plan: nil)
        }
        .sheet(item: $textPlan) { plan in
            NaturalLanguagePlanSheet(plan: plan)
        }
        .task(id: "\(hk.dailyData.count)-\(plans.reduce(0) { $0 + $1.sessions.count })") {
            autoMatchSessions()
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("No Training Plans")
                .font(.title2.bold())
            Text("Create a plan and add sessions to track your training.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button { showDescribePlan = true } label: {
                Label("Describe a Plan", systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent)
            Button("Create Plan Manually") { showAddPlan = true }
            Spacer()
        }
        .navigationTitle("Plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { addPlanMenu }
        }
    }

    private var addPlanMenu: some View {
        Menu {
            Button { showDescribePlan = true } label: {
                Label("Describe a Plan…", systemImage: "sparkles")
            }
            Button { showAddPlan = true } label: {
                Label("New Plan", systemImage: "calendar.badge.plus")
            }
        } label: {
            Image(systemName: "plus")
        }
    }

    @ViewBuilder
    private var planList: some View {
        List {
            ForEach(plansToOfferArchive) { plan in
                archiveOffer(plan)
            }
            ForEach(plans) { plan in
                Section {
                    planHeader(plan)
                        .swipeActions(edge: .leading) {
                            Button {
                                withAnimation { archive(plan) }
                            } label: {
                                Label("Archive", systemImage: "archivebox")
                            }
                            .tint(.indigo)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                planToDelete = plan
                                showDeleteAlert = true
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    sessionsToggle(plan)
                    if isExpanded(plan) {
                    ForEach(todayFirst(plan.sessions)) { session in
                        sessionRow(session, plan: plan)
                            .swipeActions(edge: .leading) {
                                if !session.isComplete {
                                    Button {
                                        session.isSkipped.toggle()
                                        try? context.save()
                                    } label: {
                                        Label(session.isSkipped ? "Unskip" : "Skip",
                                              systemImage: session.isSkipped ? "arrow.uturn.backward" : "forward.end")
                                    }
                                    .tint(.gray)
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    deleteSession(session, from: plan)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                    Button {
                        showAddSession = plan
                    } label: {
                        Label("Add Session", systemImage: "plus.circle")
                            .font(.subheadline)
                    }
                    }
                }
            }
            if plans.isEmpty {
                Section {
                    Text("No active plans. Tap + to start one.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            archivedSection
        }
        .navigationTitle("Plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    Task { await syncCalendar() }
                } label: {
                    if isSyncingCalendar {
                        ProgressView().scaleEffect(0.7)
                    } else {
                        Image(systemName: "calendar.badge.plus")
                    }
                }
                .disabled(isSyncingCalendar || plans.isEmpty)
            }
            ToolbarItem(placement: .topBarTrailing) { addPlanMenu }
        }
        .sheet(item: $showAddSession) { plan in
            AddSessionSheet(plan: plan)
        }
        .sheet(item: Binding(
            get: { linkSession.map { LinkItem(plan: $0.plan, session: $0.session) } },
            set: { _ in linkSession = nil }
        )) { item in
            LinkWorkoutSheet(plan: item.plan, session: item.session,
                             workouts: hk.dailyData.flatMap(\.workouts))
        }
        .sheet(item: $editPlan) { plan in
            EditPlanSheet(plan: plan)
        }
        .sheet(item: $editSession) { session in
            EditSessionSheet(session: session)
        }
        .sheet(item: $tablePlan) { plan in
            EditPlanTableSheet(plan: plan)
        }
        .alert("Delete Plan?", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                if let plan = planToDelete { deletePlan(plan) }
                planToDelete = nil
            }
            Button("Cancel", role: .cancel) { planToDelete = nil }
        } message: {
            Text(planToDelete.map { "\($0.title) and all its sessions will be permanently deleted." } ?? "")
        }
    }

    // MARK: - Showing and hiding a plan's sessions

    /// A key that stays the same for a plan across launches (sorted keys keep the encoding stable).
    private func planKey(_ plan: TrainingPlan) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(plan.persistentModelID))?.base64EncodedString() ?? plan.title
    }

    private var expandedPlans: Set<String> {
        Set(expandedPlansRaw.split(separator: "\n").map(String.init))
    }

    private func isExpanded(_ plan: TrainingPlan) -> Bool {
        expandedPlans.contains(planKey(plan))
    }

    private func toggleExpanded(_ plan: TrainingPlan) {
        var set = expandedPlans
        let key = planKey(plan)
        if set.contains(key) { set.remove(key) } else { set.insert(key) }
        expandedPlansRaw = set.sorted().joined(separator: "\n")
    }

    /// "Show 12 sessions" / "Hide sessions" row under each plan's summary.
    private func sessionsToggle(_ plan: TrainingPlan) -> some View {
        let expanded = isExpanded(plan)
        let count = plan.sessions.count
        let next = plan.sessions
            .filter { !$0.isComplete && !$0.isSkipped && $0.date >= Calendar.current.startOfDay(for: .now) }
            .min { $0.date < $1.date }
        return Button {
            withAnimation { toggleExpanded(plan) }
        } label: {
            HStack {
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.caption.bold())
                    .frame(width: 14)
                Text(expanded ? "Hide sessions" : "Show \(count) session\(count == 1 ? "" : "s")")
                Spacer()
                if !expanded, let next {
                    Text("Next: \(fmtDate(next.date))")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
            .foregroundStyle(Color.appTeal)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func planHeader(_ plan: TrainingPlan) -> some View {
        // Skipped sessions don't count towards (or against) completion.
        let total = plan.sessions.filter { !$0.isSkipped }.count
        let done = plan.sessions.filter(\.isComplete).count
        let race = plan.endDate
        let daysLeft = max(0, Calendar.current.dateComponents([.day], from: .now, to: race).day ?? 0)
        let pct = total > 0 ? done * 100 / total : 0
        let progress = total > 0 ? Double(done) / Double(total) : 0.0

        HStack(alignment: .top) {
            Button {
                editPlan = plan
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(plan.title).font(.headline)
                    HStack(spacing: 20) {
                        stat("\(daysLeft)", label: "days left")
                        stat("\(done)/\(total)", label: "sessions")
                        stat("\(pct)%", label: "complete")
                    }
                    ProgressView(value: progress)
                        .tint(.appTeal)
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                textPlan = plan
            } label: {
                Image(systemName: "sparkles")
                    .foregroundStyle(.appTeal)
                    .padding(.top, 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Change plan by describing it")

            Button {
                tablePlan = plan
            } label: {
                Image(systemName: "tablecells")
                    .foregroundStyle(.appTeal)
                    .padding(.top, 4)
            }
            .buttonStyle(.plain)
            .padding(.leading, 12)
        }
        .contextMenu {
            Button {
                textPlan = plan
            } label: {
                Label("Change by Describing…", systemImage: "sparkles")
            }
            ShareLink(item: ICSExporter.fileURL(for: plan)) {
                Label("Export Calendar File", systemImage: "square.and.arrow.up")
            }
            Button {
                withAnimation { archive(plan) }
            } label: {
                Label("End & Archive Plan", systemImage: "archivebox")
            }
            Button(role: .destructive) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    planToDelete = plan
                    showDeleteAlert = true
                }
            } label: {
                Label("Delete Plan", systemImage: "trash")
            }
        }
    }

    // MARK: - Archiving

    /// Active plans that ended over a week ago and whose archive offer hasn't been declined.
    private var plansToOfferArchive: [TrainingPlan] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let declined = Set(declinedArchiveRaw.split(separator: "\n").map(String.init))
        return plans.filter { $0.endDate < cutoff && !declined.contains(planKey($0)) }
    }

    private func archiveOffer(_ plan: TrainingPlan) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Label("\(plan.title) ended on \(Self.shortDateFmt.string(from: plan.endDate)).",
                      systemImage: "flag.checkered")
                    .font(.subheadline.bold())
                Text("Archive it to tidy up your plans? You can restore it at any time.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Archive") { withAnimation { archive(plan) } }
                        .buttonStyle(.borderedProminent)
                    Button("Not now") {
                        withAnimation {
                            declinedArchiveRaw = (declinedArchiveRaw.isEmpty ? "" : declinedArchiveRaw + "\n") + planKey(plan)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .font(.subheadline)
            }
            .padding(.vertical, 4)
        }
    }

    /// Ends the plan today (if it hadn't already ended), archives it and takes its sessions
    /// off the calendar. Sessions are kept, so restoring brings everything back.
    private func archive(_ plan: TrainingPlan) {
        let ids = CalendarSyncManager.shared.removeEvents(
            for: plan.sessions, eventIDs: userStore.calendarEventsBySessionKey)
        userStore.setCalendarEventIDs(ids)
        let originalEnd = plan.endDate
        if plan.endDate > .now { plan.endDate = .now }
        plan.archivedAt = .now
        try? context.save()
        undoCenter.show("Archived \(plan.title)") {
            withAnimation {
                plan.archivedAt = nil
                plan.endDate = originalEnd
                try? context.save()
            }
        }
    }

    // MARK: - Deleting with undo

    /// What's needed to put a deleted session back.
    private struct SessionCopy {
        let date: Date, type: String, target: String
        let isComplete: Bool, isSkipped: Bool, linkedWorkoutID: UUID?

        init(_ s: PlanSession) {
            date = s.date; type = s.type; target = s.target
            isComplete = s.isComplete; isSkipped = s.isSkipped; linkedWorkoutID = s.linkedWorkoutID
        }

        func make() -> PlanSession {
            let s = PlanSession(date: date, type: type, target: target)
            s.isComplete = isComplete
            s.isSkipped = isSkipped
            s.linkedWorkoutID = linkedWorkoutID
            return s
        }
    }

    private func deleteSession(_ session: PlanSession, from plan: TrainingPlan) {
        let copy = SessionCopy(session)
        let ids = CalendarSyncManager.shared.removeEvents(
            for: [session], eventIDs: userStore.calendarEventsBySessionKey)
        userStore.setCalendarEventIDs(ids)
        context.delete(session)
        try? context.save()
        undoCenter.show("Session deleted") {
            plan.sessions.append(copy.make())
            try? context.save()
        }
    }

    private func deletePlan(_ plan: TrainingPlan) {
        let title = plan.title, start = plan.startDate, end = plan.endDate, archivedAt = plan.archivedAt
        let sessions = plan.sessions.map(SessionCopy.init)
        let ids = CalendarSyncManager.shared.removeEvents(
            for: plan.sessions, eventIDs: userStore.calendarEventsBySessionKey)
        userStore.setCalendarEventIDs(ids)
        context.delete(plan)
        try? context.save()
        undoCenter.show("Deleted \(title)") {
            let restored = TrainingPlan(title: title, startDate: start, endDate: end)
            restored.archivedAt = archivedAt
            context.insert(restored)
            restored.sessions = sessions.map { $0.make() }
            try? context.save()
        }
    }

    private func restore(_ plan: TrainingPlan) {
        plan.archivedAt = nil
        try? context.save()
    }

    private static let shortDateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "d MMM yy"; return f
    }()

    @ViewBuilder
    private var archivedSection: some View {
        if !archivedPlans.isEmpty {
            Section {
                if showArchived {
                    ForEach(archivedPlans) { plan in
                        archivedRow(plan)
                    }
                }
            } header: {
                Button {
                    withAnimation { showArchived.toggle() }
                } label: {
                    HStack {
                        Image(systemName: showArchived ? "chevron.down" : "chevron.right")
                            .font(.caption.bold())
                        Text("Archived (\(archivedPlans.count))")
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func archivedRow(_ plan: TrainingPlan) -> some View {
        let total = plan.sessions.filter { !$0.isSkipped }.count
        let done = plan.sessions.filter(\.isComplete).count
        return VStack(alignment: .leading, spacing: 4) {
            Text(plan.title).font(.subheadline.bold())
            Text("\(Self.shortDateFmt.string(from: plan.startDate)) – \(Self.shortDateFmt.string(from: plan.endDate)) · \(done)/\(total) sessions done")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .swipeActions(edge: .leading) {
            Button {
                restore(plan)
            } label: {
                Label("Restore", systemImage: "arrow.uturn.backward")
            }
            .tint(.appTeal)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                planToDelete = plan
                showDeleteAlert = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .contextMenu {
            Button {
                restore(plan)
            } label: {
                Label("Restore Plan", systemImage: "arrow.uturn.backward")
            }
            ShareLink(item: ICSExporter.fileURL(for: plan)) {
                Label("Export Calendar File", systemImage: "square.and.arrow.up")
            }
            Button(role: .destructive) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    planToDelete = plan
                    showDeleteAlert = true
                }
            } label: {
                Label("Delete Plan", systemImage: "trash")
            }
        }
    }

    private func stat(_ value: String, label: String) -> some View {
        VStack(alignment: .center, spacing: 2) {
            Text(value).font(.title3.bold()).foregroundStyle(.appTeal)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func sessionRow(_ session: PlanSession, plan: TrainingPlan) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(session.isComplete ? Color.green : session.isSkipped ? Color.secondary.opacity(0.4) : sessionColor(session.type))
                .frame(width: 10, height: 10)

            Button {
                editSession = session
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(fmtDate(session.date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Label(session.type.uppercased(), systemImage: WorkoutType(rawValue: session.type)?.icon ?? "circle")
                            .font(.caption.bold())
                            .foregroundStyle(sessionColor(session.type))
                    }
                    Text(session.target)
                        .font(.subheadline)
                        .lineLimit(2)
                        .strikethrough(session.isSkipped)
                        .foregroundStyle(session.isSkipped ? .secondary : .primary)
                    if session.isSkipped {
                        Text("Skipped")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }

                    sessionTodos(session)

                    if session.isComplete, let wid = session.linkedWorkoutID,
                       let wo = hk.dailyData.flatMap(\.workouts).first(where: { $0.id == wid }) {
                        linkedWorkoutSummary(wo)
                    } else if session.isComplete || isPast(session.date) {
                        Button("Link workout →") {
                            linkSession = (plan, session)
                        }
                        .font(.caption)
                        .foregroundStyle(.appTeal)
                        .buttonStyle(.plain)
                    }
                }
            }
            .buttonStyle(.plain)

            Button {
                haptic.impactOccurred()
                session.isComplete.toggle()
                if session.isComplete { session.isSkipped = false }
                try? context.save()
            } label: {
                Image(systemName: session.isComplete ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(session.isComplete ? .green : .secondary)
                    .font(.title3)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 2)
    }

    /// Improvement notes for this session: the ones written after it, or, for an upcoming
    /// session, the latest open one from the same kind of workout.
    @ViewBuilder
    private func sessionTodos(_ session: PlanSession) -> some View {
        let open = todoStore.openItems
        if let wid = session.linkedWorkoutID, case let notes = open.filter({ $0.workoutID == wid }), !notes.isEmpty {
            ForEach(notes) { note in
                Label(note.text, systemImage: "lightbulb")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }
        } else if !session.isComplete, session.date >= Calendar.current.startOfDay(for: .now),
                  let last = open.first(where: { $0.workoutType == session.type.uppercased() }) {
            Label("Last time: \(last.text)", systemImage: "lightbulb")
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(2)
        }
    }

    @ViewBuilder
    private func linkedWorkoutSummary(_ wo: HealthWorkout) -> some View {
        let timeFmt: DateFormatter = {
            let f = DateFormatter(); f.dateFormat = "h:mm a"; return f
        }()
        HStack(spacing: 6) {
            Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
            Text(timeFmt.string(from: wo.startDate))
            Text("·")
            Text("\(wo.durationMinutes) min")
            if let km = wo.distanceKm {
                Text("·")
                Text(String(format: "%.2f km", km))
            }
            if let pace = wo.avgPacePerKm {
                Text("·")
                Text(pace)
            }
            if let cal = wo.calories {
                Text("·")
                Text("\(Int(cal)) kcal")
            }
        }
        .font(.caption)
        .foregroundStyle(.green)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func sessionColor(_ type: String) -> Color {
        WorkoutType(rawValue: type)?.color ?? .appTeal
    }

    private func isPast(_ date: Date) -> Bool {
        date < Calendar.current.startOfDay(for: .now)
    }

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f
    }()

    private func fmtDate(_ date: Date) -> String {
        Self.dateFmt.string(from: date)
    }

    private func todayFirst(_ sessions: [PlanSession]) -> [PlanSession] {
        let cal = Calendar.current
        return sessions.sorted { lhs, rhs in
            let lhsToday = cal.isDateInToday(lhs.date)
            let rhsToday = cal.isDateInToday(rhs.date)
            if lhsToday != rhsToday { return lhsToday }
            return lhs.date < rhs.date
        }
    }

    /// Links unlinked sessions to a same-day, same-type workout from Apple Health
    /// and marks them complete.
    private func autoMatchSessions() {
        let cal = Calendar.current
        let allWorkouts = hk.dailyData.flatMap(\.workouts)
        guard !allWorkouts.isEmpty else { return }
        var used = Set(plans.flatMap(\.sessions).compactMap(\.linkedWorkoutID))
        var changed = false

        for plan in plans {
            for session in plan.sessions.sorted(by: { $0.date < $1.date })
            where session.linkedWorkoutID == nil && !session.isSkipped {
                guard let type = WorkoutType(rawValue: session.type.uppercased()) else { continue }
                let match = allWorkouts
                    .filter { !used.contains($0.id) && $0.type == type
                              && cal.isDate($0.startDate, inSameDayAs: session.date) }
                    .min { abs($0.startDate.timeIntervalSince(session.date))
                         < abs($1.startDate.timeIntervalSince(session.date)) }
                if let match {
                    session.linkedWorkoutID = match.id
                    session.isComplete = true
                    used.insert(match.id)
                    changed = true
                }
            }
        }
        if changed { try? context.save() }
    }

    private func syncCalendar() async {
        isSyncingCalendar = true
        let updated = await CalendarSyncManager.shared.sync(
            plans: plans,
            eventIDs: userStore.calendarEventsBySessionKey,
            lengthMinutes: userStore.sessionLengthMinutes)
        userStore.setCalendarEventIDs(updated)
        isSyncingCalendar = false
    }
}

struct LinkItem: Identifiable {
    let id = UUID()
    let plan: TrainingPlan
    let session: PlanSession
}
