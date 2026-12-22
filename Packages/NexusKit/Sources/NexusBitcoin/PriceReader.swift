import Foundation
import NexusCore
import NexusNetworking

/// The price of 1 BTC at a moment.
public struct PricePoint: Hashable, Sendable {
    public let date: Date
    public let price: Decimal

    public init(date: Date, price: Decimal) {
        self.date = date
        self.price = price
    }
}

/// Bitcoin market prices. Requests never include an address.
public protocol PriceReader: Sendable {
    func price(in currency: FiatCurrency) async throws -> Decimal
    /// Oldest first.
    func history(in currency: FiatCurrency) async throws -> [PricePoint]
}

public struct MempoolSpacePriceReader: PriceReader {
    private let apiURL: URL
    private let client: HTTPClient

    public init(serviceURL: URL, client: HTTPClient) {
        apiURL = serviceURL.appending(path: "api/v1")
        self.client = client
    }

    public func price(in currency: FiatCurrency) async throws -> Decimal {
        let request = try HTTPRequest(url: apiURL.appending(path: "prices"))
        let prices = try await client.json([String: Decimal].self, for: request)
        guard let price = prices[currency.code], price > 0 else { throw NetworkError.invalidResponse }
        return price
    }

    public func history(in currency: FiatCurrency) async throws -> [PricePoint] {
        struct History: Decodable { let prices: [[String: Decimal]] }

        let url = apiURL.appending(path: "historical-price")
            .appending(queryItems: [URLQueryItem(name: "currency", value: currency.code)])
        let history = try await client.json(History.self, for: HTTPRequest(url: url))
        return history.prices.compactMap { entry -> PricePoint? in
            // The service marks missing prices with -1.
            guard let time = entry["time"], let price = entry[currency.code], price > 0 else { return nil }
            let seconds = NSDecimalNumber(decimal: time).doubleValue
            return PricePoint(date: Date(timeIntervalSince1970: seconds), price: price)
        }
        .sorted { $0.date < $1.date }
    }
}
