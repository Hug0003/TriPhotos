import Foundation

/// Un mois du calendrier, utilisé pour découper la galerie.
struct MonthKey: Hashable, Comparable, Sendable {
    let year: Int
    let month: Int

    private static let names = [
        "Janvier", "Février", "Mars", "Avril", "Mai", "Juin",
        "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre",
    ]

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month], from: date)
        self.init(year: parts.year ?? 0, month: parts.month ?? 1)
    }

    var title: String { "\(Self.names[(month - 1) % 12]) \(year)" }

    static func < (a: MonthKey, b: MonthKey) -> Bool {
        (a.year, a.month) < (b.year, b.month)
    }
}

/// Fiche légère d'une photo ou vidéo : jamais l'image elle-même.
struct MediaItem: Identifiable, Hashable, Sendable {
    let id: String
    let isVideo: Bool
    let month: MonthKey?
}

enum MediaFilter: String, CaseIterable, Identifiable {
    case all, photos, videos

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "Tout"
        case .photos: "Photos"
        case .videos: "Vidéos"
        }
    }

    func includes(_ item: MediaItem) -> Bool {
        switch self {
        case .all: true
        case .photos: !item.isVideo
        case .videos: item.isVideo
        }
    }
}

enum Decision { case keep, delete }

/// Ce que l'on trie : toute la galerie, ou un seul mois (`nil` = sans date).
enum Scope: Hashable {
    case all
    case month(MonthKey?)

    func includes(_ item: MediaItem) -> Bool {
        switch self {
        case .all: true
        case .month(let month): item.month == month
        }
    }

    var title: String {
        switch self {
        case .all: "Toute la galerie"
        case .month(let month): month?.title ?? "Sans date"
        }
    }
}

struct ScopeSummary: Identifiable, Equatable {
    let scope: Scope
    var total = 0
    var sorted = 0

    var id: Scope { scope }
    var remaining: Int { total - sorted }
    var progress: Double { total == 0 ? 0 : Double(sorted) / Double(total) }
}

enum Wording {
    static let locale = Locale(identifier: "fr_FR")

    static func number(_ value: Int) -> String {
        value.formatted(.number.locale(locale))
    }

    /// « 1 élément », « 12 éléments » : en français, 0 et 1 sont au singulier.
    static func items(_ count: Int) -> String {
        "\(number(count)) \(count < 2 ? "élément" : "éléments")"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
    }
}
