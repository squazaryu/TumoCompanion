"""Actual shared progress code with a protocol-only ActivityKit host boundary.

This checks formatting/counting offline, not ActivityKit delivery or iOS layout.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="tumo-install-progress-") as directory:
    work = Path(directory)
    stub = work / "ActivityKit.swift"
    stub.write_text("public protocol ActivityAttributes: Codable { associatedtype ContentState: Codable & Hashable }\n")
    subprocess.run([
        "xcrun", "swiftc", "-swift-version", "5", "-emit-library", "-emit-module",
        "-module-name", "ActivityKit", str(stub),
        "-emit-module-path", str(work / "ActivityKit.swiftmodule"),
        "-o", str(work / "libActivityKit.dylib"),
    ], check=True, timeout=120)
    model = root / "Shared/InstallProgressDisplay.swift"
    sources = ([str(model)] if model.exists() else []) + [
        str(root / "Shared/InstallActivityAttributes.swift"),
        str(root / "scripts/fixtures/install_progress/main.swift"),
    ]
    binary = work / "install-progress"
    subprocess.run([
        "xcrun", "swiftc", "-swift-version", "5", "-Onone", "-I", str(work),
        "-L", str(work), "-lActivityKit", "-Xlinker", "-rpath", "-Xlinker", str(work),
        *sources, "-o", str(binary),
    ], check=True, timeout=120)
    subprocess.run([str(binary)], check=True, timeout=15)
