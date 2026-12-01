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
print("Install progress presentation cases passed")
