"""Phase 8: File Operations Tests"""
import os, json, tempfile

def test_file_creation():
    """Test creating Python files"""
    test_file = os.path.join(tempfile.mkdtemp(), "test_phase8.py")
    with open(test_file, 'w') as f:
        f.write("# test file\nprint('hello')\n")
    assert os.path.exists(test_file)
    os.unlink(test_file)
    print("PASS: File creation")

def test_persistence():
    """Test persistent project files"""
    project_dir = tempfile.mkdtemp()
    data = {"key": "value", "number": 42}
    with open(os.path.join(project_dir, "data.json"), 'w') as f:
        json.dump(data, f)
    with open(os.path.join(project_dir, "data.json"), 'r') as f:
        loaded = json.load(f)
    assert loaded == data
    import shutil
    shutil.rmtree(project_dir)
    print("PASS: File persistence")

def test_json_operations():
    """Test JSON file operations"""
    data = {"name": "test", "nested": {"a": 1}}
    serialized = json.dumps(data)
    deserialized = json.loads(serialized)
    assert deserialized == data
    print("PASS: JSON operations")

if __name__ == "__main__":
    test_file_creation()
    test_persistence()
    test_json_operations()
