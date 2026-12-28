"""Phase 8: Standard Library Module Tests"""
import json, math, random, datetime, time, pathlib, csv, re, collections, itertools, functools, statistics, decimal, fractions, hashlib, sqlite3

def test_os_sys():
    """Test os and sys modules"""
    import os, sys
    assert hasattr(os, 'path')
    assert hasattr(sys, 'path')
    assert hasattr(sys, 'version')
    print("PASS: os and sys")

def test_math():
    """Test math module"""
    import math
    assert math.pi > 3.1
    assert math.sqrt(4) == 2.0
    print("PASS: math")

def test_random():
    """Test random module"""
    import random
    val = random.random()
    assert 0.0 <= val <= 1.0
    print("PASS: random")

def test_datetime():
    """Test datetime module"""
    import datetime
    now = datetime.datetime.now()
    assert isinstance(now, datetime.datetime)
    print("PASS: datetime")

def test_time():
    """Test time module"""
    import time
    start = time.time()
    assert isinstance(start, float)
    print("PASS: time")

def test_pathlib():
    """Test pathlib module"""
    from pathlib import Path
    p = Path("/tmp")
    assert str(p) == "/tmp"
    print("PASS: pathlib")

def test_json():
    """Test json module"""
    import json
    data = {"key": "value"}
    serialized = json.dumps(data)
    deserialized = json.loads(serialized)
    assert deserialized == data
    print("PASS: json")

def test_csv():
    """Test csv module"""
    import csv
    reader = csv.reader(["a,b,c"])
    row = next(reader)
    assert "a" in row
    print("PASS: csv")

def test_re():
    """Test re module"""
    import re
    result = re.match(r"hello (.+)", "hello world")
    assert result is not None
    assert result.group(1) == "world"
    print("PASS: re")

def test_collections():
    """Test collections module"""
    import collections
    Counter = collections.Counter
    c = Counter("hello")
    assert c["h"] == 1
    print("PASS: collections")

def test_itertools():
    """Test itertools module"""
    import itertools
    nums = [1, 2, 3]
    pairs = list(itertools.combinations(nums, 2))
    assert len(pairs) == 3
    print("PASS: itertools")

def test_functools():
    """Test functools module"""
    import functools
    @functools.lru_cache(maxsize=None)
    def fib(n):
        if n < 2:
            return n
        return fib(n-1) + fib(n-2)
    assert fib(10) == 55
    print("PASS: functools")

def test_statistics():
    """Test statistics module"""
    import statistics
    data = [1, 2, 3, 4, 5]
    assert statistics.mean(data) == 3.0
    print("PASS: statistics")

def test_decimal():
    """Test decimal module"""
    from decimal import Decimal
    result = Decimal("0.1") + Decimal("0.2")
    assert str(result) == "0.3"
    print("PASS: decimal")

def test_fractions():
    """Test fractions module"""
    from fractions import Fraction
    result = Fraction(1, 3) + Fraction(1, 6)
    assert str(result) == "1/2"
    print("PASS: fractions")

def test_hashlib():
    """Test hashlib module"""
    import hashlib
    result = hashlib.sha256(b"hello").hexdigest()
    assert len(result) == 64
    print("PASS: hashlib")

def test_sqlite3():
    """Test sqlite3 module"""
    import sqlite3
    db = sqlite3.connect(":memory:")
    cursor = db.cursor()
    cursor.execute("CREATE TABLE test (id INTEGER, name TEXT)")
    cursor.execute("INSERT INTO test VALUES (1, 'hello')")
    cursor.execute("SELECT id, name FROM test WHERE id=1")
    row = cursor.fetchone()
    assert row[0] == 1 and row[1] == "hello"
    db.close()
    print("PASS: sqlite3")

if __name__ == "__main__":
    test_os_sys()
    test_math()
    test_random()
    test_datetime()
    test_time()
    test_pathlib()
    test_json()
    test_csv()
    test_re()
    test_collections()
    test_itertools()
    test_functools()
    test_statistics()
    test_decimal()
    test_fractions()
    test_hashlib()
    test_sqlite3()
