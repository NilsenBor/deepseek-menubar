import AppKit
import Combine
import SwiftUI

@main
struct DeepSeekBalanceApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = AppState()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item

        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "yensign.circle",
                accessibilityDescription: "DeepSeek Balance"
            )
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(togglePopover(_:))
        }

        popover.behavior = .transient
        popover.animates = true

        let hosting = NSHostingController(
            rootView: MenuBarView().environmentObject(state)
        )
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting

        // Give the popover a usable size even before SwiftUI finishes its first layout.
        hosting.view.layoutSubtreeIfNeeded()
        let initialSize = hosting.view.fittingSize
        if initialSize.width > 0, initialSize.height > 0 {
            popover.contentSize = initialSize
        } else {
            popover.contentSize = NSSize(width: 360, height: 400)
        }

        hosting.publisher(for: \.preferredContentSize)
            .receive(on: RunLoop.main)
            .sink { [weak self] size in
                guard let self, size.width > 0, size.height > 0 else { return }
                self.popover.contentSize = size
            }
            .store(in: &cancellables)

        state.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateTitle()
            }
            .store(in: &cancellables)

        updateTitle()
    }

    private func updateTitle() {
        statusItem?.button?.title = " " + state.menuBarTitle
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(
                relativeTo: button.bounds,
                of: button,
                preferredEdge: .minY
            )
            state.refreshIfNeeded()
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
