import Foundation

enum AudioClipCleanup {
    /// Removes a recording file. Failures are logged and never thrown.
    static func removeFile(at url: URL, fileManager: FileManager = .default) {
        guard fileManager.fileExists(atPath: url.path) else { return }
        do {
            try fileManager.removeItem(at: url)
        } catch {
            NSLog("Unable to delete audio clip at %@: %@", url.path, String(describing: error))
        }
    }
}
