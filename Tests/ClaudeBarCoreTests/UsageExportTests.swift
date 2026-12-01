import Foundation
import Testing
@testable import ClaudeBarCore

struct UsageExportTests {
    private func snapshot() throws -> UsageSnapshot {
        let json = """
        { "five_hour": null,
          "seven_day": { "utilization": 28.44, "resets_at": "2026-12-08T07:00:00.000Z" },
          "limits": [ { "kind": "weekly_scoped", "percent": 46, "resets_at": "2026-12-08T07:00:00.000Z",
                        "scope": { "model": { "display_name": "Fable" } } } ] }
        """
        return UsageSnapshot.from(
            try UsageFetcher.decode(Data(json.utf8)),
            identity: nil,
            now: Date(timeIntervalSince1970: 1_790_000_000))
    }

    @Test
    func documentCarriesPercentagesAndNullsForMissingWindows() throws {
        let data = try #require(UsageExport.encode(try snapshot()))
        let doc = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(doc["version"] as? Int == 1)
        #expect(doc["updatedAt"] as? Int == 1_790_000_000)
        #expect(doc["source"] as? String == "oauth")
        #expect(doc["session"] is NSNull)                                  // no 5h window → null, not 0
        #expect(doc["opus"] is NSNull)
        let weekly = try #require(doc["weekly"] as? [String: Any])
        #expect(weekly["percent"] as? Double == 28.4)                      // rounded to 0.1
        let fable = try #require(doc["fable"] as? [String: Any])
        #expect(fable["percent"] as? Double == 46)
        #expect(fable["resetsAt"] as? Int != nil)
    }

    @Test
    func neverLeaksAccountOrCredentialFields() throws {
        let data = try #require(UsageExport.encode(try snapshot()))
        let text = String(decoding: data, as: UTF8.self).lowercased()
        for forbidden in ["token", "email", "account", "secret", "refresh"] {
            #expect(!text.contains(forbidden))
        }
    }

    @Test
    func writesAnOwnerOnlyFileAndSkipsFailedSnapshots() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("usage-export-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent(UsageExport.fileName)

        UsageExport.write(try snapshot(), to: url)
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        #expect((attrs[.posixPermissions] as? NSNumber)?.int16Value == 0o600)

        let before = try Data(contentsOf: url)
        let failed = UsageSnapshot(
            session: nil, weekly: RateWindow(utilization: 99, resetsAt: nil, windowMinutes: 10080),
            sonnet: nil, dailyRoutines: nil, extraUsage: nil, plan: nil,
            updatedAt: Date(), source: .oauth, error: .networkError("boom"))
        UsageExport.write(failed, to: url)                                  // must not clobber
        #expect(try Data(contentsOf: url) == before)
    }
}
