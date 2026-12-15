import AppKit
import ExposeKitCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var loginItem: LoginItemController
    let onRefresh: () -> Void
    let onCheckForUpdates: () -> Void

    @State private var accessibilityTrusted = Permissions.isAccessibilityTrusted
    @State private var inputMonitoringGranted = Permissions.isInputMonitoringGranted
    private let guidance = PermissionGuidance.current

    var body: some View {
        Form {
            Section("General") {
                Toggle("Show a close button when hovering a window", isOn: $settings.closeButtonEnabled)
                Toggle("Middle-click closes a window", isOn: $settings.middleClickEnabled)
                Toggle("Arrow keys move between windows", isOn: $settings.arrowNavigationEnabled)
                Toggle("Show app icons under windows when Mission Control does not", isOn: $settings.showAppIcons)
            }

            Section("Hotkeys while Mission Control is open") {
                Toggle("⌘W  Close window", isOn: $settings.closeWindowHotKeyEnabled)
                Toggle("⌥⌘W  Close all windows of the app", isOn: $settings.closeAllWindowsHotKeyEnabled)
                Toggle("⌘H  Hide app", isOn: $settings.hideAppHotKeyEnabled)
                Toggle("⌥⌘H  Hide other apps", isOn: $settings.hideOtherAppsHotKeyEnabled)
                Toggle("⌘Q  Quit app", isOn: $settings.quitAppHotKeyEnabled)
                Toggle("⌘M  Minimize window", isOn: $settings.minimizeWindowHotKeyEnabled)
            }

            Section("Permissions") {
                HStack(spacing: 8) {
                    Image(systemName: accessibilityTrusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(accessibilityTrusted ? .green : .orange)
                    Text(accessibilityTrusted ? "\(guidance.permissionName) granted" : "\(guidance.permissionName) is required")
                    Spacer()
                    Button("Open Settings") {
                        if !guidance.requiresManualAdd {
                            Permissions.requestAccessibility()
                        }
                        Permissions.openAccessibilitySettings()
                    }
                    Button("Check Again") {
                        refreshPermissions()
                        onRefresh()
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(guidance.settingsPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let note = guidance.note {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(Array(guidance.steps.enumerated()), id: \.offset) { index, step in
                        Text("\(index + 1). \(step)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    Image(systemName: inputMonitoringGranted ? "checkmark.circle.fill" : "info.circle.fill")
                        .foregroundStyle(inputMonitoringGranted ? .green : .secondary)
                    Text(inputMonitoringGranted ? "Input Monitoring granted (keyboard shortcuts)" : "Input Monitoring is recommended for keyboard shortcuts")
                    Spacer()
                    Button("Open Settings") {
                        Permissions.requestInputMonitoring()
                        Permissions.openInputMonitoringSettings()
                    }
                }
                Text("ExposeKit reads window positions and titles through the Accessibility API (\(guidance.permissionName) on this macOS version). It does not record your screen or send window data anywhere.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Startup") {
                Toggle("Start at login", isOn: Binding(
                    get: { loginItem.isEnabled },
                    set: { loginItem.setEnabled($0) }
                ))
                if loginItem.requiresApproval {
                    Text("Start at login is waiting for approval in System Settings → General → Login Items.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Button("Open Login Items") {
                        loginItem.openLoginItemsSettings()
                    }
                    .controlSize(.small)
                }
                if let error = loginItem.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Text("On macOS 13 and later this uses SMAppService. If registration fails, add ExposeKit manually in System Settings → General → Login Items.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Text("ExposeKit \(AppInfo.version) (\(AppInfo.build))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Check for Updates…") {
                        onCheckForUpdates()
                    }
                    .controlSize(.small)
                    Link("Source", destination: AppInfo.repositoryURL)
                        .font(.caption)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.vertical, 8)
        .frame(width: 520, height: 680)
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
        accessibilityTrusted = Permissions.isAccessibilityTrusted
        inputMonitoringGranted = Permissions.isInputMonitoringGranted
    }
}
