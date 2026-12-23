import XCTest
@testable import DeepSeekBalanceCore

final class ClientTests: XCTestCase {
    private var session: URLSession!

    override func setUp() {
        super.setUp()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        session = URLSession(configuration: configuration)
    }

    override func tearDown() {
        MockURLProtocol.handler = nil
        session = nil
        super.tearDown()
    }

    func testDeepSeekAndExchangeRateClients() async throws {
        let deepSeek = DeepSeekClient(session: session)

        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.url?.absoluteString, "https://api.deepseek.com/user/balance")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
            return (Self.response(for: request, status: 200), Self.balanceJSON)
        }

        let balance = try await deepSeek.fetchBalance(apiKey: "test-key")
        XCTAssertTrue(balance.isAvailable)
        XCTAssertEqual(balance.balanceInfos.first?.currency, "CNY")
        XCTAssertEqual(balance.balanceInfos.first?.total, Decimal(110))

        MockURLProtocol.handler = { request in
            (Self.response(for: request, status: 401), Self.errorJSON)
        }

        do {
            _ = try await deepSeek.fetchBalance(apiKey: "bad")
            XCTFail("Expected an unauthorized error")
        } catch let error as DeepSeekClient.APIError {
            XCTAssertEqual(error, .unauthorized)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let exchange = ExchangeRateClient(session: session)

        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.url?.absoluteString, "https://open.er-api.com/v6/latest/CNY")
            return (Self.response(for: request, status: 200), Self.rateJSON)
        }

        let rate = try await exchange.fetchUSDPerCNY()
        XCTAssertEqual(rate.rate, try XCTUnwrap(Decimal(string: "0.148978")))
        let updatedAt = try XCTUnwrap(rate.updatedAt)
        XCTAssertEqual(updatedAt.timeIntervalSince1970, 1797984151)

        MockURLProtocol.handler = { request in
            (Self.response(for: request, status: 200), Self.missingRateJSON)
        }

        do {
            _ = try await exchange.fetchUSDPerCNY()
            XCTFail("Expected a missing rate error")
        } catch let error as ExchangeRateError {
            XCTAssertEqual(error, .missingRate)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    private static func response(for request: URLRequest, status: Int) -> HTTPURLResponse {
        HTTPURLResponse(
            url: request.url!,
            statusCode: status,
            httpVersion: nil,
            headerFields: nil
        )!
    }

    private static let balanceJSON = Data(
        #"{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"110.00","granted_balance":"10.00","topped_up_balance":"100.00"}]}"#.utf8
    )
    private static let errorJSON = Data(
        #"{"error":{"message":"Authentication Fails","type":"authentication_error"}}"#.utf8
    )
    private static let rateJSON = Data(
        #"{"result":"success","time_last_update_unix":1797984151,"rates":{"USD":0.148978}}"#.utf8
    )
    private static let missingRateJSON = Data(
        #"{"result":"success","rates":{"CNY":1}}"#.utf8
    )
}
