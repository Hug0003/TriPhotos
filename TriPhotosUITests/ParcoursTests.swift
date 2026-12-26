import XCTest

/// Le parcours complet sur la vraie galerie du simulateur, jusqu'à la suppression par iOS.
/// La galerie doit contenir au moins 5 éléments (voir `.github/workflows/build.yml`).
@MainActor
final class ParcoursTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTrierPuisSupprimer() {
        app.launch()
        authorizeIfNeeded()
        let sortAll = app.buttons["tout-trier"]
        XCTAssertTrue(sortAll.waitForExistence(timeout: 30))
        let total = remainingOnHome()
        XCTAssertGreaterThanOrEqual(total, 5)
        capture("1-accueil-clair")

        // Gauche, droite, gauche, puis une annulation.
        sortAll.tap()
        let first = topCard()
        capture("2-tri-clair")
        checkVideoPlays(first)
        card(first).swipeLeft()
        let second = topCard(after: first)
        card(second).swipeRight()
        let third = topCard(after: second)
        card(third).swipeLeft()
        let fourth = topCard(after: third)
        app.buttons["annuler"].tap()
        XCTAssertEqual(topCard(after: fourth), third, "Annuler doit ramener la dernière carte")
        app.buttons["supprimer"].tap()
        XCTAssertEqual(topCard(after: third), fourth)
        app.buttons["supprimer"].tap()
        let fifth = topCard(after: fourth)

        // Le tri survit à la fermeture de l'app.
        app.buttons["fermer"].tap()
        XCTAssertTrue(app.buttons["corbeille"].waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["corbeille"].waitForExistence(timeout: 30))
        XCTAssertEqual(remainingOnHome(), total - 4)

        // Corbeille : 1er, 3e et 4e. On récupère le 4e.
        app.buttons["corbeille"].tap()
        for id in [first, third, fourth] {
            XCTAssertTrue(app.buttons["vignette-\(id)"].waitForExistence(timeout: 10))
        }
        XCTAssertFalse(app.buttons["vignette-\(second)"].exists)
        capture("3-corbeille-clair")
        app.buttons["recuperer-\(fourth)"].tap()
        XCTAssertTrue(app.buttons["vignette-\(fourth)"].waitForNonExistence(timeout: 10))

        // Un refus ne supprime rien.
        app.buttons["supprimer-tout"].tap()
        answerSystemAlert(["Ne pas autoriser", "Don’t Allow", "Don't Allow", "Annuler", "Cancel"], name: "4-confirmation-ios")
        XCTAssertTrue(app.buttons["supprimer-tout"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["vignette-\(first)"].exists)
        XCTAssertTrue(app.buttons["vignette-\(third)"].exists)

        // Puis on accepte.
        app.buttons["supprimer-tout"].tap()
        answerSystemAlert(["Supprimer", "Delete"], name: nil)
        XCTAssertTrue(app.alerts.buttons["OK"].waitForExistence(timeout: 20))
        capture("5-supprime")
        app.alerts.buttons["OK"].tap()
        app.buttons["fermer-corbeille"].tap()

        // On repart de zéro et on relit toute la galerie : seuls les deux bons éléments ont disparu.
        XCTAssertTrue(app.buttons["options"].waitForExistence(timeout: 10))
        capture("6-accueil-progression")
        app.buttons["options"].tap()
        app.buttons["Recommencer le tri"].firstMatch.tap()
        app.buttons["Tout remettre à trier"].firstMatch.tap()
        XCTAssertTrue(sortAll.waitForExistence(timeout: 10))
        XCTAssertEqual(remainingOnHome(), total - 2)
        sortAll.tap()
        var seen = [topCard()]
        capture("7-tri-photo")
        while seen.count < total - 2 {
            app.buttons["garder"].tap()
            seen.append(topCard(after: seen[seen.count - 1]))
        }
        app.buttons["garder"].tap()
        XCTAssertTrue(app.buttons["terminer"].waitForExistence(timeout: 10))
        capture("8-fini")
        XCTAssertEqual(Set(seen).count, total - 2)
        XCTAssertFalse(seen.contains(first))
        XCTAssertFalse(seen.contains(third))
        for id in [second, fourth, fifth] { XCTAssertTrue(seen.contains(id)) }
    }

    /// Lancé à part, une fois le simulateur passé en sombre. Vérifie aussi l'aspect du geste.
    func testThemeSombre() {
        for (index, shift) in ["-120", "120"].enumerated() {
            app.launchArguments = ["-decalage", shift]
            app.launch()
            authorizeIfNeeded()
            let sortAll = app.buttons["tout-trier"]
            if sortAll.waitForExistence(timeout: 30), !sortAll.isEnabled {
                app.buttons["options"].tap()
                app.buttons["Recommencer le tri"].firstMatch.tap()
                app.buttons["Tout remettre à trier"].firstMatch.tap()
            }
            if index == 0 { capture("s1-accueil") }
            sortAll.tap()
            _ = topCard()
            capture(index == 0 ? "s2-geste-supprimer" : "s3-geste-garder")
        }
        let first = topCard()
        app.buttons["supprimer"].tap()
        _ = topCard(after: first)
        capture("s4-tri")
        app.buttons["corbeille-tri"].tap()
        XCTAssertTrue(app.buttons["vignette-\(first)"].waitForExistence(timeout: 10))
        capture("s5-corbeille")
    }

    // MARK: Outils

    /// La vidéo de test est l'élément le plus récent, donc la première carte. Son image doit bouger.
    private func checkVideoPlays(_ id: String) {
        XCTAssertTrue(card(id).label.hasPrefix("Vidéo"), "La première carte devrait être la vidéo")
        let start = card(id).screenshot().pngRepresentation
        let limit = Date().addingTimeInterval(15)
        while Date() < limit {
            usleep(700_000)
            let a = card(id).screenshot().pngRepresentation
            usleep(700_000)
            let b = card(id).screenshot().pngRepresentation
            if a != start, b != a { return }
        }
        XCTFail("La vidéo ne se lance pas")
    }

    private var cards: XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'carte-'"))
    }

    private func card(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "carte-\(id)").firstMatch
    }

    /// L'identifiant de la carte visible, une fois que `previous` a quitté l'écran.
    private func topCard(after previous: String? = nil) -> String {
        let limit = Date().addingTimeInterval(15)
        while Date() < limit {
            let element = cards.firstMatch
            if element.waitForExistence(timeout: 2) {
                let id = String(element.identifier.dropFirst("carte-".count))
                if !id.isEmpty, id != previous { return id }
            }
            usleep(100_000)
        }
        XCTFail("Aucune nouvelle carte")
        return ""
    }

    private func remainingOnHome() -> Int {
        let label = app.staticTexts["reste"]
        XCTAssertTrue(label.waitForExistence(timeout: 10))
        return Int(label.label.filter(\.isNumber)) ?? 0
    }

    private func authorizeIfNeeded() {
        let start = app.buttons["autoriser"]
        guard start.waitForExistence(timeout: 10) else { return }
        capture("0-bienvenue")
        start.tap()
        answerSystemAlert(["Autoriser l’accès complet", "Allow Full Access"], name: nil)
    }

    private func answerSystemAlert(_ titles: [String], name: String?) {
        let wanted = NSPredicate(format: "label IN %@", titles)
        let limit = Date().addingTimeInterval(20)
        while Date() < limit {
            for source in [springboard, app] {
                let button = source.alerts.buttons.matching(wanted).firstMatch
                if button.exists {
                    if let name { capture(name) }
                    button.tap()
                    return
                }
            }
            usleep(300_000)
        }
        capture("alerte-introuvable")
        XCTFail("Alerte iOS introuvable : \(titles)\n\(springboard.debugDescription)\n\(app.debugDescription)")
    }

    private func capture(_ name: String) {
        usleep(900_000)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
