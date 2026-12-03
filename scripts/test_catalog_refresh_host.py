"""Run the real release HTTP-cache XCTest suite offline, without a device or Simulator."""
from pathlib import Path
import json
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="tumo-catalog-refresh-") as directory:
    work = Path(directory)
    logic = work / "Sources/ReleaseRefreshLogic"
    tests = work / "Tests/ReleaseRefreshLogicTests"
    logic.mkdir(parents=True)
    tests.mkdir(parents=True)
    for name in ["GitHubAPIClient.swift", "GitHubCredentials.swift"]:
        (logic / name).symlink_to(root / "Sources/Features/Updates" / name)
    catalog = root / "Sources/Features/Updates/CommunityPackCatalog.swift"
    if catalog.exists():
        (logic / catalog.name).symlink_to(catalog)
    (logic / "Cancellation.swift").write_text('''import Foundation
enum UpdateTaskCancellation {
 static func isCancellation(_ error: Error) -> Bool {
  error is CancellationError || (error as? URLError)?.code == .cancelled
 }
}
''')
    for name in ["GitHubAPIClientTests.swift", "CommunityPackCatalogTests.swift"]:
        (tests / name).write_text((root / "Tests" / name).read_text().replace(
            "@testable import UnleashedCompanion", "@testable import ReleaseRefreshLogic"))
    (work / "Package.swift").write_text('''// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "ReleaseRefreshLogic", platforms: [.macOS(.v13)], targets: [
 .target(name: "ReleaseRefreshLogic"),
 .testTarget(name: "ReleaseRefreshLogicTests", dependencies: ["ReleaseRefreshLogic"])
])
''')
    subprocess.run(["xcrun", "swift", "test", "--package-path", str(work),
                    "--scratch-path", str(work / "build"), "--jobs", "2",
                    "--enable-code-coverage", "--build-system", "native"],
                   check=True, timeout=240)
    coverage_paths = list((work / "build").rglob("ReleaseRefreshLogic.json"))
    assert len(coverage_paths) == 1, "Expected actual Swift coverage export"
    coverage = json.loads(coverage_paths[0].read_text())
    expected = {"GitHubAPIClient.swift", "CommunityPackCatalog.swift"}
    measured = set()
    for block in coverage["data"]:
        for source in block["files"]:
            name = Path(source["filename"]).name
            if name in expected:
                measured.add(name)
                percent = source["summary"]["lines"]["percent"]
                print(f"Production coverage {name}: {percent:.2f}%")
                assert percent >= 80, f"Insufficient production coverage: {name}"
    assert measured == expected
