"""Flags manual catalog keys that break Xcode's string-symbol generation (CI error), e.g. keys
without letters, %s specifiers, or two keys that differ only in case/punctuation."""
import json, re, sys, collections
d = json.load(open(sys.argv[1] if len(sys.argv) > 1 else 'LoBit/Localizable.xcstrings', encoding='utf-8'))['strings']
manual = [k for k, v in d.items() if v.get('extractionState') == 'manual']
bad = 0
def sym(k):
    w = re.sub(r'%(\d+\$)?(lld|lf|@|d|s|f)', '', k)
    return ''.join(x.lower() for x in re.findall(r'[A-Za-z0-9]+', w))
groups = collections.defaultdict(list)
for k in manual:
    if not re.search(r'[A-Za-z]', k): print('no letters:', repr(k)); bad += 1
    if '%s' in k: print('%s specifier:', repr(k)); bad += 1
    groups[sym(k)].append(k)
for ks in groups.values():
    if len(ks) > 1: print('same symbol:', ks); bad += 1
print('manual keys:', len(manual), 'problems:', bad)
sys.exit(1 if bad else 0)
