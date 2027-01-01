"""Tests for secrets.sh, run with `make test-scripts`. A pretend AWS keeps everything in a
file, and can fail at any call. Nothing here reaches the real one."""

import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = pathlib.Path(__file__).parent
APP = "/sangh/staging/"
DATABASE = "postgres://sangh_app:pw@ep-x-pooler.aws.neon.tech/sangh?sslmode=verify-full"
MIGRATOR = "postgres://sangh_migrator:pw@ep-x.aws.neon.tech/sangh?sslmode=verify-full"


def pretend_aws(state_file, args):
    """Stands in for aws.sh and restart.sh. `live` is what the running API has read."""
    state = json.loads(state_file.read_text())
    state["calls"] += 1
    fail = state["calls"] == state["fail_at"]
    if not fail:
        answer(state, args)
        if requests_fail(state):
            state["outages"].append(args)
    state_file.write_text(json.dumps(state))
    sys.exit(1 if fail else 0)


def requests_fail(state):
    """Whether the API refuses what CloudFront sends: the running one, or one that starts now."""
    sent = state["store"].get("ORIGIN_SECRET")
    if not sent or not state["live"]:
        return False  # not set up yet
    stored = [state["ssm"].get(APP + name) for name in ("ORIGIN_SECRET", "ORIGIN_SECRET_PREVIOUS")]
    return sent not in state["live"] or sent not in stored


def answer(state, args):
    ssm, store = state["ssm"], state["store"]
    value = lambda flag: args[args.index(flag) + 1]
    call = " ".join(a for a in args[:3] if not a.startswith("--"))
    if args[0] == "restart":
        state["live"] = [ssm.get(APP + n) for n in ("ORIGIN_SECRET", "ORIGIN_SECRET_PREVIOUS")]
    elif call.startswith("ssm get-parameters-by-path"):
        print(json.dumps([n for n in ssm if n.startswith(value("--path") + "/")]))
    elif call.startswith("ssm get-parameter"):
        print(ssm[value("--name")])
    elif call.startswith("ssm delete-parameter"):
        del ssm[value("--name")]
    elif call == "ssm put-parameter":
        given = json.load(sys.stdin)
        assert given["Type"] == "SecureString"
        ssm[given["Name"]] = given["Value"]
    elif call.startswith("cloudfront list-key-value-stores"):
        print(json.dumps({"KeyValueStoreList": {"Items": [{"Name": "sangh-staging", "ARN": "arn:store"}]}}))
    elif call.startswith("cloudfront-keyvaluestore list-keys"):
        print(json.dumps({"Items": [{"Key": k, "Value": v} for k, v in store.items()]}))
    elif call.startswith("cloudfront-keyvaluestore describe-key-value-store"):
        print("ETAG")
    elif call == "cloudfront-keyvaluestore put-key":
        given = json.load(sys.stdin)
        assert given["IfMatch"] == "ETAG"
        store[given["Key"]] = given["Value"]
    else:
        raise AssertionError(f"unexpected call: {args}")


class SecretsTest(unittest.TestCase):
    def setUp(self):
        self.dir = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.dir)
        shutil.copy(HERE / "secrets.sh", self.dir)
        for name, first in (("aws.sh", ""), ("restart.sh", "restart")):
            script = self.dir / name
            script.write_text(f'#!/bin/sh\nexec "{sys.executable}" "{__file__}" --aws "{self.dir}/state" {first} "$@"\n')
            script.chmod(0o755)
        self.save({"ssm": {}, "store": {}, "live": [], "calls": 0, "fail_at": 0, "outages": []})

    def state(self):
        return json.loads((self.dir / "state").read_text())

    def save(self, state):
        (self.dir / "state").write_text(json.dumps(state))

    def run_script(self, command, *args, typed="", fail_at=0):
        self.save({**self.state(), "calls": 0, "fail_at": fail_at})
        done = subprocess.run(
            [self.dir / "secrets.sh", command, "staging", *args], input=typed, text=True, capture_output=True
        )
        for secret in self.state()["ssm"].values():
            self.assertNotIn(secret, done.stdout + done.stderr, "a secret was printed")
        return done

    def set_up_staging(self):
        done = self.run_script("fill", typed=f"{DATABASE}\n{MIGRATOR}\n")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.save({**self.state(), "live": [self.state()["ssm"][APP + "ORIGIN_SECRET"], None]})

    def test_fill_creates_what_is_missing_and_changes_nothing_else(self):
        self.set_up_staging()
        first = self.state()
        self.assertEqual(first["ssm"][APP + "DATABASE_URL"], DATABASE)
        self.assertEqual(first["ssm"]["/sangh-deploy/staging/MIGRATOR_DATABASE_URL"], MIGRATOR)
        self.assertEqual(first["store"]["ORIGIN_SECRET"], first["ssm"][APP + "ORIGIN_SECRET"])
        self.assertEqual(self.run_script("fill").returncode, 0)
        self.assertEqual(self.state()["ssm"], first["ssm"])

    def test_rotation_survives_a_failure_at_any_call(self):
        for repeat in ("rotate-origin", "fill"):
            fail_at = 1
            while True:
                with self.subTest(then=repeat, fail_at=fail_at):
                    self.save({"ssm": {}, "store": {}, "live": [], "calls": 0, "fail_at": 0, "outages": []})
                    self.set_up_staging()
                    old = self.state()["store"]["ORIGIN_SECRET"]
                    failed = self.run_script("rotate-origin", fail_at=fail_at).returncode != 0
                    self.run_script(repeat)
                    self.assertEqual(self.run_script("rotate-origin").returncode, 0)
                    self.assertEqual(self.run_script("end-rotation").returncode, 0)
                    self.assertEqual(self.state()["outages"], [], "requests failed after this call")
                    self.assertNotIn(old, self.state()["live"])
                if not failed:
                    break
                fail_at += 1
            self.assertGreater(fail_at, 5)

    def test_end_rotation_keeps_the_old_value_while_it_is_needed(self):
        self.set_up_staging()
        self.run_script("rotate-origin", fail_at=7)  # before CloudFront gets the new value
        before = self.state()["ssm"]
        self.assertNotEqual(self.run_script("end-rotation").returncode, 0)
        for fail_at in (1, 2, 3):
            self.assertNotEqual(self.run_script("end-rotation", fail_at=fail_at).returncode, 0)
        self.assertEqual(self.state()["ssm"], before)

    def test_apple(self):
        self.set_up_staging()
        key = self.dir / "AuthKey.p8"
        pem = subprocess.run(
            ["openssl", "genpkey", "-algorithm", "EC", "-pkeyopt", "ec_paramgen_curve:P-256"],
            capture_output=True, text=True, check=True,
        ).stdout
        key.write_text(pem)
        before = self.state()["ssm"]
        bad = self.run_script("apple", typed=f"com.example.app\nshort\nKEY4567890\n{key}\n")
        self.assertNotEqual(bad.returncode, 0)
        self.assertEqual(self.state()["ssm"], before, "nothing is saved unless everything is right")

        typed = f"com.example.app\nTEAM567890\nKEY4567890\n{key}\n"
        self.assertEqual(self.run_script("apple", typed=typed).returncode, 0)
        saved = self.state()["ssm"]
        self.assertEqual(saved[APP + "APPLE_PRIVATE_KEY"], pem.strip(), "every line of the key is kept")
        self.run_script("apple", typed=typed)
        self.assertEqual(self.state()["ssm"][APP + "APPLE_TOKEN_KEY"], saved[APP + "APPLE_TOKEN_KEY"])

    def test_refuses_wrong_values(self):
        self.set_up_staging()
        before = self.state()["ssm"]
        for name, typed in (
            ("DATABASE_URL", MIGRATOR), ("MIGRATOR_DATABASE_URL", DATABASE), ("REVIEW_ACCOUNT_CODE", "12345"),
            ("ORIGIN_SECRET", "x" * 40), ("APPLE_TOKEN_KEY", "x" * 40), ("NOPE", "x"),
        ):
            self.assertNotEqual(self.run_script("set", name, typed=typed + "\n").returncode, 0, name)
        self.assertEqual(self.state()["ssm"], before)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--aws"]:
        pretend_aws(pathlib.Path(sys.argv[2]), sys.argv[3:])
    unittest.main()
