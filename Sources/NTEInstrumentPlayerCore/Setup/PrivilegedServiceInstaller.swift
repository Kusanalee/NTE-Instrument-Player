import AppKit
import Foundation

public enum PrivilegedServiceInstallError: Error, LocalizedError, Equatable {
    case bridgeNotEmbedded
    case cancelled
    case scriptFailed(String)

    public var errorDescription: String? {
        switch self {
        case .bridgeNotEmbedded:
            "The VirtualHID bridge helper is missing from this app bundle. Reinstall the app."
        case .cancelled:
            "The administrator prompt was cancelled."
        case let .scriptFailed(message):
            message
        }
    }
}

/// Installs and removes the two root LaunchDaemons 36-key playback depends on: Karabiner's
/// own VirtualHID daemon, and this app's bridge helper that relays keyboard reports to it.
///
/// Both are installed with a single administrator prompt (`osascript ... with administrator
/// privileges`) so setup costs the user exactly one password, not one per command. The bridge
/// binary is copied out of the app bundle first — `/Applications` is admin-group writable, so
/// a root LaunchDaemon must never execute a binary directly inside the `.app`.
public enum PrivilegedServiceInstaller {
    public static let bridgeHelperLabel = "dev.enka.NTEInstrumentPlayer.virtualhid-bridge"
    public static let karabinerDaemonLabel = "org.pqrs.service.daemon.Karabiner-VirtualHIDDevice-Daemon"

    public static let installedHelperPath = "/Library/PrivilegedHelperTools/\(bridgeHelperLabel)"
    public static let bridgeDaemonPlistPath = "/Library/LaunchDaemons/\(bridgeHelperLabel).plist"
    public static let karabinerDaemonPlistPath = "/Library/LaunchDaemons/\(karabinerDaemonLabel).plist"

    /// Marks that *we* wrote the Karabiner daemon plist, so uninstall never deletes one that
    /// belongs to a real Karabiner-Elements install.
    private static let karabinerOwnershipMarkerPath =
        "/Library/Application Support/org.pqrs/.installed-by-dev.enka.NTEInstrumentPlayer"

    private static let legacyBridgeLabel = "dev.enka.NTEPianoMidiPlayer.virtualhid-bridge"
    private static let legacyKarabinerOwnershipMarkerPath =
        "/Library/Application Support/org.pqrs/.installed-by-dev.enka.NTEPianoMidiPlayer"

    private static let karabinerDaemonProgramPath =
        "/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice/Applications/Karabiner-VirtualHIDDevice-Daemon.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Daemon"

    /// What the confirmation alert should tell the user before the password prompt.
    public static let installSummary = [
        "Copy the VirtualHID bridge helper to /Library/PrivilegedHelperTools",
        "Install the bridge LaunchDaemon and migrate the previous player’s bridge if present",
        "Install a LaunchDaemon for Karabiner's VirtualHID daemon, only if one isn't already present"
    ]

    public static func isInstalled() -> Bool {
        FileManager.default.fileExists(atPath: installedHelperPath)
            && FileManager.default.fileExists(atPath: bridgeDaemonPlistPath)
    }

    public static func embeddedHelperPath() -> String? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/NTEVirtualHIDBridge")
        return FileManager.default.fileExists(atPath: url.path) ? url.path : nil
    }

    public static func embeddedHelperVersion() -> String? {
        embeddedHelperPath().flatMap(runVersion(at:))
    }

    public static func installedHelperVersion() -> String? {
        guard FileManager.default.fileExists(atPath: installedHelperPath) else { return nil }
        return runVersion(at: installedHelperPath)
    }

    /// True when a helper is installed but doesn't match the bundled build — e.g. after an
    /// app update changed the wire protocol. The caller should offer to reinstall.
    public static func isHelperStale() -> Bool {
        guard let installed = installedHelperVersion() else { return false }
        return installed != embeddedHelperVersion()
    }

    /// Copies the bridge into place, writes both LaunchDaemon plists, and bootstraps them
    /// under launchd. Prompts for an administrator password exactly once.
    public static func install(consoleUID: uid_t = getuid()) throws {
        guard let embeddedPath = embeddedHelperPath() else {
            throw PrivilegedServiceInstallError.bridgeNotEmbedded
        }

        let legacyPlist = posixQuote("/Library/LaunchDaemons/\(legacyBridgeLabel).plist")
        let legacyHelper = posixQuote("/Library/PrivilegedHelperTools/\(legacyBridgeLabel)")
        let oldMarker = posixQuote(legacyKarabinerOwnershipMarkerPath)
        let marker = posixQuote(karabinerOwnershipMarkerPath)
        let socket = posixQuote(VirtualHIDConstants.socketPath(uid: consoleUID))
        var script = """
        set -e
        \(karabinerOwnershipCheck)
        legacy_was_running=0
        new_bootstrapped=0
        succeeded=0
        rollback() {
            if [ "$succeeded" -eq 0 ]; then
                if [ "$new_bootstrapped" -eq 1 ]; then
                    launchctl bootout system/\(bridgeHelperLabel) 2>/dev/null || true
                fi
                if [ "$legacy_was_running" -eq 1 ]; then
                    launchctl bootstrap system \(legacyPlist) || true
                fi
            fi
        }
        trap rollback EXIT
        if launchctl print system/\(legacyBridgeLabel) >/dev/null 2>&1; then
            launchctl bootout system/\(legacyBridgeLabel)
            legacy_was_running=1
        fi

        """
        script += "mkdir -p /Library/PrivilegedHelperTools\n"
        script += "launchctl bootout system/\(bridgeHelperLabel) 2>/dev/null || true\n"
        script += "ditto \(posixQuote(embeddedPath)) \(posixQuote(installedHelperPath))\n"
        script += "chown root:wheel \(posixQuote(installedHelperPath))\n"
        script += "chmod 755 \(posixQuote(installedHelperPath))\n"

        script += "if [ ! -f \(posixQuote(karabinerDaemonPlistPath)) ]; then\n"
        script += "cat > \(posixQuote(karabinerDaemonPlistPath)) << 'NTE_KARABINER_PLIST'\n"
        script += karabinerDaemonPlistContents
        script += "NTE_KARABINER_PLIST\n"
        script += "chown root:wheel \(posixQuote(karabinerDaemonPlistPath))\n"
        script += "chmod 644 \(posixQuote(karabinerDaemonPlistPath))\n"
        script += "touch \(posixQuote(karabinerOwnershipMarkerPath))\n"
        script += "fi\n"

        script += "cat > \(posixQuote(bridgeDaemonPlistPath)) << 'NTE_BRIDGE_PLIST'\n"
        script += bridgeDaemonPlistContents(consoleUID: consoleUID)
        script += "NTE_BRIDGE_PLIST\n"
        script += "chown root:wheel \(posixQuote(bridgeDaemonPlistPath))\n"
        script += "chmod 644 \(posixQuote(bridgeDaemonPlistPath))\n"

        script += """
        if ! launchctl print system/\(karabinerDaemonLabel) >/dev/null 2>&1; then
            launchctl bootstrap system \(posixQuote(karabinerDaemonPlistPath))
        fi
        rm -f \(socket)
        launchctl bootstrap system \(posixQuote(bridgeDaemonPlistPath))
        new_bootstrapped=1
        for attempt in 1 2 3 4 5; do
            [ -S \(socket) ] && break
            sleep 1
        done
        if [ ! -S \(socket) ]; then
            echo "The new VirtualHID bridge did not start." >&2
            exit 1
        fi
        succeeded=1
        if [ -f \(oldMarker) ]; then
            if nte_owns_karabiner_plist; then
                mv -f \(oldMarker) \(marker)
            else
                rm -f \(oldMarker)
            fi
        fi
        rm -f \(legacyPlist) \(legacyHelper)

        """

        try runAsAdministrator(script)
    }

    /// Boots out and removes both LaunchDaemons and the copied helper. Only removes the
    /// Karabiner daemon plist if `install()` is the one that created it.
    public static func uninstall() throws {
        var script = "set -e\n\(karabinerOwnershipCheck)\n"
        script += "launchctl bootout system/\(bridgeHelperLabel) 2>/dev/null || true\n"
        script += "rm -f \(posixQuote(bridgeDaemonPlistPath))\n"
        script += "rm -f \(posixQuote(installedHelperPath))\n"
        script += "if [ -f \(posixQuote(karabinerOwnershipMarkerPath)) ]; then\n"
        script += "if nte_owns_karabiner_plist; then\n"
        script += "launchctl bootout system/\(karabinerDaemonLabel) 2>/dev/null || true\n"
        script += "rm -f \(posixQuote(karabinerDaemonPlistPath))\n"
        script += "fi\n"
        script += "rm -f \(posixQuote(karabinerOwnershipMarkerPath))\n"
        script += "fi\n"

        try runAsAdministrator(script)
    }

    private static var karabinerOwnershipCheck: String {
        """
        nte_owns_karabiner_plist() {
            /usr/bin/cmp -s \(posixQuote(karabinerDaemonPlistPath)) - << 'NTE_EXPECTED_PLIST'
        \(karabinerDaemonPlistContents)NTE_EXPECTED_PLIST
        }
        """
    }

    private static var karabinerDaemonPlistContents: String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple Computer//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
          <dict>
            <key>Label</key>
            <string>\(karabinerDaemonLabel)</string>
            <key>KeepAlive</key>
            <true/>
            <key>ProcessType</key>
            <string>Interactive</string>
            <key>ProgramArguments</key>
            <array>
              <string>\(karabinerDaemonProgramPath)</string>
            </array>
          </dict>
        </plist>

        """
    }

    private static func bridgeDaemonPlistContents(consoleUID: uid_t) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(bridgeHelperLabel)</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(installedHelperPath)</string>
                <string>--allowed-uid</string>
                <string>\(consoleUID)</string>
            </array>
            <key>KeepAlive</key>
            <true/>
            <key>RunAtLoad</key>
            <true/>
            <key>ProcessType</key>
            <string>Interactive</string>
        </dict>
        </plist>

        """
    }

    @MainActor
    public static func installVerifiedDriverPackage(_ package: URL) throws {
        try KarabinerDriverInstaller.verify(package)
        try runAsAdministrator("/usr/sbin/installer -pkg \(posixQuote(package.path)) -target /")
        guard SetupInspector.isDriverInstalled else {
            throw PrivilegedServiceInstallError.scriptFailed("macOS finished installing, but the app could not find the driver.")
        }
    }

    private static func runAsAdministrator(_ shellScript: String) throws {
        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("nte-privileged-install-\(UUID().uuidString).sh")
        try shellScript.write(to: scriptURL, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: scriptURL) }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

        let appleScriptSource = """
        do shell script "/bin/bash " & quoted form of "\(scriptURL.path)" with administrator privileges
        """
        guard let appleScript = NSAppleScript(source: appleScriptSource) else {
            throw PrivilegedServiceInstallError.scriptFailed("Could not construct the installer script.")
        }
        var errorInfo: NSDictionary?
        appleScript.executeAndReturnError(&errorInfo)
        if let errorInfo {
            let number = (errorInfo[NSAppleScript.errorNumber] as? Int) ?? 0
            if number == -128 {
                throw PrivilegedServiceInstallError.cancelled
            }
            let message = (errorInfo[NSAppleScript.errorMessage] as? String) ?? "The installer script failed."
            throw PrivilegedServiceInstallError.scriptFailed(message)
        }
    }

    private static func runVersion(at path: String) -> String? {
        guard FileManager.default.isExecutableFile(atPath: path) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["--version"]
        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func posixQuote(_ string: String) -> String {
        "'" + string.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

public enum KarabinerDriverInstaller {
    private static let repository = "pqrs-org/Karabiner-DriverKit-VirtualHIDDevice"
    public static let releasePage = URL(string: "https://github.com/\(repository)/releases/latest")!

    private struct Release: Decodable {
        let tag_name: String
        let assets: [Asset]

        struct Asset: Decodable {
            let name: String
            let browser_download_url: URL
        }
    }

    private struct DriverVersion: Decodable {
        let package_version: String
        let driver_version: String
        let client_protocol_version: Int
    }

    public static func downloadVerifiedPackage(to directory: URL) async throws -> URL {
        let releaseURL = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        let release = try await decode(Release.self, from: releaseURL)
        let tag = release.tag_name
        guard tag.range(of: #"^v[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil else {
            throw failure("The latest release has an unexpected version tag.")
        }

        let version = String(tag.dropFirst())
        let name = "Karabiner-DriverKit-VirtualHIDDevice-\(version).pkg"
        let officialURL = URL(string: "https://github.com/\(repository)/releases/download/\(tag)/\(name)")!
        guard release.assets.contains(where: { $0.name == name && $0.browser_download_url == officialURL }) else {
            throw failure("The latest release does not contain the official driver installer.")
        }

        let versionURL = URL(string: "https://raw.githubusercontent.com/\(repository)/\(tag)/version.json")!
        let metadata = try await decode(DriverVersion.self, from: versionURL)
        guard metadata.package_version == version,
              metadata.driver_version == VirtualHIDConstants.expectedDriverVersion,
              metadata.client_protocol_version == VirtualHIDConstants.expectedClientProtocolVersion else {
            throw failure("The latest driver is incompatible with this app’s VirtualHID bridge.")
        }

        let (download, response) = try await URLSession.shared.download(from: officialURL)
        defer { try? FileManager.default.removeItem(at: download) }
        try checkResponse(response)
        try Task.checkCancellation()

        let package = directory.appendingPathComponent(name)
        try FileManager.default.moveItem(at: download, to: package)
        try verify(package)
        return package
    }

    static func verify(_ package: URL) throws {
        let signature = try checkedOutput("/usr/sbin/pkgutil", ["--check-signature", package.path])
        let leaf = #"(?m)^\s*1\. Developer ID Installer: [^\r\n]+ \(G43BCU2T37\)\s*$"#
        guard signature.range(of: leaf, options: .regularExpression) != nil else {
            throw failure("The installer’s signature does not match the official Karabiner publisher.")
        }
        _ = try checkedOutput("/usr/sbin/spctl", ["--assess", "--type", "install", package.path])
    }

    private static func checkedOutput(_ executable: String, _ arguments: [String]) throws -> String {
        let output = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw failure("macOS could not verify the installer’s signature or notarization.")
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func decode<T: Decodable>(_ type: T.Type, from url: URL) async throws -> T {
        let (data, response) = try await URLSession.shared.data(from: url)
        try checkResponse(response)
        return try JSONDecoder().decode(type, from: data)
    }

    private static func checkResponse(_ response: URLResponse) throws {
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            throw failure("GitHub could not provide the driver release. Try again or open the official release.")
        }
    }

    private static func failure(_ message: String) -> PrivilegedServiceInstallError {
        .scriptFailed(message)
    }
}
