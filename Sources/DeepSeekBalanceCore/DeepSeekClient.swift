import Foundation

/// Minimal DeepSeek client. The base URL is fixed so the key cannot be
/// accidentally sent to a third-party server.
public struct DeepSeekClient {
    public enum APIError: LocalizedError, Equatable {
        case badResponse
        case unauthorized
        case rateLimited
        case server(Int, String?)
        case decoding

        public var errorDescription: String? {
            switch self {
            case .badResponse:
                return "Invalid server response."
            case .unauthorized:
                return "The API key is invalid or revoked."
            case .rateLimited:
                return "Too many requests to DeepSeek. Try again later."
            case .server(let code, let message):
                if let message, !message.isEmpty {
                    return "DeepSeek error (\(code)): \(message)"
                }
                return "DeepSeek server error (\(code))."
            case .decoding:
                return "Could not parse the DeepSeek response."
            }
        }
    }

    private let endpoint = URL(string: "https://api.deepseek.com/user/balance")!
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchBalance(apiKey: String) async throws -> BalanceResponse {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("DeepSeekBalance/1.0 (macOS)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.badResponse
        }

        switch http.statusCode {
        case 200...299:
            do {
                return try JSONDecoder().decode(BalanceResponse.self, from: data)
            } catch {
                throw APIError.decoding
            }
        case 401, 403:
            throw APIError.unauthorized
        case 429:
            throw APIError.rateLimited
        default:
            let message = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data).error.message
            throw APIError.server(http.statusCode, message)
        }
    }
}
