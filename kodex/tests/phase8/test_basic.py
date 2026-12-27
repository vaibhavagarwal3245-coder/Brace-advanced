"""Phase 8: CPython 3.14 Basic Functionality Tests"""
import os, sys, json, math, random, datetime, time, pathlib, json, csv, re, collections, itertools, functools, statistics, decimal, fractions, hashlib, sqlite3

def test_python_version():
    """Verify CPython 3.14"""
    import sys
    assert sys.version_info >= (3, 14), f"Python {sys.version_info} too old"
    print(f"PASS: Python {sys.version}")

def test_basic_operations():
    """Test variables and data types"""
    x = 42
    y = "hello"
    assert isinstance(x, int)
    assert isinstance(y, str)
    print("PASS: Basic operations")

def test_functions():
    """Test functions"""
    def add(a, b):
        return a + b
    assert add(2, 3) == 5
    print("PASS: Functions")

def test_classes():
    """Test classes"""
    class Dog:
        def __init__(self, name):
            self.name = name
        def bark(self):
            return f"Woof! I'm {self.name}"
    d = Dog("Rex")
    assert d.bark() == "Woof! I'm Rex"
    print("PASS: Classes")

def test_imports():
    """Test standard library imports"""
    import os, sys, math, json
    print("PASS: Imports")

if __name__ == "__main__":
    test_python_version()
    test_basic_operations()
    test_functions()
    test_classes()
    test_imports()
    print("All basic tests passed!")
