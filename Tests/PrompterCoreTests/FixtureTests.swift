import Foundation
import Testing
@testable import PrompterCore

/// Replays every recorded take in Fixtures/ and checks it against its expectations.
/// A tracker change that makes any fixture worse fails CI.
///
/// Layout: Fixtures/<take>/script.md, Fixtures/<take>/<engine>.jsonl, Fixtures/<take>/expect.json
struct Expectation: Codable {
    var minCoverage: Double
    var maxStalls: Int
    var maxJumps: Int?
}

@Suite struct FixtureTests {
    static var takeDirs: [URL] {
        guard let root = Bundle.module.url(forResource: "Fixtures", withExtension: nil),
              let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        else { return [] }
        return items.filter { $0.hasDirectoryPath }.sorted { $0.path < $1.path }
    }

    @Test(arguments: takeDirs)
    func takeMeetsExpectations(dir: URL) throws {
        let script = Script(try String(contentsOf: dir.appendingPathComponent("script.md"), encoding: .utf8))
        let expect = try JSONDecoder().decode(Expectation.self,
                                              from: Data(contentsOf: dir.appendingPathComponent("expect.json")))
        let logs = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jsonl" }
        #expect(!logs.isEmpty)
        for url in logs {
            let log = try TakeLog.readJSONL(Data(contentsOf: url))
            let r = Replay.run(script: script, updates: log.updates)
            let name = "\(dir.lastPathComponent)/\(url.lastPathComponent)"
            #expect(r.coverage >= expect.minCoverage, "\(name): coverage \(r.coverage)")
            #expect(r.stalls.count <= expect.maxStalls, "\(name): \(r.stalls.count) stalls")
            if let maxJumps = expect.maxJumps {
                #expect(r.jumps <= maxJumps, "\(name): \(r.jumps) jumps")
            }
        }
    }
}
