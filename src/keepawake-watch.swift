import CoreWLAN
import Foundation
import IOKit

final class Watcher: NSObject, CWEventDelegate {
    private let statePath: String
    private let wifiClient = CWWiFiClient.shared()
    private var rootDomain: io_service_t = 0
    private var notificationPort: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private var wasLidClosed = false
    private var enabledLowPowerMode = false

    init(statePath: String) {
        self.statePath = statePath
        super.init()
    }

    func start() throws {
        guard let matching = IOServiceMatching("IOPMrootDomain") else {
            throw WatcherError.lidStateUnavailable
        }
        rootDomain = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard rootDomain != 0 else { throw WatcherError.lidStateUnavailable }

        guard let initialState = lidClosed() else { throw WatcherError.lidStateUnavailable }
        wasLidClosed = initialState
        updatePowerState(lidClosed: initialState)

        guard let port = IONotificationPortCreate(kIOMainPortDefault) else {
            throw WatcherError.notificationUnavailable
        }
        notificationPort = port
        IONotificationPortSetDispatchQueue(port, DispatchQueue.main)

        let result = IOServiceAddInterestNotification(
            port,
            rootDomain,
            kIOGeneralInterest,
            { context, service, _, _ in
                guard let context else { return }
                Unmanaged<Watcher>.fromOpaque(context).takeUnretainedValue().lidStateChanged(service)
            },
            Unmanaged.passUnretained(self).toOpaque(),
            &notifier
        )
        guard result == KERN_SUCCESS else { throw WatcherError.notificationUnavailable }

        wifiClient.delegate = self
        try wifiClient.startMonitoringEvent(with: .powerDidChange)
        try wifiClient.startMonitoringEvent(with: .ssidDidChange)
    }

    func stop() {
        try? wifiClient.stopMonitoringAllEvents()
        if notifier != 0 { IOObjectRelease(notifier); notifier = 0 }
        if let notificationPort { IONotificationPortDestroy(notificationPort); self.notificationPort = nil }
        if rootDomain != 0 { IOObjectRelease(rootDomain); rootDomain = 0 }
    }

    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) {
        updatePowerState(lidClosed: wasLidClosed)
    }

    func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        updatePowerState(lidClosed: wasLidClosed)
    }

    private func lidStateChanged(_ service: io_service_t) {
        guard let isClosed = readLidClosed(service) else { return }
        defer { wasLidClosed = isClosed }

        updatePowerState(lidClosed: isClosed)
    }

    private func updatePowerState(lidClosed: Bool) {
        let wifiConnected = wifiClient.interface()?.ssid() != nil
        let shouldPreventSleep = wifiConnected
        _ = runCommand("/usr/bin/sudo", arguments: ["-n", "/usr/bin/pmset", "-a", "disablesleep", shouldPreventSleep ? "1" : "0"])
        if shouldPreventSleep && lidClosed {
            enterLidClosedPowerSave()
        } else {
            exitLidClosedPowerSave()
        }
        do {
            try (shouldPreventSleep ? "prevent" : "allow").write(toFile: statePath, atomically: true, encoding: .utf8)
        } catch {
            fputs("Could not write sleep state: \(error)\n", stderr)
        }
    }

    private func enterLidClosedPowerSave() {
        runCommand("/usr/bin/pmset", arguments: ["displaysleepnow"])
        if !enabledLowPowerMode && currentLowPowerMode() == 0 {
            if runCommand("/usr/bin/sudo", arguments: ["-n", "/usr/bin/pmset", "-a", "lowpowermode", "1"]) == 0 {
                enabledLowPowerMode = true
            }
        }
    }

    private func exitLidClosedPowerSave() {
        if enabledLowPowerMode {
            _ = runCommand("/usr/bin/sudo", arguments: ["-n", "/usr/bin/pmset", "-a", "lowpowermode", "0"])
            enabledLowPowerMode = false
        }
    }

    private func currentLowPowerMode() -> Int? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return nil }
            for line in output.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("lowpowermode") {
                    let parts = trimmed.split(whereSeparator: { $0.isWhitespace })
                    if parts.count >= 2, let value = Int(parts[1]) {
                        return value
                    }
                }
            }
        } catch {
            return nil
        }
        return nil
    }

    @discardableResult
    private func runCommand(_ path: String, arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        } catch {
            return -1
        }
    }

    private func lidClosed() -> Bool? { readLidClosed(rootDomain) }

    private func readLidClosed(_ service: io_service_t) -> Bool? {
        guard let value = IORegistryEntryCreateCFProperty(
            service,
            "AppleClamshellState" as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() else { return nil }
        return (value as? NSNumber)?.boolValue
    }
}

private enum WatcherError: Error {
    case lidStateUnavailable
    case notificationUnavailable
}

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: keepawake-watch <ready-file> <state-file>\n", stderr)
    exit(64)
}

let watcher = Watcher(statePath: CommandLine.arguments[2])
do {
    try watcher.start()
    guard FileManager.default.createFile(atPath: CommandLine.arguments[1], contents: Data()) else {
        throw WatcherError.notificationUnavailable
    }
    dispatchMain()
} catch {
    fputs("Could not monitor lid and Wi-Fi state: \(error)\n", stderr)
    watcher.stop()
    exit(1)
}
