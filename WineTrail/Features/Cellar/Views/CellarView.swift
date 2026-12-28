import SwiftUI

/// The user's wine cellar: the bottles they currently own.
///
/// Searchable list with a color filter and a "ready to drink" filter, swipe actions to drink
/// a bottle or remove an item, and a "+" button to add bottles. The Sommelier can use the
/// cellar to suggest what to open, so the empty state mentions it.
struct CellarView: View {
    @Environment(CellarService.self) private var cellarService
    @State private var viewModel: CellarViewModel?
    @State private var showAdd = false
    @State private var itemToDelete: CellarItem?

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel)
            } else {
                WineGlassLoadingView()
            }
        }
        .navigationTitle("Your Cellar")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                filterMenu
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAdd = true
                } label: {
                    Label("Add Bottles", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddToCellarFlowView {
                Task { await viewModel?.loadInitial() }
            }
        }
        .searchable(
            text: searchBinding,
            placement: .navigationBarDrawer(displayMode: .automatic),
            prompt: "Search your cellar"
        )
        .onSubmit(of: .search) {
            Task { await viewModel?.submitSearch() }
        }
        .task {
            if viewModel == nil {
                viewModel = CellarViewModel(cellarService: cellarService)
            }
            await viewModel?.loadInitial()
        }
        .onReceive(NotificationCenter.default.publisher(for: .cellarDidChange)) { _ in
            Task { await viewModel?.loadInitial() }
        }
        .errorAlert(actionErrorBinding)
        .confirmationDialog(
            "Remove from Cellar?",
            isPresented: Binding(
                get: { itemToDelete != nil },
                set: { if !$0 { itemToDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: itemToDelete
        ) { item in
            Button("Remove All Bottles", role: .destructive) {
                Task { await viewModel?.delete(item) }
            }
        } message: { item in
            Text("\(item.wine.name) \(item.vintageText) will be removed from your cellar. It will not be added to your journal.")
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func content(_ viewModel: CellarViewModel) -> some View {
        if viewModel.error != nil, viewModel.items.isEmpty {
            ErrorStateView {
                Task { await viewModel.loadInitial() }
            }
        } else if viewModel.items.isEmpty && !viewModel.isLoading {
            if viewModel.hasActiveFilter {
                ContentUnavailableView(
                    "No Matching Bottles",
                    systemImage: "magnifyingglass",
                    description: Text("Try a different search or clear the filters.")
                )
            } else {
                EmptyStateView(
                    icon: "square.stack.3d.up",
                    title: "Your Cellar Is Empty",
                    message: "Add the bottles you own. The Sommelier can then suggest what to open tonight.",
                    actionTitle: "Add Bottles",
                    action: { showAdd = true }
                )
            }
        } else {
            List {
                if let summary = viewModel.summary {
                    Section {
                        summaryRow(summary)
                    }
                }

                Section {
                    AskSommelierButton(
                        wineName: "My Cellar",
                        customPrompt: "What should I open tonight from my cellar?",
                        title: "What Should I Open?"
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section {
                    ForEach(viewModel.items) { item in
                        NavigationLink(value: item) {
                            CellarItemRow(item: item)
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                Task { await viewModel.drinkOne(item) }
                            } label: {
                                Label("Drink One", systemImage: "wineglass")
                            }
                            .tint(.wineAccent)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                itemToDelete = item
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                        .task { await viewModel.onItemAppear(item) }
                    }

                    if viewModel.isLoading {
                        WineGlassLoadingView()
                            .frame(maxWidth: .infinity)
                            .listRowSeparator(.hidden)
                    }
                }
            }
            .listStyle(.plain)
            .navigationDestination(for: CellarItem.self) { item in
                CellarItemDetailView(item: item) { change in
                    Task {
                        switch change {
                        case .updated(let updated): await viewModel.apply(updated)
                        case .removed(let id): await viewModel.removeLocally(id: id)
                        }
                    }
                }
            }
            .refreshable {
                await Task { await viewModel.loadInitial() }.value
            }
        }
    }

    private func summaryRow(_ summary: Components.Schemas.CellarSummaryDto) -> some View {
        HStack {
            Label {
                Text("\(summary.bottleCount) \(summary.bottleCount == 1 ? "bottle" : "bottles")")
            } icon: {
                Image(systemName: "wineglass.fill")
                    .foregroundStyle(.wineAccent)
            }
            Spacer()
            Text("\(summary.itemCount) \(summary.itemCount == 1 ? "wine" : "wines")")
                .foregroundStyle(.secondary)
        }
        .font(.subheadline.weight(.medium))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Filters

    private var filterMenu: some View {
        Menu {
            if let viewModel {
                @Bindable var vm = viewModel

                Toggle("Ready to Drink", systemImage: "checkmark.seal", isOn: $vm.readyToDrinkOnly)

                Picker("Color", selection: $vm.selectedColor) {
                    Text("All Colors").tag(nil as Components.Schemas.WineColor?)
                    ForEach(allWineColors, id: \.self) { color in
                        Label(color.displayName, systemImage: "circle.fill")
                            .tint(color.accentColor)
                            .tag(color as Components.Schemas.WineColor?)
                    }
                }
            }
        } label: {
            Label("Filter", systemImage: viewModel?.hasActiveFilter == true && viewModel?.activeQuery.isEmpty == true
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease.circle")
        }
    }

    private var allWineColors: [Components.Schemas.WineColor] {
        [.RED, .WHITE, .ROSE, .ORANGE, .SPARKLING]
    }

    private var searchBinding: Binding<String> {
        Binding(
            get: { viewModel?.searchText ?? "" },
            set: { viewModel?.searchText = $0 }
        )
    }

    private var actionErrorBinding: Binding<String?> {
        Binding(
            get: { viewModel?.actionError },
            set: { viewModel?.actionError = $0 }
        )
    }
}

/// Compact row for a cellar item: wine, vintage, bottle count and drink-window status.
struct CellarItemRow: View {
    let item: CellarItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wineglass.fill")
                .font(.title3)
                .foregroundStyle(item.wine.color?.accentColor ?? .wineAccent)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(item.wine.name) \(item.vintageText)")
                    .font(.body.weight(.medium))
                    .lineLimit(1)

                HStack(spacing: 4) {
                    if let country = item.wine.country, !country.isEmpty {
                        Text(WineFlag.flag(for: country))
                    }
                    if let producer = item.wine.producer, !producer.isEmpty {
                        Text(producer)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if item.drinkStatus != .UNKNOWN {
                    Text(item.drinkStatus.displayName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(item.drinkStatus.tint)
                }
            }

            Spacer()

            Text("×\(item.quantity)")
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(.wineAccent)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
    }

    private var accessibilityDescription: String {
        var parts = ["\(item.wine.name) \(item.vintageText)"]
        parts.append("\(item.quantity) \(item.quantity == 1 ? "bottle" : "bottles")")
        if item.drinkStatus != .UNKNOWN { parts.append(item.drinkStatus.displayName) }
        return parts.joined(separator: ", ")
    }
}
