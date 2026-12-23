import Foundation
import Testing
@testable import DeepSeekBalance

@Suite("SpendCalculator")
struct SpendCalculatorTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 1, day: day, hour: hour))!
    }

    private func point(
        _ day: Int,
        total: Decimal,
        toppedUp: Decimal = 100,
        granted: Decimal = 0,
        hour: Int = 12
    ) -> BalancePoint {
        BalancePoint(
            date: date(day, hour),
            currency: "CNY",
            total: total,
            toppedUp: toppedUp,
            granted: granted
        )
    }

    @Test("Без точек истории расход нулевой")
    func noPointsIsZero() {
        let summary = SpendCalculator.summary(
            points: [],
            currency: "CNY",
            now: date(1, 18),
            calendar: calendar
        )
        #expect(summary == .zero)
    }

    @Test("Одна точка истории даёт нулевой расход")
    func singlePointIsZero() {
        let summary = SpendCalculator.summary(
            points: [point(1, total: 100)],
            currency: "CNY",
            now: date(1, 18),
            calendar: calendar
        )
        #expect(summary == .zero)
    }

    @Test("Обычное уменьшение баланса считается расходом")
    func simpleDrop() {
        let summary = SpendCalculator.summary(
            points: [point(1, total: 100), point(1, total: 90, hour: 18)],
            currency: "CNY",
            now: date(1, 19),
            calendar: calendar
        )
        #expect(summary == SpendSummary(today: 10, total: 10))
    }

    @Test("Пополнение не считается расходом")
    func topUpIsNotSpend() {
        // +50 к пополнению, но баланс вырос только до 140 => 10 всё-таки потрачено.
        let summary = SpendCalculator.summary(
            points: [
                point(1, total: 100, toppedUp: 100),
                point(1, total: 140, toppedUp: 150, hour: 13),
                point(1, total: 120, toppedUp: 150, hour: 14)
            ],
            currency: "CNY",
            now: date(1, 19),
            calendar: calendar
        )
        #expect(summary == SpendSummary(today: 30, total: 30))
    }

    @Test("Подарочные средства не считаются расходом")
    func grantInflowIsNotSpend() {
        let summary = SpendCalculator.summary(
            points: [
                point(1, total: 10, toppedUp: 10, granted: 0),
                point(1, total: 60, toppedUp: 10, granted: 50, hour: 13),
                point(1, total: 55, toppedUp: 10, granted: 50, hour: 14)
            ],
            currency: "CNY",
            now: date(1, 19),
            calendar: calendar
        )
        #expect(summary == SpendSummary(today: 5, total: 5))
    }

    @Test("Рост баланса не даёт отрицательный расход")
    func balanceIncreaseIsNotNegativeSpend() {
        let summary = SpendCalculator.summary(
            points: [point(1, total: 100), point(1, total: 150, hour: 18)],
            currency: "CNY",
            now: date(1, 19),
            calendar: calendar
        )
        #expect(summary == .zero)
    }

    @Test("Счётчик «сегодня» сбрасывается на границе дня")
    func todayResetsAtDayBoundary() {
        let summary = SpendCalculator.summary(
            points: [
                point(1, total: 100, hour: 10),
                point(1, total: 90, hour: 22),
                point(2, total: 89, hour: 9),
                point(2, total: 80, hour: 18)
            ],
            currency: "CNY",
            now: date(2, 20),
            calendar: calendar
        )
        // 1-го потрачено 10, за ночь — 1, 2-го — 9.
        #expect(summary == SpendSummary(today: 9, total: 20))
    }

    @Test("Другая валюта не влияет на расчёт")
    func otherCurrenciesAreIgnored() {
        let points = [
            point(1, total: 100),
            BalancePoint(
                date: date(1, 18),
                currency: "USD",
                total: 5,
                toppedUp: 5,
                granted: 0
            )
        ]
        let summary = SpendCalculator.summary(
            points: points,
            currency: "CNY",
            now: date(1, 19),
            calendar: calendar
        )
        #expect(summary == .zero)
    }
}
