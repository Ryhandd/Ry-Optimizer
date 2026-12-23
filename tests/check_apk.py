"""Checks RyOptimizer.apk against the module: same version, same UI files, and no Android API
newer than minSdk outside code that is guarded by a version check.
Usage: python tests/check_apk.py   (needs ANDROID_HOME with build-tools and platforms/android-36)"""
import glob, os, re, subprocess, sys, tempfile, zipfile
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SDK = os.environ.get('ANDROID_HOME') or os.environ.get('ANDROID_SDK_ROOT') or 'D:/Android/Sdk'
APK = os.path.join(ROOT, 'RyOptimizer.apk')
bt = max(glob.glob(os.path.join(SDK, 'build-tools', '*')), key=lambda p: [int(x) for x in re.findall(r'\d+', os.path.basename(p))])
tool = lambda n: next(p for p in (os.path.join(bt, n), os.path.join(bt, n + '.exe')) if os.path.exists(p))
run = lambda *a: subprocess.run(a, capture_output=True, text=True, encoding='utf-8', errors='replace', check=True).stdout
errors = []

# 1. Version
prop = dict(l.split('=', 1) for l in open(os.path.join(ROOT, 'module.prop'), encoding='utf-8').read().splitlines() if '=' in l)
badging = run(tool('aapt2'), 'dump', 'badging', APK)
code, name = re.search(r"versionCode='(\d+)' versionName='([^']+)'", badging).groups()
if (code, 'v' + name) != (prop['versionCode'], prop['version']):
    errors.append(f"APK is v{name} ({code}) but module.prop is {prop['version']} ({prop['versionCode']}): run android/build.sh")

# 2. The UI inside the APK is the current webroot
norm = lambda b: b.replace(b'\r\n', b'\n')
with zipfile.ZipFile(APK) as z:
    inside = {n[len('assets/webroot/'):]: norm(z.read(n)) for n in z.namelist() if n.startswith('assets/webroot/')}
    dex = z.read('classes.dex')
web = os.path.join(ROOT, 'webroot')
disk = {os.path.relpath(os.path.join(d, f), web).replace(os.sep, '/'): norm(open(os.path.join(d, f), 'rb').read())
        for d, _, fs in os.walk(web) for f in fs}
for f in sorted(set(inside) | set(disk)):
    if inside.get(f) != disk.get(f):
        errors.append(f'webroot/{f} differs from the copy in the APK: run android/build.sh')

# 3. API levels. Guarded classes: Bars$V30, Tiles$V33.
min_sdk = int(re.search(r"(?:minSdkVersion|sdkVersion):'(\d+)'", badging).group(1))
since, supers = {}, {}
for c in ET.parse(os.path.join(SDK, 'platforms', 'android-36', 'data', 'api-versions.xml')).getroot().iter('class'):
    cn, cs = c.get('name'), int(c.get('since', 1).split('.')[0])
    since[cn] = cs
    supers[cn] = [e.get('name') for e in c if e.tag in ('extends', 'implements')]
    for m in c:
        if m.tag in ('method', 'field'):
            since[cn + '.' + m.get('name')] = max(cs, int(m.get('since', cs).split('.')[0]) if m.get('since') else cs)
def level(cls, member):
    if cls + '.' + member in since: return since[cls + '.' + member]
    return max([level(s, member) for s in supers.get(cls, [])] or [0])
tmp = os.path.join(tempfile.mkdtemp(), 'classes.dex')
open(tmp, 'wb').write(dex)
owner, used = '', 0
for line in run(tool('dexdump'), '-d', tmp).splitlines():
    m = re.match(r"\s+Class descriptor\s+: 'L([^;]+);'", line)
    if m: owner = m.group(1); continue
    m = re.search(r"(?:invoke|[is](?:get|put))\S* .*?L(android/[^;]+);\.([^:]+):(\S+)", line)
    if not m: continue
    used += 1
    member = m.group(2) + (m.group(3) if m.group(3).startswith('(') else '')   # methods are listed with their signature
    lv, guard = level(m.group(1), member), re.search(r'\$V(\d\d)', owner)
    if lv > max(min_sdk, int(guard.group(1)) if guard else 0):
        errors.append(f'{owner} uses {m.group(1)}.{m.group(2)} (API {lv}) but minSdk is {min_sdk}')
if used < 50: errors.append(f'API check looked at only {used} calls, dexdump format changed?')

if errors:
    print('\n'.join('ERROR: ' + e for e in sorted(set(errors)))); sys.exit(1)
print(f'apk ok: v{name} ({code}), {len(disk)} UI files match, {used} Android API uses fit API {min_sdk}+')
