import unittest
from unittest.mock import patch

import solo_review as gate


class SoloReviewTests(unittest.TestCase):
    def setUp(self):
        self.head, self.base = "a" * 40, "b" * 40
        self.pr = dict(state="open", draft=False, created_at="2026-12-16T00:00:00Z",
                       user={"login": gate.OWNER}, labels=[], mergeable=True, changed_files=1,
                       head=dict(repo={"full_name": gate.REPO}, sha=self.head),
                       base=dict(repo={"full_name": gate.REPO}, ref="main", sha=self.base))
        self.marker = "PR #42 base " + self.base
        self.bot = dict(id=1, node_id="PRR_bot", user={"login": "github-actions[bot]"}, commit_id=self.head,
                        state="APPROVED", body=self.marker + "\nreview", submitted_at="2026-12-16T12:01:00Z")
        self.reviews = [self.bot]
        self.review_nodes = [dict(id=self.bot["node_id"], lastEditedAt=None)]
        self.comment = dict(id=2, user={"login": gate.OWNER}, body="/merge " + self.head,
                            created_at="2026-12-16T12:02:00Z", updated_at="2026-12-16T12:02:00Z")
        self.merged = False

    def api(self, *args):
        if args == ("api", "user"):
            return {"login": gate.OWNER}
        if args[1] == "graphql":
            if any("lastEditedAt" in arg for arg in args):
                self.assertEqual({arg for arg in args if arg.startswith("ids[]=")},
                                 {f"ids[]={r['node_id']}" for r in self.reviews})
                return dict(data=dict(nodes=self.review_nodes))
            page = dict(pageInfo=dict(hasNextPage=False), nodes=[])
            commit = dict(oid=self.head, statusCheckRollup=dict(contexts=page))
            pr = dict(reviewDecision=None, reviewThreads=page, commits=dict(nodes=[dict(commit=commit)]))
            return dict(data=dict(repository=dict(pullRequest=pr)))
        if args[1] == "--paginate":
            if "/files?" in args[-1]:
                return [[dict(filename="README.md")]]
            if "/statuses?" in args[-1]:
                return [[dict(context="runningdiary/codex-review", creator=dict(login=gate.OWNER),
                              state="success", description=self.marker, created_at="2026-12-16T12:00:00Z")]]
            return [self.reviews] if "/reviews?" in args[-1] else [[self.comment]]
        if "PUT" in args:
            self.assertIn("sha=" + self.head, args)
            self.merged = True
            return dict(merged=True, sha=self.head)
        return self.pr

    def test_exact_owner_approval(self):
        with patch.object(gate, "gh", self.api):
            gate.run("merge", "42", self.head, self.base)
        self.assertTrue(self.merged)

    def test_no_implicit_or_stale_approval(self):
        for obj, key, invalid in [
            (self.pr, "draft", True), (self.pr, "labels", [{"name": "hold"}]),
            (self.pr["base"], "sha", "c" * 40), (self.pr["head"], "sha", "d" * 40),
            (self.pr["head"]["repo"], "full_name", "other/project"),
            (self.bot, "state", "DISMISSED"), (self.bot, "commit_id", self.base),
            (self.comment, "user", {"login": "other"}), (self.comment, "body", "/merge"),
            (self.comment, "updated_at", "2026-12-16T12:03:00Z"),
        ]:
            with self.subTest(key=key), patch.dict(obj, {key: invalid}), patch.object(gate, "gh", self.api):
                with self.assertRaises(SystemExit):
                    gate.run("merge", "42", self.head, self.base)
                self.assertFalse(self.merged)

    def test_missing_or_failed_check(self):
        with self.assertRaises(SystemExit):
            gate.check_ci(["RunDiary/App.swift"], [])
        with self.assertRaises(SystemExit):
            gate.check_ci(["README.md"], [{"state": "FAILURE"}])

    def test_only_required_checks_need_a_github_actions_url(self):
        check = dict(__typename="CheckRun", name="delivery-checks", status="COMPLETED", conclusion="SUCCESS")
        files = ["Scripts/solo_review.py"]
        for url_fields in ({}, {"detailsUrl": None}, {"detailsUrl": "https://example.com/check"}):
            with self.subTest(url_fields=url_fields):
                candidate = check | url_fields
                gate.check_ci(["README.md"], [candidate])
                with self.assertRaisesRegex(SystemExit, "Unexpected CI source"):
                    gate.check_ci(files, [candidate])
        trusted = check | {"detailsUrl": f"https://github.com/{gate.REPO}/actions/runs/123"}
        gate.check_ci(files, [trusted])
        with self.assertRaisesRegex(SystemExit, "Unexpected CI source"):
            gate.check_ci(files, [trusted, check])

    def test_review_freshness_uses_submission_and_edit_times(self):
        old, new = "2026-12-16T11:59:00Z", "2026-12-16T12:00:01Z"
        for submitted, edited, blocked in [(old, None, False), (new, None, True),
                                            (old, old, False), (old, new, True), (new, old, True)]:
            with self.subTest(submitted=submitted, edited=edited):
                self.merged = False
                self.reviews[1:] = [dict(id=3, node_id="PRR_human", user={"login": "reviewer"},
                                         state="COMMENTED", body="Feedback", submitted_at=submitted)]
                self.review_nodes[1:] = [dict(id="PRR_human", lastEditedAt=edited)]
                with patch.object(gate, "gh", self.api):
                    if blocked:
                        with self.assertRaisesRegex(SystemExit, "New feedback requires review"):
                            gate.run("merge", "42", self.head, self.base)
                    else:
                        gate.run("merge", "42", self.head, self.base)
                self.assertEqual(self.merged, not blocked)

    def test_unavailable_review_metadata_blocks_merge(self):
        self.review_nodes[:] = [None]
        with patch.object(gate, "gh", self.api):
            with self.assertRaisesRegex(SystemExit, "Incomplete review metadata"):
                gate.run("merge", "42", self.head, self.base)
        self.assertFalse(self.merged)
