import CoreLocation
import XCTest
@testable import Tick

final class TickTests: XCTestCase {
    @MainActor
    func testAlphabeticalPickerTracksRenamesWithoutChangingSelectionOrSpaceOrder() async throws {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }
        let projects = [
            TickProject(name: "Project 10", sortOrder: 0),
            TickProject(name: "Beam", sortOrder: 1),
            TickProject(name: "alpha", sortOrder: 2),
            TickProject(name: "Project 2", sortOrder: 3),
            TickProject(name: "Archived", isArchived: true, sortOrder: 4)
        ]
        let store = TickDataStore(fileURL: fileURL)
        try await store.save(TickStorageSnapshot(projects: projects, sessions: []))
        let model = TickViewModel(store: store)
        await model.loadIfNeeded()
        model.selectedProjectID = projects[0].id
        XCTAssertEqual(model.alphabeticalActiveProjects.map(\.name), ["alpha", "Beam", "Project 2", "Project 10"])
        let renamed = await model.updateProjectName(id: projects[0].id, name: "Aardvark")
        XCTAssertTrue(renamed)
        XCTAssertEqual(model.alphabeticalActiveProjects.map(\.name), ["Aardvark", "alpha", "Beam", "Project 2"])
        XCTAssertEqual(model.activeProjects.map(\.id), Array(projects.prefix(4)).map(\.id))
        XCTAssertEqual(model.selectedProjectID, projects[0].id)
    }

    func testTimerDurationFormattingMatchesAcrossDevicePresentations() {
        XCTAssertEqual(TickDurationFormatter.timerString(from: 0), "0:00")
        XCTAssertEqual(TickDurationFormatter.timerString(from: 1_106), "18:26")
        XCTAssertEqual(TickDurationFormatter.timerString(from: 4_706), "1:18:26")
    }

    func testProjectAccentAssignmentUsesVisibleProjectOrderForUniqueColors() {
        let projectIDs = [
            UUID(uuidString: "00000000-0000-0000-0000-000000000101")!,
            UUID(uuidString: "00000000-0000-0000-0000-000000000102")!,
            UUID(uuidString: "00000000-0000-0000-0000-000000000103")!,
            UUID(uuidString: "00000000-0000-0000-0000-000000000104")!
        ]

        XCTAssertEqual(
            projectIDs.map { TickProjectAccent.index(for: $0, among: projectIDs) },
            [0, 1, 2, 3]
        )
    }

    func testProjectAccentResolvesPaletteCollisionsWithinProjectSet() {
        var projectIDsByAccentIndex: [Int: TickProject.ID] = [:]
        var collidingProjectIDs: [TickProject.ID] = []

        for value in 0..<1_000 {
            let projectID = UUID(uuidString: String(format: "00000000-0000-0000-0000-%012X", value))!
            let accentIndex = TickProjectAccent.index(for: projectID)

            if let existingProjectID = projectIDsByAccentIndex[accentIndex] {
                collidingProjectIDs = [existingProjectID, projectID]
                break
            }

            projectIDsByAccentIndex[accentIndex] = projectID
        }

        XCTAssertEqual(collidingProjectIDs.count, 2)
        XCTAssertEqual(
            Set(collidingProjectIDs.map { TickProjectAccent.index(for: $0, among: collidingProjectIDs) }).count,
            collidingProjectIDs.count
        )
    }

    func testWidgetStoredProjectActiveSortingMatchesDisplayOrder() {
        let archivedProject = TickWidgetStoredProject(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000201")!,
            name: "Archive",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: true,
            sortOrder: -1
        )
        let newerTiedProject = TickWidgetStoredProject(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000202")!,
            name: "Newer",
            createdAt: Date(timeIntervalSince1970: 20),
            isArchived: false,
            sortOrder: 10
        )
        let earlierSortProject = TickWidgetStoredProject(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000203")!,
            name: "First",
            createdAt: Date(timeIntervalSince1970: 30),
            isArchived: false,
            sortOrder: 5
        )
        let olderTiedProject = TickWidgetStoredProject(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000204")!,
            name: "Older",
            createdAt: Date(timeIntervalSince1970: 10),
            isArchived: false,
            sortOrder: 10
        )

        let sortedProjects = TickWidgetStoredProject.activeSortedByDisplayOrder([
            archivedProject,
            newerTiedProject,
            earlierSortProject,
            olderTiedProject
        ])

        XCTAssertEqual(
            sortedProjects.map(\.id),
            [earlierSortProject.id, olderTiedProject.id, newerTiedProject.id]
        )
    }

    func testTimerDurationUsesStartedAndEndedDates() {
        let projectID = UUID()
        let startDate = Date(timeIntervalSince1970: 100)
        let endDate = Date(timeIntervalSince1970: 250)
        let session = TimeSession(
            projectID: projectID,
            title: "",
            notes: "",
            startedAt: startDate,
            endedAt: endDate,
            manualDuration: nil,
            entrySource: .timer
        )

        XCTAssertEqual(session.duration(at: Date(timeIntervalSince1970: 400)), 150)
    }

    func testManualDurationWinsOverDates() {
        let projectID = UUID()
        let session = TimeSession(
            projectID: projectID,
            title: "Missed work",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: Date(timeIntervalSince1970: 200),
            manualDuration: 3_600,
            entrySource: .manual
        )

        XCTAssertEqual(session.duration(at: Date(timeIntervalSince1970: 500)), 3_600)
    }

    func testWidgetStoredSessionMatchesTimeSessionActiveAndDurationBehavior() {
        let projectID = UUID()
        let ruleID = UUID()
        let displayDate = Date(timeIntervalSince1970: 1_000)
        let sessions = [
            TimeSession(
                projectID: projectID,
                title: "",
                notes: "",
                startedAt: Date(timeIntervalSince1970: 100),
                endedAt: nil,
                manualDuration: nil,
                entrySource: .timer
            ),
            TimeSession(
                projectID: projectID,
                title: "",
                notes: "",
                startedAt: Date(timeIntervalSince1970: 100),
                endedAt: nil,
                manualDuration: nil,
                pausedAt: Date(timeIntervalSince1970: 400),
                accumulatedPausedDuration: 50,
                entrySource: .autoLocation,
                autoTickRuleID: ruleID
            ),
            TimeSession(
                projectID: projectID,
                title: "",
                notes: "",
                startedAt: Date(timeIntervalSince1970: 100),
                endedAt: Date(timeIntervalSince1970: 300),
                manualDuration: nil,
                entrySource: .timer
            ),
            TimeSession(
                projectID: projectID,
                title: "",
                notes: "",
                startedAt: Date(timeIntervalSince1970: 100),
                endedAt: Date(timeIntervalSince1970: 300),
                manualDuration: 500,
                entrySource: .manual
            )
        ]

        for session in sessions {
            let widgetSession = TickWidgetStoredSession(
                id: session.id,
                projectID: session.projectID,
                title: session.title,
                notes: session.notes,
                startedAt: session.startedAt,
                endedAt: session.endedAt,
                manualDuration: session.manualDuration,
                pausedAt: session.pausedAt,
                accumulatedPausedDuration: session.accumulatedPausedDuration,
                entrySource: session.entrySource.rawValue,
                autoTickRuleID: session.autoTickRuleID,
                createdAt: session.createdAt
            )

            XCTAssertEqual(widgetSession.isActive, session.isActive)
            XCTAssertEqual(widgetSession.referenceDate, session.referenceDate)
            XCTAssertEqual(widgetSession.duration(at: displayDate), session.duration(at: displayDate))
        }
    }

    func testSummaryGroupsSessionsByProjectForSelectedPeriod() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let projectA = TickProject(
            id: UUID(),
            name: "Client A",
            createdAt: Date(timeIntervalSince1970: 0)
        )
        let projectB = TickProject(
            id: UUID(),
            name: "Client B",
            createdAt: Date(timeIntervalSince1970: 0)
        )
        let referenceDate = Date(timeIntervalSince1970: 1_700_000_000)
        let oneHourSession = TimeSession(
            projectID: projectA.id,
            title: "",
            notes: "",
            startedAt: referenceDate,
            endedAt: referenceDate.addingTimeInterval(3_600),
            manualDuration: nil,
            entrySource: .timer
        )
        let manualSession = TimeSession(
            projectID: projectB.id,
            title: "",
            notes: "",
            startedAt: referenceDate.addingTimeInterval(600),
            endedAt: nil,
            manualDuration: 1_800,
            entrySource: .manual
        )
        let oldSession = TimeSession(
            projectID: projectA.id,
            title: "",
            notes: "",
            startedAt: referenceDate.addingTimeInterval(-100_000),
            endedAt: nil,
            manualDuration: 900,
            entrySource: .manual
        )

        let summary = TickSummaryCalculator.summary(
            for: .day,
            projects: [projectA, projectB],
            sessions: [oneHourSession, manualSession, oldSession],
            referenceDate: referenceDate,
            calendar: calendar
        )

        XCTAssertEqual(summary.sessionCount, 2)
        XCTAssertEqual(summary.totalDuration, 5_400)
        XCTAssertEqual(summary.durationByProject.map(\.projectName), ["Client A", "Client B"])
        XCTAssertEqual(summary.durationByProject.map(\.duration), [3_600, 1_800])
    }

    func testYearAndLifetimeSummariesUseCalendarYearAndAllRecordedTime() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let project = TickProject(id: UUID(), name: "Long Running", createdAt: .distantPast)
        let previousYearDate = calendar.date(from: DateComponents(year: 2023, month: 12, day: 31))!
        let currentYearDate = calendar.date(from: DateComponents(year: 2024, month: 6, day: 15))!
        let previousYearSession = TimeSession(
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: nil,
            endedAt: nil,
            manualDuration: 1_800,
            entrySource: .manual,
            createdAt: previousYearDate
        )
        let currentYearSession = TimeSession(
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: nil,
            endedAt: nil,
            manualDuration: 3_600,
            entrySource: .manual,
            createdAt: currentYearDate
        )

        let yearSummary = TickSummaryCalculator.summary(
            for: .year,
            projects: [project],
            sessions: [previousYearSession, currentYearSession],
            referenceDate: currentYearDate,
            calendar: calendar
        )
        let lifetimeSummary = TickSummaryCalculator.summary(
            for: .lifetime,
            projects: [project],
            sessions: [previousYearSession, currentYearSession],
            referenceDate: currentYearDate,
            calendar: calendar
        )

        XCTAssertEqual(yearSummary.sessionCount, 1)
        XCTAssertEqual(yearSummary.totalDuration, 3_600)
        XCTAssertEqual(lifetimeSummary.sessionCount, 2)
        XCTAssertEqual(lifetimeSummary.totalDuration, 5_400)
    }

    func testProjectChartExcludesZeroDurationProjects() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let referenceDate = Date(timeIntervalSince1970: 1_700_000_000)
        let zeroDurationProject = TickProject(id: UUID(), name: "Zero", createdAt: referenceDate)
        let trackedProject = TickProject(id: UUID(), name: "Tracked", createdAt: referenceDate)
        let trackedSession = TimeSession(
            projectID: trackedProject.id,
            title: "",
            notes: "",
            startedAt: referenceDate,
            endedAt: referenceDate.addingTimeInterval(3_600),
            manualDuration: nil,
            entrySource: .timer
        )

        let entries = TickChartDataBuilder.projectEntries(
            for: .day,
            projects: [zeroDurationProject, trackedProject],
            sessions: [trackedSession],
            referenceDate: referenceDate,
            calendar: calendar
        )

        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.projectID, trackedProject.id)
    }

    func testProjectChartIncludesArchivedProjectWithTime() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let referenceDate = Date(timeIntervalSince1970: 1_700_000_000)
        let archivedProject = TickProject(
            id: UUID(),
            name: "Archived",
            createdAt: referenceDate,
            isArchived: true
        )
        let session = TimeSession(
            projectID: archivedProject.id,
            title: "",
            notes: "",
            startedAt: referenceDate,
            endedAt: referenceDate.addingTimeInterval(1_800),
            manualDuration: nil,
            entrySource: .timer
        )

        let entries = TickChartDataBuilder.projectEntries(
            for: .day,
            projects: [archivedProject],
            sessions: [session],
            referenceDate: referenceDate,
            calendar: calendar
        )

        XCTAssertEqual(entries.map(\.projectID), [archivedProject.id])
    }

    func testWeeklyDayChartReturnsSevenOrderedDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2

        let referenceDate = Date(timeIntervalSince1970: 1_700_000_000)

        let entries = TickChartDataBuilder.dayEntries(
            for: .week,
            sessions: [],
            referenceDate: referenceDate,
            calendar: calendar
        )

        XCTAssertEqual(entries.count, 7)
        XCTAssertTrue(zip(entries, entries.dropFirst()).allSatisfy { lhs, rhs in
            lhs.date < rhs.date
        })
    }

    func testWeeklySummaryChartAndReportUseSundayThroughSaturdayInMondayFirstLocale() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2

        func date(_ day: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 11, day: day))!
        }
        let project = TickProject(name: "Client")
        let sessions = [(7, 60.0), (8, 120.0), (14, 180.0), (15, 240.0)].map { day, duration in
            TimeSession(projectID: project.id, title: "Work on day \(day)", notes: "",
                        startedAt: nil, endedAt: nil, manualDuration: duration,
                        entrySource: .manual, createdAt: date(day))
        }
        let referenceDate = date(11)
        let interval = SummaryPeriod.week.interval(containing: referenceDate, calendar: calendar)
        XCTAssertEqual(interval.start, date(8))
        XCTAssertEqual(interval.end, date(15))

        let summary = TickSummaryCalculator.summary(for: .week, projects: [project],
                                                    sessions: sessions, referenceDate: referenceDate,
                                                    calendar: calendar)
        XCTAssertEqual(summary.sessionCount, 2)
        XCTAssertEqual(summary.totalDuration, 300)

        let days = TickChartDataBuilder.dayEntries(for: .week, sessions: sessions,
                                                   referenceDate: referenceDate, calendar: calendar)
        XCTAssertEqual(days.map(\.date), (8...14).map(date))
        XCTAssertEqual(days.map(\.duration), [120, 0, 0, 0, 0, 0, 180])

        let range = TickReportDateRange.initial(period: .week, projectID: project.id,
                                                sessions: sessions, referenceDate: referenceDate,
                                                calendar: calendar)
        let report = TickSpaceReport(projectID: project.id, projectName: project.name,
                                     range: range, sessions: sessions, calendar: calendar)
        XCTAssertEqual(range.start, date(8))
        XCTAssertEqual(range.end, date(14))
        XCTAssertEqual(report.totalDuration, summary.totalDuration)
        XCTAssertEqual(Set(report.entries.map { $0.date }), Set([date(8), date(14)]))
    }

    func testMonthlyDayChartReturnsOrderedDaysForMonth() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let referenceDate = Date(timeIntervalSince1970: 1_709_251_200) // 2024-03-15 00:00:00 UTC

        let entries = TickChartDataBuilder.dayEntries(
            for: .month,
            sessions: [],
            referenceDate: referenceDate,
            calendar: calendar
        )

        XCTAssertEqual(entries.count, 31)
        XCTAssertTrue(zip(entries, entries.dropFirst()).allSatisfy { lhs, rhs in
            lhs.date < rhs.date
        })
    }

    func testYearAndLifetimeChartsGroupTimeByMonthAndYear() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let project = TickProject(id: UUID(), name: "Long Running", createdAt: .distantPast)
        let previousYearDate = calendar.date(from: DateComponents(year: 2023, month: 12, day: 15))!
        let januaryDate = calendar.date(from: DateComponents(year: 2024, month: 1, day: 10))!
        let februaryDate = calendar.date(from: DateComponents(year: 2024, month: 2, day: 10))!
        let referenceDate = calendar.date(from: DateComponents(year: 2024, month: 6, day: 15))!
        let sessions = [
            TimeSession(
                projectID: project.id,
                title: "",
                notes: "",
                startedAt: nil,
                endedAt: nil,
                manualDuration: 900,
                entrySource: .manual,
                createdAt: previousYearDate
            ),
            TimeSession(
                projectID: project.id,
                title: "",
                notes: "",
                startedAt: nil,
                endedAt: nil,
                manualDuration: 1_800,
                entrySource: .manual,
                createdAt: januaryDate
            ),
            TimeSession(
                projectID: project.id,
                title: "",
                notes: "",
                startedAt: nil,
                endedAt: nil,
                manualDuration: 3_600,
                entrySource: .manual,
                createdAt: februaryDate
            )
        ]

        let yearEntries = TickChartDataBuilder.periodProjectEntries(
            for: .year,
            projects: [project],
            sessions: sessions,
            referenceDate: referenceDate,
            calendar: calendar
        )
        let lifetimeEntries = TickChartDataBuilder.periodProjectEntries(
            for: .lifetime,
            projects: [project],
            sessions: sessions,
            referenceDate: referenceDate,
            calendar: calendar
        )

        XCTAssertEqual(yearEntries.map { calendar.component(.month, from: $0.date) }, [1, 2])
        XCTAssertEqual(yearEntries.map(\.duration), [1_800, 3_600])
        XCTAssertEqual(lifetimeEntries.map { calendar.component(.year, from: $0.date) }, [2023, 2024])
        XCTAssertEqual(lifetimeEntries.map(\.duration), [900, 5_400])
    }

    func testPeriodProjectChartKeepsProjectIdentity() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2

        let referenceDate = Date(timeIntervalSince1970: 1_700_000_000)
        let projectA = TickProject(id: UUID(), name: "Alpha", createdAt: referenceDate)
        let projectB = TickProject(id: UUID(), name: "Beta", createdAt: referenceDate)
        let sessionA = TimeSession(
            projectID: projectA.id,
            title: "",
            notes: "",
            startedAt: nil,
            endedAt: nil,
            manualDuration: 1_800,
            entrySource: .manual,
            createdAt: referenceDate
        )
        let sessionB = TimeSession(
            projectID: projectB.id,
            title: "",
            notes: "",
            startedAt: nil,
            endedAt: nil,
            manualDuration: 3_600,
            entrySource: .manual,
            createdAt: referenceDate
        )

        let entries = TickChartDataBuilder.periodProjectEntries(
            for: .week,
            projects: [projectB, projectA],
            sessions: [sessionB, sessionA],
            referenceDate: referenceDate,
            calendar: calendar
        )

        XCTAssertEqual(entries.map(\.projectID), [projectA.id, projectB.id])
        XCTAssertEqual(entries.map(\.duration), [1_800, 3_600])
    }

    func testActiveRunningSessionContributesChartDurationAtDisplayDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let project = TickProject(id: UUID(), name: "Active", createdAt: Date(timeIntervalSince1970: 0))
        let startDate = Date(timeIntervalSince1970: 1_700_000_000)
        let displayDate = startDate.addingTimeInterval(1_800)
        let activeSession = TimeSession(
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: startDate,
            endedAt: nil,
            manualDuration: nil,
            entrySource: .timer
        )

        let projectEntries = TickChartDataBuilder.projectEntries(
            for: .day,
            projects: [project],
            sessions: [activeSession],
            referenceDate: displayDate,
            calendar: calendar
        )
        let dayEntries = TickChartDataBuilder.dayEntries(
            for: .week,
            sessions: [activeSession],
            referenceDate: displayDate,
            calendar: calendar
        )

        XCTAssertEqual(projectEntries.first?.duration ?? 0, 1_800, accuracy: 0.1)
        XCTAssertEqual(dayEntries.reduce(0) { $0 + $1.duration }, 1_800, accuracy: 0.1)
    }

    func testDataStoreRoundTripsSnapshot() async throws {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let createdAt = Date(timeIntervalSince1970: 1_000)
        let project = TickProject(name: "Build Tick", createdAt: createdAt)
        let session = TimeSession(
            projectID: project.id,
            title: "Planning",
            notes: "MVP",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: 1_200,
            entrySource: .manual,
            createdAt: createdAt
        )
        let snapshot = TickStorageSnapshot(projects: [project], sessions: [session])
        let store = TickDataStore(fileURL: fileURL)

        try await store.save(snapshot)
        let loadedSnapshot = try await store.load()

        XCTAssertEqual(loadedSnapshot, snapshot)
    }

    func testDataStorePreservesLogicalUpdateTimeWhenFileMetadataChanges() async throws {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let updatedAt = Date(timeIntervalSince1970: 100)
        let store = TickDataStore(fileURL: fileURL)
        try await store.save(.empty, updatedAt: updatedAt)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 500)],
            ofItemAtPath: fileURL.path
        )

        let loadedState = try await store.loadVersionedSnapshot()

        XCTAssertEqual(loadedState.snapshot, .empty)
        XCTAssertEqual(loadedState.updatedAt, updatedAt)
    }

    func testDataStoreLoadsExistingUnversionedSnapshot() async throws {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let project = TickProject(name: "Existing", createdAt: Date(timeIntervalSince1970: 100))
        let snapshot = TickStorageSnapshot(projects: [project], sessions: [])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try encoder.encode(snapshot).write(to: fileURL, options: [.atomic])
        let store = TickDataStore(fileURL: fileURL)

        let loadedState = try await store.loadVersionedSnapshot()

        XCTAssertEqual(loadedState.snapshot, snapshot)
        XCTAssertNotNil(loadedState.updatedAt)
    }

    func testDataStorePreservesCorruptSnapshotAndReportsFailure() async throws {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("not-json".utf8).write(to: fileURL, options: [.atomic])
        let store = TickDataStore(fileURL: fileURL)

        do {
            _ = try await store.load()
            XCTFail("Corrupt history must not appear as an empty store")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("preserved"))
        }
        let backupURLs = try FileManager.default.contentsOfDirectory(
            at: fileURL.deletingLastPathComponent(),
            includingPropertiesForKeys: nil
        )
        .filter { $0.lastPathComponent.hasPrefix("tick-data.corrupt-") }

        XCTAssertEqual(try Data(contentsOf: fileURL), Data("not-json".utf8))
        XCTAssertEqual(backupURLs.count, 1)
        XCTAssertEqual(try Data(contentsOf: backupURLs[0]), Data("not-json".utf8))
    }

    func testDataStorePreservesMalformedEnvelopeWithIntactHistory() async throws {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = Data(#"{"updatedAt":"invalid-date","snapshot":{"projects":[{"id":"00000000-0000-0000-0000-000000000001","name":"Saved history","createdAt":"2026-10-24T00:00:00Z"}],"sessions":[]}}"#.utf8)
        try data.write(to: fileURL, options: .atomic)
        let store = TickDataStore(fileURL: fileURL)

        do {
            _ = try await store.load()
            XCTFail("Malformed envelope must not fall through to the permissive legacy decoder")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("preserved"))
        }
        let backups = try FileManager.default.contentsOfDirectory(
            at: fileURL.deletingLastPathComponent(), includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent.hasPrefix("tick-data.corrupt-") }
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first)), data)
        XCTAssertEqual(try Data(contentsOf: fileURL), data)
    }

    func testICloudResolutionUsesNewerRemoteSnapshot() {
        let project = TickProject(name: "Synced", createdAt: Date(timeIntervalSince1970: 100))
        let localSnapshot = TickStorageSnapshot.empty
        let remoteSnapshot = TickStorageSnapshot(projects: [project], sessions: [])
        let syncStore = TickICloudSyncStore()

        let resolution = syncStore.resolve(
            localSnapshot: localSnapshot,
            localUpdatedAt: Date(timeIntervalSince1970: 100),
            remoteEnvelope: (
                snapshot: remoteSnapshot,
                updatedAt: Date(timeIntervalSince1970: 200)
            )
        )

        XCTAssertEqual(resolution.snapshot, remoteSnapshot)
        XCTAssertTrue(resolution.shouldSaveLocal)
        XCTAssertFalse(resolution.shouldSaveRemote)
    }

    func testICloudResolutionPushesNewerLocalSnapshot() {
        let project = TickProject(name: "Local", createdAt: Date(timeIntervalSince1970: 100))
        let localSnapshot = TickStorageSnapshot(projects: [project], sessions: [])
        let remoteSnapshot = TickStorageSnapshot.empty
        let syncStore = TickICloudSyncStore()

        let resolution = syncStore.resolve(
            localSnapshot: localSnapshot,
            localUpdatedAt: Date(timeIntervalSince1970: 300),
            remoteEnvelope: (
                snapshot: remoteSnapshot,
                updatedAt: Date(timeIntervalSince1970: 200)
            )
        )

        XCTAssertEqual(resolution.snapshot, localSnapshot)
        XCTAssertFalse(resolution.shouldSaveLocal)
        XCTAssertTrue(resolution.shouldSaveRemote)
    }

    func testStorageSnapshotDefaultsMissingAutoTickRules() throws {
        let data = Data(#"{"projects":[],"sessions":[]}"#.utf8)

        let snapshot = try JSONDecoder().decode(TickStorageSnapshot.self, from: data)

        XCTAssertTrue(snapshot.autoTickRules.isEmpty)
    }

    func testProjectDecodingDefaultsMissingSortOrderToCreatedDate() throws {
        let data = Data(
            #"""
            {
                "id": "00000000-0000-0000-0000-000000000111",
                "name": "Legacy",
                "createdAt": "1970-01-01T00:00:10Z",
                "isArchived": false
            }
            """#.utf8
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let project = try decoder.decode(TickProject.self, from: data)

        XCTAssertEqual(project.sortOrder, project.createdAt.timeIntervalSinceReferenceDate)
    }

    func testProjectsSortByActivityThenManualDisplayOrder() {
        let olderProject = TickProject(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000201")!,
            name: "Older",
            createdAt: Date(timeIntervalSince1970: 0),
            sortOrder: 1
        )
        let mostActiveProject = TickProject(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000202")!,
            name: "Most Active",
            createdAt: Date(timeIntervalSince1970: 1),
            sortOrder: 2
        )
        let tiedProject = TickProject(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000203")!,
            name: "Tied",
            createdAt: Date(timeIntervalSince1970: 2),
            sortOrder: 3
        )

        let sortedProjects = TickProject.sortedByActivity(
            [tiedProject, mostActiveProject, olderProject],
            durationsByProjectID: [
                olderProject.id: 600,
                mostActiveProject.id: 1_200,
                tiedProject.id: 600
            ]
        )

        XCTAssertEqual(
            sortedProjects.map(\.id),
            [mostActiveProject.id, olderProject.id, tiedProject.id]
        )
    }

    func testVoiceMemoStoreRoundTripsMetadataAndDeletesAudioFile() async throws {
        let urls = temporaryVoiceMemoStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let projectID = UUID()
        let voiceMemo = VoiceMemo(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000321")!,
            projectID: projectID,
            title: "Planning note",
            duration: 42,
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        let store = TickVoiceMemoStore(
            metadataFileURL: urls.metadataFileURL,
            voiceMemoDirectoryURL: urls.audioDirectoryURL,
            usesICloud: false
        )

        let audioURL = try await store.preparedFileURL(for: voiceMemo.fileName)
        try Data([1, 2, 3]).write(to: audioURL)
        try await store.save([voiceMemo])
        let loadedVoiceMemos = try await store.load()

        XCTAssertEqual(loadedVoiceMemos, [voiceMemo])
        XCTAssertTrue(FileManager.default.fileExists(atPath: audioURL.path))

        try await store.deleteAudioFile(for: voiceMemo)

        XCTAssertFalse(FileManager.default.fileExists(atPath: audioURL.path))
    }

    @MainActor
    func testDeletingProjectRemovesProjectVoiceMemosAndAudioFiles() async throws {
        let dataFileURL = temporaryStoreURL()
        let voiceMemoURLs = temporaryVoiceMemoStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: dataFileURL.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: voiceMemoURLs.directoryURL)
        }

        let project = TickProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 10))
        let voiceMemo = VoiceMemo(
            projectID: project.id,
            title: "Client thought",
            fileName: "client-thought.m4a",
            duration: 12,
            createdAt: Date(timeIntervalSince1970: 20)
        )
        let dataStore = TickDataStore(fileURL: dataFileURL)
        let voiceMemoStore = TickVoiceMemoStore(
            metadataFileURL: voiceMemoURLs.metadataFileURL,
            voiceMemoDirectoryURL: voiceMemoURLs.audioDirectoryURL,
            usesICloud: false
        )

        try await dataStore.save(TickStorageSnapshot(projects: [project], sessions: []))
        try await voiceMemoStore.save([voiceMemo])
        let audioURL = try await voiceMemoStore.preparedFileURL(for: voiceMemo.fileName)
        try Data([4, 5, 6]).write(to: audioURL)

        let viewModel = TickViewModel(store: dataStore, voiceMemoStore: voiceMemoStore)
        await viewModel.loadIfNeeded()

        XCTAssertEqual(viewModel.voiceMemos(for: project.id), [voiceMemo])

        let didDelete = await viewModel.deleteProject(id: project.id)

        XCTAssertTrue(didDelete)
        XCTAssertTrue(viewModel.voiceMemos(for: project.id).isEmpty)
        let loadedVoiceMemos = try await voiceMemoStore.load()
        XCTAssertTrue(loadedVoiceMemos.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: audioURL.path))
    }

    @MainActor
    func testRenamingVoiceMemoPersistsTrimmedTitle() async throws {
        let dataFileURL = temporaryStoreURL()
        let voiceMemoURLs = temporaryVoiceMemoStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: dataFileURL.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: voiceMemoURLs.directoryURL)
        }

        let project = TickProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 10))
        let voiceMemo = VoiceMemo(
            projectID: project.id,
            title: "Voice memo",
            fileName: "voice-memo.m4a",
            duration: 12,
            createdAt: Date(timeIntervalSince1970: 20)
        )
        let dataStore = TickDataStore(fileURL: dataFileURL)
        let voiceMemoStore = TickVoiceMemoStore(
            metadataFileURL: voiceMemoURLs.metadataFileURL,
            voiceMemoDirectoryURL: voiceMemoURLs.audioDirectoryURL,
            usesICloud: false
        )

        try await dataStore.save(TickStorageSnapshot(projects: [project], sessions: []))
        try await voiceMemoStore.save([voiceMemo])

        let viewModel = TickViewModel(store: dataStore, voiceMemoStore: voiceMemoStore)
        await viewModel.loadIfNeeded()

        let didRename = await viewModel.updateVoiceMemoTitle(id: voiceMemo.id, title: "  Client notes  ")

        XCTAssertTrue(didRename)
        XCTAssertEqual(viewModel.voiceMemos(for: project.id).first?.title, "Client notes")
        let loadedVoiceMemos = try await voiceMemoStore.load()
        XCTAssertEqual(loadedVoiceMemos.first?.title, "Client notes")
    }

    func testVoiceMemoStoreCopiesLocalMetadataAndAudioToICloudStore() async throws {
        let urls = temporaryVoiceMemoStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let voiceMemo = VoiceMemo(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000654")!,
            projectID: UUID(),
            title: "Local memo",
            duration: 42,
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        let store = TickVoiceMemoStore(
            metadataFileURL: urls.metadataFileURL,
            voiceMemoDirectoryURL: urls.audioDirectoryURL,
            iCloudMetadataFileURL: urls.iCloudMetadataFileURL,
            iCloudVoiceMemoDirectoryURL: urls.iCloudAudioDirectoryURL
        )

        let localAudioURL = try await store.preparedFileURL(for: voiceMemo.fileName)
        try Data([1, 2, 3]).write(to: localAudioURL)
        try await store.save([voiceMemo])

        let loadedVoiceMemos = try await store.load()
        let iCloudAudioURL = urls.iCloudAudioDirectoryURL.appendingPathComponent(voiceMemo.fileName)
        let iCloudSnapshot = try decodeVoiceMemoSnapshot(at: urls.iCloudMetadataFileURL)

        XCTAssertEqual(loadedVoiceMemos, [voiceMemo])
        XCTAssertEqual(iCloudSnapshot.voiceMemos, [voiceMemo])
        XCTAssertTrue(FileManager.default.fileExists(atPath: iCloudAudioURL.path))
    }

    func testVoiceMemoAccountSwitchCannotCopyCachedRecordingToNewAccount() async throws {
        let urls = temporaryVoiceMemoStoreURLs()
        defer { try? FileManager.default.removeItem(at: urls.directoryURL) }
        let memo = VoiceMemo(
            projectID: UUID(), title: "Private recording", duration: 12,
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        let accountA = TickVoiceMemoStore(
            metadataFileURL: urls.metadataFileURL,
            voiceMemoDirectoryURL: urls.audioDirectoryURL,
            iCloudMetadataFileURL: urls.iCloudMetadataFileURL,
            iCloudVoiceMemoDirectoryURL: urls.iCloudAudioDirectoryURL,
            requiresAccountBinding: true
        )
        try await accountA.bind(to: "account-A", trustedLegacyAccountID: "account-A")
        let localAudioURL = try await accountA.preparedFileURL(for: memo.fileName)
        try Data([1, 2, 3]).write(to: localAudioURL)
        try await accountA.save([memo])

        let accountBMetadata = urls.directoryURL.appendingPathComponent("account-B/voice-memos.json")
        let accountBAudio = urls.directoryURL.appendingPathComponent("account-B/VoiceMemos")
        let accountB = TickVoiceMemoStore(
            metadataFileURL: urls.metadataFileURL,
            voiceMemoDirectoryURL: urls.audioDirectoryURL,
            iCloudMetadataFileURL: accountBMetadata,
            iCloudVoiceMemoDirectoryURL: accountBAudio,
            requiresAccountBinding: true
        )
        do {
            try await accountB.bind(to: "account-B", trustedLegacyAccountID: "account-A")
            XCTFail("Cached account-A recordings must not bind to account B")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("account changed"))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: accountBMetadata.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: accountBAudio.appendingPathComponent(memo.fileName).path))
        XCTAssertEqual(try Data(contentsOf: localAudioURL), Data([1, 2, 3]))
        let retained = try await accountA.load()
        XCTAssertEqual(retained, [memo])
    }

    func testVoiceMemoDeletionKeepsAudioUntilCloudMetadataIsDurable() async throws {
        let urls = temporaryVoiceMemoStoreURLs()
        defer { try? FileManager.default.removeItem(at: urls.directoryURL) }
        let memo = VoiceMemo(
            projectID: UUID(), title: "Keep audio", duration: 12,
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        let store = TickVoiceMemoStore(
            metadataFileURL: urls.metadataFileURL,
            voiceMemoDirectoryURL: urls.audioDirectoryURL,
            iCloudMetadataFileURL: urls.iCloudMetadataFileURL,
            iCloudVoiceMemoDirectoryURL: urls.iCloudAudioDirectoryURL
        )
        let audioURL = try await store.preparedFileURL(for: memo.fileName)
        try Data([1, 2, 3]).write(to: audioURL)
        try await store.save([memo])
        let remoteData = try Data(contentsOf: urls.iCloudMetadataFileURL)
        try FileManager.default.removeItem(at: urls.iCloudMetadataFileURL)
        try FileManager.default.createDirectory(at: urls.iCloudMetadataFileURL, withIntermediateDirectories: true)

        try await store.save([], deletedVoiceMemoIDs: [memo.id])
        let deferred = await store.hasDeferredSync()
        XCTAssertTrue(deferred)
        XCTAssertTrue(FileManager.default.fileExists(atPath: audioURL.path))
        let local = try decodeVoiceMemoSnapshot(at: urls.metadataFileURL)
        XCTAssertTrue(local.voiceMemos.isEmpty)
        XCTAssertEqual(local.deletedVoiceMemos.map(\.id), [memo.id])

        try FileManager.default.removeItem(at: urls.iCloudMetadataFileURL)
        try remoteData.write(to: urls.iCloudMetadataFileURL, options: .atomic)
        let recovered = try await store.loadSnapshot()
        XCTAssertTrue(recovered.voiceMemos.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: audioURL.path))
        let stillDeferred = await store.hasDeferredSync()
        XCTAssertFalse(stillDeferred)
    }

    func testVoiceMemoLocalRecordingSyncsAfterAccountIsVerifiedAgain() async throws {
        let urls = temporaryVoiceMemoStoreURLs()
        defer { try? FileManager.default.removeItem(at: urls.directoryURL) }
        let memo = VoiceMemo(
            projectID: UUID(), title: "Offline recording", duration: 15,
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        let store = TickVoiceMemoStore(
            metadataFileURL: urls.metadataFileURL,
            voiceMemoDirectoryURL: urls.audioDirectoryURL,
            iCloudMetadataFileURL: urls.iCloudMetadataFileURL,
            iCloudVoiceMemoDirectoryURL: urls.iCloudAudioDirectoryURL,
            requiresAccountBinding: true
        )
        try await store.bind(to: "account-A", trustedLegacyAccountID: "account-A")
        let localAudio = try await store.preparedFileURL(for: memo.fileName)
        try Data([4, 5, 6]).write(to: localAudio)
        try await store.saveLocalOnly([memo])
        let deferred = await store.hasDeferredSync()
        XCTAssertTrue(deferred)
        XCTAssertFalse(FileManager.default.fileExists(atPath: urls.iCloudMetadataFileURL.path))

        await store.invalidateAccount()
        try await store.bind(to: "account-A", trustedLegacyAccountID: "account-A")
        let recovered = try await store.loadSnapshot()
        XCTAssertEqual(recovered.voiceMemos.map(\.id), [memo.id])
        XCTAssertEqual(
            try Data(contentsOf: urls.iCloudAudioDirectoryURL.appendingPathComponent(memo.fileName)),
            Data([4, 5, 6])
        )
    }

    func testVoiceMemoStoreCopiesICloudMetadataAndAudioToLocalStore() async throws {
        let urls = temporaryVoiceMemoStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let voiceMemo = VoiceMemo(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000655")!,
            projectID: UUID(),
            title: "Remote memo",
            duration: 42,
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        let iCloudAudioURL = urls.iCloudAudioDirectoryURL.appendingPathComponent(voiceMemo.fileName)
        try FileManager.default.createDirectory(at: urls.iCloudAudioDirectoryURL, withIntermediateDirectories: true)
        try Data([4, 5, 6]).write(to: iCloudAudioURL)
        try encodeVoiceMemoSnapshot(
            TickVoiceMemoStorageSnapshot(voiceMemos: [voiceMemo]),
            at: urls.iCloudMetadataFileURL
        )
        let store = TickVoiceMemoStore(
            metadataFileURL: urls.metadataFileURL,
            voiceMemoDirectoryURL: urls.audioDirectoryURL,
            iCloudMetadataFileURL: urls.iCloudMetadataFileURL,
            iCloudVoiceMemoDirectoryURL: urls.iCloudAudioDirectoryURL
        )

        let loadedVoiceMemos = try await store.load()
        let localAudioURL = urls.audioDirectoryURL.appendingPathComponent(voiceMemo.fileName)
        let localSnapshot = try decodeVoiceMemoSnapshot(at: urls.metadataFileURL)

        XCTAssertEqual(loadedVoiceMemos, [voiceMemo])
        XCTAssertEqual(localSnapshot.voiceMemos, [voiceMemo])
        XCTAssertTrue(FileManager.default.fileExists(atPath: localAudioURL.path))
    }

    func testVoiceMemoStoreDeletionTombstoneWinsOverOlderICloudMemo() async throws {
        let urls = temporaryVoiceMemoStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let voiceMemoID = UUID(uuidString: "00000000-0000-0000-0000-000000000656")!
        let voiceMemo = VoiceMemo(
            id: voiceMemoID,
            projectID: UUID(),
            title: "Deleted memo",
            duration: 42,
            createdAt: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 1_000)
        )
        try encodeVoiceMemoSnapshot(
            TickVoiceMemoStorageSnapshot(voiceMemos: [voiceMemo]),
            at: urls.iCloudMetadataFileURL
        )
        let iCloudAudioURL = urls.iCloudAudioDirectoryURL.appendingPathComponent(voiceMemo.fileName)
        try FileManager.default.createDirectory(at: urls.iCloudAudioDirectoryURL, withIntermediateDirectories: true)
        try Data([7, 8, 9]).write(to: iCloudAudioURL)
        let store = TickVoiceMemoStore(
            metadataFileURL: urls.metadataFileURL,
            voiceMemoDirectoryURL: urls.audioDirectoryURL,
            iCloudMetadataFileURL: urls.iCloudMetadataFileURL,
            iCloudVoiceMemoDirectoryURL: urls.iCloudAudioDirectoryURL
        )

        try await store.save(
            [],
            deletedVoiceMemoIDs: [voiceMemoID],
            deletedAt: Date(timeIntervalSince1970: 2_000)
        )
        let loadedVoiceMemos = try await store.load()
        let iCloudSnapshot = try decodeVoiceMemoSnapshot(at: urls.iCloudMetadataFileURL)

        XCTAssertTrue(loadedVoiceMemos.isEmpty)
        XCTAssertTrue(iCloudSnapshot.voiceMemos.isEmpty)
        XCTAssertEqual(iCloudSnapshot.deletedVoiceMemos.first?.id, voiceMemoID)
        XCTAssertEqual(iCloudSnapshot.deletedVoiceMemos.first?.fileName, voiceMemo.fileName)
        XCTAssertFalse(FileManager.default.fileExists(atPath: iCloudAudioURL.path))
    }

    func testProjectAccentAssignmentIsStable() {
        let projectID = UUID(uuidString: "00000000-0000-0000-0000-000000000123")!

        XCTAssertEqual(TickProjectAccent.index(for: projectID), TickProjectAccent.index(for: projectID))
    }

    @MainActor
    func testProjectAccentAssignmentDistributesSampleProjects() {
        let sampleProjectIDs = [
            UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            UUID(uuidString: "00000000-0000-0000-0000-000000000004")!
        ]
        let accentIndexes = Set(sampleProjectIDs.map(TickProjectAccent.index(for:)))

        XCTAssertEqual(accentIndexes.count, sampleProjectIDs.count)
    }

    @MainActor
    func testSessionsForProjectFiltersAndSortsNewestFirst() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "First", createdAt: Date(timeIntervalSince1970: 0))
        await viewModel.addProject(name: "Second", createdAt: Date(timeIntervalSince1970: 1))
        let firstProjectID = viewModel.activeProjects[0].id
        let secondProjectID = viewModel.activeProjects[1].id

        await viewModel.addManualSession(
            projectID: firstProjectID,
            title: "Old",
            notes: "",
            date: Date(timeIntervalSince1970: 100),
            duration: 300
        )
        await viewModel.addManualSession(
            projectID: secondProjectID,
            title: "Other",
            notes: "",
            date: Date(timeIntervalSince1970: 200),
            duration: 300
        )
        await viewModel.addManualSession(
            projectID: firstProjectID,
            title: "New",
            notes: "",
            date: Date(timeIntervalSince1970: 300),
            duration: 300
        )

        let projectSessions = viewModel.sessions(for: firstProjectID)

        XCTAssertEqual(projectSessions.map(\.title), ["New", "Old"])
        XCTAssertTrue(projectSessions.allSatisfy { $0.projectID == firstProjectID })
    }

    @MainActor
    func testDeleteSessionRemovesPersistedSession() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let store = TickDataStore(fileURL: fileURL)
        let viewModel = TickViewModel(store: store)
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let projectID = viewModel.activeProjects[0].id
        await viewModel.addManualSession(
            projectID: projectID,
            title: "Planning",
            notes: "",
            date: Date(timeIntervalSince1970: 100),
            duration: 1_200
        )

        guard let sessionID = viewModel.sessions.first?.id else {
            XCTFail("Expected a session to delete.")
            return
        }

        let didDelete = await viewModel.deleteSession(id: sessionID)
        let reloadedViewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await reloadedViewModel.loadIfNeeded()

        XCTAssertTrue(didDelete)
        XCTAssertTrue(viewModel.sessions.isEmpty)
        XCTAssertTrue(reloadedViewModel.sessions.isEmpty)
    }

    @MainActor
    func testDeletingSessionUpdatesProjectTotalDuration() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let projectID = viewModel.activeProjects[0].id

        await viewModel.addManualSession(
            projectID: projectID,
            title: "Keep",
            notes: "",
            date: Date(timeIntervalSince1970: 100),
            duration: 600
        )
        await viewModel.addManualSession(
            projectID: projectID,
            title: "Delete",
            notes: "",
            date: Date(timeIntervalSince1970: 200),
            duration: 900
        )

        guard let sessionID = viewModel.sessions.first(where: { $0.title == "Delete" })?.id else {
            XCTFail("Expected a session to delete.")
            return
        }

        XCTAssertEqual(viewModel.totalDuration(for: projectID), 1_500)

        let didDelete = await viewModel.deleteSession(id: sessionID)

        XCTAssertTrue(didDelete)
        XCTAssertEqual(viewModel.totalDuration(for: projectID), 600)
    }

    @MainActor
    func testDeletingActiveSessionIsBlocked() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        await viewModel.startTick(at: Date(timeIntervalSince1970: 100))

        guard let activeSessionID = viewModel.activeSession?.id else {
            XCTFail("Expected an active session.")
            return
        }

        let didDelete = await viewModel.deleteSession(id: activeSessionID)

        XCTAssertFalse(didDelete)
        XCTAssertEqual(viewModel.sessions.count, 1)
        XCTAssertEqual(viewModel.activeSession?.id, activeSessionID)
        XCTAssertEqual(viewModel.errorMessage, "Stop the active Tick before deleting it.")
    }

    func testWidgetSnapshotGenerationWithNoProjects() {
        let snapshot = TickWidgetSnapshotBuilder.snapshot(
            from: .empty,
            defaultProjectID: nil,
            at: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(snapshot.hasProjects)
        XCTAssertNil(snapshot.defaultProjectID)
        XCTAssertNil(snapshot.activeSessionID)
        XCTAssertEqual(snapshot.todayTotalDuration, 0)
    }

    func testWidgetSnapshotGenerationWithNoActiveSession() {
        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let session = TickWidgetStoredSession(
            id: UUID(),
            projectID: project.id,
            title: "Planning",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: Date(timeIntervalSince1970: 1_000),
            manualDuration: nil,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let snapshot = TickWidgetSnapshotBuilder.snapshot(
            from: TickWidgetStorageSnapshot(projects: [project], sessions: [session]),
            defaultProjectID: project.id,
            at: Date(timeIntervalSince1970: 1_200)
        )

        XCTAssertTrue(snapshot.hasProjects)
        XCTAssertEqual(snapshot.defaultProjectID, project.id)
        XCTAssertEqual(snapshot.defaultProjectName, "Studio")
        XCTAssertNil(snapshot.activeSessionID)
        XCTAssertEqual(snapshot.todayTotalDuration, 900)
    }

    func testWidgetSnapshotGenerationWithActiveSession() {
        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let activeSession = TickWidgetStoredSession(
            id: UUID(),
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let snapshot = TickWidgetSnapshotBuilder.snapshot(
            from: TickWidgetStorageSnapshot(projects: [project], sessions: [activeSession]),
            defaultProjectID: nil,
            at: Date(timeIntervalSince1970: 700)
        )

        XCTAssertEqual(snapshot.activeSessionID, activeSession.id)
        XCTAssertEqual(snapshot.activeProjectName, "Studio")
        XCTAssertEqual(snapshot.activeSessionTitle, "1 Tick")
        XCTAssertEqual(snapshot.activeStartedAt, Date(timeIntervalSince1970: 100))
        XCTAssertNil(snapshot.activePausedAt)
        XCTAssertEqual(snapshot.activeElapsedDuration, 600)
        XCTAssertEqual(
            snapshot.runningTimerStartDate,
            Date(timeIntervalSince1970: 100)
        )
        XCTAssertEqual(snapshot.todayTotalDuration, 600)
    }

    func testWidgetSnapshotRunningTimerStartDateAccountsForResumedPauseDuration() {
        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let activeSession = TickWidgetStoredSession(
            id: UUID(),
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            pausedAt: nil,
            accumulatedPausedDuration: 600,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let snapshot = TickWidgetSnapshotBuilder.snapshot(
            from: TickWidgetStorageSnapshot(projects: [project], sessions: [activeSession]),
            defaultProjectID: nil,
            at: Date(timeIntervalSince1970: 2_800)
        )

        XCTAssertEqual(snapshot.activeStartedAt, Date(timeIntervalSince1970: 100))
        XCTAssertEqual(snapshot.activeElapsedDuration, 2_100)
        XCTAssertEqual(
            snapshot.runningTimerStartDate,
            Date(timeIntervalSince1970: 700)
        )
        XCTAssertEqual(snapshot.todayTotalDuration, 2_100)
    }

    func testWidgetRunningTimerProjectionExpiresBeforeItCanGrowOvernight() {
        let lastUpdatedAt = Date(timeIntervalSince1970: 100_000)
        let confirmedDuration: TimeInterval = 4 * 60 * 60
        let snapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: nil,
            defaultProjectName: nil,
            activeSessionID: UUID(),
            activeProjectName: "Studio",
            activeSessionTitle: "1 Tick",
            activeStartedAt: lastUpdatedAt.addingTimeInterval(-confirmedDuration),
            activeElapsedDuration: confirmedDuration,
            todayTotalDuration: confirmedDuration,
            lastUpdatedAt: lastUpdatedAt
        )
        let nextMorning = lastUpdatedAt.addingTimeInterval(14 * 60 * 60)

        XCTAssertEqual(
            snapshot.runningTimerFreshUntil,
            lastUpdatedAt.addingTimeInterval(TickWidgetTimelineSchedule.activeFreshnessInterval)
        )
        XCTAssertTrue(snapshot.isRunningTimerStale(at: nextMorning))
        XCTAssertEqual(
            snapshot.boundedRunningElapsedDuration(at: nextMorning),
            confirmedDuration + TickWidgetTimelineSchedule.activeFreshnessInterval
        )
    }

    func testWidgetTimelineScheduleRefreshesIdleContentPeriodicallyAndAtNextDayBoundary() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let date = calendar.date(
            from: DateComponents(year: 2026, month: 7, day: 29, hour: 18, minute: 30)
        ) ?? .distantPast
        let nextDayBoundary = TickWidgetTimelineSchedule.nextDayBoundary(
            after: date,
            calendar: calendar
        )
        let nextRefresh = TickWidgetTimelineSchedule.nextRefresh(after: date)

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day, .hour, .minute], from: nextDayBoundary),
            DateComponents(year: 2026, month: 7, day: 30, hour: 0, minute: 0)
        )
        XCTAssertEqual(
            nextRefresh,
            date.addingTimeInterval(15 * 60)
        )
        XCTAssertLessThan(nextRefresh, nextDayBoundary)
    }

    func testWidgetTodayTotalResetsAtNextDayBoundary() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: .distantPast,
            isArchived: false
        )
        let startedAt = calendar.date(
            from: DateComponents(year: 2026, month: 7, day: 29, hour: 13)
        ) ?? .distantPast
        let endedAt = startedAt.addingTimeInterval(4 * 60 * 60)
        let session = TickWidgetStoredSession(
            id: UUID(),
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: startedAt,
            endedAt: endedAt,
            manualDuration: nil,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: startedAt
        )
        let storageSnapshot = TickWidgetStorageSnapshot(
            projects: [project],
            sessions: [session]
        )
        let sameDaySnapshot = TickWidgetSnapshotBuilder.snapshot(
            from: storageSnapshot,
            defaultProjectID: nil,
            at: endedAt,
            calendar: calendar
        )
        let nextDaySnapshot = TickWidgetSnapshotBuilder.snapshot(
            from: storageSnapshot,
            defaultProjectID: nil,
            at: TickWidgetTimelineSchedule.nextDayBoundary(after: endedAt, calendar: calendar),
            calendar: calendar
        )

        XCTAssertEqual(sameDaySnapshot.todayTotalDuration, 4 * 60 * 60)
        XCTAssertEqual(nextDaySnapshot.todayTotalDuration, 0)
    }

    func testWidgetSnapshotGenerationWithPausedSession() {
        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let activeSession = TickWidgetStoredSession(
            id: UUID(),
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            pausedAt: Date(timeIntervalSince1970: 160),
            accumulatedPausedDuration: nil,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let snapshot = TickWidgetSnapshotBuilder.snapshot(
            from: TickWidgetStorageSnapshot(projects: [project], sessions: [activeSession]),
            defaultProjectID: nil,
            at: Date(timeIntervalSince1970: 700)
        )

        XCTAssertEqual(snapshot.activeSessionID, activeSession.id)
        XCTAssertEqual(snapshot.activePausedAt, Date(timeIntervalSince1970: 160))
        XCTAssertEqual(snapshot.activeElapsedDuration, 60)
        XCTAssertEqual(snapshot.todayTotalDuration, 60)
        XCTAssertTrue(snapshot.isActivePaused)
        XCTAssertNil(snapshot.runningTimerStartDate)
    }

    func testWidgetSnapshotDecodesLegacySnapshotWithoutPausedFields() throws {
        let id = UUID()
        let json = """
        {
          "activeProjectName" : "Studio",
          "activeSessionID" : "\(id.uuidString)",
          "activeSessionTitle" : "1 Tick",
          "activeStartedAt" : "1970-01-01T00:01:40Z",
          "defaultProjectID" : null,
          "defaultProjectName" : null,
          "hasProjects" : true,
          "lastUpdatedAt" : "1970-01-01T00:01:40Z",
          "todayTotalDuration" : 600
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let snapshot = try decoder.decode(TickWidgetSnapshot.self, from: Data(json.utf8))

        XCTAssertEqual(snapshot.activeSessionID, id)
        XCTAssertNil(snapshot.activePausedAt)
        XCTAssertNil(snapshot.activeElapsedDuration)
        XCTAssertNil(snapshot.secondarySession)
        XCTAssertFalse(snapshot.isActivePaused)
        XCTAssertEqual(
            snapshot.runningTimerStartDate,
            Date(timeIntervalSince1970: 100)
        )
    }

    func testWidgetShowsTwoActiveTicksAsChoice() throws {
        let date = Date(timeIntervalSince1970: 100)
        let first = TickWidgetStoredProject(id: UUID(), name: "Puzzles", createdAt: date, isArchived: false)
        let second = TickWidgetStoredProject(id: UUID(), name: "Ticks", createdAt: date, isArchived: false)
        var storage = TickWidgetStorageSnapshot(projects: [first, second], sessions: [])
        try TickTimerMutation.start(in: &storage, projectID: first.id, at: date)
        try TickTimerMutation.start(in: &storage, projectID: second.id, at: date.addingTimeInterval(10))

        let snapshot = TickWidgetSnapshotBuilder.snapshot(from: storage, defaultProjectID: second.id,
                                                          at: date.addingTimeInterval(20))
        XCTAssertTrue(snapshot.needsTickChoice)
        XCTAssertEqual(snapshot.activeProjectName, "Ticks")
        XCTAssertEqual(snapshot.secondarySession?.projectName, "Puzzles")
        XCTAssertEqual(snapshot.secondarySession?.isPaused, false)
        let content = TickAccessoryWidgetContentBuilder.content(from: snapshot, at: date.addingTimeInterval(20))
        XCTAssertEqual(content.rectangularTitle, "2 Ticks active")
        XCTAssertNil(content.rectangularFootnote)
        XCTAssertEqual(content.accessibilityLabel, "Two Ticks active. 0m today.")

        let firstSessionID = try XCTUnwrap(storage.sessions.first { $0.projectID == first.id }?.id)
        try TickTimerMutation.pause(in: &storage, sessionID: firstSessionID, at: date.addingTimeInterval(30))
        let pausedSnapshot = TickWidgetSnapshotBuilder.snapshot(from: storage, defaultProjectID: second.id,
                                                                at: date.addingTimeInterval(40))
        XCTAssertEqual(pausedSnapshot.secondarySession?.projectName, "Puzzles")
        XCTAssertEqual(pausedSnapshot.secondarySession?.isPaused, true)
    }

    func testAccessoryRectangularNoProjectContent() {
        let content = TickAccessoryWidgetContentBuilder.content(
            from: .empty(lastUpdatedAt: Date(timeIntervalSince1970: 100)),
            at: Date(timeIntervalSince1970: 100)
        )

        XCTAssertEqual(content.state, .noProjects)
        XCTAssertEqual(content.rectangularTitle, "Ticks")
        XCTAssertEqual(content.rectangularDetail, "Create a space")
        XCTAssertEqual(content.circularText, "0")
        XCTAssertEqual(content.inlineText, "Ticks: create a space")
    }

    func testAccessoryRectangularIdleContent() {
        let snapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: UUID(),
            defaultProjectName: "Studio",
            activeSessionID: nil,
            activeProjectName: nil,
            activeSessionTitle: nil,
            activeStartedAt: nil,
            todayTotalDuration: 4_800,
            lastUpdatedAt: Date(timeIntervalSince1970: 100)
        )
        let content = TickAccessoryWidgetContentBuilder.content(
            from: snapshot,
            at: Date(timeIntervalSince1970: 100)
        )

        XCTAssertEqual(content.state, .idle)
        XCTAssertEqual(content.rectangularTitle, "Ticks")
        XCTAssertEqual(content.rectangularDetail, "1h 20m")
        XCTAssertEqual(content.rectangularFootnote, "Studio")
        XCTAssertEqual(content.inlineText, "Ticks: 1h 20m today")
    }

    func testAccessoryRectangularActiveContent() {
        let snapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: nil,
            defaultProjectName: nil,
            activeSessionID: UUID(),
            activeProjectName: "PiSignage",
            activeSessionTitle: "1 Tick",
            activeStartedAt: Date(timeIntervalSince1970: 100),
            todayTotalDuration: 2_520,
            lastUpdatedAt: Date(timeIntervalSince1970: 100)
        )
        let content = TickAccessoryWidgetContentBuilder.content(
            from: snapshot,
            at: Date(timeIntervalSince1970: 2_620)
        )

        XCTAssertEqual(content.state, .active)
        XCTAssertEqual(content.rectangularTitle, "PiSignage")
        XCTAssertEqual(content.rectangularDetail, "42m")
        XCTAssertEqual(content.rectangularFootnote, "Running")
        XCTAssertEqual(content.inlineText, "PiSignage: 42m today")
    }

    func testAccessoryRectangularPausedContent() {
        let snapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: nil,
            defaultProjectName: nil,
            activeSessionID: UUID(),
            activeProjectName: "PiSignage",
            activeSessionTitle: "1 Tick",
            activeStartedAt: Date(timeIntervalSince1970: 100),
            activePausedAt: Date(timeIntervalSince1970: 160),
            activeElapsedDuration: 60,
            todayTotalDuration: 2_520,
            lastUpdatedAt: Date(timeIntervalSince1970: 100)
        )
        let content = TickAccessoryWidgetContentBuilder.content(
            from: snapshot,
            at: Date(timeIntervalSince1970: 2_620)
        )

        XCTAssertEqual(content.state, .active)
        XCTAssertEqual(content.rectangularTitle, "PiSignage")
        XCTAssertEqual(content.rectangularDetail, "42m")
        XCTAssertEqual(content.rectangularFootnote, "Paused")
        XCTAssertEqual(content.inlineText, "PiSignage: 42m today")
        XCTAssertEqual(content.accessibilityLabel, "PiSignage paused. 42m today.")
    }

    func testAccessoryActiveContentShowsTodayTotalInsteadOfElapsedTime() {
        let snapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: nil,
            defaultProjectName: nil,
            activeSessionID: UUID(),
            activeProjectName: "PiSignage",
            activeSessionTitle: "UI work",
            activeStartedAt: Date(timeIntervalSince1970: 100),
            todayTotalDuration: 15_180,
            lastUpdatedAt: Date(timeIntervalSince1970: 100)
        )
        let content = TickAccessoryWidgetContentBuilder.content(
            from: snapshot,
            at: Date(timeIntervalSince1970: 640)
        )

        XCTAssertEqual(content.state, .active)
        XCTAssertEqual(content.rectangularDetail, "4h 13m")
        XCTAssertEqual(content.circularText, "4h 13m")
        XCTAssertEqual(content.inlineText, "PiSignage: 4h 13m today")
    }

    func testAccessoryCircularIdleAndActiveContent() {
        let idleSnapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: UUID(),
            defaultProjectName: "Studio",
            activeSessionID: nil,
            activeProjectName: nil,
            activeSessionTitle: nil,
            activeStartedAt: nil,
            todayTotalDuration: 900,
            lastUpdatedAt: Date(timeIntervalSince1970: 100)
        )
        let activeSnapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: nil,
            defaultProjectName: nil,
            activeSessionID: UUID(),
            activeProjectName: "Studio",
            activeSessionTitle: nil,
            activeStartedAt: Date(timeIntervalSince1970: 100),
            todayTotalDuration: 7_200,
            lastUpdatedAt: Date(timeIntervalSince1970: 100)
        )

        let idleContent = TickAccessoryWidgetContentBuilder.content(
            from: idleSnapshot,
            at: Date(timeIntervalSince1970: 100)
        )
        let activeContent = TickAccessoryWidgetContentBuilder.content(
            from: activeSnapshot,
            at: Date(timeIntervalSince1970: 7_300)
        )

        XCTAssertEqual(idleContent.circularText, "15m")
        XCTAssertEqual(idleContent.circularSystemImage, "timer")
        XCTAssertEqual(activeContent.circularText, "2h 0m")
        XCTAssertEqual(activeContent.circularSystemImage, "timer")
    }

    func testWidgetStoredSessionDurationExcludesPausedTime() {
        let session = TickWidgetStoredSession(
            id: UUID(),
            projectID: UUID(),
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            pausedAt: Date(timeIntervalSince1970: 160),
            accumulatedPausedDuration: 30,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )

        XCTAssertEqual(session.duration(at: Date(timeIntervalSince1970: 400)), 30)
    }

    func testWidgetStartDoesNotCreateDuplicateActiveSessions() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let activeSession = TickWidgetStoredSession(
            id: UUID(),
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let store = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL
        )

        try await seedWidgetStore(
            TickWidgetStorageSnapshot(projects: [project], sessions: [activeSession]),
            at: urls.dataFileURL
        )

        let result = try store.startTick(at: Date(timeIntervalSince1970: 200))
        let savedSnapshot = try store.loadStorageSnapshot()

        XCTAssertFalse(result.didChange)
        XCTAssertEqual(savedSnapshot.sessions.filter(\.isActive).count, 1)
        XCTAssertEqual(savedSnapshot.sessions.first?.id, activeSession.id)
    }

    func testWidgetStopStopsOnlyActiveSession() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let activeSession = TickWidgetStoredSession(
            id: UUID(),
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let manualSession = TickWidgetStoredSession(
            id: UUID(),
            projectID: project.id,
            title: "Manual",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 50),
            endedAt: nil,
            manualDuration: 600,
            entrySource: "manual",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 50)
        )
        let store = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL
        )

        try await seedWidgetStore(
            TickWidgetStorageSnapshot(projects: [project], sessions: [manualSession, activeSession]),
            at: urls.dataFileURL
        )

        let result = try store.stopTick(at: Date(timeIntervalSince1970: 300))
        let savedSnapshot = try store.loadStorageSnapshot()

        XCTAssertTrue(result.didChange)
        XCTAssertNil(savedSnapshot.sessions.first { $0.id == activeSession.id }?.manualDuration)
        XCTAssertEqual(savedSnapshot.sessions.first { $0.id == activeSession.id }?.endedAt, Date(timeIntervalSince1970: 300))
        XCTAssertEqual(savedSnapshot.sessions.first { $0.id == manualSession.id }?.manualDuration, 600)
        XCTAssertFalse(savedSnapshot.sessions.contains(where: \.isActive))
    }

    func testWidgetSnapshotLoadReconcilesStoppedSessionFromStorage() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let sessionID = UUID()
        let stoppedSession = TickWidgetStoredSession(
            id: sessionID,
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: Date(timeIntervalSince1970: 300),
            manualDuration: nil,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let staleActiveSnapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: project.id,
            defaultProjectName: "Studio",
            activeSessionID: sessionID,
            activeProjectName: "Studio",
            activeSessionTitle: "1 Tick",
            activeStartedAt: Date(timeIntervalSince1970: 100),
            todayTotalDuration: 200,
            lastUpdatedAt: Date(timeIntervalSince1970: 200)
        )
        let store = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL
        )

        try await seedWidgetStore(
            TickWidgetStorageSnapshot(projects: [project], sessions: [stoppedSession]),
            at: urls.dataFileURL
        )
        try store.saveWidgetSnapshot(staleActiveSnapshot)

        let loadedSnapshot = try store.loadWidgetSnapshot(at: Date(timeIntervalSince1970: 400))

        XCTAssertNil(loadedSnapshot.activeSessionID)
        XCTAssertNil(loadedSnapshot.activeStartedAt)
        XCTAssertEqual(loadedSnapshot.todayTotalDuration, 200)
    }

    func testWidgetSnapshotLoadReconcilesPausedSessionFromStorage() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let sessionID = UUID()
        let pausedSession = TickWidgetStoredSession(
            id: sessionID,
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            pausedAt: Date(timeIntervalSince1970: 160),
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let staleRunningSnapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: project.id,
            defaultProjectName: "Studio",
            activeSessionID: sessionID,
            activeProjectName: "Studio",
            activeSessionTitle: "1 Tick",
            activeStartedAt: Date(timeIntervalSince1970: 100),
            activePausedAt: nil,
            activeElapsedDuration: 300,
            todayTotalDuration: 300,
            lastUpdatedAt: Date(timeIntervalSince1970: 400)
        )
        let store = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL
        )

        try await seedWidgetStore(
            TickWidgetStorageSnapshot(projects: [project], sessions: [pausedSession]),
            at: urls.dataFileURL
        )
        try store.saveWidgetSnapshot(staleRunningSnapshot)

        let loadedSnapshot = try store.loadWidgetSnapshot(at: Date(timeIntervalSince1970: 500))

        XCTAssertEqual(loadedSnapshot.activeSessionID, sessionID)
        XCTAssertEqual(loadedSnapshot.activePausedAt, Date(timeIntervalSince1970: 160))
        XCTAssertEqual(loadedSnapshot.activeElapsedDuration, 60)
        XCTAssertEqual(loadedSnapshot.todayTotalDuration, 60)
    }

    func testWidgetSnapshotLoadReconcilesChangedProjectFromStorage() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let projectID = UUID()
        let storedProject = TickWidgetStoredProject(
            id: projectID,
            name: "Renamed Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let staleSnapshot = TickWidgetSnapshot(
            hasProjects: true,
            defaultProjectID: projectID,
            defaultProjectName: "Studio",
            activeSessionID: nil,
            activeProjectName: nil,
            activeSessionTitle: nil,
            activeStartedAt: nil,
            todayTotalDuration: 0,
            lastUpdatedAt: Date(timeIntervalSince1970: 100)
        )
        let store = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL
        )

        try await seedWidgetStore(
            TickWidgetStorageSnapshot(projects: [storedProject], sessions: []),
            at: urls.dataFileURL
        )
        try store.saveWidgetSnapshot(staleSnapshot)

        let loadedSnapshot = try store.loadWidgetSnapshot(at: Date(timeIntervalSince1970: 200))

        XCTAssertEqual(loadedSnapshot.defaultProjectName, "Renamed Studio")
        XCTAssertEqual(loadedSnapshot.defaultProjectID, projectID)
    }

    @MainActor
    func testViewModelPreventsMultipleActiveSessions() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Tick", createdAt: Date(timeIntervalSince1970: 0))

        let firstStart = await viewModel.startTick(at: Date(timeIntervalSince1970: 100))
        let secondStart = await viewModel.startTick(at: Date(timeIntervalSince1970: 200))

        XCTAssertTrue(firstStart)
        XCTAssertFalse(secondStart)
        XCTAssertEqual(viewModel.sessions.filter(\.isActive).count, 1)
    }

    @MainActor
    func testTwoSpaceTicksPauseStopAndPersistIndependently() async throws {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }
        let store = TickDataStore(fileURL: fileURL)
        let viewModel = TickViewModel(store: store)
        let addedFirst = await viewModel.addProject(name: "Puzzles", createdAt: Date(timeIntervalSince1970: 0))
        let addedSecond = await viewModel.addProject(name: "Ticks", createdAt: Date(timeIntervalSince1970: 1))
        XCTAssertTrue(addedFirst)
        XCTAssertTrue(addedSecond)
        let firstSpace = try XCTUnwrap(viewModel.projects.first { $0.name == "Puzzles" }?.id)
        let secondSpace = try XCTUnwrap(viewModel.projects.first { $0.name == "Ticks" }?.id)
        let startedFirst = await viewModel.startTick(projectID: firstSpace, at: Date(timeIntervalSince1970: 100))
        let startedSecond = await viewModel.startTick(projectID: secondSpace, at: Date(timeIntervalSince1970: 110))
        let duplicateStart = await viewModel.startTick(projectID: secondSpace, at: Date(timeIntervalSince1970: 120))
        XCTAssertTrue(startedFirst)
        XCTAssertTrue(startedSecond)
        XCTAssertFalse(duplicateStart)
        let firstID = try XCTUnwrap(viewModel.activeSessions.first { $0.projectID == firstSpace }?.id)
        let secondID = try XCTUnwrap(viewModel.activeSessions.first { $0.projectID == secondSpace }?.id)
        let pausedFirst = await viewModel.pauseTick(sessionID: firstID, at: Date(timeIntervalSince1970: 130))
        let stoppedSecond = await viewModel.stopTick(sessionID: secondID, at: Date(timeIntervalSince1970: 150))
        XCTAssertTrue(pausedFirst)
        XCTAssertTrue(stoppedSecond)
        let saved = try await store.load()
        XCTAssertEqual(saved.sessions.first { $0.id == firstID }?.duration(at: Date(timeIntervalSince1970: 160)), 30)
        XCTAssertEqual(saved.sessions.first { $0.id == firstID }?.isPaused, true)
        XCTAssertEqual(saved.sessions.first { $0.id == secondID }?.duration(at: Date(timeIntervalSince1970: 160)), 40)
        XCTAssertEqual(saved.sessions.first { $0.id == secondID }?.isActive, false)
    }

    @MainActor
    func testViewModelPauseFreezesDurationUntilResume() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Tick", createdAt: Date(timeIntervalSince1970: 0))

        await viewModel.startTick(at: Date(timeIntervalSince1970: 100))
        let didPause = await viewModel.pauseTick(at: Date(timeIntervalSince1970: 160))

        XCTAssertTrue(didPause)
        XCTAssertTrue(viewModel.activeSession?.isPaused == true)
        XCTAssertEqual(viewModel.activeSession?.duration(at: Date(timeIntervalSince1970: 220)), 60)

        let didResume = await viewModel.resumeTick(at: Date(timeIntervalSince1970: 220))

        XCTAssertTrue(didResume)
        XCTAssertFalse(viewModel.activeSession?.isPaused == true)
        XCTAssertEqual(viewModel.activeSession?.duration(at: Date(timeIntervalSince1970: 250)), 90)
    }

    @MainActor
    func testResumeClearsPausedStateAfterFractionalTimestampIsSaved() async throws {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let store = TickDataStore(fileURL: fileURL)
        let viewModel = TickViewModel(store: store)
        let didAdd = await viewModel.addProject(name: "Tick", createdAt: Date(timeIntervalSince1970: 0))
        let didStart = await viewModel.startTick(at: Date(timeIntervalSince1970: 100.4))
        let didPause = await viewModel.pauseTick(at: Date(timeIntervalSince1970: 160.6))
        XCTAssertTrue(didAdd)
        XCTAssertTrue(didStart)
        XCTAssertTrue(didPause)
        XCTAssertTrue(viewModel.activeSession?.isPaused == true)

        let didResume = await viewModel.resumeTick(at: Date(timeIntervalSince1970: 220.8))
        XCTAssertTrue(didResume)
        XCTAssertFalse(viewModel.activeSession?.isPaused == true)
        let saved = try await store.load()
        XCTAssertNil(saved.sessions.first?.pausedAt)
    }

    @MainActor
    func testStoppingPausedTickDoesNotIncludePausedTime() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Tick", createdAt: Date(timeIntervalSince1970: 0))

        await viewModel.startTick(at: Date(timeIntervalSince1970: 100))
        await viewModel.pauseTick(at: Date(timeIntervalSince1970: 160))
        let didStop = await viewModel.stopTick(at: Date(timeIntervalSince1970: 400))

        XCTAssertTrue(didStop)
        XCTAssertNil(viewModel.activeSession)
        XCTAssertEqual(viewModel.sessions.first?.endedAt, Date(timeIntervalSince1970: 160))
        XCTAssertEqual(viewModel.sessions.first?.duration(at: Date(timeIntervalSince1970: 400)), 60)
    }

    @MainActor
    func testArchiveProjectRemovesProjectFromActiveProjects() async {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Alpha", createdAt: Date(timeIntervalSince1970: 0))
        guard let projectID = viewModel.activeProjects.first?.id else {
            XCTFail("Expected a project to archive.")
            return
        }

        let didArchive = await viewModel.archiveProject(id: projectID)

        XCTAssertTrue(didArchive)
        XCTAssertTrue(viewModel.projects.contains(where: { $0.id == projectID && $0.isArchived }))
        XCTAssertFalse(viewModel.activeProjects.contains(where: { $0.id == projectID }))
    }

    @MainActor
    func testRestoreProjectReturnsProjectToActiveProjects() async {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Alpha", createdAt: Date(timeIntervalSince1970: 0))
        guard let projectID = viewModel.activeProjects.first?.id else {
            XCTFail("Expected a project to restore.")
            return
        }
        _ = await viewModel.archiveProject(id: projectID)

        let didRestore = await viewModel.restoreProject(id: projectID)

        XCTAssertTrue(didRestore)
        XCTAssertTrue(viewModel.projects.contains(where: { $0.id == projectID && !$0.isArchived }))
        XCTAssertTrue(viewModel.activeProjects.contains(where: { $0.id == projectID }))
    }

    @MainActor
    func testMovingActiveProjectsPersistsDisplayOrder() async throws {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Alpha", createdAt: Date(timeIntervalSince1970: 0))
        await viewModel.addProject(name: "Beta", createdAt: Date(timeIntervalSince1970: 1))
        await viewModel.addProject(name: "Gamma", createdAt: Date(timeIntervalSince1970: 2))
        let projectIDs = viewModel.activeProjects.map(\.id)

        let didMove = await viewModel.moveActiveProjects(from: IndexSet(integer: 1), to: 0)

        XCTAssertTrue(didMove)
        XCTAssertEqual(viewModel.activeProjects.map(\.id), [projectIDs[1], projectIDs[0], projectIDs[2]])

        let reloadedViewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await reloadedViewModel.reload()

        XCTAssertEqual(reloadedViewModel.activeProjects.map(\.id), [projectIDs[1], projectIDs[0], projectIDs[2]])
    }

    @MainActor
    func testAppSavePreservesWidgetSessionWrittenAfterLoad() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let project = TickProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let store = TickDataStore(fileURL: urls.dataFileURL)
        try await store.save(TickStorageSnapshot(projects: [project], sessions: []))

        let viewModel = TickViewModel(store: store)
        await viewModel.loadIfNeeded()

        let widgetStore = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL
        )
        let widgetResult = try widgetStore.startTick(at: Date(timeIntervalSince1970: 100))

        await viewModel.addProject(name: "Admin", createdAt: Date(timeIntervalSince1970: 1))

        let savedSnapshot = try await store.load()

        XCTAssertTrue(widgetResult.didChange)
        XCTAssertEqual(savedSnapshot.projects.map(\.name), ["Studio", "Admin"])
        XCTAssertEqual(savedSnapshot.sessions.filter(\.isActive).count, 1)
        XCTAssertEqual(savedSnapshot.sessions.first?.projectID, project.id)
    }

    @MainActor
    func testAppMetadataEditKeepsWidgetStopTerminal() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer { try? FileManager.default.removeItem(at: urls.directoryURL) }
        let project = TickProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let startedAt = Date(timeIntervalSince1970: 100)
        let session = TimeSession(
            projectID: project.id, title: "Draft", notes: "", startedAt: startedAt,
            endedAt: nil, manualDuration: nil, entrySource: .timer, createdAt: startedAt
        )
        let store = TickDataStore(fileURL: urls.dataFileURL)
        try await store.save(TickStorageSnapshot(projects: [project], sessions: [session]))
        let viewModel = TickViewModel(store: store)
        await viewModel.loadIfNeeded()

        let widgetStore = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL, widgetSnapshotFileURL: urls.snapshotFileURL
        )
        XCTAssertTrue(try widgetStore.stopTick(at: Date(timeIntervalSince1970: 160)).didChange)
        let didUpdate = await viewModel.updateSession(
            id: session.id, title: "Finished", notes: "", projectID: project.id
        )
        XCTAssertTrue(didUpdate)

        let saved = try await store.load()
        XCTAssertEqual(saved.sessions.first?.title, "Finished")
        XCTAssertEqual(saved.sessions.first?.endedAt, Date(timeIntervalSince1970: 160))
        XCTAssertEqual(saved.sessions.filter(\.isActive).count, 0)
    }

    @MainActor
    func testConcurrentWidgetStartRejectsStaleAppStart() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer { try? FileManager.default.removeItem(at: urls.directoryURL) }
        let project = TickProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let store = TickDataStore(fileURL: urls.dataFileURL)
        try await store.save(TickStorageSnapshot(projects: [project], sessions: []))
        let viewModel = TickViewModel(store: store)
        await viewModel.loadIfNeeded()
        let widgetStore = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL, widgetSnapshotFileURL: urls.snapshotFileURL
        )
        XCTAssertTrue(try widgetStore.startTick(at: Date(timeIntervalSince1970: 100)).didChange)

        let didStart = await viewModel.startTick(at: Date(timeIntervalSince1970: 101))
        XCTAssertFalse(didStart)
        let saved = try await store.load()
        XCTAssertEqual(saved.sessions.filter(\.isActive).count, 1)
        XCTAssertEqual(saved.sessions.count, 1)
        XCTAssertTrue(viewModel.errorMessage?.contains("this Space has an active Tick") == true)
    }

    func testWidgetStopCannotStopReplacementTickAfterRefresh() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer { try? FileManager.default.removeItem(at: urls.directoryURL) }
        let project = TickProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let dataStore = TickDataStore(fileURL: urls.dataFileURL)
        try await dataStore.save(TickStorageSnapshot(projects: [project], sessions: []))
        let widget = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL, widgetSnapshotFileURL: urls.snapshotFileURL
        )
        _ = try widget.startTick(at: Date(timeIntervalSince1970: 100))
        let tappedSessionID = try XCTUnwrap(widget.loadStorageSnapshot().sessions.first(where: \.isActive)?.id)
        _ = try widget.stopTick(at: Date(timeIntervalSince1970: 150))
        _ = try widget.startTick(at: Date(timeIntervalSince1970: 200))

        let staleStop = try widget.stopTick(
            at: Date(timeIntervalSince1970: 210), expectedSessionID: tappedSessionID
        )
        let current = try widget.loadStorageSnapshot()
        XCTAssertFalse(staleStop.didChange)
        XCTAssertEqual(current.sessions.first(where: \.isActive)?.startedAt, Date(timeIntervalSince1970: 200))
        XCTAssertEqual(current.sessions.filter(\.isActive).count, 1)
    }

    @MainActor
    func testStaleSessionDraftChangesOnlyEditedMetadata() async throws {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }
        let project = TickProject(name: "Studio")
        let session = TimeSession(
            projectID: project.id, title: "Original title", notes: "Original notes",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: Date(timeIntervalSince1970: 160), manualDuration: nil,
            entrySource: .timer
        )
        let store = TickDataStore(fileURL: fileURL)
        try await store.save(TickStorageSnapshot(projects: [project], sessions: [session]))
        let viewModel = TickViewModel(store: store)
        await viewModel.loadIfNeeded()
        let firstSave = await viewModel.updateSession(
            id: session.id, title: "New title", notes: session.notes, projectID: project.id
        )
        let staleSave = await viewModel.updateSession(
            id: session.id, title: session.title, notes: "New notes", projectID: project.id,
            originalMetadata: session
        )

        XCTAssertTrue(firstSave)
        XCTAssertTrue(staleSave)
        let saved = try await store.load()
        XCTAssertEqual(saved.sessions.first?.title, "New title")
        XCTAssertEqual(saved.sessions.first?.notes, "New notes")
    }

    @MainActor
    func testManualTimeRejectsDeletedSpaceWithoutCreatingOrphan() async throws {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }
        let project = TickProject(name: "Studio")
        let store = TickDataStore(fileURL: fileURL)
        try await store.save(TickStorageSnapshot(projects: [project], sessions: []))
        let viewModel = TickViewModel(store: store)
        await viewModel.loadIfNeeded()
        let didDelete = await viewModel.deleteProject(id: project.id)
        XCTAssertTrue(didDelete)
        let didAdd = await viewModel.addManualSession(
            projectID: project.id, title: "Missing space", notes: "",
            date: Date(timeIntervalSince1970: 100), duration: 60
        )
        XCTAssertFalse(didAdd)
        let saved = try await store.load()
        XCTAssertTrue(saved.sessions.isEmpty)
    }

    @MainActor
    func testFailedLocalSaveDoesNotReportManualTimeSuccess() async throws {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }
        let project = TickProject(name: "Studio")
        let store = TickDataStore(fileURL: fileURL)
        try await store.save(TickStorageSnapshot(projects: [project], sessions: []))
        let viewModel = TickViewModel(store: store)
        await viewModel.loadIfNeeded()
        let originalData = try Data(contentsOf: fileURL)
        try FileManager.default.removeItem(at: fileURL)
        try FileManager.default.createDirectory(at: fileURL, withIntermediateDirectories: true)

        let didAdd = await viewModel.addManualSession(
            projectID: project.id, title: "Unsaved", notes: "",
            date: Date(timeIntervalSince1970: 100), duration: 60
        )
        XCTAssertFalse(didAdd)
        XCTAssertTrue(viewModel.sessions.isEmpty)
        XCTAssertTrue(viewModel.errorMessage?.contains("could not save") == true)

        try FileManager.default.removeItem(at: fileURL)
        try originalData.write(to: fileURL, options: .atomic)
        let reloaded = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await reloaded.reload()
        XCTAssertTrue(reloaded.sessions.isEmpty)
    }

    func testWidgetStartMirrorsStorageSnapshotToICloudStore() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let keyValueStore = InMemoryKeyValueStore()
        let widgetStore = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL,
            iCloudSyncStore: TickWidgetICloudSyncStore(keyValueStore: keyValueStore)
        )

        try await seedWidgetStore(
            TickWidgetStorageSnapshot(projects: [project], sessions: []),
            at: urls.dataFileURL
        )

        let result = try widgetStore.startTick(at: Date(timeIntervalSince1970: 100))
        let envelope = try XCTUnwrap(TickICloudSyncStore(keyValueStore: keyValueStore).loadEnvelope())

        XCTAssertTrue(result.didChange)
        XCTAssertEqual(envelope.snapshot.projects.map(\.id), [project.id])
        XCTAssertEqual(envelope.snapshot.sessions.count, 1)
        XCTAssertEqual(envelope.snapshot.sessions.first?.projectID, project.id)
        XCTAssertTrue(envelope.snapshot.sessions.first?.isActive == true)
    }

    func testWidgetSnapshotLoadUsesNewerStoppedSessionFromICloud() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let sessionID = UUID()
        let activeSession = TickWidgetStoredSession(
            id: sessionID,
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        var stoppedSession = activeSession
        stoppedSession.endedAt = Date(timeIntervalSince1970: 250)
        let keyValueStore = InMemoryKeyValueStore()
        let iCloudSyncStore = TickWidgetICloudSyncStore(keyValueStore: keyValueStore)
        let widgetStore = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL,
            iCloudSyncStore: iCloudSyncStore
        )

        try await seedWidgetStore(
            TickWidgetStorageSnapshot(projects: [project], sessions: [activeSession]),
            at: urls.dataFileURL,
            updatedAt: Date(timeIntervalSince1970: 200)
        )
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 500)],
            ofItemAtPath: urls.dataFileURL.path
        )
        try widgetStore.saveWidgetSnapshot(
            TickWidgetSnapshotBuilder.snapshot(
                from: TickWidgetStorageSnapshot(projects: [project], sessions: [activeSession]),
                defaultProjectID: project.id,
                at: Date(timeIntervalSince1970: 200)
            )
        )
        try iCloudSyncStore.save(
            TickWidgetStorageSnapshot(projects: [project], sessions: [stoppedSession]),
            updatedAt: Date(timeIntervalSince1970: 300)
        )

        let snapshot = try widgetStore.loadWidgetSnapshot(at: Date(timeIntervalSince1970: 400))
        let localStorage = try widgetStore.loadStorageSnapshot()

        XCTAssertNil(snapshot.activeSessionID)
        XCTAssertEqual(snapshot.todayTotalDuration, 150)
        XCTAssertEqual(localStorage.sessions.first?.endedAt, Date(timeIntervalSince1970: 250))
    }

    @MainActor
    func testAppStopUpdatesStaleRunningWidgetOnAnotherDevice() async throws {
        let appURLs = temporaryWidgetStoreURLs()
        let widgetURLs = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: appURLs.directoryURL)
            try? FileManager.default.removeItem(at: widgetURLs.directoryURL)
        }

        let project = TickProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let activeSession = TimeSession(
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            entrySource: .timer,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let activeSnapshot = TickStorageSnapshot(
            projects: [project],
            sessions: [activeSession]
        )
        let widgetActiveSnapshot = TickWidgetStorageSnapshot(
            projects: [
                TickWidgetStoredProject(
                    id: project.id,
                    name: project.name,
                    createdAt: project.createdAt,
                    isArchived: project.isArchived
                )
            ],
            sessions: [
                TickWidgetStoredSession(
                    id: activeSession.id,
                    projectID: project.id,
                    title: activeSession.title,
                    notes: activeSession.notes,
                    startedAt: activeSession.startedAt,
                    endedAt: nil,
                    manualDuration: nil,
                    entrySource: activeSession.entrySource.rawValue,
                    autoTickRuleID: nil,
                    createdAt: activeSession.createdAt
                )
            ]
        )
        let keyValueStore = InMemoryKeyValueStore()
        let appStore = TickDataStore(fileURL: appURLs.dataFileURL)
        let appICloudStore = TickICloudSyncStore(keyValueStore: keyValueStore)
        let widgetStore = TickWidgetActionStore(
            dataFileURL: widgetURLs.dataFileURL,
            widgetSnapshotFileURL: widgetURLs.snapshotFileURL,
            iCloudSyncStore: TickWidgetICloudSyncStore(keyValueStore: keyValueStore)
        )
        try await appStore.save(activeSnapshot, updatedAt: Date(timeIntervalSince1970: 200))
        try appICloudStore.save(activeSnapshot, updatedAt: Date(timeIntervalSince1970: 200))
        try await seedWidgetStore(
            widgetActiveSnapshot,
            at: widgetURLs.dataFileURL,
            updatedAt: Date(timeIntervalSince1970: 200)
        )
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 500)],
            ofItemAtPath: widgetURLs.dataFileURL.path
        )
        try widgetStore.saveWidgetSnapshot(
            TickWidgetSnapshotBuilder.snapshot(
                from: widgetActiveSnapshot,
                defaultProjectID: project.id,
                at: Date(timeIntervalSince1970: 200)
            )
        )
        let appViewModel = TickViewModel(
            store: appStore,
            locationService: AutoTickLocationService(),
            iCloudSyncStore: appICloudStore
        )
        await appViewModel.loadIfNeeded()

        let didStop = await appViewModel.stopTick(at: Date(timeIntervalSince1970: 300))
        let widgetSnapshot = try widgetStore.loadWidgetSnapshot(at: Date(timeIntervalSince1970: 400))
        let widgetStorage = try widgetStore.loadStorageSnapshot()

        XCTAssertTrue(didStop)
        XCTAssertNil(widgetSnapshot.activeSessionID)
        XCTAssertEqual(widgetSnapshot.todayTotalDuration, 200)
        XCTAssertEqual(widgetStorage.sessions.first?.id, activeSession.id)
        XCTAssertEqual(widgetStorage.sessions.first?.endedAt, Date(timeIntervalSince1970: 300))
    }

    func testWidgetStopUsesNewerActiveSessionFromICloud() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let project = TickWidgetStoredProject(
            id: UUID(),
            name: "Studio",
            createdAt: Date(timeIntervalSince1970: 0),
            isArchived: false
        )
        let activeSession = TickWidgetStoredSession(
            id: UUID(),
            projectID: project.id,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 100),
            endedAt: nil,
            manualDuration: nil,
            entrySource: "timer",
            autoTickRuleID: nil,
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let keyValueStore = InMemoryKeyValueStore()
        let iCloudSyncStore = TickWidgetICloudSyncStore(keyValueStore: keyValueStore)
        let widgetStore = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL,
            iCloudSyncStore: iCloudSyncStore
        )

        try await seedWidgetStore(
            TickWidgetStorageSnapshot(projects: [project], sessions: []),
            at: urls.dataFileURL
        )
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 150)],
            ofItemAtPath: urls.dataFileURL.path
        )
        try iCloudSyncStore.save(
            TickWidgetStorageSnapshot(projects: [project], sessions: [activeSession]),
            updatedAt: Date(timeIntervalSince1970: 200)
        )

        let result = try widgetStore.stopTick(at: Date(timeIntervalSince1970: 300))
        let envelope = try XCTUnwrap(iCloudSyncStore.loadEnvelope())

        XCTAssertTrue(result.didChange)
        XCTAssertEqual(envelope.snapshot.sessions.first?.id, activeSession.id)
        XCTAssertEqual(envelope.snapshot.sessions.first?.endedAt, Date(timeIntervalSince1970: 300))
    }

    @MainActor
    func testAppSaveMirrorsMergedWidgetSessionToICloudStore() async throws {
        let urls = temporaryWidgetStoreURLs()
        defer {
            try? FileManager.default.removeItem(at: urls.directoryURL)
        }

        let project = TickProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let keyValueStore = InMemoryKeyValueStore()
        let store = TickDataStore(fileURL: urls.dataFileURL)
        try await store.save(TickStorageSnapshot(projects: [project], sessions: []))

        let viewModel = TickViewModel(
            store: store,
            locationService: AutoTickLocationService(),
            iCloudSyncStore: TickICloudSyncStore(keyValueStore: keyValueStore)
        )
        await viewModel.loadIfNeeded()

        let widgetStore = TickWidgetActionStore(
            dataFileURL: urls.dataFileURL,
            widgetSnapshotFileURL: urls.snapshotFileURL,
            iCloudSyncStore: TickWidgetICloudSyncStore(keyValueStore: keyValueStore)
        )
        let widgetResult = try widgetStore.startTick(at: Date(timeIntervalSince1970: 100))

        await viewModel.addProject(name: "Admin", createdAt: Date(timeIntervalSince1970: 1))

        let envelope = try XCTUnwrap(TickICloudSyncStore(keyValueStore: keyValueStore).loadEnvelope())

        XCTAssertTrue(widgetResult.didChange)
        XCTAssertEqual(envelope.snapshot.projects.map(\.name), ["Studio", "Admin"])
        XCTAssertEqual(envelope.snapshot.sessions.filter(\.isActive).count, 1)
        XCTAssertEqual(envelope.snapshot.sessions.first?.projectID, project.id)
    }

    @MainActor
    func testAddingProjectSelectsNewProject() async {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "First", createdAt: Date(timeIntervalSince1970: 0))
        let firstProjectID = viewModel.selectedProjectID

        await viewModel.addProject(name: "Second", createdAt: Date(timeIntervalSince1970: 1))

        XCTAssertNotNil(firstProjectID)
        XCTAssertEqual(viewModel.selectedProjectID, viewModel.activeProjects.last?.id)
        XCTAssertNotEqual(viewModel.selectedProjectID, firstProjectID)
    }

    @MainActor
    func testRenamingProjectPersistsTrimmedName() async throws {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let store = TickDataStore(fileURL: fileURL)
        let viewModel = TickViewModel(store: store)
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        guard let projectID = viewModel.activeProjects.first?.id else {
            XCTFail("Expected a project to rename.")
            return
        }

        let didRename = await viewModel.updateProjectName(id: projectID, name: "  Client Work  ")

        XCTAssertTrue(didRename)
        XCTAssertEqual(viewModel.project(for: projectID)?.name, "Client Work")
        let loadedSnapshot = try await store.load()
        XCTAssertEqual(loadedSnapshot.projects.first?.name, "Client Work")
    }

    @MainActor
    func testRenamingProjectRejectsEmptyName() async {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        guard let projectID = viewModel.activeProjects.first?.id else {
            XCTFail("Expected a project to rename.")
            return
        }

        let didRename = await viewModel.updateProjectName(id: projectID, name: "   ")

        XCTAssertFalse(didRename)
        XCTAssertEqual(viewModel.errorMessage, "Space name cannot be empty.")
        XCTAssertEqual(viewModel.project(for: projectID)?.name, "Studio")
    }

    @MainActor
    func testArchivingSelectedProjectUpdatesSelectionToAnotherActiveProject() async {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "First", createdAt: Date(timeIntervalSince1970: 0))
        await viewModel.addProject(name: "Second", createdAt: Date(timeIntervalSince1970: 1))
        let firstProjectID = viewModel.activeProjects[0].id
        let secondProjectID = viewModel.activeProjects[1].id
        viewModel.selectedProjectID = firstProjectID

        let didArchive = await viewModel.archiveProject(id: firstProjectID)

        XCTAssertTrue(didArchive)
        XCTAssertEqual(viewModel.selectedProjectID, secondProjectID)
    }

    @MainActor
    func testArchivingProjectWithActiveSessionFails() async {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        guard let projectID = viewModel.activeProjects.first?.id else {
            XCTFail("Expected a project for active session test.")
            return
        }
        _ = await viewModel.startTick(at: Date(timeIntervalSince1970: 100))

        let didArchive = await viewModel.archiveProject(id: projectID)

        XCTAssertFalse(didArchive)
        XCTAssertEqual(viewModel.errorMessage, "Stop the active Tick before archiving this space.")
        XCTAssertTrue(viewModel.activeProjects.contains(where: { $0.id == projectID }))
    }

    @MainActor
    func testArchivingProjectDoesNotDeleteExistingSessions() async {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        guard let projectID = viewModel.activeProjects.first?.id else {
            XCTFail("Expected a project to archive.")
            return
        }
        await viewModel.addManualSession(
            projectID: projectID,
            title: "Manual",
            notes: "",
            date: Date(timeIntervalSince1970: 100),
            duration: 900
        )

        let didArchive = await viewModel.archiveProject(id: projectID)

        XCTAssertTrue(didArchive)
        XCTAssertEqual(viewModel.sessions(for: projectID).count, 1)
    }

    @MainActor
    func testArchivingProjectDoesNotDeleteAutoTickRules() async {
        let fileURL = temporaryStoreURL()
        defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        guard let projectID = viewModel.activeProjects.first?.id else {
            XCTFail("Expected a project to archive.")
            return
        }
        await viewModel.addAutoTickRule(
            projectID: projectID,
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 100,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )

        let didArchive = await viewModel.archiveProject(id: projectID)

        XCTAssertTrue(didArchive)
        XCTAssertEqual(viewModel.autoTickRules.count, 1)
        XCTAssertEqual(viewModel.autoTickRules.first?.projectID, projectID)
    }

    @MainActor
    func testViewModelUpdatesSessionDetailsAndPersists() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let store = TickDataStore(fileURL: fileURL)
        let viewModel = TickViewModel(store: store)
        await viewModel.addProject(name: "Original", createdAt: Date(timeIntervalSince1970: 0))
        await viewModel.addProject(name: "New Project", createdAt: Date(timeIntervalSince1970: 10))

        guard let originalProject = viewModel.activeProjects.first,
              let newProject = viewModel.activeProjects.last else {
            XCTFail("Expected test projects to exist.")
            return
        }

        await viewModel.addManualSession(
            projectID: originalProject.id,
            title: "",
            notes: "",
            date: Date(timeIntervalSince1970: 100),
            duration: 1_800
        )

        guard let session = viewModel.sessions.first else {
            XCTFail("Expected a session to update.")
            return
        }

        let didUpdate = await viewModel.updateSession(
            id: session.id,
            title: "  Follow-up planning  ",
            notes: "  Clean up tracked work.  ",
            projectID: newProject.id
        )

        XCTAssertTrue(didUpdate)
        XCTAssertEqual(viewModel.sessions.first?.title, "Follow-up planning")
        XCTAssertEqual(viewModel.sessions.first?.notes, "Clean up tracked work.")
        XCTAssertEqual(viewModel.sessions.first?.projectID, newProject.id)
        XCTAssertEqual(viewModel.sessions.first?.duration(), 1_800)
        XCTAssertEqual(viewModel.sessions.first?.entrySource, .manual)

        let reloadedViewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await reloadedViewModel.loadIfNeeded()

        XCTAssertEqual(reloadedViewModel.sessions.first?.title, "Follow-up planning")
        XCTAssertEqual(reloadedViewModel.sessions.first?.notes, "Clean up tracked work.")
        XCTAssertEqual(reloadedViewModel.sessions.first?.projectID, newProject.id)
    }

    @MainActor
    func testViewModelUpdatesAutoTickRuleAndPersists() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let store = TickDataStore(fileURL: fileURL)
        let viewModel = TickViewModel(store: store)
        await viewModel.addProject(name: "Original", createdAt: Date(timeIntervalSince1970: 0))
        await viewModel.addProject(name: "New Project", createdAt: Date(timeIntervalSince1970: 10))

        guard let originalProject = viewModel.activeProjects.first,
              let newProject = viewModel.activeProjects.last else {
            XCTFail("Expected test projects to exist.")
            return
        }

        await viewModel.addAutoTickRule(
            projectID: originalProject.id,
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )

        guard let rule = viewModel.autoTickRules.first else {
            XCTFail("Expected an Auto Tick rule to update.")
            return
        }

        let didUpdate = await viewModel.updateAutoTickRule(
            id: rule.id,
            projectID: newProject.id,
            name: "  Studio Door  ",
            radiusMeters: 225,
            startsOnArrival: false,
            stopsOnDeparture: true,
            isEnabled: false
        )

        XCTAssertTrue(didUpdate)
        XCTAssertEqual(viewModel.autoTickRules.first?.name, "Studio Door")
        XCTAssertEqual(viewModel.autoTickRules.first?.projectID, newProject.id)
        XCTAssertEqual(viewModel.autoTickRules.first?.radiusMeters, 225)
        XCTAssertFalse(viewModel.autoTickRules.first?.startsOnArrival ?? true)
        XCTAssertTrue(viewModel.autoTickRules.first?.stopsOnDeparture ?? false)
        XCTAssertFalse(viewModel.autoTickRules.first?.isEnabled ?? true)
        XCTAssertEqual(viewModel.autoTickRules.first?.latitude, 37.3318)
        XCTAssertEqual(viewModel.autoTickRules.first?.longitude, -122.0312)

        let reloadedViewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await reloadedViewModel.loadIfNeeded()

        XCTAssertEqual(reloadedViewModel.autoTickRules.first?.name, "Studio Door")
        XCTAssertEqual(reloadedViewModel.autoTickRules.first?.projectID, newProject.id)
        XCTAssertEqual(reloadedViewModel.autoTickRules.first?.radiusMeters, 225)
        XCTAssertFalse(reloadedViewModel.autoTickRules.first?.startsOnArrival ?? true)
        XCTAssertTrue(reloadedViewModel.autoTickRules.first?.stopsOnDeparture ?? false)
        XCTAssertFalse(reloadedViewModel.autoTickRules.first?.isEnabled ?? true)
    }

    @MainActor
    func testViewModelDeletesAutoTickRuleAndPersists() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let store = TickDataStore(fileURL: fileURL)
        let viewModel = TickViewModel(store: store)
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let projectID = viewModel.activeProjects[0].id

        await viewModel.addAutoTickRule(
            projectID: projectID,
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )

        guard let rule = viewModel.autoTickRules.first else {
            XCTFail("Expected an Auto Tick rule to delete.")
            return
        }

        let didDelete = await viewModel.deleteAutoTickRule(id: rule.id)

        XCTAssertTrue(didDelete)
        XCTAssertTrue(viewModel.autoTickRules.isEmpty)

        let reloadedViewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await reloadedViewModel.loadIfNeeded()

        XCTAssertTrue(reloadedViewModel.autoTickRules.isEmpty)
    }

    @MainActor
    func testInvalidAutoTickRuleUpdatesFailGracefully() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let projectID = viewModel.activeProjects[0].id

        await viewModel.addAutoTickRule(
            projectID: projectID,
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )

        guard let originalRule = viewModel.autoTickRules.first else {
            XCTFail("Expected an Auto Tick rule to validate.")
            return
        }

        let missingProjectUpdate = await viewModel.updateAutoTickRule(
            id: originalRule.id,
            projectID: UUID(),
            name: "Office",
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )
        let emptyNameUpdate = await viewModel.updateAutoTickRule(
            id: originalRule.id,
            projectID: projectID,
            name: "   ",
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )
        let zeroRadiusUpdate = await viewModel.updateAutoTickRule(
            id: originalRule.id,
            projectID: projectID,
            name: "Office",
            radiusMeters: 0,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )
        let noBehaviorUpdate = await viewModel.updateAutoTickRule(
            id: originalRule.id,
            projectID: projectID,
            name: "Office",
            radiusMeters: 150,
            startsOnArrival: false,
            stopsOnDeparture: false,
            isEnabled: true
        )

        XCTAssertFalse(missingProjectUpdate)
        XCTAssertFalse(emptyNameUpdate)
        XCTAssertFalse(zeroRadiusUpdate)
        XCTAssertFalse(noBehaviorUpdate)
        XCTAssertEqual(viewModel.autoTickRules.first, originalRule)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    @MainActor
    func testEnabledAutoTickArrivalStartsSession() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let projectID = viewModel.activeProjects[0].id

        await viewModel.addAutoTickRule(
            projectID: projectID,
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true,
            createdAt: Date(timeIntervalSince1970: 10)
        )

        let rule = viewModel.autoTickRules[0]
        let didStart = await viewModel.handleAutoTickEvent(
            ruleID: rule.id,
            event: .arrival,
            at: Date(timeIntervalSince1970: 100)
        )

        XCTAssertTrue(didStart)
        XCTAssertEqual(viewModel.activeSession?.entrySource, .autoLocation)
        XCTAssertEqual(viewModel.activeSession?.autoTickRuleID, rule.id)
        XCTAssertEqual(viewModel.activeSession?.projectID, projectID)
        XCTAssertEqual(viewModel.activeSession?.title, "Office")
    }

    @MainActor
    func testDisabledAutoTickArrivalDoesNothing() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))

        await viewModel.addAutoTickRule(
            projectID: viewModel.activeProjects[0].id,
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: false
        )

        let didStart = await viewModel.handleAutoTickEvent(
            ruleID: viewModel.autoTickRules[0].id,
            event: .arrival,
            at: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(didStart)
        XCTAssertTrue(viewModel.sessions.isEmpty)
    }

    @MainActor
    func testAutoTickArrivalDoesNotDuplicateActiveSession() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        await viewModel.startTick(at: Date(timeIntervalSince1970: 50))

        await viewModel.addAutoTickRule(
            projectID: viewModel.activeProjects[0].id,
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )

        let didStart = await viewModel.handleAutoTickEvent(
            ruleID: viewModel.autoTickRules[0].id,
            event: .arrival,
            at: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(didStart)
        XCTAssertEqual(viewModel.sessions.filter(\.isActive).count, 1)
        XCTAssertEqual(viewModel.activeSession?.entrySource, .timer)
    }

    @MainActor
    func testAutoTickArrivalResumesPausedAssociatedAutoSession() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))

        await viewModel.addAutoTickRule(
            projectID: viewModel.activeProjects[0].id,
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )

        let rule = viewModel.autoTickRules[0]
        await viewModel.handleAutoTickEvent(
            ruleID: rule.id,
            event: .arrival,
            at: Date(timeIntervalSince1970: 100)
        )
        await viewModel.pauseTick(at: Date(timeIntervalSince1970: 160))

        let didResume = await viewModel.handleAutoTickEvent(
            ruleID: rule.id,
            event: .arrival,
            at: Date(timeIntervalSince1970: 220)
        )

        XCTAssertTrue(didResume)
        XCTAssertEqual(viewModel.sessions.filter(\.isActive).count, 1)
        XCTAssertFalse(viewModel.activeSession?.isPaused == true)
        XCTAssertEqual(viewModel.activeSession?.entrySource, .autoLocation)
        XCTAssertEqual(viewModel.activeSession?.autoTickRuleID, rule.id)
        XCTAssertEqual(viewModel.activeSession?.accumulatedPausedDuration, 60)
        XCTAssertEqual(viewModel.activeSession?.duration(at: Date(timeIntervalSince1970: 250)), 90)
    }

    @MainActor
    func testAutoTickDepartureStopsOnlyAssociatedAutoSession() async {
        let fileURL = temporaryStoreURL()
        defer {
            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        }

        let viewModel = TickViewModel(store: TickDataStore(fileURL: fileURL))
        await viewModel.addProject(name: "Studio", createdAt: Date(timeIntervalSince1970: 0))
        let projectID = viewModel.activeProjects[0].id
        await viewModel.addManualSession(
            projectID: projectID,
            title: "Manual",
            notes: "",
            date: Date(timeIntervalSince1970: 20),
            duration: 600
        )

        await viewModel.addAutoTickRule(
            projectID: projectID,
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true,
            createdAt: Date(timeIntervalSince1970: 30)
        )
        await viewModel.addAutoTickRule(
            projectID: projectID,
            name: "Workshop",
            latitude: 37.332,
            longitude: -122.032,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true,
            createdAt: Date(timeIntervalSince1970: 40)
        )

        let officeRule = viewModel.autoTickRules[0]
        let workshopRule = viewModel.autoTickRules[1]
        await viewModel.handleAutoTickEvent(
            ruleID: officeRule.id,
            event: .arrival,
            at: Date(timeIntervalSince1970: 100)
        )

        let didStopWrongRule = await viewModel.handleAutoTickEvent(
            ruleID: workshopRule.id,
            event: .departure,
            at: Date(timeIntervalSince1970: 200)
        )
        XCTAssertFalse(didStopWrongRule)
        XCTAssertTrue(viewModel.activeSession?.isActive == true)

        let didStopOffice = await viewModel.handleAutoTickEvent(
            ruleID: officeRule.id,
            event: .departure,
            at: Date(timeIntervalSince1970: 300)
        )

        XCTAssertTrue(didStopOffice)
        XCTAssertNil(viewModel.activeSession)
        XCTAssertEqual(viewModel.sessions.first(where: { $0.entrySource == .manual })?.duration(), 600)
        XCTAssertEqual(viewModel.sessions.first(where: { $0.autoTickRuleID == officeRule.id })?.endedAt, Date(timeIntervalSince1970: 300))
    }

    @MainActor
    func testAutoTickRegionNotificationsSkipWhenEventDoesNotChangeSession() async {
        let notifications = AutoTickNotificationSpy()
        let service = AutoTickLocationService(notificationService: notifications)
        let rule = AutoTickRule(
            projectID: UUID(),
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )

        service.refreshMonitoring(for: [rule])
        service.regionEventHandler = { _, _ in false }

        let didNotifyStart = await service.processRegionEvent(ruleID: rule.id, event: .arrival)
        let didNotifyStop = await service.processRegionEvent(ruleID: rule.id, event: .departure)

        XCTAssertFalse(didNotifyStart)
        XCTAssertFalse(didNotifyStop)
        XCTAssertTrue(notifications.startedNotifications.isEmpty)
        XCTAssertTrue(notifications.stoppedNotifications.isEmpty)
    }

    @MainActor
    func testAutoTickRegionNotificationsSendAfterEventChangesSession() async {
        let notifications = AutoTickNotificationSpy()
        let service = AutoTickLocationService(notificationService: notifications)
        let rule = AutoTickRule(
            projectID: UUID(),
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )
        var handledEvents: [AutoTickRegionEvent] = []

        service.refreshMonitoring(for: [rule])
        service.regionEventHandler = { handledRuleID, event in
            XCTAssertEqual(handledRuleID, rule.id)
            handledEvents.append(event)
            return true
        }

        let didNotifyStart = await service.processRegionEvent(ruleID: rule.id, event: .arrival)
        let didNotifyStop = await service.processRegionEvent(ruleID: rule.id, event: .departure)

        XCTAssertTrue(didNotifyStart)
        XCTAssertTrue(didNotifyStop)
        XCTAssertEqual(handledEvents, [.arrival, .departure])
        XCTAssertEqual(notifications.startedNotifications.count, 1)
        XCTAssertEqual(notifications.startedNotifications.first?.projectName, "Tick")
        XCTAssertEqual(notifications.startedNotifications.first?.ruleName, "Office")
        XCTAssertEqual(notifications.stoppedNotifications.count, 1)
        XCTAssertEqual(notifications.stoppedNotifications.first?.projectName, "Tick")
        XCTAssertEqual(notifications.stoppedNotifications.first?.ruleName, "Office")
    }

    func testDeniedAutoTickLocationPermissionIsNonTrackingState() {
        let status = AutoTickLocationAuthorizationStatus.denied

        XCTAssertFalse(status.canRequestCurrentLocation)
        XCTAssertFalse(status.canMonitorRegions)
        XCTAssertFalse(status.needsPermissionRequest)
        XCTAssertTrue(status.displayText.contains("denied"))
    }

    func testWhenInUseAutoTickLocationPermissionDoesNotEnableBackgroundMonitoring() {
        let status = AutoTickLocationAuthorizationStatus.authorizedWhenInUse

        XCTAssertTrue(status.canRequestCurrentLocation)
        XCTAssertFalse(status.canMonitorRegions)
        XCTAssertTrue(status.canRequestAlwaysAuthorization)
        XCTAssertTrue(status.displayText.contains("Always"))
    }

    func testAlwaysAutoTickLocationPermissionEnablesBackgroundMonitoring() {
        let status = AutoTickLocationAuthorizationStatus.authorizedAlways

        XCTAssertTrue(status.canRequestCurrentLocation)
        XCTAssertTrue(status.canMonitorRegions)
        XCTAssertFalse(status.canRequestAlwaysAuthorization)
    }

    @MainActor
    func testAutoTickRegionEventWaitsForSavedRulesToLoad() async {
        let service = AutoTickLocationService(notificationService: AutoTickNotificationSpy())
        let rule = AutoTickRule(
            projectID: UUID(),
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )
        let handledEvent = expectation(description: "Queued region event handled after rules load")

        service.regionEventHandler = { handledRuleID, event in
            XCTAssertEqual(handledRuleID, rule.id)
            XCTAssertEqual(event, .arrival)
            handledEvent.fulfill()
            return false
        }

        let didHandleBeforeRulesLoaded = await service.processRegionEvent(ruleID: rule.id, event: .arrival)
        XCTAssertFalse(didHandleBeforeRulesLoaded)

        service.refreshMonitoring(for: [rule])
        await fulfillment(of: [handledEvent], timeout: 1)
    }

    @MainActor
    func testDeterminedInsideRegionIsHandledAsArrival() async {
        let service = AutoTickLocationService(notificationService: AutoTickNotificationSpy())
        let rule = AutoTickRule(
            projectID: UUID(),
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )
        let handledEvent = expectation(description: "Inside region handled as arrival")
        let region = CLCircularRegion(
            center: CLLocationCoordinate2D(latitude: rule.latitude, longitude: rule.longitude),
            radius: rule.radiusMeters,
            identifier: "tick.autoTick.\(rule.id.uuidString)"
        )

        service.refreshMonitoring(for: [rule])
        service.regionEventHandler = { handledRuleID, event in
            XCTAssertEqual(handledRuleID, rule.id)
            XCTAssertEqual(event, .arrival)
            handledEvent.fulfill()
            return false
        }

        service.locationManager(CLLocationManager(), didDetermineState: .inside, for: region)
        await fulfillment(of: [handledEvent], timeout: 1)
    }

    @MainActor
    func testAutoTickMonitoringFailurePublishesVisibleError() {
        let service = AutoTickLocationService(notificationService: AutoTickNotificationSpy())
        let rule = AutoTickRule(
            projectID: UUID(),
            name: "Office",
            latitude: 37.3318,
            longitude: -122.0312,
            radiusMeters: 150,
            startsOnArrival: true,
            stopsOnDeparture: true,
            isEnabled: true
        )
        let region = CLCircularRegion(
            center: CLLocationCoordinate2D(latitude: rule.latitude, longitude: rule.longitude),
            radius: rule.radiusMeters,
            identifier: "tick.autoTick.\(rule.id.uuidString)"
        )
        let expectedError = NSError(
            domain: kCLErrorDomain,
            code: CLError.Code.regionMonitoringFailure.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "Region monitoring failed."]
        )
        var publishedState: AutoTickLocationState?

        service.refreshMonitoring(for: [rule])
        service.stateDidChange = { publishedState = $0 }
        service.locationManager(
            CLLocationManager(),
            monitoringDidFailFor: region,
            withError: expectedError
        )

        XCTAssertEqual(publishedState?.statusMessage, "Tick could not monitor Office.")
        XCTAssertEqual(publishedState?.errorMessage, "Region monitoring failed.")
    }

    private func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("tick-data.json")
    }

    private func temporaryWidgetStoreURLs() -> (
        directoryURL: URL,
        dataFileURL: URL,
        snapshotFileURL: URL
    ) {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)

        return (
            directoryURL,
            directoryURL.appendingPathComponent("tick-data.json"),
            directoryURL.appendingPathComponent("tick-widget-snapshot.json")
        )
    }

    private func temporaryVoiceMemoStoreURLs() -> (
        directoryURL: URL,
        metadataFileURL: URL,
        audioDirectoryURL: URL,
        iCloudMetadataFileURL: URL,
        iCloudAudioDirectoryURL: URL
    ) {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let iCloudDirectoryURL = directoryURL.appendingPathComponent("iCloud", isDirectory: true)

        return (
            directoryURL,
            directoryURL.appendingPathComponent("tick-voice-memos.json"),
            directoryURL.appendingPathComponent("VoiceMemos", isDirectory: true),
            iCloudDirectoryURL.appendingPathComponent("tick-voice-memos.json"),
            iCloudDirectoryURL.appendingPathComponent("VoiceMemos", isDirectory: true)
        )
    }

    private func encodeVoiceMemoSnapshot(_ snapshot: TickVoiceMemoStorageSnapshot, at fileURL: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try encoder.encode(snapshot)
        try data.write(to: fileURL, options: [.atomic])
    }

    private func decodeVoiceMemoSnapshot(at fileURL: URL) throws -> TickVoiceMemoStorageSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try Data(contentsOf: fileURL)
        return try decoder.decode(TickVoiceMemoStorageSnapshot.self, from: data)
    }

    func testUntitledSessionsUseTickingPlaceholderWithoutReplacingNamedSessions() {
        let projectID = UUID()
        let titled = TimeSession(
            projectID: projectID,
            title: "Planning",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 1),
            endedAt: nil,
            manualDuration: 300,
            entrySource: .manual
        )
        let untitledA = TimeSession(
            projectID: projectID,
            title: " ",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 2),
            endedAt: nil,
            manualDuration: 300,
            entrySource: .manual
        )
        let untitledB = TimeSession(
            projectID: projectID,
            title: "",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 3),
            endedAt: nil,
            manualDuration: 300,
            entrySource: .manual
        )

        let titles = SessionFallbackTitleProvider.untitledSessionTitles(for: [titled, untitledA, untitledB])

        XCTAssertEqual(titles[untitledA.id], "Ticking...")
        XCTAssertEqual(titles[untitledB.id], "Ticking...")
        XCTAssertNil(titles[titled.id])
    }

    func testFallbackTitleReturnsTickForTitledSession() {
        let projectID = UUID()
        let titled = TimeSession(
            projectID: projectID,
            title: "Named",
            notes: "",
            startedAt: Date(timeIntervalSince1970: 10),
            endedAt: nil,
            manualDuration: 600,
            entrySource: .manual
        )

        let fallback = SessionFallbackTitleProvider.fallbackTitle(for: titled, in: [titled])

        XCTAssertEqual(fallback, "Tick")
    }

    private func seedWidgetStore(
        _ snapshot: TickWidgetStorageSnapshot,
        at fileURL: URL,
        updatedAt: Date? = nil
    ) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data: Data
        if let updatedAt {
            data = try encoder.encode(
                TickStorageFileEnvelope(updatedAt: updatedAt, snapshot: snapshot)
            )
        } else {
            data = try encoder.encode(snapshot)
        }
        try data.write(to: fileURL, options: [.atomic])
    }
}

private final class InMemoryKeyValueStore: TickKeyValueStore {
    private var values: [String: Data] = [:]

    func data(forKey defaultName: String) -> Data? {
        values[defaultName]
    }

    func set(_ value: Any?, forKey defaultName: String) {
        values[defaultName] = value as? Data
    }

    func synchronize() -> Bool {
        true
    }
}

@MainActor
private final class AutoTickNotificationSpy: AutoTickNotificationSending {
    private(set) var didRequestAuthorization = false
    private(set) var startedNotifications: [(projectName: String, ruleName: String)] = []
    private(set) var stoppedNotifications: [(projectName: String, ruleName: String)] = []

    func requestAuthorizationIfNeeded() async {
        didRequestAuthorization = true
    }

    func notifyAutoTickStarted(projectName: String, ruleName: String) async {
        startedNotifications.append((projectName, ruleName))
    }

    func notifyAutoTickStopped(projectName: String, ruleName: String) async {
        stoppedNotifications.append((projectName, ruleName))
    }
}
