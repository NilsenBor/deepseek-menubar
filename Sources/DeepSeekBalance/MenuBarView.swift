import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var state: AppState

    @State private var draftKey = ""
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !state.hasAPIKey {
                        setupSection
                    } else {
                        balanceSection
                        spendSection
                        if let message = state.errorMessage {
                            errorView(message)
                        }
                        metadataSection
                    }

                    if showSettings {
                        Divider()
                        settingsSection
                    }
                }
                .padding(14)
            }
            .frame(maxHeight: 470)

            Divider()
            footer
        }
        .frame(width: 360)
        .onAppear { state.refreshIfNeeded() }
    }

    // MARK: - Шапка

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "yensign.circle.fill")
                .font(.title3)
                .foregroundStyle(.tint)
            Text("DeepSeek Balance")
                .font(.headline)
            Spacer()
            if state.isLoading {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button {
                    Task { await state.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .help("Обновить баланс")
                .disabled(!state.hasAPIKey)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Подключение

    private var setupSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Подключение")
                .font(.headline)
            Text("Вставьте API-ключ DeepSeek. Ключ хранится только в связке ключей macOS (Keychain) и не попадает в код или git.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            SecureField("sk-...", text: $draftKey)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button("Сохранить") {
                    if state.saveAPIKey(draftKey) {
                        draftKey = ""
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Spacer()

                if let url = URL(string: "https://platform.deepseek.com/api_keys") {
                    Link("Получить ключ", destination: url)
                        .font(.caption)
                }
            }

            if let message = state.errorMessage {
                errorView(message)
            }
        }
    }

    // MARK: - Баланс

    @ViewBuilder
    private var balanceSection: some View {
        if let info = state.primaryInfo {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Баланс")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    availabilityBadge
                }

                Text(Money.string(info.total, currency: info.currency))
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .textSelection(.enabled)

                if let usd = state.usdEquivalent(for: info) {
                    Text("≈ \(Money.string(usd, currency: "USD")) по ручному курсу")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 4) {
                    row("Пополнено", Money.string(info.toppedUp, currency: info.currency))
                    row("Подарочные", Money.string(info.granted, currency: info.currency))
                }
                .padding(.top, 4)

                let others = (state.balance?.balanceInfos ?? []).filter {
                    $0.currency != info.currency
                }
                if !others.isEmpty {
                    Divider()
                    ForEach(others) { other in
                        row(
                            "Баланс \(other.currency.uppercased())",
                            Money.string(other.total, currency: other.currency)
                        )
                    }
                }
            }
        } else if state.isLoading {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Загружаем баланс…")
                    .foregroundStyle(.secondary)
            }
        } else if state.errorMessage == nil {
            Text("Данных пока нет.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var availabilityBadge: some View {
        if let available = state.balance?.isAvailable {
            Text(available ? "API доступен" : "API недоступен")
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    (available ? Color.green : Color.orange).opacity(0.15),
                    in: Capsule()
                )
                .foregroundStyle(available ? Color.green : Color.orange)
        }
    }

    // MARK: - Расход

    private var spendSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Списания")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let currency = state.primaryInfo?.currency {
                row("Сегодня", Money.string(state.spend.today, currency: currency))
                row("За всё время", Money.string(state.spend.total, currency: currency))
            }

            Text("Считается по изменениям баланса при обновлениях. Пополнения и подарочные начисления не считаются расходом.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Метаданные

    @ViewBuilder
    private var metadataSection: some View {
        if let date = state.lastUpdated {
            Text("Обновлено: \(date.formatted(date: .omitted, time: .shortened))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Настройки

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Настройки")
                .font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                Text("API-ключ")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if state.hasAPIKey {
                    HStack {
                        Label("Сохранён в Keychain", systemImage: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                        Spacer()
                        Button("Удалить", role: .destructive) {
                            state.removeAPIKey()
                        }
                        .font(.caption)
                    }
                }

                SecureField("Новый ключ (sk-...)", text: $draftKey)
                    .textFieldStyle(.roundedBorder)

                Button("Сохранить ключ") {
                    if state.saveAPIKey(draftKey) {
                        draftKey = ""
                    }
                }
                .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Курс юаня")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Text("1 CNY =")
                    TextField("0.14", text: $state.manualRate)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                    Text("USD")
                }

                Text("Необязательно. Приложение не запрашивает курс из сети — значение задаётся вручную.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack {
                Text("Автообновление")
                Spacer()
                Picker("", selection: $state.refreshSeconds) {
                    Text("5 минут").tag(300)
                    Text("10 минут").tag(600)
                    Text("30 минут").tag(1800)
                    Text("1 час").tag(3600)
                }
                .labelsHidden()
                .frame(width: 120)
            }

            Toggle(
                "Запускать при входе",
                isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                )
            )

        }
    }

    // MARK: - Футер

    private var footer: some View {
        HStack {
            Button(showSettings ? "Скрыть настройки" : "Настройки") {
                withAnimation(.easeInOut(duration: 0.15)) {
                    showSettings.toggle()
                }
            }
            .buttonStyle(.plain)
            .font(.caption)

            Spacer()

            Button("Выйти") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.caption)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: - Вспомогательные элементы

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.callout.monospacedDigit())
        }
    }

    private func errorView(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}
