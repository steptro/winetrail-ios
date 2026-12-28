import SwiftUI

/// Sheet that adds bottles to the cellar: search for a wine, then fill in the details.
///
/// Presented from the Cellar screen. `onAdded` runs after the bottles were saved.
struct AddToCellarFlowView: View {
    @Environment(WineService.self) private var wineService
    @Environment(\.dismiss) private var dismiss

    var onAdded: () -> Void = {}

    @State private var viewModel: WineSearchViewModel?

    var body: some View {
        NavigationStack {
            Group {
                if let viewModel {
                    results(viewModel)
                } else {
                    Color.clear
                }
            }
            .navigationTitle("Choose a Wine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
            .navigationDestination(for: WineSearch.self) { wine in
                AddToCellarView(wine: wine) {
                    onAdded()
                    dismiss()
                }
            }
        }
        .task {
            if viewModel == nil {
                viewModel = WineSearchViewModel(wineService: wineService)
            }
        }
    }

    @ViewBuilder
    private func results(_ viewModel: WineSearchViewModel) -> some View {
        @Bindable var vm = viewModel

        List {
            if viewModel.isSearching {
                WineGlassLoadingView()
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
            } else if viewModel.results.isEmpty, viewModel.hasSearched {
                ContentUnavailableView.search
            } else {
                ForEach(viewModel.results, id: \.self) { wine in
                    NavigationLink(value: wine) {
                        WineSearchRow(wine: wine)
                    }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if !viewModel.hasSearched, !viewModel.isSearching, viewModel.results.isEmpty {
                ContentUnavailableView(
                    "Find a Wine",
                    systemImage: "magnifyingglass",
                    description: Text("Search by name or producer to add it to your cellar.")
                )
            }
        }
        .searchable(
            text: $vm.query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search by name or producer"
        )
        .autocorrectionDisabled()
    }
}

/// Form to add bottles of one wine to the cellar. Also used straight from a wine's detail
/// screen, where the wine is already known.
struct AddToCellarView: View {
    @Environment(CellarService.self) private var cellarService

    let wine: WineSearch
    /// Runs after the bottles were saved. The caller dismisses the presentation.
    var onAdded: () -> Void

    @State private var form = CellarItemFormState()
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "wineglass.fill")
                        .font(.title3)
                        .foregroundStyle(wine.color?.accentColor ?? .wineAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(wine.name)
                            .font(.body.weight(.medium))
                        if let producer = wine.producer, !producer.isEmpty {
                            Text(producer)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            CellarItemFormFields(state: $form)

            if let message = form.validationMessage {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Add to Cellar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") {
                    Task { await save() }
                }
                .disabled(isSaving || form.validationMessage != nil)
            }
        }
        .errorAlert($error)
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        let request = Components.Schemas.AddCellarItemRequest(
            wineId: wine.wineId,
            newWine: wine.wineId == nil ? newWineRequest : nil,
            vintage: form.vintageValue,
            quantity: Int32(form.quantity),
            price: form.priceValue,
            currency: form.priceValue == nil ? nil : form.trimmedCurrency,
            drinkFrom: form.drinkFromValue,
            drinkUntil: form.drinkUntilValue,
            storageLocation: form.trimmedStorage.isEmpty ? nil : form.trimmedStorage,
            notes: form.trimmedNotes.isEmpty ? nil : form.trimmedNotes
        )

        do {
            _ = try await cellarService.addItem(request)
            NotificationCenter.default.post(name: .cellarDidChange, object: nil)
            onAdded()
        } catch {
            Log.error("Failed to add to cellar", error: error)
            self.error = error.localizedDescription
        }
    }

    /// A search result that is not in the catalogue yet (an AI result) is created together
    /// with the cellar item.
    private var newWineRequest: Components.Schemas.CreateWineRequest {
        Components.Schemas.CreateWineRequest(
            name: wine.name,
            producer: wine.producer,
            regionName: wine.region,
            country: wine.country,
            color: wine.color,
            grapeVarieties: wine.grapeVarieties
        )
    }
}
