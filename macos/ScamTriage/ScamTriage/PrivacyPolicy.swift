import Foundation

nonisolated struct ApplicationPrivacyPolicy: Equatable, Sendable {
    static let allowlistStorageKey = "privacy.applicationAllowlist"
    static let denylistStorageKey = "privacy.applicationDenylist"

    static let namedDefaultExclusions: [String: String] = [
        "com.apple.keychainaccess": "Keychain Access",
        "com.1password.1password": "1Password",
        "com.agilebits.onepassword7": "1Password 7",
        "com.bitwarden.desktop": "Bitwarden",
        "com.dashlane.Dashlane": "Dashlane",
        "com.lastpass.LastPass": "LastPass",
        "com.callpod.KeeperMac": "Keeper",
        "in.sinew.Enpass-Desktop": "Enpass",
        "com.nordsec.NordPass": "NordPass",
        "me.proton.pass": "Proton Pass",
    ]

    private(set) var allowlist: Set<String>
    private(set) var denylist: Set<String>
    let mandatoryDenylist: Set<String>

    init(
        defaults: UserDefaults = .standard,
        ownBundleIdentifier: String? = Bundle.main.bundleIdentifier
    ) {
        allowlist = Self.storedIdentifiers(
            forKey: Self.allowlistStorageKey,
            defaults: defaults
        )
        var mandatory = Set(Self.namedDefaultExclusions.keys)
        mandatory.insert(ownBundleIdentifier ?? "harrisonwang.ScamTriage")
        mandatoryDenylist = mandatory
        denylist = Self.storedIdentifiers(
            forKey: Self.denylistStorageKey,
            defaults: defaults
        ).union(mandatory)
    }

    func permits(_ bundleIdentifier: String) -> Bool {
        !denylist.contains(bundleIdentifier)
            && (allowlist.isEmpty || allowlist.contains(bundleIdentifier))
    }

    mutating func addAllowed(_ bundleIdentifier: String, defaults: UserDefaults) {
        guard let identifier = Self.normalizedIdentifier(bundleIdentifier) else { return }
        guard !denylist.contains(identifier) else { return }
        allowlist.insert(identifier)
        save(in: defaults)
    }

    mutating func removeAllowed(_ bundleIdentifier: String, defaults: UserDefaults) {
        allowlist.remove(bundleIdentifier)
        save(in: defaults)
    }

    mutating func addDenied(_ bundleIdentifier: String, defaults: UserDefaults) {
        guard let identifier = Self.normalizedIdentifier(bundleIdentifier) else { return }
        allowlist.remove(identifier)
        denylist.insert(identifier)
        save(in: defaults)
    }

    mutating func removeDenied(_ bundleIdentifier: String, defaults: UserDefaults) {
        guard !mandatoryDenylist.contains(bundleIdentifier) else { return }
        denylist.remove(bundleIdentifier)
        save(in: defaults)
    }

    func displayName(for bundleIdentifier: String) -> String {
        if mandatoryDenylist.contains(bundleIdentifier),
           bundleIdentifier == Bundle.main.bundleIdentifier
            || bundleIdentifier == "harrisonwang.ScamTriage" {
            return "Scam Triage"
        }
        return Self.namedDefaultExclusions[bundleIdentifier] ?? bundleIdentifier
    }

    private func save(in defaults: UserDefaults) {
        defaults.set(allowlist.sorted(), forKey: Self.allowlistStorageKey)
        defaults.set(denylist.sorted(), forKey: Self.denylistStorageKey)
    }

    private static func storedIdentifiers(
        forKey key: String,
        defaults: UserDefaults
    ) -> Set<String> {
        Set((defaults.stringArray(forKey: key) ?? []).compactMap(normalizedIdentifier))
    }

    private static func normalizedIdentifier(_ value: String) -> String? {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty,
              normalized.count <= 255,
              normalized.range(
                of: #"^[A-Za-z0-9][A-Za-z0-9.-]*$"#,
                options: .regularExpression
              ) != nil else { return nil }
        return normalized
    }
}

nonisolated enum CapturePauseReason: Equatable, Sendable {
    case manual
    case timed(until: Date)
    case screenLocked
}

nonisolated enum PrivacyRetentionState: Equatable, Sendable {
    case cleared
    case transientMemoryOnly

    var title: LocalizedStringResource {
        switch self {
        case .cleared: "Cleared"
        case .transientMemoryOnly: "Transient memory only"
        }
    }
}

nonisolated enum InferenceBackendKind: Equatable, Sendable {
    case fake
    case openVINO
    case externalLocal

    var title: LocalizedStringResource {
        switch self {
        case .fake: "Deterministic local test backend"
        case .openVINO: "OpenVINO GenAI on CPU"
        case .externalLocal: "Local Unix-socket inference"
        }
    }
}

nonisolated enum WebsitePrivacyPolicy {
    static func origin(for value: String?) -> String? {
        guard let value,
              let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = components.host?.lowercased(),
              !host.isEmpty else { return nil }
        var origin = "\(scheme)://\(host)"
        if let port = components.port { origin += ":\(port)" }
        return origin
    }
}
