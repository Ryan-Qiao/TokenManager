import Foundation
import SQLite3

private let SQLITE_TRANSIENT_DESTRUCTOR = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public struct FileCheckpoint: Equatable, Sendable {
    public let path: String
    public let inode: Int64
    public let byteOffset: Int64
    public let updatedAt: Double

    public init(path: String, inode: Int64, byteOffset: Int64, updatedAt: Double = Date().timeIntervalSince1970) {
        self.path = path
        self.inode = inode
        self.byteOffset = byteOffset
        self.updatedAt = updatedAt
    }
}

public struct DailyUsageRollup: Equatable, Sendable {
    public let provider: String
    public let model: String
    public let dateKey: String // YYYY-MM-DD
    public let inputTokens: Int64
    public let outputTokens: Int64
    public let cacheReadTokens: Int64
    public let cacheWriteTokens: Int64
    public let estimatedCostUSD: Double

    public var totalTokens: Int64 {
        inputTokens + outputTokens + cacheReadTokens + cacheWriteTokens
    }

    public init(
        provider: String,
        model: String,
        dateKey: String,
        inputTokens: Int64,
        outputTokens: Int64,
        cacheReadTokens: Int64 = 0,
        cacheWriteTokens: Int64 = 0,
        estimatedCostUSD: Double
    ) {
        self.provider = provider
        self.model = model
        self.dateKey = dateKey
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheReadTokens = cacheReadTokens
        self.cacheWriteTokens = cacheWriteTokens
        self.estimatedCostUSD = estimatedCostUSD
    }
}

public enum SQLiteStoreError: Error, LocalizedError {
    case openFailed(String)
    case executionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "SQLite open failed: \(msg)"
        case .executionFailed(let msg): return "SQLite execution failed: \(msg)"
        }
    }
}

/// Thread-safe actor managing local SQLite persistence for log checkpoints and daily token rollups.
public actor SQLiteStore {
    nonisolated(unsafe) private var db: OpaquePointer?
    public let databasePath: String

    public init(databasePath: String? = nil) throws {
        let resolvedPath: String
        if let databasePath {
            resolvedPath = databasePath
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("TokenManager", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            resolvedPath = dir.appendingPathComponent("usage.sqlite").path
        }
        self.databasePath = resolvedPath

        var pointer: OpaquePointer?
        let rc = sqlite3_open_v2(resolvedPath, &pointer, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil)
        guard rc == SQLITE_OK, let pointer else {
            let msg = pointer.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            sqlite3_close(pointer)
            throw SQLiteStoreError.openFailed(msg)
        }
        self.db = pointer
        try Self.initializeSchema(db: pointer)
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    private static func initializeSchema(db: OpaquePointer) throws {
        let sql = """
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = NORMAL;

        CREATE TABLE IF NOT EXISTS file_checkpoints (
            path TEXT PRIMARY KEY,
            inode INTEGER NOT NULL,
            byte_offset INTEGER NOT NULL,
            updated_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS daily_usage_rollups (
            provider TEXT NOT NULL,
            model TEXT NOT NULL,
            date_key TEXT NOT NULL,
            input_tokens INTEGER NOT NULL DEFAULT 0,
            output_tokens INTEGER NOT NULL DEFAULT 0,
            cache_read_tokens INTEGER NOT NULL DEFAULT 0,
            cache_write_tokens INTEGER NOT NULL DEFAULT 0,
            estimated_cost_usd REAL NOT NULL DEFAULT 0,
            PRIMARY KEY (provider, model, date_key)
        );

        CREATE INDEX IF NOT EXISTS idx_rollups_provider_date
            ON daily_usage_rollups(provider, date_key);
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "Schema init failed"
            sqlite3_free(errMsg)
            throw SQLiteStoreError.executionFailed(msg)
        }
    }

    public func upsertCheckpoint(_ checkpoint: FileCheckpoint) throws {
        guard let db else { return }
        let sql = """
        INSERT INTO file_checkpoints (path, inode, byte_offset, updated_at)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(path) DO UPDATE SET
            inode = excluded.inode,
            byte_offset = excluded.byte_offset,
            updated_at = excluded.updated_at;
        """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw SQLiteStoreError.executionFailed(String(cString: sqlite3_errmsg(db)))
        }
        sqlite3_bind_text(stmt, 1, checkpoint.path, -1, SQLITE_TRANSIENT_DESTRUCTOR)
        sqlite3_bind_int64(stmt, 2, checkpoint.inode)
        sqlite3_bind_int64(stmt, 3, checkpoint.byteOffset)
        sqlite3_bind_double(stmt, 4, checkpoint.updatedAt)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw SQLiteStoreError.executionFailed(String(cString: sqlite3_errmsg(db)))
        }
    }

    public func fetchCheckpoint(path: String) throws -> FileCheckpoint? {
        guard let db else { return nil }
        let sql = "SELECT path, inode, byte_offset, updated_at FROM file_checkpoints WHERE path = ?;"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw SQLiteStoreError.executionFailed(String(cString: sqlite3_errmsg(db)))
        }
        sqlite3_bind_text(stmt, 1, path, -1, SQLITE_TRANSIENT_DESTRUCTOR)
        if sqlite3_step(stmt) == SQLITE_ROW {
            let p = String(cString: sqlite3_column_text(stmt, 0))
            let inode = sqlite3_column_int64(stmt, 1)
            let offset = sqlite3_column_int64(stmt, 2)
            let updatedAt = sqlite3_column_double(stmt, 3)
            return FileCheckpoint(path: p, inode: inode, byteOffset: offset, updatedAt: updatedAt)
        }
        return nil
    }

    public func addDailyUsage(_ rollup: DailyUsageRollup) throws {
        guard let db else { return }
        let sql = """
        INSERT INTO daily_usage_rollups
            (provider, model, date_key, input_tokens, output_tokens, cache_read_tokens, cache_write_tokens, estimated_cost_usd)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(provider, model, date_key) DO UPDATE SET
            input_tokens = input_tokens + excluded.input_tokens,
            output_tokens = output_tokens + excluded.output_tokens,
            cache_read_tokens = cache_read_tokens + excluded.cache_read_tokens,
            cache_write_tokens = cache_write_tokens + excluded.cache_write_tokens,
            estimated_cost_usd = estimated_cost_usd + excluded.estimated_cost_usd;
        """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw SQLiteStoreError.executionFailed(String(cString: sqlite3_errmsg(db)))
        }
        sqlite3_bind_text(stmt, 1, rollup.provider, -1, SQLITE_TRANSIENT_DESTRUCTOR)
        sqlite3_bind_text(stmt, 2, rollup.model, -1, SQLITE_TRANSIENT_DESTRUCTOR)
        sqlite3_bind_text(stmt, 3, rollup.dateKey, -1, SQLITE_TRANSIENT_DESTRUCTOR)
        sqlite3_bind_int64(stmt, 4, rollup.inputTokens)
        sqlite3_bind_int64(stmt, 5, rollup.outputTokens)
        sqlite3_bind_int64(stmt, 6, rollup.cacheReadTokens)
        sqlite3_bind_int64(stmt, 7, rollup.cacheWriteTokens)
        sqlite3_bind_double(stmt, 8, rollup.estimatedCostUSD)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw SQLiteStoreError.executionFailed(String(cString: sqlite3_errmsg(db)))
        }
    }

    public func fetchDailyRollups(provider: String? = nil) throws -> [DailyUsageRollup] {
        guard let db else { return [] }
        let sql: String
        if provider != nil {
            sql = """
            SELECT provider, model, date_key, input_tokens, output_tokens, cache_read_tokens, cache_write_tokens, estimated_cost_usd
            FROM daily_usage_rollups
            WHERE provider = ?
            ORDER BY date_key ASC;
            """
        } else {
            sql = """
            SELECT provider, model, date_key, input_tokens, output_tokens, cache_read_tokens, cache_write_tokens, estimated_cost_usd
            FROM daily_usage_rollups
            ORDER BY date_key ASC;
            """
        }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw SQLiteStoreError.executionFailed(String(cString: sqlite3_errmsg(db)))
        }
        if let provider {
            sqlite3_bind_text(stmt, 1, provider, -1, SQLITE_TRANSIENT_DESTRUCTOR)
        }
        var rows: [DailyUsageRollup] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            rows.append(DailyUsageRollup(
                provider: String(cString: sqlite3_column_text(stmt, 0)),
                model: String(cString: sqlite3_column_text(stmt, 1)),
                dateKey: String(cString: sqlite3_column_text(stmt, 2)),
                inputTokens: sqlite3_column_int64(stmt, 3),
                outputTokens: sqlite3_column_int64(stmt, 4),
                cacheReadTokens: sqlite3_column_int64(stmt, 5),
                cacheWriteTokens: sqlite3_column_int64(stmt, 6),
                estimatedCostUSD: sqlite3_column_double(stmt, 7)
            ))
        }
        return rows
    }
}
