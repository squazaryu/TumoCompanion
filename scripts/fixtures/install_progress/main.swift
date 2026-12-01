import Foundation

typealias State = InstallActivityAttributes.ContentState

// Internal work units must never look like file counts in the tiny island.
let weighted = State(current: 2_500, total: 10_000, detail: "plugin.fap", phase: .running)
precondition(weighted.compactProgressText == "25%", "raw work units leaked into compact Live Activity")
let community = State(current: 1_000, total: 2_000, detail: "asset.bin", phase: .running)
precondition(community.compactProgressText == "50%")
let nearly = State(current: 999, total: 1_000, detail: "Checking", phase: .running)
precondition(nearly.progressText == "99%", "unfinished work rounded up to 100%")
precondition(State(current: 1, total: 1, detail: "Done", phase: .succeeded).compactProgressText == "✓")
let files = State(current: 18, total: 145, detail: "one.fap", phase: .running, unit: .files)
precondition(files.display.counter == "18 / 145 files")
precondition(files.compactProgressText == "12%")
let work = State(current: 2_500, total: 10_000, detail: "one.fap", phase: .running, unit: .work)
precondition(work.display.counter == nil)
for unit in [InstallProgressUnit.bytes, .files, .work, .indeterminate] {
    for current in [Int.min, -1, 0, 1, 999, Int.max - 1, Int.max] {
        for total in [Int.min, -1, 0, 1, 1_000, Int.max] {
            let display = InstallProgressDisplay(current: current, total: total, unit: unit)
            precondition(display.fraction.isFinite && (0...1).contains(display.fraction))
            precondition(display.percentage.count <= 4)
            if display.isIndeterminate {
                precondition(display.percentage == "…")
            } else if max(0, current) < max(0, total) {
                precondition(display.percentage != "100%")
            }
        }
    }
}
let unknown = State(current: 12_345, total: 0, detail: "Downloading", phase: .running, unit: .bytes, stage: .downloading)
precondition(unknown.display.isIndeterminate && unknown.progressText == "…")
precondition(unknown.display.counter != nil && !unknown.display.counter!.contains(" / "))
let bytes = State(current: 2_500_000, total: 10_000_000, detail: "pack.zip", phase: .running, unit: .bytes)
precondition(bytes.compactProgressText == "25%")
precondition(bytes.display.counter!.count < 32)
let legacyJSON = #"{"current":5000,"total":10000,"detail":"old.fap","phase":"running"}"#.data(using: .utf8)!
let legacy = try JSONDecoder().decode(State.self, from: legacyJSON)
precondition(legacy.compactProgressText == "50%" && legacy.display.counter == nil)
let malformedJSON = #"{"current":-100,"total":0,"detail":"old","phase":"running"}"#.data(using: .utf8)!
let malformed = try JSONDecoder().decode(State.self, from: malformedJSON)
precondition(malformed.fraction == 0 && malformed.display.isIndeterminate)
let decoded = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(unknown))
precondition(decoded == unknown)
print("Install progress presentation cases passed")
