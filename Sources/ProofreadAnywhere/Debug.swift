import Foundation

// Opt-in diagnostics: enable with
//   defaults write com.harisha.proofreadanywhere debugLogging -bool true
// then check ~/Library/Logs/ProofreadAnywhere.log
private let debugLogURL: URL? = {
    let enabled = UserDefaults.standard.bool(forKey: "debugLogging")
        || ProcessInfo.processInfo.environment["PA_DEBUG"] != nil
    guard enabled else { return nil }
    return FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/ProofreadAnywhere.log")
}()

func debugLog(_ message: String) {
    guard let debugLogURL else { return }
    let line = "\(Date()) \(message)\n"
    guard let data = line.data(using: .utf8) else { return }
    if let handle = try? FileHandle(forWritingTo: debugLogURL) {
        handle.seekToEndOfFile()
        handle.write(data)
        try? handle.close()
    } else {
        try? data.write(to: debugLogURL)
    }
}
