#!/usr/bin/env python3
import argparse
import pathlib
import plistlib
import shutil
import subprocess
import sys

p = argparse.ArgumentParser()
p.add_argument('--runtime', type=pathlib.Path, required=True)
p.add_argument('--output', type=pathlib.Path, required=True)
a = p.parse_args()

runtime = a.runtime.resolve()
out = a.output.resolve()
src = pathlib.Path(__file__).with_name('BrainMini.m')

if not (runtime / 'client.py').is_file():
    raise SystemExit('Missing dispatcher runtime')

if out.exists():
    if not out.is_dir() or not out.name.endswith('.app'):
        raise SystemExit('Output exists and is not a .app bundle; refusing to replace it')
    shutil.rmtree(out)

contents = out / 'Contents'
exe = contents / 'MacOS' / 'BrainMini'
exe.parent.mkdir(parents=True, exist_ok=True)

subprocess.run([
    '/usr/bin/clang',
    '-fobjc-arc',
    '-arch', 'x86_64',
    '-arch', 'arm64',
    '-Wno-incompatible-pointer-types',
    '-Wno-deprecated-declarations',
    '-framework', 'AppKit',
    '-framework', 'Foundation',
    '-framework', 'ApplicationServices',
    str(src),
    '-o', str(exe)
], check=True)

plist = {
    'CFBundleIdentifier': 'com.daybyday.brain-mini',
    'CFBundleName': 'Brain Mini',
    'CFBundleDisplayName': 'Brain Mini',
    'CFBundleExecutable': 'BrainMini',
    'CFBundlePackageType': 'APPL',
    'CFBundleShortVersionString': '1.0',
    'CFBundleVersion': '1',
    'LSUIElement': True,
    'BrainRuntime': str(runtime),
    'BrainPython': sys.executable
}
(contents / 'Info.plist').write_bytes(plistlib.dumps(plist))
subprocess.run(['/usr/bin/xattr', '-cr', str(out)], check=True)
subprocess.run(['/usr/bin/codesign', '--force', '--sign', '-', str(out)], check=True)
print(out)