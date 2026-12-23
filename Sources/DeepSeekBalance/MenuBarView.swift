import AppKit
import DeepSeekBalanceCore
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var state: AppState

    @State private var draftKey = ""
    @State private var showSettings = false
    @FocusState private var keyFieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if !state.hasAPIKey {
                setupSection
                    .padding(14)
            } else {
                balanceSection
                    .padding(14)
            }

            if showSettings, state.hasAPIKey {
                Divider()
                settingsSection
                    .padding(14)
            }

            Divider()
            footer
        }
        .frame(width: 360)
        .onAppear { state.refreshIfNeeded() }
        .task {
            guard !state.hasAPIKey else { return }
            try? await Task.sleep(for: .milliseconds(150))
            keyFieldFocused = true
        }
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
                .focused($keyFieldFocused)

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
            VStack(alignment: .leading, spacing: 4) {
                Text(Money.string(info.total, currency: info.currency))
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .textSelection(.enabled)

                if let usd = state.usdEquivalent(for: info) {
                    Text("≈ \(Money.string(usd, currency: "USD"))")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                if let message = state.errorMessage {
                    errorView(message)
                        .padding(.top, 8)
                }
            }
        } else if state.isLoading {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Loading…")
                    .foregroundStyle(.secondary)
            }
        } else if let message = state.errorMessage {
            errorView(message)
        } else {
            Text("No data yet.")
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

                SecureField("Replace key (sk-...)", text: $draftKey)
                    .textFieldStyle(.roundedBorder)

                Button("Replace key") {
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

                Toggle("Update rate automatically", isOn: $state.autoExchangeRate)

                HStack(spacing: 6) {
                    Text("1 CNY =")
                    TextField("0.14", text: $state.manualRate)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                    Text("USD")
                }

                Text("Manual fallback rate. Automatic updates use open.er-api.com in a separate request without an API key.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if state.autoExchangeRate {
                    if let error = state.exchangeRateError {
                        Text("Auto rate update failed: \(error)")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let updated = state.exchangeRateUpdatedAt {
                        Text("Rate updated: \(updated.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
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
            if state.hasAPIKey {
                Button(showSettings ? "Hide settings" : "Settings") {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showSettings.toggle()
                    }
                }
                .buttonStyle(.plain)
                .font(.caption)
            }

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
