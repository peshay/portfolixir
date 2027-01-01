#!/usr/bin/env python3
"""Self-tests for scripts/gates.sh.

Run with::

    python3 -B -m unittest discover --start-directory scripts --pattern "test_gates.py"

The pre-commit hook `scripts-self-tests` runs them, with every other
``scripts/test_*.py``, in CI's pre-commit job. ``mix``, ``npm`` and
``pre-commit`` are stubs on PATH, so no test compiles anything.

User story:
As the agent that is about to push,
I want one command that runs every check of AGENTS.md at once and names the
ones that failed,
so that the full list is run before every push and not only the quick part.

Acceptance criteria:
- every command of AGENTS.md's "Required Local Checks" is run, and the script
  runs none that the list does not hold;
- one red check makes the script exit 1 and is named, with the end of its log;
- with every check green the script exits 0;
- the prefix for a container stands before every mix and npm command, and not
  before pre-commit;
- no browser walk starts before the suite has ended, red or green, because each
  of them fills the machine and a starved one runs into its time limits.
"""

from __future__ import annotations

import os
import re
import subprocess
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPT = os.path.join(ROOT, "scripts", "gates.sh")

# Writes what it was called with to $CALLS, and fails when $RED is in it. The
# suite takes a second and notes its end in $CALLS.order, as a walk its start.
STUB = """#!/bin/sh
echo "$(basename "$0") $*" >> "$CALLS"
case "$*" in
  coveralls*) sleep 1; echo "the suite ended" >> "$CALLS.order";;
  "test test/browser"*) echo "a walk started" >> "$CALLS.order";;
esac
case "$(basename "$0") $*" in *"$RED"*) echo "the stub is red"; exit 3;; esac
"""


def listed_in_agents_md() -> list[str]:
    with open(os.path.join(ROOT, "AGENTS.md"), encoding="utf-8") as handle:
        section = handle.read().split("\n## Required Local Checks\n", 1)[1]
    block = re.search(r"```bash\n(.*?)```", section, re.S)
    return [line for line in block.group(1).splitlines() if line.strip()]


# A command of the list and the one the script runs for it, where they differ.
RUN_AS = {
    "mix format": "mix format --check-formatted",
    # The suite runs once, under the coverage tool.
    "mix test": "mix coveralls",
}


class GatesTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.dir = directory.name
        self.calls = os.path.join(self.dir, "calls")
        for name in ("mix", "npm", "pre-commit", "inside"):
            path = os.path.join(self.dir, name)
            with open(path, "w", encoding="utf-8") as handle:
                handle.write(
                    STUB
                    if name != "inside"
                    else '#!/bin/sh\necho "inside $*" >> "$CALLS"\nexec "$@"\n'
                )
            os.chmod(path, 0o755)

    def run_gates(self, red="no check is called this", **more):
        env = dict(os.environ)
        env.pop("GATES_MIX_IN", None)
        env.update(
            PATH=self.dir + os.pathsep + env["PATH"],
            CALLS=self.calls,
            RED=red,
            GATES_LOG_DIR=os.path.join(self.dir, "logs"),
            **more,
        )
        done = subprocess.run(
            [SCRIPT], env=env, capture_output=True, text=True, timeout=60
        )
        with open(self.calls, encoding="utf-8") as handle:
            return done, handle.read().splitlines()

    def test_every_listed_check_runs_and_no_other(self):
        done, calls = self.run_gates()
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)

        wanted = {RUN_AS.get(line, line) for line in listed_in_agents_md()}
        self.assertGreater(len(wanted), 12)

        for command in wanted:
            self.assertTrue(
                any(call.startswith(command) for call in calls),
                f"AGENTS.md lists `{command}`, and scripts/gates.sh does not run it",
            )
        for call in calls:
            self.assertTrue(
                "ecto.create" in call
                or any(call.startswith(command) for command in wanted),
                f"scripts/gates.sh runs `{call}`, which AGENTS.md does not list",
            )

    def test_a_red_check_is_named_and_fails_the_run(self):
        done, _calls = self.run_gates(red="credo")
        self.assertEqual(done.returncode, 1)
        self.assertRegex(done.stdout, r"red after \d+s: credo\n")
        self.assertIn("the stub is red", done.stdout)

    def test_no_walk_starts_beside_the_suite(self):
        for red in ("no check is called this", "coveralls"):
            with self.subTest(red=red):
                self.run_gates(red=red)
                with open(self.calls + ".order", encoding="utf-8") as handle:
                    order = handle.read().splitlines()
                os.remove(self.calls + ".order")
                self.assertEqual(order, ["the suite ended"] + ["a walk started"] * 3)

    def test_the_container_prefix_stands_before_mix_and_npm_only(self):
        done, calls = self.run_gates(GATES_MIX_IN="inside")
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        prefixed = [call for call in calls if call.startswith("inside ")]
        outside = [call for call in calls if not call.startswith("inside ")]
        self.assertFalse([call for call in prefixed if "pre-commit run" in call])
        self.assertEqual(
            len(prefixed), len([c for c in outside if not c.startswith("pre-commit")])
        )


if __name__ == "__main__":
    unittest.main()
