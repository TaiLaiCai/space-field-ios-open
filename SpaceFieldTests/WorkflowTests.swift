import XCTest
import SQLite3
@testable import SpaceField

final class WorkflowTests: XCTestCase {
    private func makeFile() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        return folder.appendingPathComponent("合成.sqlite")
    }

    func testManualHeadingMissingErrorsAndRoundTrip() throws {
        XCTAssertNil(try Heading.parse("  \n"))
        for text in ["-1", "360.01", "3..5", "nan", "°", "1e2", "0.0000001"] {
            XCTAssertThrowsError(try Heading.parse(text))
        }
        for value in [0, 0.000001, 22.499999, 22.5, 337.5, 360] {
            XCTAssertEqual(try Heading.parse(Heading.text(value)), value)
        }
        XCTAssertEqual(try Heading.parse(" 22,5 "), 22.5)
        XCTAssertEqual(Heading.summary(nil), "朝向未填")
    }

    func testFixedNorthGridAndUnknowns() {
        XCTAssertEqual((0...8).map { Sector.title($0) },
                       ["西北", "北", "东北", "西", "中心", "东", "西南", "南", "东南"])
        for value: Int? in [nil, -1, 9] { XCTAssertEqual(Sector.title(value), "未定位") }
        let home = Home(name: "住宅")
        let spot = Spot(homeID: home.id, name: "卧室")
        let report = Report(home: home, snapshot: Snapshot(homes: [home], spots: [spot]))
        XCTAssertEqual(report.answered, 0)
        XCTAssertEqual(report.unplaced, 1)
        XCTAssertTrue(report.questions.allSatisfy { $0.answerText == "未查" })
        XCTAssertTrue(report.actions.isEmpty)
    }

    func testHouseholdIsolationAndExplicitNo() {
        let home = Home(name: "一层")
        let other = Home(name: "一层")
        let here = Spot(homeID: home.id, name: "窗", light: false, air: true)
        let there = Spot(homeID: other.id, name: "窗", damp: true)
        let data = Snapshot(homes: [home, other], spots: [here, there],
                            done: [ActionKey(spotID: there.id, issue: .damp)])
        let report = Report(home: home, snapshot: data)
        XCTAssertEqual(report.spots, [here])
        XCTAssertEqual(report.answered, 2)
        XCTAssertEqual(report.firstUnanswered, 2)
        XCTAssertEqual(report.actions.map(\.issue), [.air])
        XCTAssertEqual(report.pending, 1)
        XCTAssertTrue(report.completed.isEmpty)
    }

    @MainActor
    func testHomeSpotAndChecklistSurviveReopenThenRecompute() async throws {
        let file = try makeFile()
        let home = Home(name: "甲", layout: "一居", heading: 0)
        let spot = Spot(homeID: home.id, kind: .door, name: "大门", sector: 3, note: "午后 '引号'")
        let key = ActionKey(spotID: spot.id, issue: .path)
        do {
            let store = Store(file: file)
            store.open()
            XCTAssertEqual(store.phase, .ready)
            XCTAssertEqual(store.snapshot, Snapshot())
            try store.save(home)
            try store.save(spot)
            XCTAssertThrowsError(try store.toggle(key))
            for issue in Issue.allCases {
                try store.answer(ActionKey(spotID: spot.id, issue: issue), with: issue == .path)
            }
            try store.toggle(key)
        }
        let store = Store(file: file)
        store.open()
        let report = try XCTUnwrap(store.snapshot.report(for: home.id))
        XCTAssertEqual(report.home, home)
        XCTAssertEqual(report.spots.first?.note, spot.note)
        XCTAssertEqual(report.answered, 4)
        XCTAssertNil(report.firstUnanswered)
        XCTAssertEqual(report.completed, [key])
        XCTAssertEqual(report.pending, 0)
        try store.toggle(key)
        XCTAssertTrue(store.snapshot.done.isEmpty)
        try store.toggle(key)
        try store.answer(key, with: nil)
        XCTAssertTrue(store.snapshot.done.isEmpty)
        XCTAssertEqual(store.snapshot.report(for: home.id)?.answered, 3)
        try store.answer(key, with: true)
        XCTAssertEqual(store.snapshot.report(for: home.id)?.pending, 1)
        var edited = home
        edited.name = "乙"
        edited.heading = nil
        try store.save(edited)
        XCTAssertEqual(store.snapshot.homes, [edited])
        XCTAssertEqual(store.snapshot.spots.first?.sector, 3)
        try store.remove(spotID: spot.id)
        XCTAssertThrowsError(try store.answer(key, with: false))
        XCTAssertTrue(store.snapshot.spots.isEmpty)
        try store.remove(homeID: home.id)
        XCTAssertEqual(try Database(url: file).load(), Snapshot())
    }

    @MainActor
    func testAllIssuesClearAndReappearIndependently() async throws {
        let store = Store(file: try makeFile())
        store.open()
        let home = Home(name: "测试")
        try store.save(home)
        let spot = Spot(homeID: home.id, name: "走廊")
        try store.save(spot)
        for issue in Issue.allCases {
            let key = ActionKey(spotID: spot.id, issue: issue)
            try store.answer(key, with: true)
            XCTAssertEqual(store.snapshot.report(for: home.id)?.actions.map(\.id), [key])
            try store.toggle(key)
            try store.answer(key, with: false)
            XCTAssertTrue(store.snapshot.done.isEmpty)
            try store.answer(key, with: true)
            XCTAssertEqual(store.snapshot.report(for: home.id)?.pending, 1)
            try store.answer(key, with: nil)
        }
        XCTAssertEqual(store.snapshot.report(for: home.id)?.answered, 0)
    }

    @MainActor
    func testSampleCannotBecomeUserDataAndCanBeReadded() async throws {
        let store = Store(file: try makeFile())
        store.open()
        let real = Home(name: "本机")
        try store.save(real)
        let id = try store.addSample()
        XCTAssertEqual(try store.addSample(), id)
        var demo = try XCTUnwrap(store.snapshot.report(for: id))
        XCTAssertTrue(demo.home.isSample)
        XCTAssertEqual(Set(demo.spots.map(\.kind)), Set(SpotKind.allCases))
        XCTAssertEqual(demo.answered, 8)
        XCTAssertEqual(demo.actions.count, 4)
        var changed = demo.home
        changed.isSample = false
        XCTAssertThrowsError(try store.save(changed))
        demo = try XCTUnwrap(store.snapshot.report(for: id))
        XCTAssertTrue(demo.home.isSample)
        try store.toggle(try XCTUnwrap(demo.actions.first?.id))
        try store.remove(homeID: id)
        XCTAssertEqual(store.snapshot, Snapshot(homes: [real]))
        XCTAssertNotEqual(try store.addSample(), id)
    }

    @MainActor
    func testValidationAndFailedWritesDoNotPublishDraft() async throws {
        let store = Store(file: try makeFile())
        store.open()
        XCTAssertThrowsError(try store.save(Home(name: "  ")))
        XCTAssertThrowsError(try store.save(Home(name: "A", heading: .infinity)))
        let home = Home(name: "居所")
        try store.save(home)
        for bad in [Spot(homeID: home.id, name: "\n"), Spot(homeID: UUID(), name: "无归属"),
                    Spot(homeID: home.id, name: "窗", sector: 9)] {
            XCTAssertThrowsError(try store.save(bad))
        }
        XCTAssertEqual(store.snapshot, Snapshot(homes: [home]))
        try store.save(Spot(homeID: home.id, name: "窗", sector: 8))
        XCTAssertEqual(store.snapshot.spots.count, 1)
    }

    func testFutureSchemaIsRejectedWithoutOverwriting() throws {
        let file = try makeFile()
        var raw: OpaquePointer?
        XCTAssertEqual(sqlite3_open(file.path, &raw), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(raw, "PRAGMA user_version=2", nil, nil, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_close(raw), SQLITE_OK)
        let before = try Data(contentsOf: file)
        XCTAssertThrowsError(try Database(url: file))
        XCTAssertEqual(try Data(contentsOf: file), before)
    }

    func testSampleTransactionRollback() throws {
        let db = try Database(url: makeFile())
        let home = Home(name: "虚构", isSample: true)
        XCTAssertThrowsError(try db.insertSample(home, spots: [
            Spot(homeID: home.id, name: "第一处"),
            Spot(homeID: home.id, name: "第二处", sector: 10)
        ]))
        XCTAssertEqual(try db.load(), Snapshot())
    }
}
