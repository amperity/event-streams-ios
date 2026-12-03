struct StandardContextAssembler: ContextAssembler {
    private let provider: ContextProvider
    private let libraryName: String
    private let libraryVersion: String

    init(provider: ContextProvider, libraryName: String, libraryVersion: String) {
        self.provider = provider
        self.libraryName = libraryName
        self.libraryVersion = libraryVersion
    }

    func assemble(consent: ConsentState?) -> [String: JSONValue] {
        var context: [String: JSONValue] = [:]
        for (key, value) in provider.collect() where !Self.reserved.contains(key) {
            context[key] = value
        }

        context["library"] = .object([
            "name": .string(libraryName),
            "version": .string(libraryVersion),
        ])

        context["channel"] = .string(Self.channel)

        if let consent {
            var record: [String: JSONValue] = ["granted": .bool(consent.granted)]
            if let details = consent.details { record["details"] = .object(details) }
            context["consent"] = .object(record)
        }

        return context
    }

    static let channel = "mobile"

    static let reserved: Set<String> = ["library", "channel", "consent", "sessionId"]
}

package struct DeviceFacts: Sendable, Equatable {
    public var appName: String?
    public var appVersion: String?
    public var appBuild: String?
    public var appNamespace: String?
    public var manufacturer: String?
    public var model: String?
    public var osName: String?
    public var osVersion: String?
    public var screenWidth: Int
    public var screenHeight: Int
    public var screenDensity: Double
    public var localeTag: String?
    public var timezoneId: String?
    public var hasWifi: Bool
    public var hasCellular: Bool
    public var hasBluetooth: Bool

    public init(
        appName: String? = nil, appVersion: String? = nil, appBuild: String? = nil,
        appNamespace: String? = nil, manufacturer: String? = nil, model: String? = nil,
        osName: String? = nil, osVersion: String? = nil,
        screenWidth: Int = 0, screenHeight: Int = 0, screenDensity: Double = 0,
        localeTag: String? = nil, timezoneId: String? = nil,
        hasWifi: Bool = false, hasCellular: Bool = false, hasBluetooth: Bool = false
    ) {
        self.appName = appName; self.appVersion = appVersion; self.appBuild = appBuild
        self.appNamespace = appNamespace; self.manufacturer = manufacturer; self.model = model
        self.osName = osName; self.osVersion = osVersion
        self.screenWidth = screenWidth; self.screenHeight = screenHeight
        self.screenDensity = screenDensity
        self.localeTag = localeTag; self.timezoneId = timezoneId
        self.hasWifi = hasWifi; self.hasCellular = hasCellular; self.hasBluetooth = hasBluetooth
    }
}

package func buildContext(_ facts: DeviceFacts) -> [String: JSONValue] {
    var out: [String: JSONValue] = [:]

    var app: [String: JSONValue] = [:]
    if let v = facts.appName { app["name"] = .string(v) }
    if let v = facts.appVersion { app["version"] = .string(v) }
    if let v = facts.appBuild { app["build"] = .string(v) }
    if let v = facts.appNamespace { app["namespace"] = .string(v) }
    if !app.isEmpty { out["app"] = .object(app) }

    var device: [String: JSONValue] = [:]
    if let v = facts.manufacturer { device["manufacturer"] = .string(v) }
    if let v = facts.model { device["model"] = .string(v) }
    device["type"] = .string("ios")
    out["device"] = .object(device)

    var os: [String: JSONValue] = [:]
    os["name"] = .string(facts.osName ?? "iOS")
    if let v = facts.osVersion { os["version"] = .string(v) }
    out["os"] = .object(os)

    if facts.screenWidth > 0 && facts.screenHeight > 0 {
        out["screen"] = .object([
            "width": .int(Int64(facts.screenWidth)),
            "height": .int(Int64(facts.screenHeight)),
            "density": .double(facts.screenDensity),
        ])
    }

    out["network"] = .object([
        "wifi": .bool(facts.hasWifi),
        "cellular": .bool(facts.hasCellular),
        "bluetooth": .bool(facts.hasBluetooth),
    ])

    if let v = facts.localeTag { out["locale"] = .string(v) }
    if let v = facts.timezoneId { out["timezone"] = .string(v) }
    out["userAgent"] = .string(userAgent(facts))

    return out
}

package func userAgent(_ facts: DeviceFacts) -> String {
    let model = facts.model ?? "unknown"
    let version = (facts.osVersion ?? "unknown").replacingOccurrences(of: "." as Character, with: "_" as Character)
    return "Mozilla/5.0 (\(model); CPU iPhone OS \(version) like Mac OS X)"
}

private extension String {
    func replacingOccurrences(of target: Character, with replacement: Character) -> String {
        String(map { $0 == target ? replacement : $0 })
    }
}
