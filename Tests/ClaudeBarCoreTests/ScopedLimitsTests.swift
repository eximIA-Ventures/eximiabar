import Foundation
import Testing
@testable import ClaudeBarCore

/// The per-model weekly caps (Fable, Opus…) arrive as `kind == "weekly_scoped"` rows of `limits[]`,
/// not as `seven_day_<model>` keys. Fixture shape taken from a live `/api/oauth/usage` response
/// (values and timestamps are made up).
struct ScopedLimitsTests {
    private let live = """
    {
      "five_hour": null,
      "seven_day": { "utilization": 29.0, "resets_at": "2026-12-08T07:00:00.000Z" },
      "seven_day_opus": null,
      "limits": [
        { "kind": "weekly_all", "group": "weekly", "percent": 29, "severity": "normal",
          "resets_at": "2026-12-08T07:00:00.000Z", "scope": null, "is_active": false },
        { "kind": "weekly_scoped", "group": "weekly", "percent": 46, "severity": "normal",
          "resets_at": "2026-12-08T07:00:00.000Z",
          "scope": { "model": { "id": null, "display_name": "Fable" }, "surface": null },
          "is_active": true }
      ]
    }
    """

    @Test
    func fableComesFromTheScopedLimitRow() throws {
        let snapshot = UsageSnapshot.from(try UsageFetcher.decode(Data(live.utf8)))
        #expect(snapshot.fable?.utilization == 46)
        #expect(snapshot.fable?.windowMinutes == 10080)
        #expect(snapshot.fable?.resetsAt != nil)
        #expect(snapshot.weekly.utilization == 29)      // the unscoped row is not mistaken for Fable
        #expect(snapshot.opus == nil)                   // no Opus row → no 0% placeholder
        #expect(snapshot.session == nil)                // five_hour null stays "no 5h window"
    }

    @Test
    func opusFallsBackToItsScopedRowToo() throws {
        let json = """
        { "seven_day": { "utilization": 10 },
          "limits": [ { "kind": "weekly_scoped", "percent": 7.5, "resets_at": null,
                        "scope": { "model": { "display_name": "opus" } } } ] }
        """
        let snapshot = UsageSnapshot.from(try UsageFetcher.decode(Data(json.utf8)))
        #expect(snapshot.opus?.utilization == 7.5)      // matched ignoring case
        #expect(snapshot.fable == nil)
    }

    @Test
    func theDedicatedKeyStillWinsOverTheLimitsRow() throws {
        let json = """
        { "seven_day": { "utilization": 10 },
          "seven_day_fable": { "utilization": 12 },
          "limits": [ { "kind": "weekly_scoped", "percent": 99,
                        "scope": { "model": { "display_name": "Fable" } } } ] }
        """
        let snapshot = UsageSnapshot.from(try UsageFetcher.decode(Data(json.utf8)))
        #expect(snapshot.fable?.utilization == 12)
    }

    @Test
    func aMalformedRowIsDroppedNotFatal() throws {
        let json = """
        { "seven_day": { "utilization": 10 },
          "limits": [ "junk", 42, { "kind": 7, "percent": "x" },
                      { "kind": "weekly_scoped", "percent": 31,
                        "scope": { "model": { "display_name": "Fable" } } } ] }
        """
        let snapshot = UsageSnapshot.from(try UsageFetcher.decode(Data(json.utf8)))
        #expect(snapshot.fable?.utilization == 31)
        #expect(snapshot.weekly.utilization == 10)
    }

    @Test
    func aMissingLimitsKeyChangesNothing() throws {
        let snapshot = UsageSnapshot.from(
            try UsageFetcher.decode(Data(#"{ "seven_day": { "utilization": 10 } }"#.utf8)))
        #expect(snapshot.fable == nil)
        #expect(snapshot.opus == nil)
    }
}
