import Foundation
import Testing
@testable import ClaudeBarCore

/// `claude` ignores keystrokes sent before its first render, and treats an Enter written in the same
/// chunk as the command as part of a paste. Both made every `/usage` probe end in `cliTimeout`.
struct CLIProbePacingTests {
    @Test
    func usageProbeTypesTheCommandThenSubmitsWithASeparateEnter() throws {
        for steps in [CLISession.usageSteps(), CLISession.statusSteps()] {
            let typed = try #require(steps.firstIndex { $0.send == "/usage" || $0.send == "/status" })
            #expect(steps[typed].idleSeconds > 0)                    // waits for the TUI to settle
            #expect(steps[typed + 1].send == "\r")
            #expect(steps[typed + 1].pauseBefore > 0)                // Enter comes later, alone
        }
    }

    @Test
    func theRunnerWaitsForQuietAndPausesBetweenSteps() async {
        // A fake TUI: prints a banner after 0.4 s, then echoes the line it reads as `GOT[<line>]`.
        let script = "sleep 0.4; printf 'READY\\n'; read -r line; printf 'GOT[%s]\\n' \"$line\""
        let config = ClaudePTYRunner.Configuration(
            binary: "/bin/sh",
            arguments: ["-c", script],
            environment: ProcessInfo.processInfo.environment,
            workdir: FileManager.default.temporaryDirectory,
            watchdogPath: nil,
            timeout: 10)
        let started = Date()
        let result = await ClaudePTYRunner(configuration: config).run(steps: [
            .init(whenSees: "", send: "/usage", idleSeconds: 0.5),
            .init(whenSees: "", send: "\r", isTerminal: true, pauseBefore: 0.5),
        ])
        #expect(result.output.contains("GOT[/usage]"))
        #expect(Date().timeIntervalSince(started) >= 1.0)            // 0.4 banner + 0.5 idle + 0.5 pause
    }
}
