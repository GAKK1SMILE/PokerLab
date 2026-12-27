#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import json, pathlib, re, subprocess, xml.etree.ElementTree as ET
root = pathlib.Path.cwd()
for document in [root/'README.md', *root.glob('docs/*.md')]:
    missing = [url for url in re.findall(r'\]\(([^)]*)\)',document.read_text())
               if '://' not in url and not (document.parent/url).exists()]
    if missing:
        raise SystemExit(f'{document.name} 未找到 {missing}')
c = json.loads((root/'PokerLab-Levels.json').read_text())
files = list(root.glob('Sources/Content/Guides/*.json'))
ids = {key for file in files for key in json.loads(file.read_text())['lessons']}
assert len(files) == 18 and ids == {l['id'] for l in c['levels']}
project = json.loads(subprocess.check_output(['plutil','-convert','json','-o','-','PokerLab.xcodeproj/project.pbxproj']))
objects = project['objects']
for item in objects.values():
    if item['isa'] == 'PBXFileReference' and item['sourceTree'] == 'SOURCE_ROOT':
        assert (root/item['path']).exists(),item
    for field in ['fileRef','productRef','buildConfigurationList','productReference','mainGroup','productRefGroup','package']:
        if field in item:
            assert item[field] in objects
    for field in ['children','files','buildConfigurations','buildPhases','targets','packageProductDependencies','packageReferences']:
        assert all(ref in objects for ref in item.get(field,[]))
for ref in ET.parse('PokerLab.xcodeproj/xcshareddata/xcschemes/PokerLab.xcscheme').findall('.//BuildableReference'):
    target = objects[ref.attrib['BlueprintIdentifier']]
    assert target['name'] == ref.attrib['BlueprintName']
    assert target['productName']+'.app' == ref.attrib['BuildableName']
print('文档链接、专题清单、工程引用和 Scheme 目标一致')
PY
