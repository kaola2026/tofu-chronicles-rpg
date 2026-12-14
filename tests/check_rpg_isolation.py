#!/usr/bin/env python3
import hashlib
import json
from pathlib import Path
import subprocess
import sys

project = Path(__file__).resolve().parents[1]
snapshot = json.loads(Path(sys.argv[1]).read_text())
original = Path(sys.argv[2])
failures = []


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None


for relative, expected in snapshot['original_files'].items():
    if digest(original / relative) != expected:
        failures.append('original file changed: ' + relative)
for filename, expected in snapshot['zips'].items():
    if digest(Path(filename)) != expected:
        failures.append('original package changed: ' + filename)
for filename, expected in snapshot['saves'].items():
    if digest(Path(filename)) != expected:
        failures.append('original save changed: ' + filename)
save_root = Path(snapshot['save_dir'])
current_saves = {str(path) for path in save_root.rglob('*') if path.is_file()}
if current_saves != set(snapshot['saves']):
    failures.append('original save directory file set changed')
for args, expected in [(['rev-parse', 'HEAD'], snapshot['git_head']), (['status', '--porcelain'], snapshot['git_status'].strip())]:
    actual = subprocess.check_output(['git', *args], cwd=original, text=True).strip()
    if actual != expected:
        failures.append('original git state changed: ' + ' '.join(args))
subprocess.run(['git', 'diff', '--exit-code', snapshot['git_head'], '--', 'core', 'view', 'data'], check=True, cwd=project)
if failures:
    print('\n'.join(failures))
    sys.exit(1)
print('ISOLATION OK original project files=%d packages=%d saves=%d; main HEAD/status unchanged; core/view/data byte-identical' % (
    len(snapshot['original_files']), len(snapshot['zips']), len(snapshot['saves'])))
