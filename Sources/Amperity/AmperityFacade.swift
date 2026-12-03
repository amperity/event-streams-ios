#if canImport(UIKit)
import Foundation
import AmperityCore

public final class Amperity: Sendable {
    public static let sdkName = AmperityCore.sdkName
    public static let sdkVersion = AmperityCore.sdkVersion

    private let core: AmperityCore

    package init(core: AmperityCore) { self.core = core }

    public static func start(
        writeKey: String,
        endpoint: String,
        consentConfigured: Bool = false
    ) async -> Amperity? {
        await start(writeKey: writeKey, endpoint: endpoint,
                    consentConfigured: consentConfigured, platform: nil)
    }

    package static func start(
        writeKey: String,
        endpoint: String,
        consentConfigured: Bool = false,
        platform: Platform?
    ) async -> Amperity? {
        guard let configuration = AmperityConfiguration(
            writeKey: writeKey,
            endpoint: endpoint,
            consentConfigured: consentConfigured
        ) else { return nil }

        let resolved: Platform
        if let platform {
            resolved = platform
        } else {
            resolved = await MainActor.run { IOSPlatform() }
        }
        let core = AmperityCore.create(configuration: configuration, platform: resolved)
        await core.load()
        return Amperity(core: core)
    }

    @discardableResult
    public func track(_ event: String, properties: [String: JSONValue] = [:]) async -> SendResult {
        await core.track(event, properties: properties)
    }

    @discardableResult
    public func screen(_ name: String, properties: [String: JSONValue] = [:]) async -> SendResult {
        await core.screen(name, properties: properties)
    }

    @discardableResult
    public func identify(userId: String? = nil, traits: [String: JSONValue]? = nil) async -> SendResult {
        await core.identify(userId: userId, traits: traits)
    }

    @discardableResult
    public func identify(userId: Int64, traits: [String: JSONValue]? = nil) async -> SendResult {
        await core.identify(userId: userId, traits: traits)
    }

    public func reset() async { await core.reset() }

    public func consent(granted: Bool, details: [String: JSONValue]? = nil) {
        core.consent(granted: granted, details: details)
    }

    public func anonymousId() async -> String { await core.anonymousId() }

    public func onReady(_ callback: @escaping @Sendable () -> Void) async {
        await core.onReady(callback)
    }

    public func flush() async { await core.flush() }

    public func debugState() async -> DebugState { await core.debugState() }

    public var loadState: LoadState { get async { await core.loadState } }

    public func purgeStorage() { core.purgeStorage() }
}
#endif
