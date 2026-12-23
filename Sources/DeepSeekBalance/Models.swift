import Foundation

/// Ответ `GET https://api.deepseek.com/user/balance`.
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
        // DeepSeek всегда присылает сумму в формате "110.00" независимо от локали.
        Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}

/// Тело ошибки DeepSeek: `{"error": {"message": "...", "type": "..."}}`.
struct APIErrorEnvelope: Decodable {
    struct Detail: Decodable {
        let message: String
    }

    let error: Detail
}

/// Точка истории баланса, снятая при очередном обновлении.
struct BalancePoint: Codable, Equatable {
    var date: Date
    var currency: String
    var total: Decimal
    var toppedUp: Decimal
    var granted: Decimal
}

struct SpendSummary: Equatable {
    var today: Decimal
    var total: Decimal

    static let zero = SpendSummary(today: 0, total: 0)
}

/// Считает расход по истории баланса.
///
/// API DeepSeek не отдаёт расход напрямую, поэтому мы сравниваем соседние снимки.
/// Пополнения и новые подарочные средства восстанавливаются по разнице полей
/// `topped_up_balance` / `granted_balance`, чтобы не принять их за отрицательный расход.
enum SpendCalculator {
    static func summary(
        points: [BalancePoint],
        currency: String,
        now: Date,
        calendar: Calendar
    ) -> SpendSummary {
        let series = points
            .filter { $0.currency.caseInsensitiveCompare(currency) == .orderedSame }
            .sorted { $0.date < $1.date }

        guard series.count > 1 else { return .zero }

        var summary = SpendSummary.zero
        for index in 1..<series.count {
            let previous = series[index - 1]
            let current = series[index]

            let topUpInflow = max(0, current.toppedUp - previous.toppedUp)
            let grantInflow = max(0, current.granted - previous.granted)
            let spend = previous.total + topUpInflow + grantInflow - current.total

            guard spend > 0 else { continue }

            summary.total += spend
            if calendar.isDate(previous.date, inSameDayAs: now),
               calendar.isDate(current.date, inSameDayAs: now) {
                summary.today += spend
            }
        }
        return summary
    }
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
