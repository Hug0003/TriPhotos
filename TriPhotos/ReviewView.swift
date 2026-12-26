import SwiftUI

/// La corbeille de l'app : on revoit tout, on récupère, puis on supprime d'un coup.
struct ReviewView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var enlarged: MediaItem?
    @State private var message: Message?

    private struct Message {
        let title: String
        let text: String
    }

    var body: some View {
        NavigationStack {
            Group {
                if app.trash.isEmpty {
                    ContentUnavailableView(
                        "La corbeille est vide", systemImage: "trash",
                        description: Text("Balaye une photo vers la gauche pour la mettre ici."))
                } else {
                    grid
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.ground)
            .navigationTitle("Corbeille")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }.accessibilityIdentifier("fermer-corbeille")
                }
            }
            .alert(
                message?.title ?? "",
                isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })
            ) {
                Button("OK") {}
            } message: {
                Text(message?.text ?? "")
            }
        }
        .foregroundStyle(Theme.ink)
        .interactiveDismissDisabled(app.isDeleting)
        .sheet(item: $enlarged) { EnlargedView(item: $0) }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 4)], spacing: 4) {
                ForEach(app.trash) { item in
                    Thumbnail(item: item, open: { enlarged = item }, restore: { app.restore(item) })
                }
            }
            .padding(4)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                Button {
                    Task { await delete() }
                } label: {
                    if app.isDeleting {
                        ProgressView().tint(.white)
                    } else {
                        Text("Supprimer \(Wording.items(app.trash.count))")
                    }
                }
                .buttonStyle(FilledButton(color: Theme.delete, text: .white))
                .disabled(app.isDeleting)
                .accessibilityIdentifier("supprimer-tout")
                Text("Récupérables 30 jours dans « Supprimés récemment ». Avec Photos iCloud, la suppression touche tous tes appareils.")
                    .font(.footnote)
                    .foregroundStyle(Theme.quiet)
                    .multilineTextAlignment(.center)
            }
            .padding(16)
            .background(.bar)
        }
    }

    private func delete() async {
        switch await app.deleteTrash() {
        case .cancelled:
            break
        case .failed(let reason):
            message = Message(title: "Suppression impossible", text: "Rien n'a été supprimé. \(reason)")
        case .done(let deleted, let refused):
            var text = "L'espace sera libéré dans 30 jours, ou dès que tu vides « Supprimés récemment » dans Photos."
            if refused > 0 {
                text += " iOS interdit de supprimer \(Wording.items(refused)) : ils restent dans la corbeille."
            }
            message = Message(title: "Supprimé : \(Wording.items(deleted))", text: text)
        }
    }
}

private struct Thumbnail: View {
    let item: MediaItem
    let open: () -> Void
    let restore: () -> Void

    var body: some View {
        Button(action: open) {
            AssetImage(id: item.id, pixelSize: CGSize(width: 400, height: 400), mode: .fill)
                .background(Theme.card)
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    if item.isVideo {
                        Text(Wording.duration(MediaLoader.shared.asset(item.id)?.duration ?? 0))
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .background(.black.opacity(0.6), in: .capsule)
                            .padding(6)
                    }
                }
                .clipShape(.rect(cornerRadius: 8))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.isVideo ? "Vidéo à supprimer, agrandir" : "Photo à supprimer, agrandir")
        .accessibilityIdentifier("vignette-\(item.id)")
        .overlay(alignment: .topTrailing) {
            Button("Récupérer", systemImage: "arrow.uturn.backward.circle.fill", action: restore)
                .labelStyle(.iconOnly)
                .font(.title2)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, Theme.keep)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                .accessibilityIdentifier("recuperer-\(item.id)")
        }
    }
}

private struct EnlargedView: View {
    let item: MediaItem
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @State private var soundOn = false

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { proxy in
                MediaCard(
                    item: item,
                    pixelSize: CGSize(
                        width: proxy.size.width * displayScale, height: proxy.size.height * displayScale),
                    isActive: true, soundOn: $soundOn)
            }
            HStack(spacing: 12) {
                Button("Retour") { dismiss() }
                    .buttonStyle(FilledButton(color: Theme.card, text: Theme.ink))
                Button("Garder finalement") {
                    app.restore(item)
                    dismiss()
                }
                .buttonStyle(FilledButton(color: Theme.keep, text: .white))
            }
        }
        .padding(16)
        .background(Theme.ground)
    }
}
