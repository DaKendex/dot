"""Tests for ai-agent-rows. Run: python3 -m unittest discover -s ~/.config/bin/tests

The three producers and tmux are stubbed on PATH, so these never touch the
live tmux server or real agent processes.
"""

import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "ai-agent-rows"

BRIGHT = "\033[1;34m"
DIM = "\033[90m"
RESET = "\033[0m"

# rank * 1e15 + inverted frecency * 1e10 + inverted recency, as the producers pack it.
RANK = 1_000_000_000_000_000
FREC = 10_000_000_000


def key(rank, invfrec=99999, invrecency=9999999999):
    return rank * RANK + invfrec * FREC + invrecency


def row(sortkey, pane, pid, display):
    return f"{sortkey}\t{pane}\t{pid}\t{display}"


def pane(pane_id, session, path="/tmp"):
    return f"{pane_id}\t{session}\t{path}"


class AiAgentRowsTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.stubs = Path(self._tmp.name)
        for producer in ("claude", "codex", "copilot"):
            self._stub(f"{producer}-agent-rows", f'cat "$STUB_DIR/{producer}" 2>/dev/null\nexit 0')
        # A missing panes file stands in for tmux failing (no server running).
        self._stub("tmux", 'cat "$STUB_DIR/panes" 2>/dev/null || exit 1')

    def tearDown(self):
        self._tmp.cleanup()

    def _stub(self, name, body):
        path = self.stubs / name
        path.write_text(f"#!/bin/sh\n{body}\n")
        path.chmod(path.stat().st_mode | stat.S_IXUSR)

    def _write(self, name, lines):
        (self.stubs / name).write_text("".join(f"{line}\n" for line in lines))

    def run_rows(self, *args):
        env = dict(os.environ, STUB_DIR=str(self.stubs), PATH=f"{self.stubs}:{os.environ['PATH']}")
        result = subprocess.run(
            [str(SCRIPT), *args], env=env, capture_output=True, text=True, check=True
        )
        return [line.split("\t") for line in result.stdout.splitlines()]

    def test_groups_by_repo_with_most_urgent_group_first(self):
        # A flat sort would interleave the repos: %1, %2, %3.
        self._write(
            "claude",
            [
                row(key(0), "%1", "101", "waiting tf-a"),
                row(key(1), "%2", "102", "idle wiz"),
                row(key(3), "%3", "103", "working tf-b"),
            ],
        )
        self._write(
            "panes",
            [
                pane("%1", "example-infra/TASK-1-a"),
                pane("%2", "example-service/patch-x"),
                pane("%3", "example-infra/TASK-2-b"),
            ],
        )

        self.assertEqual([r[1] for r in self.run_rows()], ["%1", "%3", "%2"])

    def test_groups_tied_on_rank_and_frecency_order_by_name_not_recency(self):
        # Recency alone must not reorder whole groups, or they swap on every reload.
        self._write(
            "claude",
            [
                row(key(1, invrecency=5), "%1", "101", "zeta row"),
                row(key(1, invrecency=9), "%2", "102", "alpha row"),
            ],
        )
        self._write("panes", [pane("%1", "zeta/x"), pane("%2", "alpha/y")])

        self.assertEqual([r[1] for r in self.run_rows()], ["%2", "%1"])

    def test_first_row_of_group_is_bright_and_repeats_are_dim(self):
        self._write(
            "claude",
            [
                row(key(0), "%1", "101", "first"),
                row(key(1), "%2", "102", "second"),
                row(key(2), "%3", "103", "other"),
            ],
        )
        self._write(
            "panes",
            [
                pane("%1", "example-infra/TASK-1-a"),
                pane("%2", "example-infra/TASK-2-b"),
                pane("%3", "example-service/patch-x"),
            ],
        )

        displays = [r[3] for r in self.run_rows()]

        # Repo, then thread, then the producer display: the thread has to land
        # inside the visible width of a narrow list pane.
        width = max(len("example-infra"), len("example-service"))
        self.assertEqual(
            displays,
            [
                f"{BRIGHT}{'example-infra':<{width}}{RESET}  TASK-1-a  first",
                f"{DIM}{'example-infra':<{width}}{RESET}  TASK-2-b  second",
                f"{BRIGHT}{'example-service':<{width}}{RESET}  patch-x   other",
            ],
        )

    def test_session_without_slash_uses_last_two_path_segments_as_thread(self):
        self._write("claude", [row(key(1), "%1", "101", "dots")])
        self._write("panes", [pane("%1", "Dotfiles", "/workspace/example/repo/dot")])

        self.assertEqual(self.run_rows()[0][3], f"{BRIGHT}Dotfiles{RESET}  repo/dot  dots")

    def test_filter_mode_lists_only_that_agent(self):
        self._write("claude", [row(key(0), "%1", "101", "claude row")])
        self._write("codex", [row(key(1), "%2", "102", "codex row")])
        self._write("panes", [pane("%1", "a/x"), pane("%2", "b/y")])

        self.assertEqual([r[1] for r in self.run_rows("codex")], ["%2"])

    def test_rows_keep_four_field_contract_with_ascending_sortkey(self):
        self._write(
            "claude",
            [row(key(3), "%1", "101", "late"), row(key(0), "%2", "102", "early")],
        )
        self._write("copilot", [row(key(1), "%3", "103", "middle")])
        self._write("panes", [pane("%1", "a/x"), pane("%2", "b/y"), pane("%3", "a/z")])

        rows = self.run_rows()

        self.assertTrue(all(len(r) == 4 for r in rows))
        keys = [int(r[0]) for r in rows]
        self.assertEqual(keys, sorted(keys))

    def test_no_agents_outputs_nothing(self):
        self._write("panes", [pane("%1", "a/x")])

        self.assertEqual(self.run_rows(), [])

    def test_tmux_lookup_failure_falls_back_to_ungrouped_rows(self):
        self._write(
            "claude",
            [row(key(3), "%1", "101", "late"), row(key(0), "%2", "102", "early")],
        )

        self.assertEqual(
            self.run_rows(),
            [[str(key(0)), "%2", "102", "early"], [str(key(3)), "%1", "101", "late"]],
        )

    def test_row_for_pane_tmux_no_longer_lists_is_dropped(self):
        self._write(
            "claude",
            [row(key(0), "%1", "101", "gone"), row(key(1), "%2", "102", "live")],
        )
        self._write("panes", [pane("%2", "a/x")])

        self.assertEqual([r[1] for r in self.run_rows()], ["%2"])


if __name__ == "__main__":
    unittest.main()
