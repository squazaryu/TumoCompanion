"""Choose a predictable phone on the Xcode 27 runner, never a legacy runtime."""
import json
import re
import sys


def select_phone(devices, sdk):
    if not re.fullmatch(r"27\.\d+(?:\.\d+)?", sdk):
        raise ValueError(f"Expected the iOS 27 simulator SDK, got {sdk!r}")
    sdk_version = tuple(map(int, sdk.split(".")[:2]))
    # Use a standard phone viewport regardless of the runner's generated UDIDs.
    models = ("iPhone 17", "iPhone 17e", "iPhone 18 Pro")
    candidates = []
    for runtime, entries in devices.items():
        match = re.fullmatch(r"com\.apple\.CoreSimulator\.SimRuntime\.iOS-27-(\d+)(?:-\d+)?", runtime)
        if not match or (27, int(match[1])) > sdk_version:
            continue
        for device in entries:
            name = device["name"]
            if device.get("isAvailable") and name in models:
                candidates.append((int(match[1]), -models.index(name), name, device["udid"]))
    if not candidates:
        raise ValueError(f"No compatible iOS 27 iPhone on the runner (SDK {sdk})")
    minor, _, name, udid = max(candidates)
    print(f"CI destination: {name}, iOS 27.{minor} (SDK {sdk})", file=sys.stderr)
    return udid


if __name__ == "__main__":
    try:
        print(select_phone(json.load(sys.stdin)["devices"], sys.argv[1]))
    except ValueError as exc:
        sys.exit(str(exc))
