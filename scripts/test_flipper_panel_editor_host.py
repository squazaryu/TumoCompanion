"""Actual editor state machine with an owned fake device and in-memory backup."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="tumo-panel-editor-") as directory:
    binary = Path(directory) / "editor"
    editor = root / "Sources/Features/Settings/FlipperPanelEditor.swift"
    subprocess.run([
        "xcrun", "swiftc", "-swift-version", "5", "-Onone", "-parse-as-library",
        str(root / "Sources/Features/Settings/FlipperPanelModel.swift"),
        *([str(editor)] if editor.exists() else []),
        str(root / "scripts/fixtures/flipper_panel_editor/main.swift"), "-o", str(binary),
    ], check=True, timeout=120)
    subprocess.run([str(binary)], check=True, timeout=30)
