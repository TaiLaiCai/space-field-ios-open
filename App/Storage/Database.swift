import Foundation
import SQLite3

struct Snapshot: Equatable {
    var homes: [Home] = []
    var spots: [Spot] = []
    var done: Set<ActionKey> = []
}

private enum StorageError: LocalizedError {
    case incompatible, invalid, unavailable

    var errorDescription: String? {
        switch self {
        case .incompatible: return "本地数据库版本不兼容，请保留原数据并检查应用版本。"
        case .invalid: return "记录格式无效，请检查名称、方位和走查内容。"
        case .unavailable: return "无法访问本地记录，请检查可用存储空间后重试。"
        }
    }
}

// The UI owns a single connection and calls it serially. Each mutation is either
// a single atomic statement or an explicit transaction (the whole sample).
final class Database {
    private let db: OpaquePointer

    init(url: URL) throws {
        var handle: OpaquePointer?
        guard url.isFileURL, sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw StorageError.unavailable
        }
        db = handle
        try execute("PRAGMA foreign_keys = ON")
        try transaction("BEGIN IMMEDIATE") {
            let version = try scalar("PRAGMA user_version")
            if version == 1 { return }
            guard version == 0, try scalar("SELECT count(*) FROM sqlite_master") == 0 else {
                throw StorageError.incompatible
            }
            guard let resource = Bundle.main.url(forResource: "Schema", withExtension: "sql") else {
                throw StorageError.unavailable
            }
            try execute(String(contentsOf: resource, encoding: .utf8))
        }
    }

    deinit { sqlite3_close(db) }

    func load() throws -> Snapshot {
        try transaction("BEGIN") {
            let homes = try query(SQL.homes) { row in
                Home(
                    id: try row.uuid(0), name: try row.text(1), layout: try row.text(2),
                    heading: row.real(3), isSample: row.flag(4) == true
                )
            }
            let spots = try query(SQL.spots) { row -> Spot in
                guard let kind = SpotKind(rawValue: try row.text(2)) else { throw StorageError.invalid }
                return Spot(
                    id: try row.uuid(0), homeID: try row.uuid(1), kind: kind, name: try row.text(3),
                    sector: row.integer(4), light: row.flag(5), air: row.flag(6),
                    path: row.flag(7), damp: row.flag(8), note: try row.text(9)
                )
            }
            let keys = try query(SQL.done) { row -> ActionKey in
                guard let issue = Issue(rawValue: try row.text(1)) else { throw StorageError.invalid }
                return ActionKey(spotID: try row.uuid(0), issue: issue)
            }
            return Snapshot(homes: homes, spots: spots, done: Set(keys))
        }
    }

    func save(_ home: Home) throws {
        guard !home.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              home.heading?.isFinite != false else { throw StorageError.invalid }
        try write(SQL.saveHome, [
            .text(home.id.uuidString), .text(home.name), .text(home.layout),
            .real(home.heading), .flag(home.isSample)
        ])
    }

    func save(_ spot: Spot) throws {
        guard !spot.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw StorageError.invalid
        }
        try write(SQL.saveSpot, [
            .text(spot.id.uuidString), .text(spot.homeID.uuidString),
            .text(spot.kind.rawValue), .text(spot.name), .integer(spot.sector),
            .flag(spot.light), .flag(spot.air), .flag(spot.path), .flag(spot.damp), .text(spot.note)
        ])
    }

    func delete(homeID: UUID) throws {
        try write(SQL.deleteHome, [.text(homeID.uuidString)])
    }

    func delete(spotID: UUID) throws {
        try write(SQL.deleteSpot, [.text(spotID.uuidString)])
    }

    func setDone(_ key: ActionKey, done: Bool) throws {
        try write(done ? SQL.check : SQL.uncheck, [.text(key.spotID.uuidString), .text(key.issue.rawValue)])
    }

    func insertSample(_ home: Home, spots: [Spot]) throws {
        guard home.isSample, spots.allSatisfy({ $0.homeID == home.id }),
              Set(spots.map(\.id)).count == spots.count else { throw StorageError.invalid }
        try transaction("BEGIN IMMEDIATE") {
            guard try scalar("SELECT count(*) FROM homes WHERE is_sample = 1") == 0 else {
                throw StorageError.invalid
            }
            try save(home)
            for spot in spots { try save(spot) }
        }
    }

    private func transaction<T>(_ begin: String, _ body: () throws -> T) throws -> T {
        try execute(begin)
        do {
            let result = try body()
            try execute("COMMIT")
            return result
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    // Only static commands and bundled DDL reach sqlite3_exec. All user input is bound.
    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw StorageError.unavailable }
    }

    private func scalar(_ sql: String) throws -> Int {
        let values = try query(sql) { $0.integer(0) }
        guard let first = values.first, let value = first else { throw StorageError.invalid }
        return value
    }

    private func write(_ sql: String, _ arguments: [Value]) throws {
        _ = try query(sql, arguments) { _ in () }
    }

    private func query<T>(_ sql: String, _ arguments: [Value] = [], read: (Row) throws -> T) throws -> [T] {
        var raw: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &raw, nil) == SQLITE_OK, let statement = raw else {
            throw StorageError.unavailable
        }
        defer { sqlite3_finalize(statement) }
        for (offset, value) in arguments.enumerated() {
            try value.bind(to: statement, at: Int32(offset + 1))
        }
        var results: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: results.append(try read(Row(statement: statement)))
            case SQLITE_DONE: return results
            case SQLITE_CONSTRAINT: throw StorageError.invalid
            default: throw StorageError.unavailable
            }
        }
    }
}

private enum Value {
    case text(String), integer(Int?), real(Double?), flag(Bool?)

    func bind(to statement: OpaquePointer, at index: Int32) throws {
        let status: Int32
        switch self {
        case .text(let value):
            // SQLITE_TRANSIENT makes SQLite copy the bytes before Swift releases the buffer.
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            guard !value.utf8.contains(0) else { throw StorageError.invalid }
            status = sqlite3_bind_text(statement, index, value, -1, transient)
        case .integer(let value?): status = sqlite3_bind_int64(statement, index, Int64(value))
        case .real(let value?): status = sqlite3_bind_double(statement, index, value)
        case .flag(let value?): status = sqlite3_bind_int(statement, index, value ? 1 : 0)
        default: status = sqlite3_bind_null(statement, index)
        }
        guard status == SQLITE_OK else { throw StorageError.unavailable }
    }
}

private struct Row {
    let statement: OpaquePointer

    func text(_ index: Int32) throws -> String {
        guard let start = sqlite3_column_text(statement, index) else { throw StorageError.invalid }
        let buffer = UnsafeBufferPointer(start: start, count: Int(sqlite3_column_bytes(statement, index)))
        guard let value = String(bytes: buffer, encoding: .utf8) else { throw StorageError.invalid }
        return value
    }

    func uuid(_ index: Int32) throws -> UUID {
        guard let id = UUID(uuidString: try text(index)) else { throw StorageError.invalid }
        return id
    }

    func real(_ index: Int32) -> Double? {
        sqlite3_column_type(statement, index) == SQLITE_NULL ? nil : sqlite3_column_double(statement, index)
    }

    func integer(_ index: Int32) -> Int? {
        sqlite3_column_type(statement, index) == SQLITE_NULL ? nil : Int(sqlite3_column_int64(statement, index))
    }

    func flag(_ index: Int32) -> Bool? {
        integer(index).map { $0 == 1 }
    }
}

// Checks/storage.py executes these same statements against the bundled schema.
private enum SQL {
    static let homes = "SELECT id, name, layout, heading, is_sample FROM homes ORDER BY rowid"
    static let spots = """
        SELECT id, home_id, kind, name, sector, light, air, path, damp, note FROM spots ORDER BY rowid
        """
    static let done = "SELECT spot_id, issue FROM completions"
    static let saveHome = """
        INSERT INTO homes(id, name, layout, heading, is_sample) VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET name = excluded.name, layout = excluded.layout,
            heading = excluded.heading, is_sample = excluded.is_sample
        """
    static let saveSpot = """
        INSERT INTO spots(id, home_id, kind, name, sector, light, air, path, damp, note)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET home_id = excluded.home_id, kind = excluded.kind, name = excluded.name,
            sector = excluded.sector, light = excluded.light, air = excluded.air, path = excluded.path,
            damp = excluded.damp, note = excluded.note
        """
    static let deleteHome = "DELETE FROM homes WHERE id = ?"
    static let deleteSpot = "DELETE FROM spots WHERE id = ?"
    static let check = "INSERT INTO completions(spot_id, issue) VALUES (?, ?) ON CONFLICT DO NOTHING"
    static let uncheck = "DELETE FROM completions WHERE spot_id = ? AND issue = ?"
}
