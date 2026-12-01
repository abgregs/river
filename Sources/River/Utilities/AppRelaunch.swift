import AppKit
import os

/// Quits River and opens it again, for the setup wizard's Reopen River (planning 0040): a
/// permission granted while River runs may only be used by a new launch.
enum AppRelaunch {
    private static let logger = Logger(subsystem: Constants.loggingSubsystem, category: "app")

    /// The helper that outlives this launch: it waits for process `processID` to end, for 10 s
    /// at most, then opens the app at `bundleURL`. `open` on an app still running only brings it
    /// forward, and a second copy started beside the first would be refused the hot keys the
    /// first still holds, so the new launch has to follow the old one's end. The two values
    /// are the script's arguments, never part of its text, so no path can change the command.
    /// Nil when River isn't running from an app bundle, as under `swift run`.
    static func helper(bundleURL: URL, processID: Int32) -> (executable: URL, arguments: [String])? {
        guard bundleURL.pathExtension == "app" else { return nil }
        let script = #"n=0; while /bin/kill -0 "$0" 2>/dev/null && [ "$n" -lt 100 ]; do /bin/sleep 0.1; n=$((n+1)); done; /usr/bin/open "$1""#
        return (URL(fileURLWithPath: "/bin/sh"), ["-c", script, String(processID), bundleURL.path])
    }

    /// Starts the helper and quits River; false, with River still running, when it can't.
    @MainActor
    @discardableResult
    static func relaunch() -> Bool {
        guard let helper = helper(bundleURL: Bundle.main.bundleURL, processID: ProcessInfo.processInfo.processIdentifier) else {
            logger.error("Can't reopen River: it isn't running from an app bundle")
            return false
        }
        let process = Process()
        process.executableURL = helper.executable
        process.arguments = helper.arguments
        do {
            try process.run()
        } catch {
            logger.error("Can't reopen River: \(LogRedaction.redactUserPaths(error.localizedDescription), privacy: .public)")
            return false
        }
        logger.info("Quitting to reopen River")
        NSApp.terminate(nil)
        return true
    }
}
