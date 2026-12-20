"""Run one isolated UI shard and check the actual XCTest cases, including skips."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys


SHARDS = {
    "catalog": (
        "CatalogRefreshUITests",
        "UpdateSourceLayoutUITests/testEmptyDevCatalogCanSwitchToStableInLightMode",
        "UpdateSourceLayoutUITests/testEmptyDevCatalogCanSwitchToStableInDarkMode",
    ),
    "connection": ("ConnectionStatusUITests", "PocketIconUITests"),
    "field": ("CommunityCleanupUITests", "FieldReportsUITests", "FieldWorkflowsUITests"),
    "home": ("FirmwareReleaseLabelUITests", "LiveDeckHomeUITests"),
    "tap-controls": ("CatalogTapAreaUITests", "FolderTapAreaUITests", "SettingsTapAreaUITests"),
    "tap-forms": ("AdditionalTapAreaUITests", "FormTapAreaUITests", "ServiceTapAreaUITests"),
}


def declared_cases():
    """Our XCTest files may contain multiple classes, not always named after the file."""
    cases = set()
    for path in (Path(__file__).resolve().parents[1] / "UITests").glob("*.swift"):
        owner = None
        for line in path.read_text().splitlines():
            suite = re.match(r"^(?:final )?class (\w+)\s*:\s*XCTestCase\b", line)
            if suite:
                owner = suite[1]
            method = re.match(r"\s+(?:@MainActor )?func (test\w+)\(\)", line)
            if method and owner:
                cases.add(f"{owner}/{method[1]}()")
    return cases


def expected_cases(group):
    available = declared_cases()
    expected = set()
    for selector in SHARDS[group]:
        hits = {case for case in available if case.startswith(selector + "/") or case == selector + "()"}
        if not hits or hits & expected:
            raise ValueError(f"Missing or overlapping UI selector: {selector}")
        expected.update(hits)
    return expected


def case_ids(nodes):
    for node in nodes:
        if node.get("nodeType") == "Test Case":
            yield node["nodeIdentifier"]
        else:
            yield from case_ids(node.get("children", []))


def require_complete(summary, report, expected):
    if (not expected or summary["result"] != "Passed" or summary["skippedTests"] != 0
            or summary["failedTests"] != 0 or summary["totalTestCount"] != len(expected)
            or summary["passedTests"] != len(expected)):
        raise ValueError(f"Expected {len(expected)} passing tests without skips; "
                         f"got {summary.get('passedTests')} passes and {summary.get('skippedTests')} skips")
    observed = list(case_ids(report["testNodes"]))
    if len(observed) != len(expected) or set(observed) != expected:
        raise ValueError(f"UI case mismatch: missing={sorted(expected - set(observed))}, "
                         f"unexpected={sorted(set(observed) - expected)}")


def main(group):
    expected = expected_cases(group)
    output = Path("build") / f"UI-{group}.xcresult"
    output.parent.mkdir(exist_ok=True)
    simulator = os.environ["TUMO_CI_SIMULATOR_ID"]
    print(f"{group}: expecting {len(expected)} UI checks on {simulator}", flush=True)
    subprocess.run([
        "xcodebuild", "test", "-project", "UnleashedCompanion.xcodeproj",
        "-scheme", "UnleashedCompanion", "-configuration", "Debug",
        "-destination", f"platform=iOS Simulator,id={simulator}",
        "-jobs", os.environ["XCODE_JOBS"], "-parallel-testing-enabled", "NO",
        "-test-timeouts-enabled", "YES", "-default-test-execution-time-allowance", "480",
        "-maximum-test-execution-time-allowance", "600",
        *[f"-only-testing:UnleashedUITests/{selector}" for selector in SHARDS[group]],
        "-resultBundlePath", str(output), "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO",
    ], check=True)
    def result(kind):
        return json.loads(subprocess.check_output([
            "xcrun", "xcresulttool", "get", "test-results", kind, "--path", str(output)
        ]))
    require_complete(result("summary"), result("tests"), expected)


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in SHARDS:
        sys.exit("Choose a UI group: " + ", ".join(SHARDS))
    main(sys.argv[1])
