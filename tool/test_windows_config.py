"""Run with python tool/test_windows_config.py. All inputs are synthetic."""
import json
import unittest
from windows_config import FIXTURE, KEYS, validate


class ConfigTests(unittest.TestCase):
    def test_guard(self):
        for prefix, size in [(b"ecp_", 64), (b"lic_", 48)]:
            self.assertTrue(bool(KEYS.search(b"before " + prefix + b"A" * size + b" after")))
            self.assertFalse(bool(KEYS.search(prefix + b"a" * (size - 1))))
        self.assertFalse(bool(KEYS.search(FIXTURE.read_bytes())))

    def test_contract(self):
        data = json.loads(FIXTURE.read_bytes())
        with self.assertRaises(ValueError):
            validate(FIXTURE.read_bytes())
        data["public_key"] = "ecp_" + "b" * 64
        validate(json.dumps(data).encode())
        for key in data:
            with self.assertRaises((KeyError, ValueError, TypeError)):
                validate(json.dumps({**data, key: ""}).encode())
        for extra in [{"services": ["config"]}, {"scopes": ["licenses.use"]},
                      {"admin_key": "unsafe"}, {"api_base": "http://example.invalid/"}]:
            with self.assertRaises(ValueError):
                validate(json.dumps({**data, **extra}).encode())
        # Relay sync is optional: sync.use is allowed, unknown scopes are not.
        validate(json.dumps({**data, "scopes": data["scopes"] + ["sync.use"]}).encode())
        with self.assertRaises(ValueError):
            validate(json.dumps({**data, "scopes": data["scopes"] + ["sync.admin"]}).encode())


if __name__ == "__main__":
    unittest.main()
