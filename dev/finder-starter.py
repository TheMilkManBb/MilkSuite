#!/usr/bin/env python3
"""Builds addons/MilkSuite_Finder/Starter.lua from one or more lists saved by the app's
"Save my Finder list" button (lines: item number <TAB> kind <TAB> name).
Lists are merged; an item number already taken keeps its first name.
Usage: python3 -I dev/finder-starter.py <out Starter.lua> <list.txt> [<list.txt> ...]"""
import re, sys

LINE = re.compile(r'^(\d{1,8})\t(-?\d{1,3})\t([^\t\r\n]{1,100})$')

def main(out, lists):
    items = {}
    for path in lists:
        with open(path, encoding='utf-8-sig') as f:
            first = f.readline().strip()
            if first != 'MilkSuite Finder list 1':
                sys.exit(path + ': not a Finder list')
            for line in f:
                line = line.rstrip('\r\n')
                if not line or line.startswith('#'): continue
                m = LINE.match(line)
                name = m and m.group(3).strip()
                if not m or not name or ']==]' in name or any(ord(c) < 32 for c in name): continue
                items.setdefault(int(m.group(1)), (int(m.group(2)), name))
    with open(out, 'w', encoding='utf-8', newline='\n') as f:
        f.write('-- Finder\'s starter list: item names players shared with the app\'s "Save my Finder list"\n'
                '-- (built by dev/finder-starter.py; do not edit by hand). Added to your list once,\n'
                '-- so Finder starts already filled in. Item number <tab> kind <tab> name.\n'
                'local _, FD = ...\n')
        f.write('FD.STARTER_VERSION = %d\n' % len(items))
        f.write('FD.STARTER = [==[\n')
        for i in sorted(items):
            f.write('%d\t%d\t%s\n' % (i, items[i][0], items[i][1]))
        f.write(']==]\n')
    print('starter items', len(items))

if __name__ == '__main__':
    if len(sys.argv) < 3: sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2:])
