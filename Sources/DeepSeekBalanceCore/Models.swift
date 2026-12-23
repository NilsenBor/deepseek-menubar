import Foundation

/// Response from `GET https://api.deepseek.com/user/balance`.
public struct BalanceResponse: Codable, Equatable {
    public let isAvailable: Bool
    public let balanceInfos: [BalanceInfo]

    enum CodingKeys: String, CodingKey {
        case isAvailable = "is_available"
        case balanceInfos = "balance_infos"
    }
}

public struct BalanceInfo: Codable, Identifiable, Equatable {
    public let currency: String
    public let totalBalance: String
    public let grantedBalance: String
    public let toppedUpBalance: String

    public var id: String { currency }

    public var total: Decimal { Self.decimal(totalBalance) }
    public var granted: Decimal { Self.decimal(grantedBalance) }
    public var toppedUp: Decimal { Self.decimal(toppedUpBalance) }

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

/// DeepSeek error body: `{"error": {"message": "...", "type": "..."}}`.
struct APIErrorEnvelope: Decodable {
    struct Detail: Decodable {
        let message: String
    }

    let error: Detail
}

public enum Money {
    public static func symbol(for currency: String) -> String {
        switch currency.uppercased() {
        case "CNY": return "¥"
        case "USD": return "$"
        default: return currency + " "
        }
    }

    public static func string(_ value: Decimal, currency: String) -> String {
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
