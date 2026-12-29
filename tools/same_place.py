"""Чем отличаются два плейса: python tools/same_place.py было.rbxlx стало.rbxlx (только чтение)"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from merge_place import items, props
sys.stdout.reconfigure(encoding="utf-8")
a, b = (open(p, encoding="utf-8", newline="").read() for p in sys.argv[1:3])
x, y = items(a)[0], items(b)[0]
print("предметов:", len(x), len(y), "убрано:", sorted(set(x) - set(y)), "добавлено:", sorted(set(y) - set(x)))
for k in x:
    if k in y and a[slice(*x[k])] != b[slice(*y[k])]:
        p, q = props(a[slice(*x[k])]), props(b[slice(*y[k])])
        print(k, [n for n in sorted(set(p) | set(q)) if n not in p or n not in q or p[n].group(3) != q[n].group(3)])
