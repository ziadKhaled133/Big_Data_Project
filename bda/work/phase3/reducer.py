#!/usr/bin/env python3
import sys

current, total, count = None, 0, 0
for line in sys.stdin:
    key, value, n = line.rstrip("\n").split("\t")
    if key != current:
        if current is not None:
            print(f"{current}\t{total / count:.2f}\t{count}")
        current, total, count = key, 0, 0
    total += int(value)
    count += int(n)
if current is not None:
    print(f"{current}\t{total / count:.2f}\t{count}")
