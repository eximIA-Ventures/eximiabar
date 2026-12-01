import Foundation

/// Publishes the latest usage reading as a tiny JSON file so other local tools (a terminal status
/// line, a script) can show the same numbers without calling the API or touching the credential.
///
/// Only percentages and reset instants are written — never a token, e-mail or account id. The file
/// lives next to the app's other state, `0600`, and is replaced atomically on every good fetch.
///
/// ```json
/// { "version": 1, "updatedAt": 1790000000, "source": "oauth",
///   "session": null,
///   "weekly": { "percent": 29, "resetsAt": 1790600000 },
///   "opus": null,
///   "fable": { "percent": 46, "resetsAt": 1790600000 } }
/// ```
/// Times are Unix seconds. A window the plan does not have is `null`, never a `0` placeholder.
public enum UsageExport {
    public static let fileName = "usage.json"

    public static func defaultURL() -> URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        return base
            .appendingPathComponent("com.eximia.eximiabar", isDirectory: true)
            .appendingPathComponent(Self.fileName)
    }

    /// The JSON document for `snapshot`. Pure, so it can be tested without touching the disk.
    public static func encode(_ snapshot: UsageSnapshot) -> Data? {
        func window(_ w: RateWindow?) -> [String: Any] {
            guard let w else { return [:] }
            var out: [String: Any] = ["percent": (w.utilization * 10).rounded() / 10]
            if let reset = w.resetsAt { out["resetsAt"] = Int(reset.timeIntervalSince1970) }
            return out
        }
        func entry(_ w: RateWindow?) -> Any { w == nil ? NSNull() : window(w) }
        let root: [String: Any] = [
            "version": 1,
            "updatedAt": Int(snapshot.updatedAt.timeIntervalSince1970),
            "source": snapshot.source.rawValue,
            "session": entry(snapshot.session),
            "weekly": entry(snapshot.weekly),
            "opus": entry(snapshot.opus),
            "fable": entry(snapshot.fable),
        ]
        return try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
    }

    /// Best-effort: a failure to write must never affect the fetch that produced the snapshot.
    public static func write(_ snapshot: UsageSnapshot, to url: URL = UsageExport.defaultURL()) {
        guard snapshot.error == nil, let data = Self.encode(snapshot) else { return }
        try? PrivateFile.write(data, to: url)
    }
}
