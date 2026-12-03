#if canImport(UIKit)
import Foundation
import CoreTelephony
import UIKit
import AmperityCore

package struct IOSContextProvider: ContextProvider {
    private let facts: DeviceFacts

    @MainActor
    public init() { facts = Self.capture() }

    public init(facts: DeviceFacts) { self.facts = facts }

    public func collect() -> [String: JSONValue] { buildContext(facts) }

    @MainActor
    static func capture() -> DeviceFacts {
        let bundle = Bundle.main.infoDictionary ?? [:]
        let screen = currentScreenPixels()

        return DeviceFacts(
            appName: bundle["CFBundleDisplayName"] as? String
                ?? bundle["CFBundleName"] as? String,
            appVersion: bundle["CFBundleShortVersionString"] as? String,
            appBuild: bundle["CFBundleVersion"] as? String,
            appNamespace: Bundle.main.bundleIdentifier,
            manufacturer: "Apple",
            model: hardwareIdentifier(),
            osName: UIDevice.current.systemName,
            osVersion: UIDevice.current.systemVersion,
            screenWidth: screen?.width ?? 0,
            screenHeight: screen?.height ?? 0,
            screenDensity: screen?.density ?? 0,
            localeTag: Locale.current.identifier.replacingOccurrences(of: "_", with: "-"),
            timezoneId: TimeZone.current.identifier,
            hasWifi: true,
            hasCellular: hasCellularRadio(),
            hasBluetooth: true
        )
    }

    @MainActor
    static func currentScreenPixels() -> ScreenPixels? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        if let screen = scene?.screen,
           let pixels = ScreenPixels.make(
               widthPoints: Double(screen.bounds.width),
               heightPoints: Double(screen.bounds.height),
               scale: Double(screen.scale)) {
            return pixels
        }
        return legacyMainScreenPixels()
    }

    @MainActor
    private static func legacyMainScreenPixels() -> ScreenPixels? {
        let screen = UIScreen.main
        return ScreenPixels.make(
            widthPoints: Double(screen.bounds.width),
            heightPoints: Double(screen.bounds.height),
            scale: Double(screen.scale))
    }

    static func hardwareIdentifier() -> String? {
        var info = utsname()
        uname(&info)
        let identifier = withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        return identifier.isEmpty ? nil : identifier
    }

    static func hasCellularRadio() -> Bool {
        CTTelephonyNetworkInfo().serviceSubscriberCellularProviders?.isEmpty == false
    }
}
#else
import AmperityCore

package struct IOSContextProvider: ContextProvider {
    public init() {}
    public func collect() -> [String: JSONValue] { [:] }
}
#endif
