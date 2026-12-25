#!/usr/bin/env python3
"""Сторож ланцюжків: чи не перекрив один файл функцію чи змінну іншого мовчки. python3 tools/lint.py
Навмисне перекриття позначають рядком «# override» у кінці оголошення func у файлі-нащадку."""
import glob, os, re, sys
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ENGINE = {"_ready", "_process", "_draw", "_input", "_init", "_unhandled_input", "_gui_input"}
bad = 0
ext, decl = {}, {}
for p in glob.glob(R + "/scripts/**/*.gd", recursive=True):
    k = "res://" + os.path.relpath(p, R).replace(os.sep, "/")
    t = open(p, encoding="utf8").read()
    m = re.search(r'^extends "(res://[^"]+)"', t, re.M)
    ext[k] = m.group(1) if m else None
    decl[k] = {}
    for n, l in enumerate(t.split("\n"), 1):
        m = re.match(r"(?:static )?(func|var|const|signal) (\w+)", l)
        if m:
            decl[k][m.group(2)] = (n, "# override" in l, m.group(1))
for k in ext:
    up = ext[k]
    while up:
        for name, (n, okay, kind) in decl[k].items():
            if name in decl.get(up, {}) and not okay:
                bad += 1
                print("%s:%d: %s %s мовчки перекриває %s:%d" % (k, n, kind, name, up, decl[up][name][0]))
        up = ext.get(up)
# частини показу: чуже з підкресленням — внутрішня справа тієї частини
PARTS = "relief|nature|units|lens|field|village|scene|night|scars|fx|film|hand"
for p in glob.glob(R + "/scripts/**/*.gd", recursive=True):
    for n, l in enumerate(open(p, encoding="utf8"), 1):
        for k in re.findall(r'(?<![\w".])((?:view\.)?(?:%s)\._\w+)' % PARTS, l.split("#")[0]):
            bad += 1
            print("%s:%d: %s — внутрішнє чужої частини" % (os.path.relpath(p, R), n, k))
# числа балансу: усе, що читає код, мусить бути в data/balance.json
import json
B = set()
for sec, v in json.load(open(R + "/data/balance.json", encoding="utf8")).items():
    if isinstance(v, dict): B |= set(v)
for p in glob.glob(R + "/scripts/**/*.gd", recursive=True):
    for n, l in enumerate(open(p, encoding="utf8"), 1):
        for k in re.findall(r'\bB\["(\w+)"\]', l):
            if k not in B:
                bad += 1
                print("%s:%d: у balance.json нема «%s»" % (os.path.relpath(p, R), n, k))
print("помилок: %d" % bad)
sys.exit(1 if bad else 0)
