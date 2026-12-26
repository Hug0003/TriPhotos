import SwiftUI

/// L'écran de tri. Ouvert en plein écran, sans retour par le bord :
/// sinon, balayer à droite depuis le bord fermerait l'écran au lieu de garder la photo.
struct DeckView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let deck: DeckModel
    @State private var offset = DeckView.initialOffset
    @State private var isLeaving = false
    @State private var soundOn = false
    @State private var showsTrash = false
    @GestureState private var isDragging = false

    var body: some View {
        VStack(spacing: 12) {
            header
            GeometryReader { proxy in
                if deck.current == nil {
                    finished
                } else {
                    cards(in: proxy.size)
                }
            }
            buttons
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .foregroundStyle(Theme.ink)
        .background(Theme.ground)
        .sensoryFeedback(.impact(weight: .light), trigger: deck.position)
        .onChange(of: app.items) { deck.removeMissing(existing: Set(app.items.map(\.id))) }
        .sheet(isPresented: $showsTrash) { ReviewView() }
    }

    /// Pour photographier le geste en cours pendant les tests : `-decalage -120`.
    private static var initialOffset: CGSize {
        #if DEBUG
        CGSize(width: UserDefaults.standard.double(forKey: "decalage"), height: 0)
        #else
        .zero
        #endif
    }

    // MARK: Haut

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .frame(width: 60, height: 44, alignment: .leading)
                    .contentShape(.rect)
            }
                .accessibilityLabel("Fermer")
                .accessibilityIdentifier("fermer")
            Spacer()
            VStack(spacing: 0) {
                Text(deck.scope.title).font(.headline)
                Text("\(Wording.number(deck.remaining)) à trier")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Theme.quiet)
            }
            Spacer()
            Button { openTrash() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "trash")
                    Text(Wording.number(app.store.state.toDelete.count)).monospacedDigit()
                }
                .frame(minWidth: 60, minHeight: 44, alignment: .trailing)
                .contentShape(.rect)
            }
            .accessibilityLabel("Corbeille, \(Wording.items(app.store.state.toDelete.count))")
            .accessibilityIdentifier("corbeille-tri")
        }
        .font(.body.weight(.semibold))
        .padding(.horizontal, 8)
    }

    private func openTrash() {
        app.refresh()
        showsTrash = true
    }

    // MARK: Cartes

    private func cards(in size: CGSize) -> some View {
        let pixels = CGSize(width: size.width * displayScale, height: size.height * displayScale)
        let next = deck.upcoming(2)
        return ZStack {
            ForEach(next.reversed()) { item in
                let isTop = item.id == next.first?.id
                MediaCard(item: item, pixelSize: pixels, isActive: isTop && !showsTrash, soundOn: $soundOn)
                    .overlay { if isTop { stamp(width: size.width) } }
                    .rotationEffect(.degrees(isTop && !reduceMotion ? offset.width / 28 : 0))
                    .offset(isTop ? offset : .zero)
                    .scaleEffect(isTop ? 1 : 0.96)
                    .accessibilityHidden(!isTop)
                    .accessibilityAction(named: "Garder") { leave(.keep, width: size.width) }
                    .accessibilityAction(named: "Supprimer") { leave(.delete, width: size.width) }
                    .accessibilityIdentifier(isTop ? "carte-\(item.id)" : "")
                    .allowsHitTesting(isTop)
            }
        }
        .gesture(drag(width: size.width))
        .onChange(of: isDragging) {
            // Un geste interrompu (appel, notification) ne doit pas laisser la carte de travers.
            if !isDragging, !isLeaving { settle() }
        }
        .task(id: deck.position) {
            MediaLoader.shared.prepare(deck.upcoming(4).map(\.id), size: pixels)
        }
    }

    private func stamp(width: CGFloat) -> some View {
        let strength = min(abs(offset.width) / (width * 0.28), 1)
        let deleting = offset.width < 0
        return RoundedRectangle(cornerRadius: 24)
            .fill((deleting ? Theme.delete : Theme.keep).opacity(0.55 * strength))
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: deleting ? "trash.fill" : "checkmark")
                        .font(.system(size: 56, weight: .bold))
                    Text(deleting ? "Supprimer" : "Garder").font(.title.bold())
                }
                .foregroundStyle(.white)
                .opacity(strength)
            }
            .allowsHitTesting(false)
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($isDragging) { _, state, _ in state = true }
            .onChanged { value in
                if !isLeaving { offset = value.translation }
            }
            .onEnded { value in
                guard !isLeaving else { return }
                let moved = value.translation.width
                let thrown = value.predictedEndTranslation.width
                let isFar = abs(moved) > width * 0.28
                let isThrown = abs(moved) > 40 && abs(thrown) > width * 0.7 && moved * thrown > 0
                if isFar || isThrown {
                    leave(moved < 0 ? .delete : .keep, width: width)
                } else {
                    settle()
                }
            }
    }

    private func settle() {
        withAnimation(.spring(duration: 0.3)) { offset = .zero }
    }

    private func leave(_ decision: Decision, width: CGFloat) {
        guard !isLeaving, deck.current != nil else { return }
        guard !reduceMotion else {
            deck.decide(decision)
            offset = .zero
            return
        }
        isLeaving = true
        withAnimation(.easeOut(duration: 0.18), completionCriteria: .logicallyComplete) {
            offset = CGSize(width: decision == .delete ? -width * 1.4 : width * 1.4, height: offset.height)
        } completion: {
            deck.decide(decision)
            offset = .zero
            isLeaving = false
        }
    }

    // MARK: Bas

    private var buttons: some View {
        HStack(spacing: 12) {
            Button { leave(.delete, width: 400) } label: { Label("Supprimer", systemImage: "trash.fill") }
                .buttonStyle(FilledButton(color: Theme.delete, text: .white))
                .disabled(deck.current == nil)
                .accessibilityIdentifier("supprimer")
            Button("Annuler le dernier choix", systemImage: "arrow.uturn.backward") {
                if !isLeaving { deck.undo() }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(FilledButton(color: Theme.card, text: Theme.ink))
            .frame(width: 64)
            .disabled(!deck.canUndo)
            .accessibilityIdentifier("annuler")
            Button { leave(.keep, width: 400) } label: { Label("Garder", systemImage: "checkmark") }
                .buttonStyle(FilledButton(color: Theme.keep, text: .white))
                .disabled(deck.current == nil)
                .accessibilityIdentifier("garder")
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private var finished: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(Theme.keep)
            Text("C'est trié").font(.largeTitle.bold())
            if !app.store.state.toDelete.isEmpty {
                Text("\(Wording.items(app.store.state.toDelete.count)) dans la corbeille")
                    .foregroundStyle(Theme.quiet)
                Button("Revoir la corbeille") { openTrash() }
                    .buttonStyle(FilledButton(color: Theme.delete, text: .white))
            }
            Button("Retour à l'accueil") { dismiss() }
                .buttonStyle(FilledButton())
                .accessibilityIdentifier("terminer")
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
