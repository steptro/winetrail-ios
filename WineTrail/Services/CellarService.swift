import Foundation
import Observation
import HTTPTypes
import OpenAPIRuntime

/// The user's wine cellar: the bottles they currently own.
///
/// Wraps the generated cellar endpoints. Drinking a bottle only lowers the count on the
/// server; it never creates a journal entry.
@Observable
final class CellarService {
    private let apiClient: APIClient

    init(apiClient: APIClient) {
        self.apiClient = apiClient
    }

    /// Lists cellar items ordered by wine name then vintage (paginated).
    /// - Parameters:
    ///   - query: Optional search text matched against wine name and producer.
    ///   - color: Optional wine color filter.
    ///   - readyToDrink: When true, only items inside their drink window.
    func getItems(
        page: Int,
        size: Int = 20,
        query: String? = nil,
        color: Components.Schemas.WineColor? = nil,
        readyToDrink: Bool = false
    ) async throws -> PagedResult<CellarItem> {
        let trimmed = query?.trimmingCharacters(in: .whitespacesAndNewlines)
        let response = try await apiClient.client.listCellarItems(
            query: .init(
                q: (trimmed?.isEmpty == false) ? trimmed : nil,
                color: color,
                readyToDrink: readyToDrink,
                page: Int32(page),
                size: Int32(size)
            )
        )
        let dto = try response.ok.body.json
        return PagedResult(
            content: dto.content ?? [],
            totalPages: Int(dto.page?.totalPages ?? 0),
            totalElements: Int(dto.page?.totalElements ?? 0),
            currentPage: Int(dto.page?.number ?? 0),
            isLast: Int(dto.page?.number ?? 0) >= Int(dto.page?.totalPages ?? 1) - 1
        )
    }

    /// Fetches one cellar item.
    func getItem(id: String) async throws -> CellarItem {
        let response = try await apiClient.client.getCellarItem(path: .init(id: id))
        switch response {
        case .ok(let ok):
            return try ok.body.json
        case .undocumented(let statusCode, let payload):
            throw await Self.error(statusCode: statusCode, payload: payload)
        }
    }

    /// Adds bottles to the cellar. When the wine and vintage are already in the cellar the
    /// server adds to the existing item's quantity and returns that item.
    /// - Returns: The resulting item.
    func addItem(_ request: Components.Schemas.AddCellarItemRequest) async throws -> CellarItem {
        let response = try await apiClient.client.addCellarItem(body: .json(request))
        switch response {
        case .ok(let ok):
            // 200: merged into an existing item.
            return try ok.body.json
        case .undocumented(let statusCode, let payload):
            guard statusCode == 201 else {
                throw await Self.error(statusCode: statusCode, payload: payload)
            }
            // 201: a new item. The spec documents only 200, so the generated client hands the
            // body over undocumented. Read the id and fetch the item through the typed endpoint.
            guard let id = await Self.createdId(from: payload) else {
                throw WineTrailError.unknown(underlying: nil)
            }
            return try await getItem(id: id)
        }
    }

    /// Updates an item. A nil field in the request is left unchanged on the server.
    func updateItem(id: String, _ request: Components.Schemas.UpdateCellarItemRequest) async throws -> CellarItem {
        let response = try await apiClient.client.updateCellarItem(
            path: .init(id: id),
            body: .json(request)
        )
        switch response {
        case .ok(let ok):
            return try ok.body.json
        case .undocumented(let statusCode, let payload):
            throw await Self.error(statusCode: statusCode, payload: payload)
        }
    }

    /// Removes an item from the cellar.
    func deleteItem(id: String) async throws {
        let response = try await apiClient.client.deleteCellarItem(path: .init(id: id))
        switch response {
        case .ok:
            return
        case .undocumented(let statusCode, let payload):
            guard statusCode == 204 else {
                throw await Self.error(statusCode: statusCode, payload: payload)
            }
        }
    }

    /// Marks bottles as drunk.
    /// - Returns: The item with its lowered quantity, or nil when the last bottle was drunk
    ///   and the server removed the item.
    func drink(id: String, count: Int = 1) async throws -> CellarItem? {
        let response = try await apiClient.client.drinkCellarItem(
            path: .init(id: id),
            body: .json(.init(count: Int32(count)))
        )
        switch response {
        case .ok(let ok):
            return try ok.body.json
        case .undocumented(let statusCode, let payload):
            if statusCode == 204 { return nil }
            throw await Self.error(statusCode: statusCode, payload: payload)
        }
    }

    /// Fetches the cellar totals.
    func getSummary() async throws -> Components.Schemas.CellarSummaryDto {
        let response = try await apiClient.client.getCellarSummary()
        switch response {
        case .ok(let ok):
            return try ok.body.json
        case .undocumented(let statusCode, let payload):
            throw await Self.error(statusCode: statusCode, payload: payload)
        }
    }

    // MARK: - Error mapping

    /// Maps an undocumented response to a `WineTrailError`. The cellar API answers a broken
    /// rule (drinking more than owned, an invalid drink window) with 422 and a message, and
    /// bean-validation failures with 400.
    private static func error(statusCode: Int, payload: OpenAPIRuntime.UndocumentedPayload) async -> WineTrailError {
        let message = await errorMessage(from: payload)
        if statusCode == 400 || statusCode == 422 {
            return .validationFailed(message: message ?? "This cellar entry can't be saved. Please check the details and try again.")
        }
        return WineTrailError.from(httpStatus: .init(code: statusCode), message: message)
    }

    /// Best-effort decode of the backend's `ErrorDto.message` from an undocumented response body.
    private static func errorMessage(from payload: OpenAPIRuntime.UndocumentedPayload) async -> String? {
        guard let body = payload.body else { return nil }
        guard let data = try? await Data(collecting: body, upTo: 8 * 1024) else { return nil }

        struct ErrorDto: Decodable { let message: String? }
        return (try? JSONDecoder().decode(ErrorDto.self, from: data))?.message
    }

    /// Reads the `id` from a 201 response body.
    private static func createdId(from payload: OpenAPIRuntime.UndocumentedPayload) async -> String? {
        guard let body = payload.body else { return nil }
        guard let data = try? await Data(collecting: body, upTo: 64 * 1024) else { return nil }

        struct Created: Decodable { let id: String }
        return (try? JSONDecoder().decode(Created.self, from: data))?.id
    }
}
