import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

private let hotKeySignature: OSType = OSType(0x4E414C4E) // "NALN"

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    nonisolated(unsafe) static weak var shared: AppDelegate?

    let settings = SettingsStore()
    private(set) var store: NoteStore!
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var settingsWindow: NSWindow?
    private var hotKeyRef: EventHotKeyRef?
    private var observation: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        NSApp.setActivationPolicy(.accessory)

        store = NoteStore(settings: settings)
        setupStatusItem()
        registerHotKey()
    }

    // MARK: - Status item & popover

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "NoteAlong")
            button.target = self
            button.action = #selector(togglePopover)
        }
        statusItem = item

        let content = MenuContentView()
            .environmentObject(store)
            .environmentObject(settings)
        let host = NSHostingController(rootView: content)

        let popover = NSPopover()
        popover.contentSize = NSSize(width: 400, height: 520)
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
        self.popover = popover
    }

    @objc func togglePopover() {
        guard let button = statusItem?.button, let popover else { return }
        if popover.isShown {
            closePopover()
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    func closePopover() {
        popover?.performClose(nil)
    }

    // MARK: - Settings window

    func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView()
                .environmentObject(settings)
                .environmentObject(store)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "NoteAlong Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.setContentSize(NSSize(width: 460, height: 560))
            window.center()
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: - Global hotkey (⌘⇧R)

    private func registerHotKey() {
        var handlerRef: EventHandlerRef?
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr,
                  hotKeyID.signature == hotKeySignature,
                  let shared = AppDelegate.shared
            else { return noErr }
            Task { @MainActor in
                shared.toggleRecording()
            }
            return noErr
        }, 1, &eventType, nil, &handlerRef)

        let hotKeyID = EventHotKeyID(signature: hotKeySignature, id: 1)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_R),
            UInt32(cmdKey | shiftKey),
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &hotKeyRef
        )
    }

    private func toggleRecording() {
        switch store.phase {
        case .idle:
            store.startRecording()
        case .recording:
            store.pauseRecording()
        case .paused:
            store.resumeRecording()
        default:
            break
        }
    }
}
