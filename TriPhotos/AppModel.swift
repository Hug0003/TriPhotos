import Foundation
import Observation

enum LibraryAccess { case notAsked, full, limited, denied }

/// Accès à la galerie. Un protocole, pour tester la logique sans vraies photos.
protocol MediaLibrary: AnyObject {
    @MainActor var onChange: (() -> Void)? { get set }
    func access() -> LibraryAccess
    func requestAccess() async -> LibraryAccess
    /// Toute la galerie, de la plus récente à la plus ancienne.
    func loadIndex() async -> [MediaItem]
    /// Supprime après confirmation par iOS, et renvoie ce qu'iOS interdit de supprimer.
    /// Lève `CancellationError` si la personne refuse.
    func delete(_ ids: [String]) async throws -> Set<String>
}

enum DeletionOutcome: Equatable {
    case done(deleted: Int, refused: Int)
    case cancelled
    case failed(String)
}

@MainActor
@Observable
final class AppModel {
    private(set) var access: LibraryAccess
    private(set) var items: [MediaItem] = []
    private(set) var hasLoaded = false
    private(set) var isDeleting = false
    private(set) var filter: MediaFilter

    // Résumés calculés une fois, pas à chaque affichage : la galerie peut être énorme.
    private(set) var overall = ScopeSummary(scope: .all)
    private(set) var months: [ScopeSummary] = []
    private(set) var trash: [MediaItem] = []
    private(set) var preview: [MediaItem] = []

    let store: DecisionStore
    @ObservationIgnored private let library: MediaLibrary
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var loadNumber = 0
    @ObservationIgnored private var pendingReload: Task<Void, Never>?

    init(store: DecisionStore, library: MediaLibrary, defaults: UserDefaults = .standard) {
        self.store = store
        self.library = library
        self.defaults = defaults
        filter = MediaFilter(rawValue: defaults.string(forKey: "filter") ?? "") ?? .all
        access = library.access()
        library.onChange = { [weak self] in self?.scheduleReload() }
    }

    func requestAccess() async {
        access = await library.requestAccess()
        await reload()
    }

    /// À l'ouverture et au retour dans l'app : l'accès a pu changer dans Réglages.
    func becameActive() async {
        access = library.access()
        if !hasLoaded { await reload() }
    }

    func reload() async {
        guard access == .full || access == .limited else { return }
        loadNumber += 1
        let number = loadNumber
        let index = await library.loadIndex()
        guard number == loadNumber else { return }
        items = index
        hasLoaded = true
        if !index.isEmpty {
            store.forget(store.state.toDelete.subtracting(index.lazy.map(\.id)))
        }
        refresh()
    }

    func setFilter(_ newValue: MediaFilter) {
        filter = newValue
        defaults.set(newValue.rawValue, forKey: "filter")
        refresh()
    }

    /// Recalcule la progression et la corbeille.
    func refresh() {
        var all = ScopeSummary(scope: .all)
        var byMonth: [MonthKey?: ScopeSummary] = [:]
        var marked: [MediaItem] = []
        var next: [MediaItem] = []
        for item in items {
            let decision = store.decision(for: item.id)
            if decision == .delete { marked.append(item) }
            guard filter.includes(item) else { continue }
            let sorted = decision == nil ? 0 : 1
            if decision == nil, next.count < 3 { next.append(item) }
            all.total += 1
            all.sorted += sorted
            byMonth[item.month, default: ScopeSummary(scope: .month(item.month))].total += 1
            byMonth[item.month]?.sorted += sorted
        }
        overall = all
        trash = marked
        preview = next
        months = byMonth
            .sorted { a, b in
                guard let left = a.key else { return false }
                guard let right = b.key else { return true }
                return left > right
            }
            .map(\.value)
    }

    func makeDeck(_ scope: Scope) -> DeckModel {
        let queue = items.filter {
            scope.includes($0) && filter.includes($0) && store.decision(for: $0.id) == nil
        }
        return DeckModel(scope: scope, queue: queue, store: store)
    }

    func restore(_ item: MediaItem) {
        store.set(.keep, for: item.id)
        refresh()
    }

    func resetDecisions() {
        store.reset()
        refresh()
    }

    /// La corbeille n'est vidée que si iOS confirme la suppression.
    func deleteTrash() async -> DeletionOutcome {
        guard !isDeleting else { return .cancelled }
        isDeleting = true
        defer { isDeleting = false }
        let ids = trash.map(\.id)
        do {
            let refused = try await library.delete(ids)
            let removed = Set(ids).subtracting(refused)
            store.forget(removed)
            items.removeAll { removed.contains($0.id) }
            refresh()
            return .done(deleted: removed.count, refused: refused.count)
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// iCloud peut envoyer beaucoup de changements d'affilée : on attend une accalmie.
    private func scheduleReload() {
        pendingReload?.cancel()
        pendingReload = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await self?.reload()
        }
    }
}
