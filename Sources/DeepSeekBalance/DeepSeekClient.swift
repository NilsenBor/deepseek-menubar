import Foundation

/// Минимальный клиент DeepSeek. Базовый адрес зашит, чтобы ключ нельзя было
/// случайно отправить на сторонний сервер.
struct DeepSeekClient {
    enum APIError: LocalizedError {
        case badResponse
        case unauthorized
        case rateLimited
        case server(Int, String?)
        case decoding

        var errorDescription: String? {
            switch self {
            case .badResponse:
                return "Некорректный ответ сервера."
            case .unauthorized:
                return "API-ключ недействителен или отозван."
            case .rateLimited:
                return "Слишком много запросов к DeepSeek. Попробуйте позже."
            case .server(let code, let message):
                if let message, !message.isEmpty {
                    return "Ошибка DeepSeek (\(code)): \(message)"
                }
                return "Ошибка сервера DeepSeek (\(code))."
            case .decoding:
                return "Не удалось разобрать ответ DeepSeek."
            }
        }
    }

    private let endpoint = URL(string: "https://api.deepseek.com/user/balance")!

    func fetchBalance(apiKey: String) async throws -> BalanceResponse {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("DeepSeekBalance/1.0 (macOS)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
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
