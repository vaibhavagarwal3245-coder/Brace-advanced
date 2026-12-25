# brace_graphics with a stand-in _atharv module (the C side is covered by test_python_bridge.py's build).
import json, os, sys, types
sent, queue = [], [(5, 1, 10, 20, 0, "")]
sys.modules["_atharv"] = types.SimpleNamespace(gfx=sent.append, event=lambda: queue.pop() if queue else None, reset_events=lambda: None)
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "ATHARVCode", "Resources", "app"))
import brace_graphics as g
g.open(100, 80); g.rect(1, 2, 3, 4); g.text(0, 0, "hi"); g.show()
assert [o[0] for o in json.loads(sent[-1])] == ["rect", "text"]
assert list(g.events())[0]["type"] == "mousedown"
print("brace_graphics: OK")
