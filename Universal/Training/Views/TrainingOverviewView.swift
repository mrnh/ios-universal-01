import SwiftUI

/// The current cycle at a glance: the next session, every week with its sessions, and the progress.
struct TrainingOverviewView: View {
    let store: TrainingStore
    let data: TrainingData
    let cycle: Cycle
    /// Opens a session on top of the overview.
    let openSession: (String) -> Void

    /// The numbers the next cycle starts from, while its setup is open.
    @State private var nextCycle: NextCycleSetup?
    @State private var importing = false
    @State private var confirmsImport = false
    @State private var exporting = false
    @State private var importError: String?

    private var variant: ProgramVariant { cycle.variant }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                if cycle.isAborted {
                    abortedSection
                } else {
                    if let next = cycle.activePlan ?? cycle.nextSession {
                        nextUpSection(next)
                    }
                    if cycle.isComplete {
                        cycleCompleteSection
                    }
                }
                ForEach(variant.weeks.indices, id: \.self) { index in
                    weekSection(week: index + 1, plans: variant.weeks[index])
                        .id(index + 1)
                }
                progressSection
            }
            .onAppear {
                // With a session up next, its row at the top is what matters; scrolling to the
                // current week would push it out of view. Otherwise show the current week.
                if cycle.isAborted || (cycle.activePlan ?? cycle.nextSession) == nil {
                    proxy.scrollTo(cycle.currentWeek, anchor: .top)
                }
            }
        }
        .navigationTitle(variant.name)
        // Program names are long ("Russian Masters Program"): a large title would be cut off
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink(value: TrainingRoute.history) {
                    Label("History", systemImage: "clock.arrow.circlepath")
                }
                .accessibilityIdentifier("training.history")
            }
            ToolbarItem(placement: .primaryAction) {
                NavigationLink(value: TrainingRoute.settings) {
                    Label("Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("training.settings")
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Start Extra Session", systemImage: "figure.strengthtraining.traditional") {
                        let plan = SessionPlan.unplanned(key: cycle.nextUnplannedKey)
                        store.update { $0.startSession(plan) }
                        openSession(plan.key)
                    }
                    .disabled(cycle.active != nil || cycle.isAborted)
                    .accessibilityIdentifier("training.startExtra")
                    Button("Start New Cycle…", systemImage: "plus") {
                        nextCycle = NextCycleSetup(numbers: cycle.nextCycleNumbers().mapValues(\.value))
                    }
                    Divider()
                    Button("Export Backup…", systemImage: "square.and.arrow.up") { exporting = true }
                    Button("Import Backup…", systemImage: "square.and.arrow.down") { confirmsImport = true }
                }
                .accessibilityIdentifier("training.menu")
            }
        }
        .sheet(item: $nextCycle) { setup in
            NavigationStack {
                CycleSetupView(store: store, mode: .next(numbers: setup.numbers)) { nextCycle = nil }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { nextCycle = nil }
                        }
                    }
            }
        }
        .confirmationDialog("Replace all training data with the backup?", isPresented: $confirmsImport, titleVisibility: .visible) {
            Button("Choose Backup…", role: .destructive) { importing = true }
        } message: {
            Text("Your cycles and workouts on this iPhone are replaced by the ones in the backup.")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { result in
            importError = importTrainingBackup(result, into: store)
        }
        .fileExporter(
            isPresented: $exporting,
            document: TrainingBackupDocument(data: data),
            contentType: .json,
            defaultFilename: TrainingData.backupFileName()
        ) { _ in }
        .alert("Couldn't Import Backup", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
    }

    // MARK: Sections

    private func nextUpSection(_ plan: SessionPlan) -> some View {
        Section(cycle.active?.key == plan.key ? "In Progress" : "Next Up") {
            NavigationLink(value: TrainingRoute.session(plan.key)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.name)
                        .font(.headline)
                    Text(summary(plan))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
            .accessibilityIdentifier("training.nextUp")
        }
    }

    private var cycleCompleteSection: some View {
        let numbers = cycle.nextCycleNumbers()
        let ids = cycle.primaries.compactMap { $0 }
        return Section {
            ForEach(ids, id: \.self) { id in
                if let number = numbers[id] {
                    LabeledContent(data.exerciseName(id)) {
                        if let increase = number.increase {
                            Text("\(Weight.text(cycle.oneRM[id])) → \(Weight.kg(number.value)) (+\(Weight.text(increase)))")
                        } else if number.result {
                            Text("\(Weight.text(cycle.oneRM[id])) → \(Weight.kg(number.value))")
                        } else {
                            Text("\(Weight.kg(number.value)), kept")
                        }
                    }
                    .monospacedDigit()
                }
            }
            Button("Start Next Cycle") {
                nextCycle = NextCycleSetup(numbers: numbers.mapValues(\.value))
            }
            .accessibilityIdentifier("training.startNextCycle")
        } header: {
            Text("Cycle Complete")
        } footer: {
            Text(variant.increase != nil
                 ? "Suggested 1RMs for the next cycle. You can change them in the next step."
                 : "New 1RMs from the week-\(variant.weekCount) re-test; a lift whose single wasn't ticked keeps its number. You can change them in the next step.")
        }
    }

    private var abortedSection: some View {
        Section {
            Button("Start a New Cycle") {
                nextCycle = NextCycleSetup(numbers: cycle.oneRM)
            }
        } header: {
            Text("Cycle Aborted")
        } footer: {
            Text("This cycle ended on \(TrainingDay.text(cycle.abortedAt ?? cycle.startDate)). Everything you finished stays in your history.")
        }
    }

    private func weekSection(week: Int, plans: [SessionPlan]) -> some View {
        let isCurrent = week == cycle.currentWeek && !cycle.isAborted
        return Section {
            ForEach(plans) { plan in
                NavigationLink(value: TrainingRoute.session(plan.key)) {
                    SessionRow(plan: plan, status: status(plan), summary: summary(plan))
                }
                .accessibilityIdentifier("training.session.\(plan.key)")
            }
        } header: {
            HStack {
                Text("Week \(week)")
                Spacer()
                Text(weekNote(week, isCurrent: isCurrent))
                    .textCase(nil)
            }
            .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        }
    }

    private var progressSection: some View {
        let progress = cycle.progress
        return Section {
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                Text("\(progress.done) of \(progress.total) sessions done")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("training.progress")
            }
            .padding(.vertical, 4)
        } footer: {
            Text("\(TrainingDay.text(cycle.startDate)) – \(TrainingDay.text(cycle.endDate))")
        }
    }

    // MARK: Helpers

    /// The current week shows its dates, the first week when the cycle started, the last week when it ends.
    private func weekNote(_ week: Int, isCurrent: Bool) -> String {
        if isCurrent {
            return "\(TrainingDay.shortText(cycle.weekStart(week))) – \(TrainingDay.shortText(cycle.weekEnd(week)))"
        }
        if week == 1 { return "started \(TrainingDay.shortText(cycle.weekStart(1)))" }
        if week == variant.weekCount { return "ends \(TrainingDay.shortText(cycle.endDate))" }
        return ""
    }

    private func status(_ plan: SessionPlan) -> SessionRow.Status {
        if cycle.isFinished(plan) { return .done }
        if cycle.active?.key == plan.key { return .inProgress }
        if cycle.nextSession?.key == plan.key, cycle.active == nil { return .next }
        return .open
    }

    /// "Squat 6×4 @ 112 kg · Deadlift 6×2 @ 144 kg".
    private func summary(_ plan: SessionPlan) -> String {
        if plan.unplanned { return "Outside the program" }
        let lifts = cycle.mainLifts(plan).compactMap { lift -> String? in
            guard let id = cycle.liftID(lift) else { return nil }
            return "\(data.exerciseName(id)) \(cycle.prescription(lift).text(bodyweight: data.isBodyweight(id)))"
        }
        return lifts.isEmpty ? "Accessory work, group \(plan.group ?? "–")" : lifts.joined(separator: " · ")
    }
}

/// Opening the setup of the next cycle with these numbers.
struct NextCycleSetup: Identifiable {
    let id = UUID()
    var numbers: [String: Double]
}

/// A session in a week: its status, name and main lifts.
private struct SessionRow: View {
    enum Status {
        case done, inProgress, next, open
    }

    let plan: SessionPlan
    let status: Status
    let summary: String

    var body: some View {
        HStack(spacing: 12) {
            statusIcon
                .font(.title3)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.name)
                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(statusText)
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch status {
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .inProgress:
            Image(systemName: "circle.lefthalf.filled").foregroundStyle(.tint)
        case .next:
            Image(systemName: "circle").foregroundStyle(.tint)
        case .open:
            Image(systemName: "circle").foregroundStyle(.tertiary)
        }
    }

    private var statusText: String {
        switch status {
        case .done: "Done"
        case .inProgress: "In progress"
        case .next: "Next up"
        case .open: ""
        }
    }
}
