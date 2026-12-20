"""Prevent Xcode's specific selectors from narrowing the complete unit target."""
from pathlib import Path
import json
import re
import subprocess
import sys

text = (Path(__file__).resolve().parents[1] / '.github/workflows/ios-build.yml').read_text()
commands = re.findall(r'xcodebuild test.*?CODE_SIGNING_REQUIRED=NO', text, re.S)
selections = [set(re.findall(r'-only-testing:([^\s\\]+)', command)) for command in commands]
unit = [values for values in selections if 'UnleashedTests' in values]
assert len(unit) == 1 and unit[0] == {'UnleashedTests'}, (
    'Complete unit target must run alone, without narrowing class or UI selectors', selections)
ui = [values for values in selections if any(value.startswith('UnleashedUITests/') for value in values)]
assert len(ui) == 1 and not any(value.startswith('UnleashedTests') for value in ui[0])
assert {'UnleashedUITests/CommunityCleanupUITests', 'UnleashedUITests/FieldReportsUITests',
        'UnleashedUITests/FieldWorkflowsUITests',
        'UnleashedUITests/ConnectionStatusUITests', 'UnleashedUITests/LiveDeckHomeUITests',
        'UnleashedUITests/PocketIconUITests'} <= ui[0]
assert 'name: Test complete unit target\n' in text
assert 'name: Test critical package channel and field UI\n' in text
tap_suites = {f'UnleashedUITests/{area}TapAreaUITests'
              for area in ('Settings', 'Catalog', 'Folder', 'Form', 'Service', 'Additional')}
assert tap_suites <= ui[0], ('Missing hit-area regression tests', tap_suites - ui[0])
print('Complete unit target and critical UI use independent Xcode invocations')

assert 'runs-on: xcode-27' in text
assert 'python3 scripts/select_ci_simulator.py "$SDK_VERSION"' in text
runtime = 'com.apple.CoreSimulator.SimRuntime.iOS-'
phone = {'isAvailable': True, 'name': 'iPhone 17', 'udid': 'standard'}
devices = {
    runtime + '26-2': [dict(phone, udid='old')],
    runtime + '27-0': [phone, dict(phone, name='iPhone 17e', udid='z')],
    runtime + '27-1': [dict(phone, name='iPhone Duo'), dict(phone, isAvailable=False)],
    runtime + '27-2': [dict(phone, udid='new')],
    runtime + '27-10': [dict(phone, udid='newest')],
}


def check_destination(sdk, inventory, expected):
    result = subprocess.run(
        [sys.executable, str(Path(__file__).with_name('select_ci_simulator.py')), sdk],
        input=json.dumps({'devices': inventory}), text=True, capture_output=True)
    assert (result.returncode == 0) == (expected is not None), result.stderr
    assert result.stdout.strip() == (expected or ''), result.stdout


check_destination('27.1', devices, 'standard')
check_destination('27.2', devices, 'new')
check_destination('27.10', devices, 'newest')
check_destination('26.2', devices, None)
check_destination('27.0', {runtime + '26-2': [phone]}, None)
check_destination('27.0', {runtime + '27-0': [dict(phone, isAvailable=False)]}, None)
print('CI uses an available iOS 27 phone and rejects a mismatched SDK/runtime')
