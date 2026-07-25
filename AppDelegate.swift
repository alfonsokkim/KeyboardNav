//
//  AppDelegate.swift
//  KeyboardNav
//
//  Created by Alfonso Kim on 30/11/2025.
//


import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {

    var controller: MouseNavController!
    var statusItem: NSStatusItem!
    var modeMenuItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu bar only — no Dock icon, no app switcher entry
        NSApp.setActivationPolicy(.accessory)

        setupMenuBar()

        controller = MouseNavController()
        controller.onModeChange = { [weak self] text in
            self?.showMode(text)
        }
        controller.start()
    }

    func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "⌨️"

        let menu = NSMenu()
        modeMenuItem = NSMenuItem(title: "Mode: Typing", action: nil, keyEquivalent: "")
        modeMenuItem.isEnabled = false
        menu.addItem(modeMenuItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit KeyboardNav", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func showMode(_ text: String) {
        switch text {
        case "GRID NAV MODE": statusItem.button?.title = "🟩"
        case "MANUAL MODE":   statusItem.button?.title = "🕹️"
        default:              statusItem.button?.title = "⌨️"
        }
        modeMenuItem.title = "Mode: \(text.capitalized)"
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }
}
