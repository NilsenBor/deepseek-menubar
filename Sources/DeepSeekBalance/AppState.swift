import Foundation
import ServiceManagement
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    private enum Keys {
        static let refreshSeconds = "refreshSeconds"
        static let manualRate = "manualRate"
    }

    @Published private(set) var balance: BalanceResponse?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var spend: SpendSummary = .zero
    @Published private(set) var hasAPIKey = false
    @Published private(set) var launchAtLogin = false

    @Published var manualRate: String {
        didSet { defaults.set(manualRate, forKey: Keys.manualRate) }
    }

    @Published var refreshSeconds: Int {
        didSet {
            defaults.set(refreshSeconds, forKey: Keys.refreshSeconds)
            scheduleAutoRefresh()
        }
    }

    private let defaults = UserDefaults.standard
    private let history = BalanceHistory()
    private let client = DeepSeekClient()
    private var refreshTask: Task<Void, Never>?

    init() {
        let storedInterval = defaults.integer(forKey: Keys.refreshSeconds)
        refreshSeconds = storedInterval > 0 ? storedInterval : 600
        manualRate = defaults.string(forKey: Keys.manualRate) ?? ""
        hasAPIKey = KeychainStore.hasKey
        launchAtLogin = SMAppService.mainApp.status == .enabled

        recomputeSpend()

        if hasAPIKey {
            Task { await refresh() }
            scheduleAutoRefresh()
        }
    }

    // MARK: - Производные значения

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

    /// Перевод в USD по ручному курсу. Для USD-баланса перевод не нужен.
    func usdEquivalent(for info: BalanceInfo) -> Decimal? {
        guard info.currency.uppercased() == "CNY", let rate = parsedRate else {
            return nil
        }
        return info.total * rate
    }

    var menuBarTitle: String {
        guard hasAPIKey else { return "DeepSeek" }
        guard let primary = primaryInfo else {
            return isLoading ? "…" : "DeepSeek"
        }

        return Money.string(primary.total, currency: primary.currency)
    }

    // MARK: - Загрузка

    func refreshIfNeeded() {
        guard hasAPIKey, !isLoading else { return }
        if let lastUpdated {
            if Date().timeIntervalSince(lastUpdated) < TimeInterval(max(60, refreshSeconds)) {
                return
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        guard !isLoading else { return }

        guard let key = KeychainStore.load(), !key.isEmpty else {
            hasAPIKey = false
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let response = try await client.fetchBalance(apiKey: key)
            balance = response
            lastUpdated = Date()
            errorMessage = nil

            let now = Date()
            for info in response.balanceInfos {
                history.append(
                    BalancePoint(
                        date: now,
                        currency: info.currency,
                        total: info.total,
                        toppedUp: info.toppedUp,
                        granted: info.granted
                    )
                )
            }
            history.trim(now: now)
            history.save()
            recomputeSpend()
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    private func recomputeSpend() {
        guard let currency = primaryCurrency else {
            spend = .zero
            return
        }
        spend = SpendCalculator.summary(
            points: history.points,
            currency: currency,
            now: Date(),
            calendar: .current
        )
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

    // MARK: - Ключ

    @discardableResult
    func saveAPIKey(_ raw: String) -> Bool {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            errorMessage = "Введите API-ключ."
            return false
        }

        do {
            let existingKey = KeychainStore.load()
            if existingKey != key {
                // Новый ключ может относиться к другому аккаунту — начинаем историю заново.
                history.clear()
                spend = .zero
            }
            try KeychainStore.save(key)
            hasAPIKey = true
            errorMessage = nil
            Task { await refresh() }
            scheduleAutoRefresh()
            return true
        } catch {
            errorMessage = "Не удалось сохранить ключ в Keychain: \(error.localizedDescription)"
            return false
        }
    }

    func removeAPIKey() {
        KeychainStore.delete()
        history.clear()
        hasAPIKey = false
        balance = nil
        lastUpdated = nil
        spend = .zero
        errorMessage = nil
        refreshTask?.cancel()
        refreshTask = nil
    }

    // MARK: - Автозапуск

    func setLaunchAtLogin(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = "Не удалось изменить автозапуск: \(error.localizedDescription)"
        }

        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled
        if enabled, status == .requiresApproval {
            errorMessage = "Разрешите автозапуск в «Системные настройки → Основные → Элементы входа»."
        }
    }

    // MARK: - Ошибки

    private static func message(for error: Error) -> String {
        if let apiError = error as? DeepSeekClient.APIError {
            return apiError.errorDescription ?? "Ошибка запроса."
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                return "Нет подключения к интернету."
            case .timedOut:
                return "Сервер DeepSeek не ответил вовремя."
            case .cannotFindHost, .dnsLookupFailed:
                return "Не удалось найти api.deepseek.com."
            default:
                return "Сетевая ошибка: \(urlError.localizedDescription)"
            }
        }
        return error.localizedDescription
    }
}
