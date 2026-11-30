import ApplicationServices
import AppKit
import Foundation

public enum AccessibilityPermission {
    public static var canPostEvents: Bool { CGPreflightPostEventAccess() }

    public static var settingsPaneName: String {
        if #available(macOS 27.3, *) { return "Accessibility" }
        if #available(macOS 27.0, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }

    public static var postingAccessGuidance: String {
        """
        In System Settings › Privacy & Security › \(settingsPaneName), add and enable the app at the path below. If the switch is already on and Check Again still reports unavailable, remove that entry, add this copy again, then quit and reopen it.
        """
    }

    public static func requestPostingAccess() {
        if !canPostEvents { _ = CGRequestPostEventAccess() }
    }

    public static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}

public final class ForegroundAppGuard {
    public var acceptedNames: [String]

    public init(acceptedNames: [String]) {
        self.acceptedNames = acceptedNames
    }

    public func isAcceptedFrontmostApp() -> Bool {
        guard let name = NSWorkspace.shared.frontmostApplication?.localizedName else {
            return false
        }
        return Self.isAccepted(appName: name, acceptedNames: acceptedNames)
    }

    public static func isAccepted(appName: String, acceptedNames: [String]) -> Bool {
        let normalizedAppName = appName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedAppName.isEmpty else { return false }
        return acceptedNames.contains { candidate in
            let normalizedCandidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalizedCandidate.isEmpty else { return false }
            return normalizedAppName == normalizedCandidate || normalizedAppName.contains(normalizedCandidate)
        }
    }
}
