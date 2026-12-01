"""Actual panel configuration codec/model, offline and without BLE or a device."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="tumo-panels-") as directory:
    binary = Path(directory) / "panels"
    model = root / "Sources/Features/Settings/FlipperPanelModel.swift"
    subprocess.run([
        "xcrun", "swiftc", "-swift-version", "5", "-Onone",
        *([str(model)] if model.exists() else []),
        str(root / "scripts/fixtures/flipper_panels/main.swift"), "-o", str(binary),
    ], check=True, timeout=120)
    subprocess.run([str(binary)], check=True, timeout=15)
