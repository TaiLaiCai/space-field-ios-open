import Foundation
import Combine

@MainActor
final class Store: ObservableObject {
    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var snapshot = Snapshot()
    private var database: Database?
    private let file: URL?

    init(file: URL? = nil) {
        self.file = file
    }

    private func localURL() throws -> URL {
        let manager = FileManager.default
        let base = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                   appropriateFor: nil, create: true)
        var folder = base.appendingPathComponent("Walkthrough", isDirectory: true)
        #if DEBUG
        // UI tests opt in to their own sandbox. Only a UUID can select a test directory.
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-testLibrary"), args.indices.contains(index + 1),
           let id = UUID(uuidString: args[index + 1]) {
            folder = manager.temporaryDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
        }
        #endif
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder.appendingPathComponent("homes.sqlite")
    }

    func open() {
        do {
            let db = try Database(url: file ?? localURL())
            snapshot = try db.load()
            database = db
            phase = .ready
        } catch {
            database = nil
            phase = .failed(error.localizedDescription)
        }
    }

    private func write(_ operation: (Database) throws -> Void) throws {
        guard let database else { throw EntryError.unavailable }
        try operation(database)
        do {
            snapshot = try database.load()
        } catch {
            // The write committed. Block edits until a fresh read, avoiding duplicate inserts.
            self.database = nil
            phase = .failed("写入已完成，刷新失败。请重试读取本机资料。")
        }
    }

    private func checkedName(_ input: String, extra: String) throws -> String {
        let clean = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw EntryError.emptyName }
        guard !input.contains("\0"), !extra.contains("\0") else { throw EntryError.invalidText }
        return clean
    }

    func save(_ draft: Home) throws {
        var home = draft
        home.name = try checkedName(home.name, extra: home.layout)
        if home.heading != nil && Compass.direction(home.heading) == nil {
            throw EntryError.invalidHeading
        }
        try write { try $0.save(home) }
    }

    func save(_ draft: Spot) throws {
        var spot = draft
        spot.name = try checkedName(spot.name, extra: spot.note)
        try write { try $0.save(spot) }
    }

    func answer(_ key: ActionKey, with value: Bool?) throws {
        guard var spot = snapshot.spots.first(where: { $0.id == key.spotID })
        else { throw EntryError.missingRecord }
        spot[key.issue] = value
        try save(spot)
    }

    func toggle(_ key: ActionKey) throws {
        let done = !snapshot.done.contains(key)
        try write { try $0.setDone(key, done: done) }
    }

    func remove(homeID: UUID) throws {
        try write { try $0.delete(homeID: homeID) }
    }

    func remove(spotID: UUID) throws {
        try write { try $0.delete(spotID: spotID) }
    }

    @discardableResult
    func addSample() throws -> UUID {
        if let existing = snapshot.homes.first(where: { $0.isSample }) { return existing.id }
        let home = Home(name: "小院一层", layout: "两室一厅", heading: 165, isSample: true)
        let spots = [
            Spot(homeID: home.id, kind: .door, name: "入户门", sector: 7,
                 light: false, path: true, damp: false, note: "纸箱挡住一半过道。"),
            Spot(homeID: home.id, kind: .window, name: "厨房窗", sector: 0,
                 light: false, air: true, path: false, damp: true, note: "窗边放了置物架，玻璃有水珠。"),
            Spot(homeID: home.id, kind: .room, name: "卧室", sector: 5, light: true)
        ]
        try write { try $0.insertSample(home, spots: spots) }
        return home.id
    }
}
