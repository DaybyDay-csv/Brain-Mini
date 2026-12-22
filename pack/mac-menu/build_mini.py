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

resources = contents / 'Resources'
resources.mkdir(parents=True, exist_ok=True)
assets = src.with_name('assets')
for asset_name in ('AppIcon.icns', 'Logo.png', 'Logo@2x.png', 'LogoMenuTemplate.png', 'LogoMenuTemplate@2x.png'):
    asset = assets / asset_name
    if asset.is_file():
        shutil.copy2(asset, resources / asset_name)

plist = {
    'CFBundleIdentifier': 'com.daybyday.brain-mini',
    'CFBundleName': 'Brain Mini',
    'CFBundleDisplayName': 'Brain Mini',
    'CFBundleExecutable': 'BrainMini',
    'CFBundlePackageType': 'APPL',
    'CFBundleShortVersionString': '1.0',
    'CFBundleVersion': '2',
    'CFBundleIconFile': 'AppIcon',
    'NSHighResolutionCapable': True,
    'NSAppleEventsUsageDescription': 'Brain Mini usa System Events para activar o desactivar Turbo Boost y ajustar el modo diario.',
    'LSUIElement': True,
    'BrainRuntime': str(runtime),
    'BrainPython': sys.executable
}
(contents / 'Info.plist').write_bytes(plistlib.dumps(plist))
for attr in ('com.apple.FinderInfo', 'com.apple.fileprovider.fpfs#P'):
    subprocess.run(['/usr/bin/xattr', '-d', attr, str(out)], capture_output=True)
subprocess.run(['/usr/bin/xattr', '-cr', str(out)], check=True)
subprocess.run(['/usr/bin/codesign', '--force', '--sign', '-', str(out)], check=True)
print(out)