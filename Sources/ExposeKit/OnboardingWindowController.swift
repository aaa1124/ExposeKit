import AppKit
import ExposeKitCore
import SwiftUI

private struct OnboardingView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var loginItem: LoginItemController
    let onDone: () -> Void

    @State private var trusted = Permissions.isAccessibilityTrusted
    @State private var inputMonitoringGranted = Permissions.isInputMonitoringGranted
    private let guidance = PermissionGuidance.current

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: "rectangle.3.group")
                    .font(.system(size: 38, weight: .regular))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to ExposeKit")
                        .font(.title2.weight(.semibold))
                    Text("Window controls for Mission Control.")
                        .foregroundStyle(.secondary)
                }
            }

            Text("ExposeKit adds a close button, window actions, and keyboard navigation to Mission Control. It needs \(guidance.permissionName) access to read window positions and press the real window buttons.")
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(trusted ? .green : .orange)
                    Text(trusted ? "\(guidance.permissionName) access granted" : "\(guidance.permissionName) access required")
                        .font(.headline)
                }
                Text(guidance.settingsPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let note = guidance.note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(guidance.steps.enumerated()), id: \.offset) { index, step in
                        Text("\(index + 1). \(step)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack {
                    Button(guidance.openButtonTitle) {
                        if !guidance.requiresManualAdd {
                            Permissions.requestAccessibility()
                        }
                        Permissions.openAccessibilitySettings()
                    }
                    Button("Check Again") {
                        refreshPermissions()
                    }
                }

                Divider()

                HStack(spacing: 8) {
                    Image(systemName: inputMonitoringGranted ? "checkmark.circle.fill" : "info.circle.fill")
                        .foregroundStyle(inputMonitoringGranted ? .green : .secondary)
                    Text("Input Monitoring is recommended for keyboard shortcuts")
                        .font(.caption)
                    Spacer()
                    Button("Open") {
                        Permissions.requestInputMonitoring()
                        Permissions.openInputMonitoringSettings()
                    }
                    .controlSize(.small)
                }
            }
            .padding(14)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))

            Toggle("Start ExposeKit at login", isOn: Binding(
                get: { loginItem.isEnabled },
                set: { loginItem.setEnabled($0) }
            ))

            if loginItem.requiresApproval {
                HStack(spacing: 8) {
                    Text("Start at login is waiting for approval in System Settings → General → Login Items.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Spacer()
                    Button("Open Login Items") {
                        loginItem.openLoginItemsSettings()
                    }
                    .controlSize(.small)
                }
            }

            if let error = loginItem.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Spacer()

            HStack {
                Text("No screen recording. No analytics. No network access for window data.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Continue") {
                    finish()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!trusted)
            }
        }
        .padding(24)
        .frame(width: 560, height: 660)
        .onAppear {
            refreshPermissions()
            loginItem.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
            loginItem.refresh()
        }
    }

    private func refreshPermissions() {
        trusted = Permissions.isAccessibilityTrusted
        inputMonitoringGranted = Permissions.isInputMonitoringGranted
    }

    private func finish() {
        guard trusted else {
            return
        }
        settings.hasCompletedOnboarding = true
        onDone()
    }
}

@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var onDone: (() -> Void)?

    func show(settings: SettingsStore, loginItem: LoginItemController, onDone: @escaping () -> Void) {
        self.onDone = onDone
        let view = OnboardingView(
            settings: settings,
            loginItem: loginItem,
            onDone: { [weak self] in
                self?.close()
            }
        )
        let controller = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: controller)
        window.title = "Welcome to ExposeKit"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        AppActivation.bringToFront()
        self.window = window
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        let callback = onDone
        onDone = nil
        callback?()
    }
}
