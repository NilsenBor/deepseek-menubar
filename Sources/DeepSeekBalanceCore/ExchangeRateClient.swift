import Foundation

struct ExchangeRateResponse: Decodable {
    let result: String
    let timeLastUpdateUnix: TimeInterval?
    let rates: [String: Decimal]

    enum CodingKeys: String, CodingKey {
        case result
        case timeLastUpdateUnix = "time_last_update_unix"
        case rates
    }
}

public enum ExchangeRateError: LocalizedError, Equatable {
    case badResponse
    case unsuccessful(String)
    case missingRate
    case decoding

    public var errorDescription: String? {
        switch self {
        case .badResponse:
            return "Invalid exchange rate response."
        case .unsuccessful(let result):
            return "Exchange rate provider returned: \(result)."
        case .missingRate:
            return "The USD rate is missing from the response."
        case .decoding:
            return "Could not parse the exchange rate response."
        }
    }
}

/// Fetches the CNY → USD rate in a separate request. No API key is needed.
public struct ExchangeRateClient {
    private let endpoint = URL(string: "https://open.er-api.com/v6/latest/CNY")!
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchUSDPerCNY() async throws -> (rate: Decimal, updatedAt: Date?) {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("DeepSeekBalance/1.0 (macOS)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ExchangeRateError.badResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw ExchangeRateError.badResponse
        }

        let decoded: ExchangeRateResponse
        do {
            decoded = try JSONDecoder().decode(ExchangeRateResponse.self, from: data)
        } catch {
            throw ExchangeRateError.decoding
        }

        guard decoded.result.lowercased() == "success" else {
            throw ExchangeRateError.unsuccessful(decoded.result)
        }
        guard let usd = decoded.rates["USD"], usd > 0 else {
            throw ExchangeRateError.missingRate
        }

        let updatedAt = decoded.timeLastUpdateUnix.map {
            Date(timeIntervalSince1970: $0)
        }
        return (usd, updatedAt)
    }
}
