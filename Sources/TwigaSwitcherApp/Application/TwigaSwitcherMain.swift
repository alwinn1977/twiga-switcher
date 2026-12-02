import AppKit
import TwigaSwitcherCore
import SwiftUI

@main
struct TwigaSwitcherMain: App {
    @StateObject private var controller = AppController(presentDialogs: true)

    var body: some Scene {
        MenuBarExtra {
            TwigaSwitcherMenu(controller: controller)
                .environment(\.locale, controller.displayLanguage.locale)
        } label: {
            Image(nsImage: MenuBarIcon.image(for: controller.state))
                .accessibilityLabel(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Twiga Switcher")
                .accessibilityValue(controller.statusTitle)
        }
        Window(InterfaceText.dictionaries.localized(controller.displayLanguage), id: "dictionaries") {
            DictionaryManagerView(controller: controller)
                .environment(\.locale, controller.displayLanguage.locale)
        }
        Window(InterfaceText.rules.localized(controller.displayLanguage), id: "rules") {
            RulesManagerView(controller: controller)
                .environment(\.locale, controller.displayLanguage.locale)
        }
        Window(InterfaceText.settings.localized(controller.displayLanguage), id: "settings") {
            ShortcutSettingsView(controller: controller)
                .environment(\.locale, controller.displayLanguage.locale)
        }
        Window(InterfaceText.about.localized(controller.displayLanguage), id: "about") {
            AboutView(controller: controller)
                .environment(\.locale, controller.displayLanguage.locale)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }
}

private struct TwigaSwitcherMenu: View {
    @ObservedObject var controller: AppController
    @Environment(\.openWindow) private var openWindow
    private var language: DisplayLanguage { controller.displayLanguage }

    var body: some View {
        if let label = controller.experimentalBuildLabel {
            Text(label)
        }
        Text(controller.statusTitle)
        Toggle(InterfaceText.enableSwitching.localized(language), isOn: Binding(
            get: { controller.isEnabled },
            set: { controller.setEnabled($0) }
        ))
        Picker(InterfaceText.switchingMode.localized(language), selection: Binding(
            get: { controller.correctionMode },
            set: { controller.setCorrectionMode($0) }
        )) {
            ForEach(CorrectionMode.allCases, id: \.self) { mode in
                Text(mode.title(in: language)).tag(mode)
            }
        }
        .pickerStyle(.inline)
        if controller.state == .permissionsRequired {
            Button(InterfaceText.setupPermissions.localized(language)) { showWindow(id: "settings") }
        }
        if case .error = controller.state {
            Button(InterfaceText.restartMonitor.localized(language)) { controller.restartMonitor() }
        }
        Divider()
        Button(InterfaceText.dictionariesMenu.localized(language)) { showWindow(id: "dictionaries") }
        Button(InterfaceText.rulesMenu.localized(language)) { showWindow(id: "rules") }
        Button(InterfaceText.settingsMenu.localized(language)) { showWindow(id: "settings") }
        Divider()
        Button(InterfaceText.about.localized(language)) { showWindow(id: "about") }
        Button(InterfaceText.quit.localized(language)) { NSApplication.shared.terminate(nil) }
    }

    private func showWindow(id: String) {
        // Opening a MenuBarExtra does not activate this accessory application.
        NSApplication.shared.activate()
        openWindow(id: id)
        // Wait for the menu to dismiss and SwiftUI to create/order the scene.
        DispatchQueue.main.async {
            guard let window = NSApplication.shared.windows.first(where: {
                $0.identifier?.rawValue == id
            }) else { return }
            if window.isMiniaturized { window.deminiaturize(nil) }
            if id == "about" { window.center() }
            NSApplication.shared.activate()
            window.makeKeyAndOrderFront(nil)
        }
    }
}
