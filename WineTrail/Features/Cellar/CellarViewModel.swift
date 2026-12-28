import Foundation
import Observation

/// ViewModel for the Cellar screen.
///
/// Manages infinite-scroll pagination of the user's cellar with a debounced search, a color
/// filter and a "ready to drink" filter. Drinking and removing update the list in place and
/// refresh the totals.
@MainActor @Observable
final class CellarViewModel {
    private let cellarService: CellarService
    @ObservationIgnored private let paginator = Paginator<CellarItem>(logContext: "cellar")

    /// Debounce interval for search-as-you-type.
    private static let searchDebounce: Duration = .milliseconds(300)
    private var searchDebounceTask: Task<Void, Never>?

    /// The text bound to the search field. Editing schedules a debounced search.
    var searchText: String = "" {
        didSet {
            guard oldValue != searchText else { return }
            scheduleDebouncedSearch()
        }
    }

    /// The query currently applied to the loaded results.
    private(set) var activeQuery: String = ""

    /// Color filter. Nil shows every color. Changing it reloads the list.
    var selectedColor: Components.Schemas.WineColor? = nil {
        didSet {
            guard oldValue != selectedColor else { return }
            Task { await loadInitial() }
        }
    }

    /// When true, only items inside their drink window are shown. Changing it reloads the list.
    var readyToDrinkOnly = false {
        didSet {
            guard oldValue != readyToDrinkOnly else { return }
            Task { await loadInitial() }
        }
    }

    /// Cellar totals (distinct items and bottles), independent of the active filters.
    private(set) var summary: Components.Schemas.CellarSummaryDto?

    /// A message for the error alert after a failed drink or remove.
    var actionError: String?

    init(cellarService: CellarService) {
        self.cellarService = cellarService
        paginator.setFetch { [weak self] page, size in
            guard let self else { return PagedResult(content: [], totalPages: 0, totalElements: 0, currentPage: page, isLast: true) }
            return try await self.cellarService.getItems(
                page: page,
                size: size,
                query: self.activeQuery.isEmpty ? nil : self.activeQuery,
                color: self.selectedColor,
                readyToDrink: self.readyToDrinkOnly
            )
        }
    }

    // MARK: - Paginator passthrough

    var items: [CellarItem] { paginator.items }
    var isLoading: Bool { paginator.isLoading }
    var error: Error? { paginator.error }

    /// True when a search or filter narrows the list, so an empty result is not an empty cellar.
    var hasActiveFilter: Bool {
        !activeQuery.isEmpty || selectedColor != nil || readyToDrinkOnly
    }

    /// Reloads the first page and the totals.
    func loadInitial() async {
        async let totals: Void = refreshSummary()
        await paginator.loadInitial()
        await totals
    }

    func onItemAppear(_ item: CellarItem) async {
        await paginator.loadMoreIfNeeded(currentItem: item)
    }

    // MARK: - Search

    private func scheduleDebouncedSearch() {
        searchDebounceTask?.cancel()
        searchDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: Self.searchDebounce)
            guard !Task.isCancelled else { return }
            await self?.applySearch()
        }
    }

    /// Applies `searchText` as the active query and reloads if it changed.
    func applySearch() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != activeQuery else { return }
        activeQuery = trimmed
        await loadInitial()
    }

    /// Submits the search immediately (Return key), bypassing the debounce delay.
    func submitSearch() async {
        searchDebounceTask?.cancel()
        await applySearch()
    }

    // MARK: - Actions

    /// Drinks one bottle. The item disappears from the list when it was the last one.
    func drinkOne(_ item: CellarItem) async {
        do {
            if let remaining = try await cellarService.drink(id: item.id, count: 1) {
                paginator.replace(remaining)
            } else {
                paginator.remove(id: item.id)
            }
            await refreshSummary()
        } catch {
            Log.error("Failed to drink cellar bottle", error: error)
            actionError = error.localizedDescription
        }
    }

    /// Removes the whole item from the cellar.
    func delete(_ item: CellarItem) async {
        do {
            try await cellarService.deleteItem(id: item.id)
            paginator.remove(id: item.id)
            await refreshSummary()
        } catch {
            Log.error("Failed to remove cellar item", error: error)
            actionError = error.localizedDescription
        }
    }

    /// Applies an updated item (from the detail screen) to the list and the totals.
    func apply(_ item: CellarItem) async {
        paginator.replace(item)
        await refreshSummary()
    }

    /// Drops an item that was drunk up or removed from the detail screen.
    func removeLocally(id: String) async {
        paginator.remove(id: id)
        await refreshSummary()
    }

    private func refreshSummary() async {
        do {
            summary = try await cellarService.getSummary()
        } catch {
            if !error.isCancellation {
                Log.error("Failed to load cellar summary", error: error)
            }
        }
    }
}
