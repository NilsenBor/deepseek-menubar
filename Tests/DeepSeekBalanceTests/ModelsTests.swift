import XCTest
@testable import DeepSeekBalanceCore

final class ModelsTests: XCTestCase {
    func testMoneyFormatting() throws {
        let cny = try XCTUnwrap(Decimal(string: "1234.5"))
        let usd = try XCTUnwrap(Decimal(string: "16.39"))

        XCTAssertEqual(Money.string(cny, currency: "CNY"), "¥1 234.50")
        XCTAssertEqual(Money.string(usd, currency: "USD"), "$16.39")
    }

    func testBalanceResponseDecoding() throws {
        let json = Data(
            #"{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"110.00","granted_balance":"10.00","topped_up_balance":"100.00"}]}"#.utf8
        )
        let response = try JSONDecoder().decode(BalanceResponse.self, from: json)

        XCTAssertTrue(response.isAvailable)
        XCTAssertEqual(response.balanceInfos.count, 1)

        let info = try XCTUnwrap(response.balanceInfos.first)
        XCTAssertEqual(info.currency, "CNY")
        XCTAssertEqual(info.total, try XCTUnwrap(Decimal(string: "110.00")))
        XCTAssertEqual(info.granted, try XCTUnwrap(Decimal(string: "10.00")))
        XCTAssertEqual(info.toppedUp, try XCTUnwrap(Decimal(string: "100.00")))
    }
}
