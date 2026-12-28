import SwiftUI
import PhotosUI

/// Sheet that adds bottles to the cellar: search for a wine, then fill in the details.
///
/// Presented from the Cellar screen. `onAdded` runs after the bottles were saved.
struct AddToCellarFlowView: View {
    @Environment(WineService.self) private var wineService
    @Environment(PhotoService.self) private var photoService
    @Environment(\.dismiss) private var dismiss

    var onAdded: () -> Void = {}

    @State private var viewModel: WineSearchViewModel?

    // Label scanning: camera or library, read by the backend with an on-device fallback.
    @State private var showScanSourceDialog = false
    @State private var showScanCamera = false
    @State private var showScanPhotoPicker = false
    @State private var scanPhotoItem: PhotosPickerItem?
    @State private var isScanning = false
    @State private var scanWarning: String?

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
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        scanWarning = nil
                        showScanSourceDialog = true
                    } label: {
                        Image(systemName: "camera.viewfinder")
                    }
                    .disabled(isScanning)
                    .accessibilityLabel("Scan a Wine Label")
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
        .fullScreenCover(isPresented: $showScanCamera) {
            LabelScanCameraView { image in
                showScanCamera = false
                guard let image else { return }
                scanLabel(image)
            }
            .ignoresSafeArea()
        }
        .confirmationDialog("Scan a Wine Label", isPresented: $showScanSourceDialog, titleVisibility: .visible) {
            Button("Take Photo") { showScanCamera = true }
            Button("Choose from Library") { showScanPhotoPicker = true }
            Button("Cancel", role: .cancel) {}
        }
        .photosPicker(isPresented: $showScanPhotoPicker, selection: $scanPhotoItem, matching: .images)
        .onChange(of: scanPhotoItem) { _, newItem in
            guard let newItem else { return }
            scanWarning = nil
            Task {
                defer { scanPhotoItem = nil }
                guard
                    let data = try? await newItem.loadTransferable(type: Data.self),
                    let image = UIImage(data: data)
                else {
                    scanWarning = "Couldn't load that photo. Try another one."
                    return
                }
                scanLabel(image)
            }
        }
    }

    // MARK: - Label Scanning

    /// Sends the photo to the backend, which reads the label and returns matching wines. When
    /// that fails (for example offline) the label is read on the device and searched by text.
    private func scanLabel(_ image: UIImage) {
        guard let viewModel else { return }

        isScanning = true
        scanWarning = nil

        Task {
            defer { isScanning = false }

            let identified = await viewModel.identifyFromPhoto(imageData: photoService.compressImage(image))
            if identified {
                if viewModel.results.isEmpty {
                    scanWarning = "Couldn't identify a wine from that photo. Try a clearer, well-lit shot of the label, or search by name."
                }
                return
            }

            await scanLabelOnDevice(image, viewModel: viewModel)
        }
    }

    private func scanLabelOnDevice(_ image: UIImage, viewModel: WineSearchViewModel) async {
        do {
            let result = try await WineLabelScanner.scan(image)
            let query = result.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if !result.isConfident || query.isEmpty {
                scanWarning = "Couldn't confidently identify the wine from the label. Check or edit the search text."
            }
            if !query.isEmpty {
                viewModel.query = query
            }
        } catch WineLabelScanner.ScanError.noTextFound {
            scanWarning = "No readable text found on the label. Try again with a clearer, well-lit photo."
        } catch {
            Log.error("Wine label scan failed", error: error)
            scanWarning = "Couldn't read the label. Try again or search by name."
        }
    }

    @ViewBuilder
    private func results(_ viewModel: WineSearchViewModel) -> some View {
        @Bindable var vm = viewModel

        List {
            if isScanning {
                HStack {
                    ProgressView()
                        .controlSize(.small)
                    Text("Reading label...")
                        .font(Theme.captionFont)
                        .foregroundStyle(.secondary)
                }
                .listRowSeparator(.hidden)
            }

            if let scanWarning {
                Label(scanWarning, systemImage: "exclamationmark.triangle")
                    .font(Theme.captionFont)
                    .foregroundStyle(.orange)
                    .listRowSeparator(.hidden)
            }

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
                    description: Text("Search by name or producer, or scan the label, to add it to your cellar.")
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
