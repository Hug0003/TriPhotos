import XCTest
@testable import TriPhotos

/// Fausse galerie : enregistre ce que l'app demande de supprimer.
private final class FakeLibrary: MediaLibrary {
    @MainActor var onChange: (() -> Void)?
    var items: [MediaItem]
    var refused: Set<String> = []
    var error: Error?
    var asked: [String] = []

    init(_ items: [MediaItem]) { self.items = items }

    func access() -> LibraryAccess { .full }
    func requestAccess() async -> LibraryAccess { .full }
    func loadIndex() async -> [MediaItem] { items }

    func delete(_ ids: [String]) async throws -> Set<String> {
        asked = ids
        if let error { throw error }
        items.removeAll { ids.contains($0.id) && !refused.contains($0.id) }
        return refused
    }
}

@MainActor
final class TriPhotosTests: XCTestCase {
    private var file: URL!
    private var defaults: UserDefaults!

    private let december = MonthKey(year: 2026, month: 12)
    private let march = MonthKey(year: 2024, month: 3)

    override func setUp() async throws {
        file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/decisions.json")
        defaults = UserDefaults(suiteName: UUID().uuidString)
    }

    private func makeApp() async -> (AppModel, FakeLibrary) {
        let library = FakeLibrary([
            MediaItem(id: "a", isVideo: false, month: december),
            MediaItem(id: "b", isVideo: true, month: december),
            MediaItem(id: "c", isVideo: false, month: march),
            MediaItem(id: "d", isVideo: false, month: nil),
        ])
        let app = AppModel(store: DecisionStore(fileURL: file), library: library, defaults: defaults)
        await app.reload()
        return (app, library)
    }

    func testGarderEtSupprimer() async {
        let (app, _) = await makeApp()
        let deck = app.makeDeck(.all)
        deck.decide(.keep)
        deck.decide(.delete)
        app.refresh()

        XCTAssertEqual(deck.current?.id, "c")
        XCTAssertEqual(app.trash.map(\.id), ["b"])
        XCTAssertEqual(app.overall.sorted, 2)
        XCTAssertEqual(app.preview.map(\.id), ["c", "d"])
    }

    func testAnnulerRevientEnArriere() async {
        let (app, _) = await makeApp()
        let deck = app.makeDeck(.all)
        deck.undo()
        XCTAssertEqual(deck.current?.id, "a")

        deck.decide(.delete)
        deck.decide(.keep)
        deck.undo()
        deck.undo()
        app.refresh()

        XCTAssertEqual(deck.current?.id, "a")
        XCTAssertFalse(deck.canUndo)
        XCTAssertTrue(app.trash.isEmpty)
        XCTAssertEqual(app.overall.sorted, 0)
    }

    func testFinDePile() async {
        let (app, _) = await makeApp()
        let deck = app.makeDeck(.month(march))
        deck.decide(.keep)
        deck.decide(.delete)
        XCTAssertNil(deck.current)
        XCTAssertTrue(deck.upcoming(3).isEmpty)
        XCTAssertNil(app.store.decision(for: "d"))
    }

    func testRepriseApresFermeture() async {
        let (app, _) = await makeApp()
        let deck = app.makeDeck(.all)
        deck.decide(.keep)
        deck.decide(.delete)
        app.store.flush()

        let (reopened, _) = await makeApp()
        XCTAssertEqual(reopened.makeDeck(.all).queue.map(\.id), ["c", "d"])
        XCTAssertEqual(reopened.trash.map(\.id), ["b"])
    }

    func testFichierAbimeRepartDeZero() throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("abîmé".utf8).write(to: file)
        XCTAssertEqual(DecisionStore(fileURL: file).state, .init())
    }

    func testMoisEtFiltre() async {
        let (app, _) = await makeApp()
        XCTAssertEqual(app.months.map(\.scope), [.month(december), .month(march), .month(nil)])
        XCTAssertEqual(app.makeDeck(.month(december)).queue.map(\.id), ["a", "b"])

        app.setFilter(.videos)
        XCTAssertEqual(app.overall.total, 1)
        XCTAssertEqual(app.makeDeck(.all).queue.map(\.id), ["b"])
    }

    func testSuppressionConfirmee() async {
        let (app, library) = await makeApp()
        app.store.set(.delete, for: "a")
        app.store.set(.delete, for: "c")
        app.store.set(.keep, for: "b")
        app.refresh()

        let outcome = await app.deleteTrash()
        XCTAssertEqual(outcome, .done(deleted: 2, refused: 0))
        XCTAssertEqual(library.asked, ["a", "c"])
        XCTAssertEqual(app.items.map(\.id), ["b", "d"])
        XCTAssertTrue(app.trash.isEmpty)
        XCTAssertEqual(app.store.decision(for: "b"), .keep)
    }

    func testSuppressionRefuseeLaisseToutEnPlace() async {
        let (app, library) = await makeApp()
        library.error = CancellationError()
        app.store.set(.delete, for: "a")
        app.refresh()

        let outcome = await app.deleteTrash()
        XCTAssertEqual(outcome, .cancelled)
        XCTAssertEqual(app.trash.map(\.id), ["a"])
        XCTAssertEqual(app.items.count, 4)
        XCTAssertFalse(app.isDeleting)
    }

    func testErreurLaisseToutEnPlace() async {
        let (app, library) = await makeApp()
        library.error = CocoaError(.fileWriteUnknown)
        app.store.set(.delete, for: "a")
        app.refresh()

        guard case .failed = await app.deleteTrash() else { return XCTFail("échec attendu") }
        XCTAssertEqual(app.trash.map(\.id), ["a"])
    }

    func testElementNonSupprimableResteDansLaCorbeille() async {
        let (app, library) = await makeApp()
        library.refused = ["c"]
        app.store.set(.delete, for: "a")
        app.store.set(.delete, for: "c")
        app.refresh()

        let outcome = await app.deleteTrash()
        XCTAssertEqual(outcome, .done(deleted: 1, refused: 1))
        XCTAssertEqual(app.trash.map(\.id), ["c"])
    }

    func testPhotoSupprimeeAilleurs() async {
        let (app, library) = await makeApp()
        let deck = app.makeDeck(.all)
        deck.decide(.delete)
        deck.decide(.keep)
        library.items.removeAll { $0.id == "a" || $0.id == "c" }
        await app.reload()
        deck.removeMissing(existing: Set(app.items.map(\.id)))

        XCTAssertEqual(deck.current?.id, "d")
        XCTAssertTrue(app.trash.isEmpty)
        XCTAssertNil(app.store.decision(for: "a"))
        deck.undo()
        XCTAssertEqual(deck.current?.id, "b")
    }

    func testRecupererEtRecommencer() async {
        let (app, _) = await makeApp()
        app.store.set(.delete, for: "a")
        app.refresh()
        app.restore(app.trash[0])
        XCTAssertTrue(app.trash.isEmpty)
        XCTAssertEqual(app.store.decision(for: "a"), .keep)

        app.resetDecisions()
        XCTAssertEqual(app.overall.remaining, 4)
    }

    func testGrandeGalerie() async {
        let library = FakeLibrary((0..<50_000).map {
            MediaItem(id: "\($0)/L0/001", isVideo: $0 % 10 == 0, month: MonthKey(year: 2000 + $0 % 26, month: $0 % 12 + 1))
        })
        let app = AppModel(store: DecisionStore(fileURL: file), library: library, defaults: defaults)
        await app.reload()
        let deck = app.makeDeck(.all)
        let start = Date()
        for index in 0..<1_000 { deck.decide(index % 2 == 0 ? .keep : .delete) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
        app.refresh()
        XCTAssertEqual(app.trash.count, 500)
        XCTAssertEqual(app.overall.remaining, 49_000)
    }

    func testTextes() {
        XCTAssertEqual(Wording.items(1), "1 élément")
        XCTAssertEqual(Wording.items(2), "2 éléments")
        XCTAssertEqual(Wording.duration(65), "1:05")
        XCTAssertEqual(Wording.duration(3_725), "1:02:05")
        XCTAssertEqual(december.title, "Décembre 2026")
    }
}
