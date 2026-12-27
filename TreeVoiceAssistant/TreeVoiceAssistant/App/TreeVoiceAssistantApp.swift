import AppKit
import SwiftUI

/// アプリのエントリポイント。
@main
struct TreeVoiceAssistantApp: App {
    @State private var updateCheck = UpdateCheckController()
    @State private var toolsUpdate = ToolsUpdateController()
    @State private var settings = SettingsViewModel()
    @State private var navigation = MainNavigation()
    @State private var settingsDialog = SettingsDialogState()
    @State private var convertJobStore = ConvertJobStore()

    init() {
        settings.requestNotificationAuthorization()
        let logsURL = AppPaths().logsURL
        RunLogStore.rotate(directory: logsURL)
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { _ in
            RunLogStore.rotate(directory: logsURL)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(
                navigation: navigation, settingsDialog: settingsDialog, settings: settings,
                updateCheck: updateCheck, toolsUpdate: toolsUpdate, convertJobStore: convertJobStore
            )
            .frame(minWidth: 800, minHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(L10n.string(.menuCheckForUpdates, language: settings.language)) {
                    updateCheck.checkForUpdate(language: settings.language)
                }
                .disabled(!updateCheck.canCheckForUpdates)
                Button(L10n.string(.menuSettings, language: settings.language)) {
                    settingsDialog.open(.basic)
                }
                .keyboardShortcut(",")
                Divider()
            }
        }
    }
}
