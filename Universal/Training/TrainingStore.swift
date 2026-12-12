import Foundation
import Observation
import OSLog

/// Why a backup could not be read.
enum TrainingBackupError: LocalizedError, Equatable {
    case notABackup
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .notABackup:
            "This file is not a backup of the Training Cycle app."
        case .unsupportedVersion(let version):
            "This backup has data version \(version), but only version \(TrainingData.currentVersion) can be imported. Open it in the current web app and export it again."
        }
    }
}

extension TrainingData {
    /// Reads a backup of the web app (data version 10) or of this app.
    static func decodeBackup(_ data: Data) throws -> TrainingData {
        struct Header: Decodable { var version: Int? }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), let version = header.version else {
            throw TrainingBackupError.notABackup
        }
        guard version == currentVersion else { throw TrainingBackupError.unsupportedVersion(version) }
        do {
            let decoded = try JSONDecoder().decode(TrainingData.self, from: data)
            guard !decoded.cycles.isEmpty else { throw TrainingBackupError.notABackup }
            return decoded
        } catch let error as TrainingBackupError {
            throw error
        } catch {
            Logger.training.error("Backup could not be decoded: \(error)")
            throw TrainingBackupError.notABackup
        }
    }

    /// The data as a backup file the web app can read too.
    func encodedBackup() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// Name of a backup file: "20261130_1711_training-data.json" for 5:11 pm.
    static func backupFileName(_ now: Date = .now) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        return String(format: "%04d%02d%02d_%02d%02d_training-data.json", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }
}

/// The training data of the app: one JSON file on the device, in the web app's backup format.
/// Every change is saved straight away.
@MainActor
@Observable
final class TrainingStore {
    /// nil until the first cycle is started or a backup is imported.
    private(set) var data: TrainingData?
    /// The last saving error, for the UI to show.
    var saveError: String?

    @ObservationIgnored private let fileURL: URL?
    /// Called after every change, e.g. to schedule the rest timer's notifications.
    @ObservationIgnored var onChange: (@MainActor (TrainingData?) -> Void)?

    /// A store kept in a file; nil keeps everything in memory (previews, UI tests).
    init(fileURL: URL?, data: TrainingData? = nil) {
        self.fileURL = fileURL
        self.data = data
        if data == nil, let fileURL { load(from: fileURL) }
    }

    /// The store of the app, in Application Support.
    static func live() -> TrainingStore {
        let directory = URL.applicationSupportDirectory.appending(path: "Training", directoryHint: .isDirectory)
        let store = TrainingStore(fileURL: directory.appending(path: "training-data.json"))
        store.onChange = { RestTimerNotifications.shared.update(data: $0) }
        return store
    }

    private func load(from url: URL) {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        do {
            data = try JSONDecoder().decode(TrainingData.self, from: Data(contentsOf: url))
        } catch {
            // Keep the unreadable file for inspection instead of overwriting it on the next save
            Logger.training.fault("Training data could not be read: \(error)")
            let broken = url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: url, to: broken)
        }
    }

    private func save() {
        onChange?(data)
        guard let fileURL, let data else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.encodedBackup().write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            saveError = nil
        } catch {
            Logger.training.error("Training data could not be saved: \(error)")
            saveError = error.localizedDescription
        }
    }

    /// Replaces all data (first start, import).
    func replace(with newData: TrainingData) {
        data = newData
        save()
    }

    /// Changes the data and saves it.
    func update(_ change: (inout TrainingData) -> Void) {
        guard var current = data else { return }
        change(&current)
        data = current
        save()
    }

    /// Starts a cycle: the first one, or the next one after the current cycle.
    func start(_ cycle: Cycle) {
        if data == nil {
            replace(with: .initial(cycle))
        } else {
            update { $0.startCycle(cycle) }
        }
    }

    /// Replaces all data with a backup.
    func importBackup(_ fileData: Data) throws {
        replace(with: try TrainingData.decodeBackup(fileData))
    }
}
