#!/usr/bin/env python3
"""Quick, read-only catalog audit and generator work list."""
import json, sys, pathlib
root = pathlib.Path(__file__).resolve().parents[1]
c = json.loads((root / 'PokerLab-Levels.json').read_text())
levels = {l['id']:l for l in c["levels"]}
assert sorted(i for batch in c["buildBatches"] for i in batch["levelIds"]) == sorted(levels)
assert {l["moduleId"] for l in c["levels"]} == {m["id"] for m in c["modules"]}
assert {m["areaId"] for m in c["modules"]} == {a["id"] for a in c["areas"]}
assert len(levels)==144 and len(set(x['id'] for x in c['concepts']))==288
if '--initial' in sys.argv:
    with open(root/'docs/coverage.md','x') as f:
        print('# 逐关覆盖记录\n\n|批次|关卡|教学|练习|评分|变式|复盘|测试|\n|---|---|---|---|---|---|---|---|', file=f)
        for b in c["buildBatches"]:
            for id in b["levelIds"]:
                print('|'+b['id']+'|'+id+' '+levels[id]['title']+'|'+'待实施|'*6,file=f)
else:
    for b in c["buildBatches"]:
        for id in b["levelIds"]:
            if not sys.argv[1:] or b['id'] in sys.argv or any(id.startswith(x) for x in sys.argv[1:]):
                l=levels[id]
                print(id,l['title'],l['interaction'],l['answerBasis'],l['task'],'→',l['check'],'Δ',l['variation'],'◆',l['trainingConstraints'])
