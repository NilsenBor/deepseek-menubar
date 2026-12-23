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

    @Test("No history points means zero spend")
    func noPointsIsZero() {
        let summary = SpendCalculator.summary(
            points: [],
            currency: "CNY",
            now: date(1, 18),
            calendar: calendar
        )
        #expect(summary == .zero)
    }

    @Test("A single history point means zero spend")
    func singlePointIsZero() {
        let summary = SpendCalculator.summary(
            points: [point(1, total: 100)],
            currency: "CNY",
            now: date(1, 18),
            calendar: calendar
        )
        #expect(summary == .zero)
    }

    @Test("A regular balance drop counts as spend")
    func simpleDrop() {
        let summary = SpendCalculator.summary(
            points: [point(1, total: 100), point(1, total: 90, hour: 18)],
            currency: "CNY",
            now: date(1, 19),
            calendar: calendar
        )
        #expect(summary == SpendSummary(today: 10, total: 10))
    }

    @Test("A top-up is not counted as spend")
    func topUpIsNotSpend() {
        // +50 topped up, but the balance only rose to 140, so 10 was still spent.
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

    @Test("Granted funds are not counted as spend")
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

    @Test("A balance increase does not produce negative spend")
    func balanceIncreaseIsNotNegativeSpend() {
        let summary = SpendCalculator.summary(
            points: [point(1, total: 100), point(1, total: 150, hour: 18)],
            currency: "CNY",
            now: date(1, 19),
            calendar: calendar
        )
        #expect(summary == .zero)
    }

    @Test("The \"today\" counter resets at the day boundary")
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
        // 10 spent on day 1, 1 overnight, 9 on day 2.
        #expect(summary == SpendSummary(today: 9, total: 20))
    }

    @Test("Another currency does not affect the calculation")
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
