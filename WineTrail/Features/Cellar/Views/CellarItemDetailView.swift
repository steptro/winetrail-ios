import SwiftUI

/// A change made on the detail screen that the Cellar list needs to reflect.
enum CellarItemChange {
    case updated(CellarItem)
    case removed(id: String)
}

/// Detail of one cellar item with actions to drink a bottle, edit and remove it.
struct CellarItemDetailView: View {
    @Environment(CellarService.self) private var cellarService
    @Environment(JournalService.self) private var journalService
    @Environment(\.dismiss) private var dismiss

    @State private var item: CellarItem
    /// Photos from the user's own tastings of this wine, shown in the header.
    @State private var photos: [Photo] = []
    /// The user's own tastings of this wine, for the rating stats.
    @State private var tastings: [Tasting] = []
    let onChange: (CellarItemChange) -> Void

    @State private var showEdit = false
    @State private var showDeleteConfirmation = false
    @State private var error: String?

    init(item: CellarItem, onChange: @escaping (CellarItemChange) -> Void) {
        _item = State(initialValue: item)
        self.onChange = onChange
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header

                VStack(alignment: .leading, spacing: Theme.largeSpacing) {
                    wineIdentity

                    AskSommelierButton(
                        wineName: item.wine.name,
                        producer: item.wine.producer,
                        region: item.wine.regionName
                    )

                    aboutSection
                    cellarStats
                    ratingStats
                    detailsSection
                }
                .padding(.horizontal, Theme.spacing)
                .padding(.top, Theme.spacing)
                .padding(.bottom, 40)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        showEdit = true
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        showDeleteConfirmation = true
                    } label: {
                        Label("Remove from Cellar", systemImage: "trash")
                    }
                } label: {
                    Label("Contextual", systemImage: "ellipsis")
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            EditCellarItemView(item: item) { updated in
                item = updated
                onChange(.updated(updated))
            }
        }
        .confirmationDialog("Remove from Cellar?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button("Remove All Bottles", role: .destructive) {
                Task { await delete() }
            }
        } message: {
            Text("This wine will be removed from your cellar. It will not be added to your journal.")
        }
        .errorAlert($error)
        .task { await loadPhotos() }
    }

    // MARK: - Photo Header

    /// The photos from the user's tastings of this wine, or the colored placeholder when
    /// there are none. Same header as the wine detail page.
    @ViewBuilder
    private var header: some View {
        if !photos.isEmpty {
            TabView {
                ForEach(photos, id: \.id) { photo in
                    ZoomableScrollView {
                        CachedAsyncImage(url: URL(string: photo.url)) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Rectangle()
                                .fill(.quaternary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
            .frame(height: 480)
        } else {
            WinePlaceholderView(color: item.wine.color)
        }
    }

    // MARK: - Wine Identity

    private var wineIdentity: some View {
        HStack(spacing: 12) {
            Image(systemName: "wineglass.fill")
                .font(.title)
                .foregroundStyle(item.wine.color?.accentColor ?? .wineAccent)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.wine.name)
                    .font(.title3.weight(.bold))

                HStack(spacing: 6) {
                    if let country = item.wine.country, !country.isEmpty {
                        Text(WineFlag.flag(for: country))
                    }
                    if let producer = item.wine.producer, !producer.isEmpty {
                        Text(producer)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let region = item.wine.regionName, !region.isEmpty {
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text(region)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - About (grape varieties + description)

    @ViewBuilder
    private var aboutSection: some View {
        let grapes = item.wine.grapeVarieties?.trimmingCharacters(in: .whitespacesAndNewlines)
        let description = item.wine.description?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasGrapes = !(grapes ?? "").isEmpty
        let hasDescription = !(description ?? "").isEmpty

        if hasGrapes || hasDescription {
            VStack(alignment: .leading, spacing: Theme.smallSpacing) {
                if hasGrapes, let grapes {
                    Label {
                        Text(grapes)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "leaf.fill")
                            .foregroundStyle(.wineAccent)
                    }
                }

                if hasDescription, let description {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.spacing)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
        }
    }

    // MARK: - Cellar Stats

    private var cellarStats: some View {
        HStack(spacing: Theme.spacing) {
            statItem(title: item.quantity == 1 ? "Bottle" : "Bottles", value: "\(item.quantity)", icon: "wineglass")
            if let vintage = item.vintage {
                statItem(title: "Vintage", value: String(vintage), icon: "calendar")
            }
            if item.drinkStatus != .UNKNOWN {
                statItem(title: "Drink Window", value: item.drinkStatus.displayName, icon: "checkmark.seal", tint: item.drinkStatus.tint)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// How often the user tasted this wine and their average rating. Hidden until they have
    /// logged at least one tasting of it.
    @ViewBuilder
    private var ratingStats: some View {
        if !tastings.isEmpty {
            let average = tastings.map { Double($0.rating) }.reduce(0, +) / Double(tastings.count)

            HStack(spacing: Theme.spacing) {
                statItem(title: "Times Tasted", value: "\(tastings.count)", icon: "wineglass")
                statItem(title: "Avg Rating", value: String(format: "%.1f", average), icon: "star.fill")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func statItem(title: String, value: String, icon: String, tint: Color = .wineAccent) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(height: 24)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(height: 20)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(height: 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Theme.smallSpacing)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: Theme.smallCornerRadius))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Details

    @ViewBuilder
    private var detailsSection: some View {
        let storage = item.storageLocation?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let notes = item.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let window = item.drinkWindowText

        if item.price != nil || window != nil || !storage.isEmpty || !notes.isEmpty {
            VStack(alignment: .leading, spacing: Theme.smallSpacing) {
                if let price = item.price {
                    detailRow("Price per Bottle", priceText(price))
                }
                if let window {
                    detailRow("Drink Window", window)
                }
                if !storage.isEmpty {
                    detailRow("Storage", storage)
                }
                if !notes.isEmpty {
                    Text(notes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.spacing)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
            Spacer()
            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func priceText(_ price: Double) -> String {
        let code = item.currency ?? Locale.current.currency?.identifier ?? "EUR"
        return price.formatted(.currency(code: code))
    }

    // MARK: - Actions

    /// Photos and ratings are extras: a failure leaves the placeholder and hides the ratings.
    private func loadPhotos() async {
        do {
            let result = try await journalService.getTastingsForWine(wineId: item.wine.id, page: 0, size: 50)
            tastings = result.content
            photos = result.content.flatMap(\.photos)
        } catch {
            if !error.isCancellation {
                Log.error("Failed to load tastings for cellar item", error: error)
            }
        }
    }

    private func delete() async {
        do {
            try await cellarService.deleteItem(id: item.id)
            onChange(.removed(id: item.id))
            dismiss()
        } catch {
            Log.error("Failed to remove cellar item", error: error)
            self.error = error.localizedDescription
        }
    }
}

/// Edit the bottle count, price, drink window, storage and notes of a cellar item.
///
/// The wine and vintage cannot change: remove the item and add it again. The server
/// treats a missing price or drink year as "unchanged", so those cannot be cleared here.
struct EditCellarItemView: View {
    @Environment(CellarService.self) private var cellarService
    @Environment(\.dismiss) private var dismiss

    let item: CellarItem
    let onSaved: (CellarItem) -> Void

    @State private var form: CellarItemFormState
    @State private var isSaving = false
    @State private var error: String?

    init(item: CellarItem, onSaved: @escaping (CellarItem) -> Void) {
        self.item = item
        self.onSaved = onSaved
        _form = State(initialValue: CellarItemFormState(item: item))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(item.vintage.map { "\(item.wine.name) \($0)" } ?? item.wine.name)
                        .font(.body.weight(.medium))
                }

                CellarItemFormFields(state: $form, vintageEditable: false)

                if let message = form.validationMessage {
                    Section {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Edit Bottles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .disabled(isSaving || form.validationMessage != nil)
                }
            }
            .errorAlert($error)
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        // Text fields are always sent so they can be cleared; numbers are only sent when set.
        let request = Components.Schemas.UpdateCellarItemRequest(
            quantity: Int32(form.quantity),
            price: form.priceValue,
            currency: form.priceValue == nil ? nil : form.trimmedCurrency,
            drinkFrom: form.drinkFromValue,
            drinkUntil: form.drinkUntilValue,
            storageLocation: form.trimmedStorage,
            notes: form.trimmedNotes
        )

        do {
            let updated = try await cellarService.updateItem(id: item.id, request)
            onSaved(updated)
            dismiss()
        } catch {
            Log.error("Failed to update cellar item", error: error)
            self.error = error.localizedDescription
        }
    }
}
