import SwiftUI

/// A change made on the detail screen that the Cellar list needs to reflect.
enum CellarItemChange {
    case updated(CellarItem)
    case removed(id: String)
}

/// Detail of one cellar item with actions to drink a bottle, edit and remove it.
struct CellarItemDetailView: View {
    @Environment(CellarService.self) private var cellarService
    @Environment(\.dismiss) private var dismiss

    @State private var item: CellarItem
    let onChange: (CellarItemChange) -> Void

    @State private var showEdit = false
    @State private var showDeleteConfirmation = false
    @State private var isWorking = false
    @State private var error: String?

    init(item: CellarItem, onChange: @escaping (CellarItemChange) -> Void) {
        _item = State(initialValue: item)
        self.onChange = onChange
    }

    var body: some View {
        List {
            Section {
                header
            }

            Section {
                row("Vintage", item.vintageText)
                row("Bottles", "\(item.quantity)")
                if let price = item.price {
                    row("Price per Bottle", priceText(price))
                }
                if let storage = item.storageLocation, !storage.isEmpty {
                    row("Storage", storage)
                }
            }

            if let window = item.drinkWindowText {
                Section("Drink Window") {
                    row("Years", window)
                    HStack {
                        Text("Status")
                        Spacer()
                        Text(item.drinkStatus.displayName)
                            .fontWeight(.semibold)
                            .foregroundStyle(item.drinkStatus.tint)
                    }
                }
            }

            if let notes = item.notes, !notes.isEmpty {
                Section("Notes") {
                    Text(notes)
                }
            }

            Section {
                Button {
                    Task { await drinkOne() }
                } label: {
                    Label("Drink a Bottle", systemImage: "wineglass")
                        .font(Theme.bodyFont.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.wineAccent)
                .disabled(isWorking)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text("Lowers your bottle count. It does not add a journal entry.")
            }

            Section {
                AskSommelierButton(
                    wineName: item.wine.name,
                    producer: item.wine.producer,
                    region: item.wine.regionName
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle(item.wine.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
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
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("More")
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
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "wineglass.fill")
                .font(.largeTitle)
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
                    }
                    if let region = item.wine.regionName, !region.isEmpty {
                        Text("·").foregroundStyle(.tertiary)
                        Text(region)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func priceText(_ price: Double) -> String {
        let code = item.currency ?? Locale.current.currency?.identifier ?? "EUR"
        return price.formatted(.currency(code: code))
    }

    // MARK: - Actions

    private func drinkOne() async {
        isWorking = true
        defer { isWorking = false }

        do {
            if let remaining = try await cellarService.drink(id: item.id, count: 1) {
                item = remaining
                onChange(.updated(remaining))
            } else {
                // The last bottle: the server removed the item.
                onChange(.removed(id: item.id))
                dismiss()
            }
        } catch {
            Log.error("Failed to drink cellar bottle", error: error)
            self.error = error.localizedDescription
        }
    }

    private func delete() async {
        isWorking = true
        defer { isWorking = false }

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
                    Text("\(item.wine.name) \(item.vintageText)")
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
