import Foundation
import ServiceManagement
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    private enum Keys {
        static let refreshSeconds = "refreshSeconds"
        static let manualRate = "manualRate"
        static let autoExchangeRate = "autoExchangeRate"
        static let cachedRate = "cachedRate"
        static let cachedRateDate = "cachedRateDate"
    }

    @Published private(set) var hasAPIKey = false
    @Published private(set) var balance: BalanceResponse?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var launchAtLogin = false
    @Published private(set) var exchangeRate: Decimal?
    @Published private(set) var exchangeRateUpdatedAt: Date?
    @Published private(set) var exchangeRateError: String?
    @Published private(set) var isUpdatingRate = false

    @Published var manualRate: String {
        didSet { defaults.set(manualRate, forKey: Keys.manualRate) }
    }

    @Published var autoExchangeRate: Bool {
        didSet {
            defaults.set(autoExchangeRate, forKey: Keys.autoExchangeRate)
            if autoExchangeRate {
                Task { await refreshExchangeRate() }
            } else {
                exchangeRateError = nil
            }
        }
    }

    @Published var refreshSeconds: Int {
        didSet {
            defaults.set(refreshSeconds, forKey: Keys.refreshSeconds)
            scheduleAutoRefresh()
        }
    }

    private let defaults = UserDefaults.standard
    private let client = DeepSeekClient()
    private let rateClient = ExchangeRateClient()
    private var apiKey: String?
    private var refreshTask: Task<Void, Never>?

    init() {
        let storedInterval = defaults.integer(forKey: Keys.refreshSeconds)
        refreshSeconds = storedInterval > 0 ? storedInterval : 600
        manualRate = defaults.string(forKey: Keys.manualRate) ?? ""
        autoExchangeRate = defaults.object(forKey: Keys.autoExchangeRate) as? Bool ?? true
        launchAtLogin = SMAppService.mainApp.status == .enabled

        // The app now keeps one key. Older versions could store several; keep the first one.
        let entries = KeychainStore.loadEntries()
        if let first = entries.first {
            apiKey = first.apiKey
            hasAPIKey = true
            if entries.count > 1 {
                try? KeychainStore.saveEntries([first])
            }
        }

        if let cached = defaults.string(forKey: Keys.cachedRate),
           let value = Decimal(string: cached, locale: Locale(identifier: "en_US_POSIX")),
           value > 0 {
            exchangeRate = value
            let timestamp = defaults.double(forKey: Keys.cachedRateDate)
            exchangeRateUpdatedAt = timestamp > 0
                ? Date(timeIntervalSince1970: timestamp)
                : nil
        }

        if hasAPIKey {
            Task { await refresh() }
            scheduleAutoRefresh()
        }
    }

    // MARK: - Derived values

    var primaryInfo: BalanceInfo? {
        guard let infos = balance?.balanceInfos, !infos.isEmpty else { return nil }
        return infos.first { $0.currency.uppercased() == "CNY" } ?? infos.first
    }

    var primaryCurrency: String? {
        primaryInfo?.currency
    }

    private var parsedRate: Decimal? {
        let normalized = manualRate
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Decimal(
            string: normalized,
            locale: Locale(identifier: "en_US_POSIX")
        ), value > 0 else {
            return nil
        }
        return value
    }

    /// Rate used for the USD equivalent: automatic when available, manual otherwise.
    var conversionRate: Decimal? {
        if autoExchangeRate, let exchangeRate {
            return exchangeRate
        }
        return parsedRate
    }

    var conversionRateIsAutomatic: Bool {
        autoExchangeRate && exchangeRate != nil
    }

    /// USD equivalent using the active rate. A USD balance needs no conversion.
    func usdEquivalent(for info: BalanceInfo) -> Decimal? {
        guard info.currency.uppercased() == "CNY", let rate = conversionRate else {
            return nil
        }
        return info.total * rate
    }

    var menuBarTitle: String {
        guard let primary = primaryInfo else {
            return hasAPIKey && isLoading ? "…" : "DeepSeek"
        }
        return Money.string(primary.total, currency: primary.currency)
    }

    // MARK: - Loading

    func refreshIfNeeded() {
        guard hasAPIKey, !isLoading else { return }
        if let lastUpdated,
           Date().timeIntervalSince(lastUpdated) < TimeInterval(max(60, refreshSeconds)) {
            return
        }
        Task { await refresh() }
    }

    func refresh() async {
        guard !isLoading else { return }
        guard let key = apiKey, !key.isEmpty else {
            hasAPIKey = false
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let response = try await client.fetchBalance(apiKey: key)
            guard apiKey == key else { return }

            balance = response
            lastUpdated = Date()
            errorMessage = nil

            if autoExchangeRate {
                Task { await refreshExchangeRate() }
            }
        } catch {
            guard apiKey == key else { return }
            errorMessage = Self.message(for: error)
        }
    }

    func refreshExchangeRate() async {
        guard autoExchangeRate, !isUpdatingRate else { return }

        let hasCNY = balance?.balanceInfos.contains {
            $0.currency.uppercased() == "CNY"
        } ?? false
        guard hasCNY else { return }

        isUpdatingRate = true
        defer { isUpdatingRate = false }

        do {
            let result = try await rateClient.fetchUSDPerCNY()
            let updatedAt = result.updatedAt ?? Date()
            exchangeRate = result.rate
            exchangeRateUpdatedAt = updatedAt
            exchangeRateError = nil

            defaults.set(result.rate.description, forKey: Keys.cachedRate)
            defaults.set(updatedAt.timeIntervalSince1970, forKey: Keys.cachedRateDate)
        } catch {
            exchangeRateError = Self.rateMessage(for: error)
        }
    }

    private func scheduleAutoRefresh() {
        refreshTask?.cancel()
        guard hasAPIKey else { return }

        let seconds = max(60, refreshSeconds)
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { break }
                await self?.refresh()
            }
        }
    }

    // MARK: - API key

    @discardableResult
    func saveAPIKey(_ raw: String) -> Bool {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            errorMessage = "Enter an API key."
            return false
        }

        let entry = APIKeyEntry(id: UUID(), label: "DeepSeek", apiKey: key)
        do {
            try KeychainStore.saveEntries([entry])
            apiKey = key
            hasAPIKey = true
            balance = nil
            lastUpdated = nil
            errorMessage = nil
            scheduleAutoRefresh()

            Task {
                while isLoading {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                await refresh()
            }
            return true
        } catch {
            errorMessage = "Could not save the key to Keychain: \(error.localizedDescription)"
            return false
        }
    }

    func removeAPIKey() {
        try? KeychainStore.saveEntries([])
        apiKey = nil
        hasAPIKey = false
        balance = nil
        lastUpdated = nil
        errorMessage = nil
        refreshTask?.cancel()
        refreshTask = nil
    }

    // MARK: - Launch at login

    func setLaunchAtLogin(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = "Could not change launch at login: \(error.localizedDescription)"
        }

        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled
        if enabled, status == .requiresApproval {
            errorMessage = "Allow launch at login in System Settings → General → Login Items."
        }
    }

    // MARK: - Errors

    private static func message(for error: Error) -> String {
        if let apiError = error as? DeepSeekClient.APIError {
            return apiError.errorDescription ?? "Request failed."
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                return "No internet connection."
            case .timedOut:
                return "The DeepSeek server did not respond in time."
            case .cannotFindHost, .dnsLookupFailed:
                return "Could not resolve api.deepseek.com."
            default:
                return "Network error: \(urlError.localizedDescription)"
            }
        }
        return error.localizedDescription
    }

    private static func rateMessage(for error: Error) -> String {
        if let rateError = error as? ExchangeRateError {
            return rateError.errorDescription ?? "Exchange rate request failed."
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                return "No internet connection."
            case .timedOut:
                return "The exchange rate server did not respond in time."
            case .cannotFindHost, .dnsLookupFailed:
                return "Could not reach open.er-api.com."
            default:
                return "Exchange rate network error: \(urlError.localizedDescription)"
            }
        }
        return error.localizedDescription
    }
}
