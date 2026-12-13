#!/usr/bin/env python3
"""Generate docs/THIRD_PARTY_LICENSES.md from pubspec.lock.

Stdlib only. For hosted pub.dev packages the exact locked archive is
downloaded and its LICENSE/COPYING file is classified with conservative
text heuristics. Anything not recognised is reported as UNKNOWN rather
than guessed. Results are cached under /tmp by package+version.
"""
import io, json, re, sys, tarfile, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CACHE = Path('/tmp/glucofree-license-cache.json')

def parse_lock(path):
    packages, current = {}, None
    for line in path.read_text().splitlines():
        m = re.match(r'^  ([A-Za-z0-9_]+):$', line)
        if m:
            current = m.group(1); packages[current] = {}; continue
        if current:
            m = re.match(r'^    (dependency|source|version):\s*"?([^"]+)"?$', line)
            if m: packages[current][m.group(1)] = m.group(2)
            m = re.match(r'^      path:\s*(.+)$', line)
            if m: packages[current]['path'] = m.group(1)
    return packages

def classify(text):
    t = ' '.join(text.lower().split())
    if t.startswith('mozilla public license'): return 'MPL-2.0'
    found = []
    if 'apache license' in t and 'version 2.0' in t: found.append('Apache-2.0')
    if 'gnu lesser general public license' in t: found.append('LGPL (version to verify)')
    elif 'gnu general public license' in t: found.append('GPL (version to verify)')
    if 'mozilla public license' in t: found.append('MPL-2.0')
    if 'permission is hereby granted, free of charge' in t and 'the software is provided "as is"' in t: found.append('MIT')
    if 'redistribution and use in source and binary forms' in t:
        found.append('BSD-3-Clause' if 'neither the name' in t else 'BSD-2-Clause')
    if 'permission to use, copy, modify, and/or distribute this software' in t: found.append('ISC')
    if 'zlib license' in t or 'this software is provided \'as-is\'' in t: found.append('Zlib')
    if 'the unlicense' in t or 'this is free and unencumbered software released into the public domain' in t: found.append('Unlicense')
    if 'creative commons' in t and 'cc0' in t: found.append('CC0-1.0')
    if 'eclipse public license' in t: found.append('EPL (version to verify)')
    return ' OR '.join(dict.fromkeys(found)) if found else 'UNKNOWN'

def fetch_license(name, version, cache):
    key = f'{name}@{version}'
    if key in cache: return cache[key]
    result = 'UNKNOWN'
    try:
        with urllib.request.urlopen(f'https://pub.dev/api/packages/{name}/versions/{version}', timeout=30) as r:
            archive_url = json.load(r)['archive_url']
        with urllib.request.urlopen(archive_url, timeout=60) as r:
            data = r.read()
        with tarfile.open(fileobj=io.BytesIO(data), mode='r:gz') as tar:
            candidates = [m for m in tar.getmembers() if m.isfile() and re.search(r'(^|/)(LICENSE|LICENCE|COPYING)(\..*)?$', m.name, re.I)]
            candidates.sort(key=lambda m: (m.name.count('/'), len(m.name)))
            texts = []
            for member in candidates[:1]:
                f = tar.extractfile(member)
                if f: texts.append(f.read().decode('utf-8', 'replace'))
            if texts: result = classify('\n'.join(texts))
    except Exception as exc:
        print(f'warning: {key}: {exc}', file=sys.stderr)
    cache[key] = result
    return result

def main():
    packages = parse_lock(ROOT / 'pubspec.lock')
    cache = json.loads(CACHE.read_text()) if CACHE.exists() else {}
    rows = []
    for name in sorted(packages):
        info = packages[name]
        dep, source, version = info.get('dependency',''), info.get('source',''), info.get('version','')
        use = {'direct main':'runtime (direct)','direct dev':'dev (direct)','transitive':'transitive'}.get(dep, dep)
        if source == 'hosted':
            license_id = fetch_license(name, version, cache)
            origin = f'[pub.dev](https://pub.dev/packages/{name}/versions/{version})'
        elif source == 'path':
            license_id, origin = 'MIT', f"`{info.get('path','')}` (OpenGlucose)"
        elif source == 'sdk':
            license_id, origin = 'BSD-3-Clause', 'Flutter SDK'
        else:
            license_id, origin = 'UNKNOWN', source
        rows.append((name, version, use, license_id, origin))
    CACHE.write_text(json.dumps(cache, indent=2, sort_keys=True))
    unknown = [r for r in rows if 'UNKNOWN' in r[3] or 'verify' in r[3]]
    lines = []
    lines.append('# Third-party licenses\n')
    lines.append('GlucoFree itself is licensed under GPL-3.0-only (see `LICENSE`).')
    lines.append('This inventory records third-party components resolved at the time of')
    lines.append('generation. It is a technical inventory, not legal advice.\n')
    lines.append('## How this file is generated\n')
    lines.append('Run `python3 tool/license_inventory.py` after changing dependencies.')
    lines.append('The script parses `pubspec.lock`, downloads each exact hosted archive')
    lines.append('from pub.dev, and classifies its LICENSE/COPYING text with conservative')
    lines.append('heuristics. Unrecognised texts are marked `UNKNOWN`, never guessed.')
    lines.append('Native, asset and service entries below are maintained manually in the')
    lines.append('same script and must be reviewed when those components change.\n')
    lines.append(f'## Pub packages ({len(rows)} resolved)\n')
    lines.append('| Package | Version | Use | License (SPDX where identified) | Source |')
    lines.append('|---|---:|---|---|---|')
    for name, version, use, license_id, origin in rows:
        lines.append(f'| {name} | {version} | {use} | {license_id} | {origin} |')
    lines.append('\n## Vendored source\n')
    lines.append('| Component | Version/revision | Use | License | Source |')
    lines.append('|---|---|---|---|---|')
    revision = (ROOT/'third_party/openglucose/REVISION').read_text().strip()
    lines.append(f'| OpenGlucose packages (cgm_aidex, cgm_ble, cgm_ble_flutter, cgm_core) | {revision} | runtime | MIT | `third_party/openglucose/` (see its LICENSE and NOTICE.md) |')
    lines.append('\n## Native and build components\n')
    lines.append('| Component | Version | Use | License | Source / notes |')
    lines.append('|---|---:|---|---|---|')
    lines += [
      '| Flutter / Dart SDK | >=3.50.1 / ^3.14.0 | runtime + build | BSD-3-Clause | Flutter SDK |',
      '| Android Gradle Plugin | 9.3.1 | build | Apache-2.0 | `android/settings.gradle.kts` |',
      '| Kotlin Android plugin | 2.4.20 | build | Apache-2.0 | `android/settings.gradle.kts` |',
      '| Flutter Gradle plugin | 1.0.0 | build | BSD-3-Clause | `android/settings.gradle.kts` |',
      '| Google ML Kit Text Recognition | 16.0.1 | Android runtime | Proprietary — Google ML Kit terms (no SPDX) | `android/app/build.gradle.kts`; verify redistribution terms before binary distribution |',
      '| iOS system frameworks / widget extension | — | iOS runtime | Apple platform terms | No Podfile, Podfile.lock or Package.swift in repo; no third-party iOS pods declared |',
      '| Node.js runtime (server) | 24.x on Render | server runtime | MIT | No `package.json`; server uses only Node built-in modules |',
    ]
    lines.append('\n## GitHub Actions (build-time only)\n')
    lines.append('| Action | Version | License |')
    lines.append('|---|---:|---|')
    lines += [
      '| actions/checkout | v5 | MIT |',
      '| actions/setup-node | v4 | MIT |',
      '| actions/configure-pages | v5 | MIT |',
      '| actions/upload-pages-artifact | v4 | MIT |',
      '| actions/deploy-pages | v4 | MIT |',
      '| subosito/flutter-action | v2 | MIT |',
      '| gitleaks/gitleaks-action | v2 | MIT (Gitleaks itself MIT; check action terms for organisation use) |',
    ]
    lines.append('\n## Fonts and assets\n')
    lines.append('| Asset | License | Notes |')
    lines.append('|---|---|---|')
    lines += [
      '| Roboto (`assets/report/roboto-*.ttf`) | Apache-2.0 | License text in `assets/report/roboto_license.txt` |',
      '| Instrument Sans (`site/assets/instrument-sans.woff2`) | OFL-1.1 | License text in `site/assets/instrument-sans-OFL.txt` |',
      '| Alert sounds (`assets/sounds/*.wav`, `android/app/src/main/res/raw/monitor_*.wav`) | UNKNOWN | Origin not documented in repo — confirm author/license before distribution |',
      '| App icons, widget previews, launch images, site/web icons (PNG/ICO) | UNKNOWN | Presumed project artwork; confirm authorship/license and record it here |',
      '| Dexcom intermediate CA certificate (`certs/dexcom_cert1.pem/.der`) | UNKNOWN / vendor material | Public certificate, not a private key; origin and redistribution terms to confirm via Dexcom partner process (see `certs/README.md`) |',
    ]
    lines.append('\n## Items to verify\n')
    if unknown:
        lines.append('Pub packages whose license could not be identified automatically:')
        lines.append('')
        for name, version, use, license_id, origin in unknown:
            lines.append(f'- {name} {version} ({use}): {license_id}')
        lines.append('')
    lines += [
      '- Alert sounds and artwork: document origin and license (see table above).',
      '- Google ML Kit: confirm current terms allow the intended distribution model alongside GPL-3.0-only app code; proprietary binary components need particular care.',
      '- Dexcom certificate material: confirm redistribution/use rights through the official partner process.',
      '- Before a binary release, include required copyright/attribution notices in the app (for example via Flutter `LicenseRegistry` / `showLicensePage`) and re-run this inventory on the exact release lockfile.',
      '- Permissive licenses (MIT, BSD, Apache-2.0, ISC, Zlib) are generally compatible with GPL-3.0 distribution when their notice conditions are preserved; reciprocal or proprietary components above need explicit review. This is a technical summary, not legal advice.',
      '',
    ]
    out = ROOT / 'docs/THIRD_PARTY_LICENSES.md'
    out.parent.mkdir(exist_ok=True)
    out.write_text('\n'.join(lines))
    print(f'wrote {out} with {len(rows)} pub packages, {len(unknown)} unknown/to-verify')

if __name__ == '__main__':
    main()
