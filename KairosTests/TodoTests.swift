import AppKit
import XCTest
@testable import Kairos

final class TodoTests: XCTestCase {
    private func makeTempStore() -> (TodoStore, URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("kairos-todos-test-\(UUID().uuidString).json")
        return (TodoStore(storageURL: url), url)
    }

    func testTodoStoreCRUDAndPersistenceAcrossRestart() throws {
        let (store, url) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: url) }

        let day = CivilDate(year: 2026, month: 12, day: 26)
        XCTAssertNil(store.add(title: "   \n ", for: day))
        let first = try XCTUnwrap(store.add(title: "整理周报", for: day))
        let second = try XCTUnwrap(store.add(title: "评审台历新交互", for: day))

        XCTAssertEqual(store.items(for: day).count, 2)
        XCTAssertEqual(store.summary(for: day).completed, 0)

        let toggled = try XCTUnwrap(store.toggle(id: first.id, for: day))
        XCTAssertTrue(toggled.isCompleted)
        XCTAssertNotNil(toggled.completedAt)
        XCTAssertEqual(store.summary(for: day).completed, 1)

        // Reload from disk to verify atomic JSON persistence.
        let reloaded = TodoStore(storageURL: url)
        XCTAssertEqual(reloaded.items(for: day).map(\.title), ["整理周报", "评审台历新交互"])
        XCTAssertTrue(reloaded.items(for: day)[0].isCompleted)
        XCTAssertFalse(reloaded.items(for: day)[1].isCompleted)

        // Clear completed keeps incomplete items.
        XCTAssertEqual(reloaded.clearCompleted(for: day), 1)
        XCTAssertEqual(reloaded.items(for: day).map(\.id), [second.id])
        XCTAssertTrue(reloaded.delete(id: second.id, for: day))
        XCTAssertTrue(reloaded.items(for: day).isEmpty)
    }

    func testTodoSummaryPrioritizesIncompleteWhenOverflowing() throws {
        let (store, url) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: url) }

        let day = CivilDate(year: 2026, month: 12, day: 26)
        let a = try XCTUnwrap(store.add(title: "已完成一", for: day))
        let b = try XCTUnwrap(store.add(title: "已完成二", for: day))
        let c = try XCTUnwrap(store.add(title: "待办三", for: day))
        let d = try XCTUnwrap(store.add(title: "待办四", for: day))
        _ = store.toggle(id: a.id, for: day)
        _ = store.toggle(id: b.id, for: day)

        let summary = store.summary(for: day)
        XCTAssertEqual(summary.total, 4)
        XCTAssertEqual(summary.completed, 2)
        XCTAssertEqual(summary.overflowCount, 2)
        XCTAssertEqual(summary.visibleItems.map(\.id), [c.id, d.id])
    }

    func testCarryOverMovesOnlyIncompleteAndDeduplicates() throws {
        let (store, url) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: url) }

        let today = CivilDate(year: 2026, month: 12, day: 26)
        let yesterday = today.adding(days: -1)
        let doneYesterday = try XCTUnwrap(store.add(title: "已完成的旧事", for: yesterday))
        _ = store.toggle(id: doneYesterday.id, for: yesterday)
        _ = store.add(title: "顺延这项", for: yesterday)
        _ = store.add(title: "今天已有", for: yesterday)
        _ = store.add(title: "今天已有", for: today)

        XCTAssertEqual(store.pendingCarryOverCount(before: today), 1)
        XCTAssertEqual(store.carryOverIncomplete(to: today), 1)

        // Completed item stays on yesterday; incomplete item moved to today without duplicating.
        XCTAssertEqual(store.items(for: yesterday).map(\.title), ["已完成的旧事"])
        XCTAssertEqual(store.items(for: today).map(\.title), ["今天已有", "顺延这项"])
        XCTAssertEqual(store.pendingCarryOverCount(before: today), 0)
    }

    func testDailyNoteCatalogCoversSolarTermsFestivalsAndOrdinaryDays() {
        let winterSolstice = CivilDate(year: 2026, month: 12, day: 22)
        let solsticeNote = DailyNoteCatalog.note(for: winterSolstice)
        XCTAssertEqual(solsticeNote.tag, "节气 · 冬至")
        XCTAssertTrue(solsticeNote.footnote.contains("冬至三候"))

        let newYear = CivilDate(year: 2027, month: 1, day: 1)
        let newYearNote = DailyNoteCatalog.note(for: newYear)
        XCTAssertEqual(newYearNote.tag, "岁时 · 元旦")

        let ordinary1 = CivilDate(year: 2026, month: 12, day: 26)
        let ordinary2 = CivilDate(year: 2026, month: 12, day: 27)
        let note1 = DailyNoteCatalog.note(for: ordinary1)
        let note2 = DailyNoteCatalog.note(for: ordinary2)
        XCTAssertTrue(note1.tag.contains("冬签"))
        XCTAssertNotEqual(note1.text, note2.text)
    }

    func testBottomCardModeSettingDefaultsToDailyTodoAndPersists() {
        let suite = "kairos.bottomcard.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.bottomCardMode, .dailyTodo)
        store.bottomCardMode = .aiEvents
        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.bottomCardMode, .aiEvents)
        defaults.removePersistentDomain(forName: suite)
    }

    func testSceneTodoPanelAndDirectCheckboxToggleAndFocusReturn() throws {
        let previousMode = SettingsStore.shared.bottomCardMode
        SettingsStore.shared.bottomCardMode = .dailyTodo
        let day = CivilDate(year: 2099, month: 6, day: 15)
        defer {
            for item in TodoStore.shared.items(for: day) {
                TodoStore.shared.delete(id: item.id, for: day)
            }
            SettingsStore.shared.bottomCardMode = previousMode
        }

        let scene = CalendarSceneView(store: CalendarStore(clock: FixedClock(now: day.noonDate(), calendar: .kairos)))
        // Open TodoPanel from bottom card focus.
        scene.openBottomCard(returnFocus: .aiCard)
        XCTAssertTrue(scene.isTodoPanelOpen)
        XCTAssertFalse(scene.isDetailOpen)

        let added = try XCTUnwrap(scene.todoPanelSubmit("测试纸面勾选"))
        XCTAssertEqual(scene.todoPanelDisplayedItems.count, 1)
        XCTAssertFalse(added.isCompleted)

        // Dismiss returns focus to bottom card (.aiCard).
        scene.dismissTodoPanel()
        XCTAssertFalse(scene.isTodoPanelOpen)
        XCTAssertEqual(scene.focusTarget, .aiCard)

        // Direct paper-face checkbox toggle on row 0 works without opening overlay.
        let hit = PaperRegions.todoCheckboxHitRect(at: 0)
        let scenePoint = CGPoint(
            x: DesignMetrics.paperOriginX + hit.midX,
            y: DesignMetrics.paperOriginY + hit.midY
        )
        let toggled = try XCTUnwrap(scene.togglePaperTodoCheckbox(at: scenePoint))
        XCTAssertTrue(toggled.isCompleted)
        XCTAssertFalse(scene.isTodoPanelOpen)

        // Month picker accessibility label reflects the todo count on that day.
        scene.openMonthPicker(returnFocus: .monthButton)
        let dateElements = scene.monthPickerAccessibleDates()
        XCTAssertTrue(dateElements.contains { $0.accessibilityLabel()?.contains("有 1 项待办") == true })
        scene.dismissMonthPicker()
    }
}
