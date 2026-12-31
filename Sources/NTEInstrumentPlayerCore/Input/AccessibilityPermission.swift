import ApplicationServices
import AppKit
import Foundation

public enum AccessibilityPermission {
    public static var canPostEvents: Bool { CGPreflightPostEventAccess() }

    public static var settingsPaneName: String {
        if #available(macOS 27.3, *) { return "System & App Protection Override" }
        if #available(macOS 27.0, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }

    public static var postingAccessGuidance: String {
        if #available(macOS 27.3, *) {
            return """
            In System Settings › Privacy & Security › System & App Protection Override, select or add the copy of NTE Instrument Player shown below. If macOS offers Choose Apps, select NTE. Return here and click Check Again. If keyboard access is still unavailable, quit and reopen this copy.
            """
        }

        return """
        In System Settings › Privacy & Security › \(settingsPaneName), check access for the exact app copy shown below. Debug and Release have separate permissions. After granting access, click Check Again. If access is still unavailable, quit and reopen this copy, then check that the grant applies to this build.
        """
    }

    public static func requestPostingAccess() {
        if !canPostEvents { _ = CGRequestPostEventAccess() }
    }

    public static func openAccessibilitySettings() {
        let privacyPane = "x-apple.systempreferences:com.apple.preference.security"
        let destination: String
        if #available(macOS 27.3, *) {
            destination = privacyPane
        } else {
            destination = privacyPane + "?Privacy_Accessibility"
        }
        if let permissionURL = URL(string: destination),
           NSWorkspace.shared.open(permissionURL) {
            return
        }
        if let privacyURL = URL(string: privacyPane) {
            NSWorkspace.shared.open(privacyURL)
        }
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
