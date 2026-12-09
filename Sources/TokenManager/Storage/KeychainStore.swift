import Foundation

public enum KeychainError: Error, LocalizedError {
    case encodingFailed
    case ioFailed(String)

    public var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Failed to encode credential"
        case .ioFailed(let msg):
            return "Credential storage I/O error: \(msg)"
        }
    }
}

/// App-private credential store persisted in ~/Library/Application Support/TokenManager/credentials.json
/// with 0600 (owner read/write only) permissions — avoids macOS Keychain prompts on ad-hoc signed builds.
public struct KeychainStore: Sendable {
    public let fileURL: URL

    public init(service: String = "com.ryanqiao.TokenManager", fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("TokenManager", isDirectory: true)
            self.fileURL = dir.appendingPathComponent("credentials.json")
        }
    }

    public func saveSecret(_ value: String, account: String) throws {
        var dict = loadAll()
        dict[account] = value
        try persist(dict)
    }

    public func readSecret(account: String) throws -> String? {
        loadAll()[account]
    }

    public func deleteSecret(account: String) throws {
        var dict = loadAll()
        dict.removeValue(forKey: account)
        try persist(dict)
    }

    private func loadAll() -> [String: String] {
        guard let data = try? Data(contentsOf: fileURL),
              let dict = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return dict
    }

    private func persist(_ dict: [String: String]) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(dict)
        try data.write(to: fileURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
