import SwiftUI

@main
struct TriPhotosApp: App {
    @State private var app = AppModel(store: DecisionStore(), library: PhotoLibrary())
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(\.locale, Wording.locale)
                .tint(Theme.ink)
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                Task { await app.becameActive() }
            } else {
                app.store.flush()
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        switch app.access {
        case .notAsked: WelcomeView()
        case .denied: DeniedView()
        case .full, .limited: HomeView()
        }
    }
}

private struct WelcomeView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            HStack(spacing: 0) {
                side("Supprimer", icon: "arrow.left", color: Theme.delete)
                side("Garder", icon: "arrow.right", color: Theme.keep)
            }
            .clipShape(.rect(cornerRadius: 24))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("À gauche, supprimer. À droite, garder.")
            Text("Balaye pour trier tes photos")
                .font(.largeTitle.bold())
            Text("Rien n'est supprimé pendant le tri : tu revois tout avant de confirmer. Tes photos restent sur ton iPhone.")
                .foregroundStyle(Theme.quiet)
            Spacer()
            Button("Continuer") { Task { await app.requestAccess() } }
                .buttonStyle(FilledButton())
                .accessibilityIdentifier("autoriser")
        }
        .foregroundStyle(Theme.ink)
        .padding(24)
        .background(Theme.ground)
    }

    private func side(_ title: String, icon: String, color: Color) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 44, weight: .bold))
            Text(title).font(.headline)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 240)
        .background(color)
    }
}

private struct DeniedView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Pas d'accès aux photos", systemImage: "photo.badge.exclamationmark")
        } description: {
            Text("Dans Réglages, ouvre Photos et choisis « Accès complet » pour pouvoir trier ta galerie.")
        } actions: {
            SettingsButton().buttonStyle(.borderedProminent).foregroundStyle(Theme.ground)
        }
        .background(Theme.ground)
    }
}

struct SettingsButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button("Ouvrir Réglages") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
    }
}
