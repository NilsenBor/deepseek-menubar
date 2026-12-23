import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var state: AppState

    @State private var draftKey = ""
    @State private var showSettings = false
    @State private var contentHeight: CGFloat = 320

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
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: ContentHeightKey.self,
                            value: proxy.size.height
                        )
                    }
                )
            }
            .frame(height: min(max(contentHeight, 1), 470))
            .onPreferenceChange(ContentHeightKey.self) { height in
                contentHeight = height
            }

            Divider()
            footer
        }
        .frame(width: 360)
        .onAppear { state.refreshIfNeeded() }
    }

    // MARK: - Header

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
                .help("Refresh balance")
                .disabled(!state.hasAPIKey)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Setup

    private var setupSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Connect")
                .font(.headline)
            Text("Paste your DeepSeek API key. It is stored only in the macOS Keychain and never in code or git.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            SecureField("sk-...", text: $draftKey)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button("Save") {
                    if state.saveAPIKey(draftKey) {
                        draftKey = ""
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Spacer()

                if let url = URL(string: "https://platform.deepseek.com/api_keys") {
                    Link("Get a key", destination: url)
                        .font(.caption)
                }
            }

            if let message = state.errorMessage {
                errorView(message)
            }
        }
    }

    // MARK: - Balance

    @ViewBuilder
    private var balanceSection: some View {
        if let info = state.primaryInfo {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Balance")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    availabilityBadge
                }

                Text(Money.string(info.total, currency: info.currency))
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .textSelection(.enabled)

                if let usd = state.usdEquivalent(for: info) {
                    Text("≈ \(Money.string(usd, currency: "USD")) at the manual rate")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 4) {
                    row("Topped up", Money.string(info.toppedUp, currency: info.currency))
                    row("Granted", Money.string(info.granted, currency: info.currency))
                }
                .padding(.top, 4)

                let others = (state.balance?.balanceInfos ?? []).filter {
                    $0.currency != info.currency
                }
                if !others.isEmpty {
                    Divider()
                    ForEach(others) { other in
                        row(
                            "\(other.currency.uppercased()) balance",
                            Money.string(other.total, currency: other.currency)
                        )
                    }
                }
            }
        } else if state.isLoading {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Loading balance…")
                    .foregroundStyle(.secondary)
            }
        } else if state.errorMessage == nil {
            Text("No data yet.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var availabilityBadge: some View {
        if let available = state.balance?.isAvailable {
            Text(available ? "API available" : "API unavailable")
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

    // MARK: - Spend

    private var spendSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Spend")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let currency = state.primaryInfo?.currency {
                row("Today", Money.string(state.spend.today, currency: currency))
                row("All time", Money.string(state.spend.total, currency: currency))
            }

            Text("Estimated from balance changes on refresh. Top-ups and granted funds are not counted as spend.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Metadata

    @ViewBuilder
    private var metadataSection: some View {
        if let date = state.lastUpdated {
            Text("Updated: \(date.formatted(date: .omitted, time: .shortened))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Settings")
                .font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                Text("API key")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if state.hasAPIKey {
                    HStack {
                        Label("Saved in Keychain", systemImage: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                        Spacer()
                        Button("Remove", role: .destructive) {
                            state.removeAPIKey()
                        }
                        .font(.caption)
                    }
                }

                SecureField("New key (sk-...)", text: $draftKey)
                    .textFieldStyle(.roundedBorder)

                Button("Save key") {
                    if state.saveAPIKey(draftKey) {
                        draftKey = ""
                    }
                }
                .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("CNY rate")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Text("1 CNY =")
                    TextField("0.14", text: $state.manualRate)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                    Text("USD")
                }

                Text("Optional. The app does not fetch the rate from the network; set it manually.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack {
                Text("Auto-refresh")
                Spacer()
                Picker("", selection: $state.refreshSeconds) {
                    Text("5 minutes").tag(300)
                    Text("10 minutes").tag(600)
                    Text("30 minutes").tag(1800)
                    Text("1 hour").tag(3600)
                }
                .labelsHidden()
                .frame(width: 120)
            }

            Toggle(
                "Launch at login",
                isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                )
            )

        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Button(showSettings ? "Hide settings" : "Settings") {
                withAnimation(.easeInOut(duration: 0.15)) {
                    showSettings.toggle()
                }
            }
            .buttonStyle(.plain)
            .font(.caption)

            Spacer()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.caption)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: - Helpers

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

private struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
