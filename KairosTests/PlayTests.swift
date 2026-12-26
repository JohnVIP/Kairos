import XCTest
import AppKit
@testable import Kairos

final class PlayTests: XCTestCase {
    private let day = CivilDate(year: 2026, month: 12, day: 26)
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func tearDown() {
        try? FileManager.default.removeItem(at: url)
        super.tearDown()
    }

    func testLetterLifecycleAndEarlyAccess() throws {
        let box = LetterBox(url: url)
        XCTAssertFalse(box.damaged)
        XCTAssertThrowsError(try box.send(" ", due: day.adding(days: 1), today: day))
        XCTAssertThrowsError(try box.send("a", due: day, today: day))
        XCTAssertThrowsError(try box.send(String(repeating: "字", count: 501), due: day.adding(days: 1), today: day))
        let letter = try box.send("  见字如面。 ", due: day.adding(days: 1), today: day)
        let due = day.adding(days: 10)
        try box.changeDate(letter.id, to: due, today: day)
        let reloaded = LetterBox(url: url)
        XCTAssertThrowsError(try reloaded.unseal(letter.id, today: day.adding(days: 9)))
        XCTAssertEqual(reloaded.arrivals(on: day), 0)
        XCTAssertEqual(reloaded.arrivals(on: due), 1)
        XCTAssertThrowsError(try reloaded.changeDate(letter.id, to: due.adding(days: 1), today: due))
        XCTAssertEqual(try reloaded.unseal(letter.id, today: due), "见字如面。")
        XCTAssertEqual(LetterBox(url: url).arrivals(on: due), 0)
        try reloaded.remove(letter.id)
        XCTAssertTrue(LetterBox(url: url).letters.isEmpty)
    }

    func testDamagedMailboxIsNotOverwritten() throws {
        let original = Data([0, 1, 2])
        try original.write(to: url)
        let box = LetterBox(url: url)
        XCTAssertTrue(box.damaged)
        XCTAssertThrowsError(try box.send("信", due: day.adding(days: 1), today: day))
        XCTAssertEqual(try Data(contentsOf: url), original)
    }

    func testTwelveStoriesAndWeekBoundary() {
        var stories = Set<String>()
        for month in 1...12 {
            let first = CivilDate(year: 2028, month: month, day: 9).startOfWeekMonday()
            let week = (0...6).map { PaperTheatre(day: first.adding(days: $0), monday: true) }
            XCTAssertEqual(week.map(\.frame), Array(0...6))
            XCTAssertEqual(Set(week.map(\.caption)).count, 7)
            stories.insert(week[0].title)
        }
        XCTAssertEqual(stories.count, 12)
        let sunday = CivilDate(year: 2027, month: 1, day: 3)
        XCTAssertEqual(PaperTheatre(day: sunday, monday: true).month, 12)
        XCTAssertEqual(PaperTheatre(day: sunday, monday: false).frame, 0)
    }

    @MainActor func testPlayMenuAndPaperCache() throws {
        let scene = CalendarSceneView(store: CalendarStore())
        XCTAssertEqual(scene.hitHoverTarget(at: CGPoint(x: 178, y: 84)), .playButton)
        let menu = AppDelegate().playMenu()
        XCTAssertEqual(menu.items.count, SettingsStore.shared.theatreEnabled ? 4 : 3)
        XCTAssertTrue(menu.items.contains { $0.title.contains("邮局") })
        var look = PaperLook(dark: false, festivalEnabled: true, weekStartsOnMonday: true)
        func render() -> NSImage { PaperPainter.scene(day: day, today: day, look: look, scale: 1) }
        let plain = render()
        look.theatreEnabled = true
        let theatre = render()
        XCTAssertFalse(plain === theatre)
        look.hasMail = true
        XCTAssertFalse(theatre === render())
    }

    func testReplayPacingAndReducedMotion() throws {
        let continuous = (0..<780).compactMap { StoryTimeline(elapsed: Double($0)/100, reduceMotion: false) }
        XCTAssertEqual(continuous.count, 780)
        XCTAssertEqual(Set(continuous.map(\.frame)), Set(0...6))
        XCTAssertEqual(continuous.first?.progress, 0)
        XCTAssertEqual(continuous.last?.progress, 1)
        XCTAssertEqual(continuous.first?.opacity, 0)
        XCTAssertLessThan(try XCTUnwrap(continuous.last).opacity, 0.01)
        for i in 36...724 {
            let step = continuous[i].progress - continuous[i-1].progress
            XCTAssertGreaterThan(step, 0)
            XCTAssertLessThan(step, 0.002)
        }
        for i in 0..<7 {
            let still = try XCTUnwrap(StoryTimeline(elapsed: Double(i)+0.85, reduceMotion: true))
            XCTAssertEqual(still.frame, i)
            XCTAssertEqual(still.progress, CGFloat(i)/6)
            XCTAssertEqual(still.opacity, 1)
        }
        XCTAssertNil(StoryTimeline(elapsed: 7, reduceMotion: true))
        XCTAssertNil(StoryTimeline(elapsed: 7.8, reduceMotion: false))
    }

    func testAllMonthlyScenesMatchTheirReplayPositions() throws {
        let buffer = try XCTUnwrap(CGContext(data: nil, width: 340, height: 94, bitsPerComponent: 8,
            bytesPerRow: 340 * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        buffer.translateBy(x: 0, y: -PaperRegions.story.minY)
        for month in 1...12 {
            let first = CivilDate(year: 2027, month: month, day: 9).startOfWeekMonday()
            let theme = PaperTheme.resolve(day: first, dark: month.isMultiple(of: 2), festivalEnabled: false)
            var images = Set<Data>()
            for i in 0...6 {
                let scene = PaperTheatre(day: first.adding(days: i), monday: true)
                func draw(_ progress: CGFloat?) throws -> Data {
                    buffer.clear(PaperRegions.story)
                    scene.draw(buffer, theme: theme, progress: progress)
                    return Data(bytes: try XCTUnwrap(buffer.data), count: buffer.height * buffer.bytesPerRow)
                }
                let still = try draw(nil)
                XCTAssertEqual(try draw(CGFloat(i)/6), still)
                images.insert(still)
            }
            XCTAssertEqual(images.count, 7, "month \(month)")
        }
    }

    func testTheatreHonoursSavedChoice() throws {
        let suite = "kairos.theatre.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        XCTAssertTrue(settings.theatreEnabled)
        settings.theatreEnabled = false
        XCTAssertFalse(SettingsStore(defaults: defaults).theatreEnabled)
    }

    @MainActor func testReplayControlAtDifferentSizesAndInterruption() throws {
        let initial = SettingsStore.shared.theatreEnabled
        defer { SettingsStore.shared.theatreEnabled = initial }
        SettingsStore.shared.theatreEnabled = true
        let scene = CalendarSceneView(store: CalendarStore(clock: FixedClock(now: day.noonDate(), calendar: .kairos)))
        let window = CalendarPanel(contentRect: scene.bounds, styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
        window.contentView = scene
        for size in CalendarSize.allCases {
            window.setContentSize(NSSize(width: DesignMetrics.sceneWidth * size.scale,
                                         height: DesignMetrics.sceneHeight * size.scale))
            scene.fitToWindow()
            let centre = CGPoint(x: scene.bounds.midX, y: scene.bounds.height * 0.585)
            XCTAssertEqual(scene.hitHoverTarget(at: centre), .replayButton)
            func click() throws {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: scene.convert(centre, to: nil),
                        modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                        eventNumber: 1, clickCount: 1, pressure: 1))
                    if type == .leftMouseDown { scene.mouseDown(with: event) } else { scene.mouseUp(with: event) }
                }
            }
            try click()
            XCTAssertTrue(scene.isReplaying)
            try click()
            XCTAssertFalse(scene.isReplaying)
            XCTAssertEqual(scene.store.viewingDay, day)
        }
        let replayKey = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .option,
            timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "®",
            charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15))
        scene.keyDown(with: replayKey)
        XCTAssertTrue(scene.isReplaying)
        scene.openMonthPicker()
        XCTAssertFalse(scene.isReplaying)
        scene.dismissMonthPicker()
        scene.replayWeek()
        scene.jump(to: day.adding(days: 1))
        XCTAssertFalse(scene.isReplaying)
        scene.replayWeek()
        SettingsStore.shared.theatreEnabled = false
        XCTAssertFalse(scene.isReplaying)
        XCTAssertNil(scene.hitHoverTarget(at: CGPoint(x: scene.bounds.midX, y: scene.bounds.height * 0.585)))
        SettingsStore.shared.theatreEnabled = true
        scene.replayWeek()
        window.contentView = nil
        XCTAssertFalse(scene.isReplaying)
    }

    func testNotesBreakAtPhraseBoundariesAndPreserveText() {
        XCTAssertEqual(PaperPainter.noteLines("安静地完成一件小事，胜过宏大却未动笔的蓝图。"),
                       ["安静地完成一件小事，", "胜过宏大却未动笔的蓝图。"])
        for offset in 0..<366 {
            let note = DailyNoteCatalog.note(for: day.adding(days: offset))
            let lines = PaperPainter.noteLines(note.text)
            XCTAssertEqual(lines.joined(), note.text)
            XCTAssertLessThanOrEqual(lines.count, 2)
        }
    }

    @MainActor func testMailControls() throws {
        let box = LetterBox(url: url)
        let office = PostOffice(box: box)
        let root = try XCTUnwrap(office.window?.contentView)
        let scroll = try XCTUnwrap(root.subviews.compactMap { $0 as? NSScrollView }.first)
        let editor = try XCTUnwrap(scroll.documentView as? NSTextView)
        func click(_ title: String) throws {
            let button = try XCTUnwrap(root.subviews.compactMap { $0 as? NSButton }.first { $0.title == title })
            XCTAssertTrue(button.isEnabled)
            button.performClick(nil)
        }
        let today = CivilDate.today()
        office.present(day: today.adding(days: 4))
        defer { office.close() }
        editor.string = String(repeating: "信", count: LetterBox.limit + 1)
        editor.didChangeText()
        let submit = try XCTUnwrap(root.subviews.compactMap { $0 as? NSButton }.first { $0.title == "封好这封信" })
        XCTAssertFalse(submit.isEnabled)
        XCTAssertTrue(root.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("超出 1 字") })
        editor.string = "一封信"
        editor.didChangeText()
        try click("封好这封信")
        XCTAssertEqual(box.letters.first?.due, today.adding(days: 4))
        XCTAssertTrue(editor.string.isEmpty)
        XCTAssertTrue(scroll.isHidden)
        let picker = try XCTUnwrap(root.subviews.compactMap { $0 as? NSPopUpButton }.first)
        XCTAssertEqual(picker.selectedItem?.representedObject as? UUID, box.letters.first?.id)
        try click("写一封信")
        XCTAssertTrue(editor.isEditable)
        picker.selectItem(at: picker.numberOfItems - 1)
        XCTAssertTrue(picker.sendAction(picker.action, to: picker.target))
        XCTAssertTrue(scroll.isHidden)
        office.close()
        try box.send("昨日来信", due: today, today: today.adding(days: -1))
        office.present(day: today)
        XCTAssertTrue(editor.string.isEmpty)
        try click("拆开这封信")
        XCTAssertEqual(editor.string, "昨日来信")
        XCTAssertFalse(editor.isEditable)
        try click("收起信件")
        XCTAssertTrue(editor.string.isEmpty)
    }
}
