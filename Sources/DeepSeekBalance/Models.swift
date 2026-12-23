import Foundation

/// Response from `GET https://api.deepseek.com/user/balance`.
struct BalanceResponse: Codable, Equatable {
    let isAvailable: Bool
    let balanceInfos: [BalanceInfo]

    enum CodingKeys: String, CodingKey {
        case isAvailable = "is_available"
        case balanceInfos = "balance_infos"
    }
}

struct BalanceInfo: Codable, Identifiable, Equatable {
    let currency: String
    let totalBalance: String
    let grantedBalance: String
    let toppedUpBalance: String

    var id: String { currency }

    var total: Decimal { Self.decimal(totalBalance) }
    var granted: Decimal { Self.decimal(grantedBalance) }
    var toppedUp: Decimal { Self.decimal(toppedUpBalance) }

    enum CodingKeys: String, CodingKey {
        case currency
        case totalBalance = "total_balance"
        case grantedBalance = "granted_balance"
        case toppedUpBalance = "topped_up_balance"
    }

    private static func decimal(_ raw: String) -> Decimal {
        // DeepSeek always returns amounts as "110.00" regardless of locale.
        Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}

struct APIKeyEntry: Codable, Identifiable, Equatable {
    let id: UUID
    var label: String
    var apiKey: String
}

/// DeepSeek error body: `{"error": {"message": "...", "type": "..."}}`.
struct APIErrorEnvelope: Decodable {
    struct Detail: Decodable {
        let message: String
    }

    let error: Detail
}

enum Money {
    static func symbol(for currency: String) -> String {
        switch currency.uppercased() {
        case "CNY": return "¥"
        case "USD": return "$"
        default: return currency + " "
        }
    }

    static func string(_ value: Decimal, currency: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = " "
        let number = formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
        return symbol(for: currency) + number
    }
}
