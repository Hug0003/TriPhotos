import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var app
    @State private var deck: DeckModel?
    @State private var showsTrash = false
    @State private var asksReset = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if app.access == .limited { limitedNotice }
                    if !app.hasLoaded {
                        ProgressView("Lecture de la galerie…")
                            .frame(maxWidth: .infinity, minHeight: 320)
                    } else if app.items.isEmpty {
                        ContentUnavailableView("Aucune photo", systemImage: "photo.on.rectangle")
                    } else {
                        filterPicker
                        pile
                        if !app.trash.isEmpty { trashButton }
                        monthList
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.ground)
            .navigationTitle("Tri Photos")
            .toolbar {
                Menu("Options", systemImage: "ellipsis.circle") {
                    Button("Recommencer le tri", systemImage: "arrow.counterclockwise") { asksReset = true }
                }
                .accessibilityIdentifier("options")
            }
            .confirmationDialog("Recommencer le tri ?", isPresented: $asksReset, titleVisibility: .visible) {
                Button("Tout remettre à trier", role: .destructive) { app.resetDecisions() }
                Button("Retour", role: .cancel) {}
            } message: {
                Text("Tes choix sont oubliés et la corbeille de l'app est vidée. Aucune photo n'est supprimée.")
            }
        }
        .fullScreenCover(item: $deck, onDismiss: { app.refresh() }) { DeckView(deck: $0) }
        .sheet(isPresented: $showsTrash) { ReviewView() }
    }

    private var limitedNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Accès limité").font(.headline)
            Text("Tu ne vois que les photos que tu as choisies. Passe en « Accès complet » pour tout trier.")
                .font(.subheadline)
            SettingsButton().font(.subheadline.weight(.semibold)).underline()
                .frame(minHeight: 44)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: 16))
    }

    private var filterPicker: some View {
        Picker("Type", selection: Binding(get: { app.filter }, set: { app.setFilter($0) })) {
            ForEach(MediaFilter.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    /// La pile qui attend : les vraies prochaines photos, pas une illustration.
    private var pile: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !app.preview.isEmpty {
                ZStack {
                    ForEach(Array(app.preview.enumerated()).reversed(), id: \.element.id) { index, item in
                        AssetImage(id: item.id, pixelSize: CGSize(width: 900, height: 900), mode: .fill)
                            .background(Theme.card)
                            .frame(width: 230, height: 270)
                            .clipShape(.rect(cornerRadius: 20))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.ground, lineWidth: 4))
                            .rotationEffect(.degrees([0, -7, 8][index]))
                            .offset(x: [0, -34, 36][index], y: [0, 6, 10][index])
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(app.overall.remaining == 0 ? "Tout est trié" : "\(Wording.items(app.overall.remaining)) à trier")
                    .font(.title.bold())
                    .accessibilityIdentifier("reste")
                Text("\(Wording.number(app.overall.sorted)) sur \(Wording.number(app.overall.total)) déjà faits")
                    .foregroundStyle(Theme.quiet)
            }
            ProgressView(value: app.overall.progress).tint(Theme.keep)
            Button("Tout trier") { deck = app.makeDeck(.all) }
                .buttonStyle(FilledButton())
                .disabled(app.overall.remaining == 0)
                .accessibilityIdentifier("tout-trier")
        }
    }

    private var trashButton: some View {
        Button { showsTrash = true } label: {
            HStack {
                Label("Corbeille", systemImage: "trash.fill")
                Spacer()
                Text(Wording.items(app.trash.count))
                Image(systemName: "chevron.right").font(.footnote.bold())
            }
            .padding(.horizontal, 16)
        }
        .buttonStyle(FilledButton(color: Theme.delete, text: .white))
        .accessibilityIdentifier("corbeille")
    }

    private var monthList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Par mois").font(.title2.bold()).padding(.top, 12).padding(.bottom, 4)
            LazyVStack(spacing: 0) {
                ForEach(app.months) { month in
                    Button { deck = app.makeDeck(month.scope) } label: { MonthRow(month: month) }
                        .buttonStyle(.plain)
                        .disabled(month.remaining == 0)
                    Divider()
                }
            }
        }
    }
}

private struct MonthRow: View {
    let month: ScopeSummary

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(month.scope.title).font(.body.weight(.semibold))
                    Spacer()
                    Text(month.remaining == 0 ? "Trié" : "\(Wording.number(month.remaining)) à trier")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(Theme.quiet)
                }
                ProgressView(value: month.progress).tint(Theme.keep)
            }
            Image(systemName: month.remaining == 0 ? "checkmark" : "chevron.right")
                .font(.footnote.bold())
                .foregroundStyle(month.remaining == 0 ? Theme.keep : Theme.quiet)
                .frame(width: 16)
        }
        .padding(.vertical, 14)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
