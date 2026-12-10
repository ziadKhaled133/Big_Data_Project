#!/usr/bin/env python3
import sys

for line in sys.stdin:
    f = line.rstrip("\n").split(",")
    if len(f) != 31 or f[0] == "YEAR":      # skip the header and malformed lines
        continue
    airline, dep_delay, arr_delay, diverted, cancelled = f[4], f[11], f[22], f[23], f[24]
    if cancelled != "0" or diverted != "0" or dep_delay == "" or arr_delay == "":
        continue
    print(f"{airline}\t{arr_delay}\t1")
