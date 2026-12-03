"""Compile the actual pure firmware presentation models and run their real XCTest."""
from pathlib import Path
import json
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]


def declaration(text, signature):
    start = text.index(signature)
    end = text.index("{", start) + 1
    depth = 1
    while depth:
        depth += (text[end] == "{") - (text[end] == "}")
        end += 1
    return text[start:end]


with tempfile.TemporaryDirectory(prefix="tumo-firmware-labels-") as directory:
    work = Path(directory)
    logic = work / "Sources/FirmwarePresentation"
    tests = work / "Tests/FirmwarePresentationTests"
    logic.mkdir(parents=True)
    tests.mkdir(parents=True)
    library = (root / "Sources/Features/Updates/FirmwareLibrary.swift").read_text()
    models = "\n\n".join(declaration(library, name) for name in [
        "struct FirmwareRelease:", "struct FirmwareVersionGroup:", "enum FirmwareReleaseGrouping {"])
    model_text = "import Foundation\n" + models + "\n"
    (logic / "FirmwareModel.swift").write_text(model_text)
    routing = (root / "Sources/Features/Updates/TumoflipFirmwareRouting.swift").read_text()
    (logic / "Channel.swift").write_text("import Foundation\n" + declaration(
        routing, "enum TumoflipFirmwareChannel:"))
    (tests / "FirmwareReleaseLabelTests.swift").write_text(
        (root / "Tests/FirmwareReleaseLabelTests.swift").read_text().replace(
            "@testable import UnleashedCompanion", "@testable import FirmwarePresentation"))
    (work / "Package.swift").write_text('''// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "FirmwarePresentation", platforms: [.macOS(.v13)], targets: [
 .target(name: "FirmwarePresentation"),
 .testTarget(name: "FirmwarePresentationTests", dependencies: ["FirmwarePresentation"])
])
''')
    subprocess.run(["xcrun", "swift", "test", "--package-path", str(work),
                    "--scratch-path", str(work / "build"), "--jobs", "2",
                    "--enable-code-coverage", "--build-system", "native"],
                   check=True, timeout=240)
    start = model_text.index("var catalogLabel:")
    body = declaration(model_text, "var catalogLabel:")
    first_line = model_text[:start].count("\n") + 1
    last_line = first_line + body.count("\n")
    reports = list((work / "build").rglob("FirmwarePresentation.json"))
    assert len(reports) == 1
    covered_lines = {}
    for block in json.loads(reports[0].read_text())["data"]:
        for source in block["files"]:
            if Path(source["filename"]).name != "FirmwareModel.swift":
                continue
            for line, _, count, has_count, _, *gap in source["segments"]:
                if first_line <= line <= last_line and has_count and not (gap and gap[0]):
                    covered_lines[line] = covered_lines.get(line, False) or count > 0
    assert covered_lines
    percent = 100 * sum(covered_lines.values()) / len(covered_lines)
    print(f"Actual catalogLabel executable-line coverage: {percent:.2f}%")
    assert percent >= 80
