import Observation

/// La pile en cours de tri. La liste est fixée à l'ouverture : balayer ne fait qu'avancer.
@MainActor
@Observable
final class DeckModel: Identifiable {
    let scope: Scope
    private(set) var queue: [MediaItem]
    private(set) var position = 0
    @ObservationIgnored private let store: DecisionStore

    init(scope: Scope, queue: [MediaItem], store: DecisionStore) {
        self.scope = scope
        self.queue = queue
        self.store = store
    }

    var current: MediaItem? { position < queue.count ? queue[position] : nil }
    var remaining: Int { queue.count - position }
    var canUndo: Bool { position > 0 }

    /// La carte visible, puis les suivantes.
    func upcoming(_ count: Int) -> [MediaItem] {
        Array(queue[position...].prefix(count))
    }

    func decide(_ decision: Decision) {
        guard let current else { return }
        store.set(decision, for: current.id)
        position += 1
    }

    func undo() {
        guard canUndo else { return }
        position -= 1
        store.clear(queue[position].id)
    }

    /// Retire de la pile ce qui a disparu de la galerie entre-temps.
    func removeMissing(existing: Set<String>) {
        guard queue.contains(where: { !existing.contains($0.id) }) else { return }
        let done = queue[..<position].filter { existing.contains($0.id) }
        let left = queue[position...].filter { existing.contains($0.id) }
        queue = done + left
        position = done.count
    }
}
