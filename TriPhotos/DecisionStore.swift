import Foundation
import Observation

/// Retient ce qui est gardé et ce qui attend d'être supprimé, même après fermeture.
@MainActor
@Observable
final class DecisionStore {
    struct Snapshot: Codable, Equatable, Sendable {
        var kept: Set<String> = []
        var toDelete: Set<String> = []
    }

    private(set) var state: Snapshot
    @ObservationIgnored private let writer: SnapshotWriter

    init(fileURL: URL = DecisionStore.defaultURL) {
        writer = SnapshotWriter(url: fileURL)
        state = SnapshotWriter.read(fileURL)
    }

    nonisolated static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "decisions.json")
    }

    func decision(for id: String) -> Decision? {
        if state.toDelete.contains(id) { return .delete }
        if state.kept.contains(id) { return .keep }
        return nil
    }

    func set(_ decision: Decision, for id: String) {
        switch decision {
        case .keep:
            state.toDelete.remove(id)
            state.kept.insert(id)
        case .delete:
            state.kept.remove(id)
            state.toDelete.insert(id)
        }
        save()
    }

    func clear(_ id: String) {
        state.kept.remove(id)
        state.toDelete.remove(id)
        save()
    }

    /// Oublie des éléments qui n'existent plus dans la galerie.
    func forget(_ ids: Set<String>) {
        guard !ids.isEmpty else { return }
        state.kept.subtract(ids)
        state.toDelete.subtract(ids)
        save()
    }

    func reset() {
        state = Snapshot()
        save()
    }

    /// Attend que tout soit écrit sur le disque.
    func flush() { writer.flush() }

    private func save() { writer.write(state) }
}

/// Écrit en arrière-plan. Si plusieurs états s'accumulent, seul le dernier est écrit.
private final class SnapshotWriter: @unchecked Sendable {
    private let url: URL
    private let queue = DispatchQueue(label: "fr.triphotos.decisions", qos: .utility)
    private let lock = NSLock()
    private var pending: DecisionStore.Snapshot?

    init(url: URL) { self.url = url }

    static func read(_ url: URL) -> DecisionStore.Snapshot {
        guard let data = try? Data(contentsOf: url) else { return .init() }
        return (try? JSONDecoder().decode(DecisionStore.Snapshot.self, from: data)) ?? .init()
    }

    func write(_ snapshot: DecisionStore.Snapshot) {
        lock.withLock { pending = snapshot }
        queue.async { [self] in writePending() }
    }

    func flush() { queue.sync { writePending() } }

    private func writePending() {
        let next = lock.withLock {
            defer { pending = nil }
            return pending
        }
        guard let next else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: url, options: .atomic)
        } catch {
            NSLog("Tri Photos : enregistrement impossible (%@)", error.localizedDescription)
        }
    }
}
