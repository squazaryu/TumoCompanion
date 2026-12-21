"""Prevent Xcode's specific selectors from narrowing the complete unit target."""
from pathlib import Path
import json
import re
import subprocess
import sys

from ci_ui import SHARDS, expected_cases, require_complete

text = (Path(__file__).resolve().parents[1] / '.github/workflows/ios-build.yml').read_text()
commands = re.findall(r'xcodebuild test.*?CODE_SIGNING_REQUIRED=NO', text, re.S)
selections = [set(re.findall(r'-only-testing:([^\s\\]+)', command)) for command in commands]
unit = [values for values in selections if 'UnleashedTests' in values]
assert len(unit) == 1 and unit[0] == {'UnleashedTests'}, (
    'Complete unit target must run alone, without narrowing class or UI selectors', selections)
assert len(commands) == 1 and '-skip-testing:' not in commands[0]
assert 'name: Test complete unit target\n' in text
assert '  build:\n    needs: ui\n' in text
assert 'fail-fast: false' in text and 'continue-on-error:' not in text
assert 'run: python3 scripts/ci_ui.py "${{ matrix.suite }}"' in text
groups = re.search(r'^ +suite: \[([^\]]+)\]$', text, re.M)[1].split(', ')

required = {
    'CatalogRefreshUITests', 'CommunityCleanupUITests', 'FieldReportsUITests',
    'FieldWorkflowsUITests', 'ConnectionStatusUITests', 'LiveDeckHomeUITests',
    'FirmwareReleaseLabelUITests', 'PocketIconUITests',
    'UpdateSourceLayoutUITests/testEmptyDevCatalogCanSwitchToStableInLightMode',
    'UpdateSourceLayoutUITests/testEmptyDevCatalogCanSwitchToStableInDarkMode',
}
required.update({f'{area}TapAreaUITests' for area in (
    'Settings', 'Catalog', 'Folder', 'Form', 'Service', 'Additional')})
assert sorted(groups) == sorted(SHARDS)
selectors = [case for group in groups for case in SHARDS[group]]
assert len(selectors) == len(set(selectors)) and set(selectors) == required
cases = [case for group in groups for case in expected_cases(group)]
assert len(set(cases)) == len(cases) and len(cases) >= 79

# An equal count is not sufficient: a duplicated or unexpected case must fail.
expected = {'Example/a()', 'Example/b()'}
passed = dict(result='Passed', totalTestCount=2, passedTests=2, skippedTests=0, failedTests=0)
def check(summary, names):
    nodes = [{'nodeType': 'Test Case', 'nodeIdentifier': name} for name in names]
    require_complete(summary, {'testNodes': [{'children': nodes}]}, expected)

check(passed, sorted(expected))
for summary, names in [
    ({**passed, 'skippedTests': 1, 'passedTests': 1}, sorted(expected)),
    ({**passed, 'failedTests': 1, 'result': 'Failed'}, sorted(expected)),
    (passed, ['Example/a()']),
    (passed, ['Example/a()', 'Example/a()']),
    (passed, ['Example/a()', 'Other/b()']),
]:
    try:
        check(summary, names)
    except ValueError:
        continue
    raise AssertionError(f'Invalid result accepted: {summary} {names}')
print(f'Entire unit target; {len(cases)} UI cases across {len(groups)} mandatory groups')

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
