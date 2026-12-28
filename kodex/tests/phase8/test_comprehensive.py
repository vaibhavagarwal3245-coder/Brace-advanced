"""Phase 8: Comprehensive CPython 3.14 Tests"""
import os, sys, json, math, random, datetime, time, pathlib, csv, re, collections, itertools, functools, statistics, decimal, fractions, hashlib, sqlite3

failures = []

def make_assertion(title, condition):
    if condition:
        print(f"PASS: {title}")
    else:
        print(f"FAIL: {title}")
        failures.append(title)

# 1. Python Version
make_assertion("Python 3.14+", sys.version_info >= (3, 14))

# 2. Basic Operations
x, y = 42, "hello"
make_assertion("int isinstance", isinstance(x, int))
make_assertion("str isinstance", isinstance(y, str))

# 3. Functions
def add(a, b): return a + b
make_assertion("function add(2,3)=5", add(2, 3) == 5)

# 4. Classes
class Dog:
    def __init__(self, name): self.name = name
    def bark(self): return f"Woof! I'm {self.name}"
dog = Dog("Rex")
make_assertion("dog.bark()", dog.bark() == "Woof! I'm Rex")

# 5. Imports
import os, sys, math, json
make_assertion("os.path exists", hasattr(os, 'path'))
make_assertion("sys.version", hasattr(sys, 'version'))
make_assertion("math.pi", math.pi > 3.1)
make_assertion("json roundtrip", json.loads(json.dumps({"a":1})) == {"a":1})

# 6. Random
import random
val = random.random()
make_assertion("random 0-1", 0.0 <= val <= 1.0)

# 7. Datetime
import datetime
now = datetime.datetime.now()
make_assertion("datetime type", isinstance(now, datetime.datetime))

# 8. Time
import time; start = time.time()
make_assertion("time float", isinstance(start, float))

# 9. Pathlib
from pathlib import Path; p = Path("/tmp")
make_assertion("pathlib str", str(p) == "/tmp")

# 10. CSV
import csv; r = csv.reader(["a,b,c"]); row = next(r)
make_assertion("csv has a", "a" in row)

# 11. Regex
import re; m = re.match(r"hello (.+)", "hello world")
make_assertion("regex match", m is not None and m.group(1) == "world")

# 11. Collections
import collections; c = collections.Counter("hello")
make_assertion("collections Counter", c["h"] == 1)

# 12. Statistics
import statistics; data = [1,2,3,4,5]
make_assertion("statistics mean", statistics.mean(data) == 3.0)

# 13. Decimal
from decimal import Decimal; result = Decimal("0.1") + Decimal("0.2")
make_assertion("decimal 0.1+0.2=0.3", str(result) == "0.3")

# 14. Fractions
from fractions import Fraction; result = Fraction(1,3) + Fraction(1,6)
make_assertion("fractions 1/3+1/6=1/2", str(result) == "1/2")

# 14. Hashlib
import hashlib; h = hashlib.sha256(b"hello").hexdigest()
make_assertion("hashlib 64 chars", len(h) == 64)

# 14. SQLite
import sqlite3; db = sqlite3.connect(":memory:"); db.close()
make_assertion("sqlite3 in-memory", True)

print("\n=== Phase 8 Comprehensive Tests Complete ===")
if failures:
    sys.exit(f"{len(failures)} assertion(s) failed: {failures}")
