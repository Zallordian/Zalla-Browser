#!/usr/bin/env python3
"""Unit tests for App Store Connect private key format handling."""

from __future__ import annotations

import base64
import io
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import asc_update_listing as listing  # noqa: E402


def dummy_pem() -> str:
    key = ec.generate_private_key(ec.SECP256R1())
    return key.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    ).decode("ascii")


def pem_body(pem: str) -> str:
    lines = [
        line.strip()
        for line in pem.splitlines()
        if line.strip() and not line.startswith("-----")
    ]
    return "".join(lines)


class PrivateKeyFormatTests(unittest.TestCase):
    def setUp(self) -> None:
        self.pem = dummy_pem()
        self.body = pem_body(self.pem)
        self.env = {
            "APP_STORE_CONNECT_PRIVATE_KEY": "",
            "APP_STORE_CONNECT_KEY_IDENTIFIER": "TESTKEYID1",
        }

    def load_with_env(self, **extra: str) -> tuple[str, str]:
        env = dict(self.env)
        env.update(extra)
        stdout = io.StringIO()
        with mock.patch.dict(os.environ, env, clear=False):
            with redirect_stdout(stdout):
                loaded = listing.load_private_key()
        output = stdout.getvalue()
        self.assertNotIn(self.body[:16], output)
        self.assertNotIn("BEGIN PRIVATE KEY", output)
        self.assertNotIn(self.pem.strip(), output)
        return loaded, output

    def assert_loads_same_key(self, loaded: str) -> None:
        self.assertIn("-----BEGIN PRIVATE KEY-----", loaded)
        listing.validate_pem_private_key(loaded)
        self.assertEqual(pem_body(loaded), self.body)

    def test_pem(self) -> None:
        loaded, output = self.load_with_env(APP_STORE_CONNECT_PRIVATE_KEY=self.pem)
        self.assert_loads_same_key(loaded)
        self.assertIn("Private key format: PEM", output)

    def test_pem_literal_newlines_and_crlf(self) -> None:
        literal = self.pem.replace("\n", "\\n")
        loaded, output = self.load_with_env(APP_STORE_CONNECT_PRIVATE_KEY=literal)
        self.assert_loads_same_key(loaded)
        self.assertIn("Private key format: PEM", output)

        crlf = self.pem.replace("\n", "\r\n")
        loaded, output = self.load_with_env(APP_STORE_CONNECT_PRIVATE_KEY=crlf)
        self.assert_loads_same_key(loaded)
        self.assertIn("Private key format: PEM", output)

        literal_crlf = self.pem.replace("\n", "\\r\\n")
        loaded, output = self.load_with_env(APP_STORE_CONNECT_PRIVATE_KEY=literal_crlf)
        self.assert_loads_same_key(loaded)
        self.assertIn("Private key format: PEM", output)

    def test_base64_pem(self) -> None:
        encoded = base64.b64encode(self.pem.encode("ascii")).decode("ascii")
        loaded, output = self.load_with_env(APP_STORE_CONNECT_PRIVATE_KEY=encoded)
        self.assert_loads_same_key(loaded)
        self.assertIn("Private key format: base64 PEM", output)

    def test_raw_body(self) -> None:
        loaded, output = self.load_with_env(APP_STORE_CONNECT_PRIVATE_KEY=self.body)
        self.assert_loads_same_key(loaded)
        self.assertIn("Private key format: raw body", output)

        wrapped_lines = "\n".join(self.body[index : index + 64] for index in range(0, len(self.body), 64))
        loaded, output = self.load_with_env(APP_STORE_CONNECT_PRIVATE_KEY=wrapped_lines)
        self.assert_loads_same_key(loaded)
        self.assertIn("Private key format: raw body", output)

    def test_file_from_env_path(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "AuthKey_TESTKEYID1.p8"
            path.write_text(self.pem, encoding="utf-8")
            loaded, output = self.load_with_env(APP_STORE_CONNECT_PRIVATE_KEY=str(path))
            self.assert_loads_same_key(loaded)
            self.assertIn("Private key format: file", output)

    def test_file_from_home_private_keys(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            key_dir = home / "private_keys"
            key_dir.mkdir()
            (key_dir / "AuthKey_TESTKEYID1.p8").write_text(self.pem, encoding="utf-8")
            env = dict(self.env)
            env["APP_STORE_CONNECT_PRIVATE_KEY"] = "not-a-usable-key"
            stdout = io.StringIO()
            with mock.patch.dict(os.environ, env, clear=False):
                with mock.patch.object(listing.Path, "home", return_value=home):
                    with redirect_stdout(stdout):
                        loaded = listing.load_private_key()
            output = stdout.getvalue()
            self.assert_loads_same_key(loaded)
            self.assertIn("Private key format: file", output)
            self.assertNotIn(self.body[:16], output)

    def test_invalid_key_fails_without_leaking(self) -> None:
        stdout = io.StringIO()
        stderr = io.StringIO()
        env = dict(self.env)
        env["APP_STORE_CONNECT_PRIVATE_KEY"] = "definitely-not-a-key"
        with mock.patch.dict(os.environ, env, clear=False):
            with mock.patch.object(listing, "iter_private_key_files", return_value=[]):
                with redirect_stdout(stdout):
                    with self.assertRaises(listing.AscError) as raised:
                        listing.load_private_key()
        message = str(raised.exception)
        self.assertNotIn("definitely-not-a-key", message)
        self.assertNotIn(self.body[:16], message)
        self.assertNotIn("definitely-not-a-key", stdout.getvalue())
        self.assertNotIn("definitely-not-a-key", stderr.getvalue())


if __name__ == "__main__":
    unittest.main()
