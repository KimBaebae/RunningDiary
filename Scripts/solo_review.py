"""Gate bot approval and owner-authorized squash merges on the reviewed revision."""
import json
import os
import re
import subprocess
import sys
from fnmatch import fnmatchcase

REPO = "KimBaebae/RunningDiary"
OWNER = "khyeji98"
START = "2026-12-15T02:48:01Z"
HOLD = {"hold", "do-not-merge", "no-auto-merge"}
APP = ("RunDiary/", "RunDiaryUITests/", "Dependencies/", "RunDiary.xcodeproj/", "RunDiary.xcworkspace/")
DELIVERY = (".github/workflows/", "fastlane/", ".agents/skills/")


def require(condition, reason):
    if not condition:
        raise SystemExit(reason)


def gh(*args):
    return json.loads(subprocess.check_output(["gh", *args], text=True))


def pages(path):
    data = gh("api", "--paginate", "--slurp", f"repos/{REPO}/{path}?per_page=100")
    return [row for page in data for row in page]


def check_pr(pr, head, base):
    require(pr["state"] == "open" and not pr["draft"] and pr["created_at"] > START, "Ineligible PR")
    require(pr["user"]["login"] == OWNER and pr["base"]["ref"] == "main", "Wrong author or target")
    require(pr["head"]["repo"]["full_name"] == REPO and pr["base"]["repo"]["full_name"] == REPO, "Wrong repository")
    require(pr["head"]["sha"] == head and pr["base"]["sha"] == base, "Review is stale")
    require(not any(label["name"].lower() in HOLD for label in pr["labels"]), "PR is on hold")
    require(pr["mergeable"] is True, "Mergeability unconfirmed")


def check_ci(files, checks):
    required = set()
    for path in files:
        if path.startswith(APP) or path in {"Gemfile", "Gemfile.lock", "Scripts/run-ui-flow.sh", ".github/workflows/build-and-test.yml"}:
            required.add("build-and-test")
        if (path.startswith(DELIVERY) or path == "docs/engineering/delivery.md"
                or fnmatchcase(path, "Scripts/*delivery*") or fnmatchcase(path, "Scripts/*solo_review.py")):
            required.add("delivery-checks")
    passed = set()
    for check in checks:
        if check.get("__typename") == "CheckRun":
            require(check["status"] == "COMPLETED" and check["conclusion"] == "SUCCESS", "Check not green")
            if check["name"] in required:
                require((check.get("detailsUrl") or "").startswith(f"https://github.com/{REPO}/actions/runs/"),
                        "Unexpected CI source")
                passed.add(check["name"])
        else:
            require(check.get("state") == "SUCCESS", "Status not green")
    require(required <= passed, f"Missing CI: {sorted(required - passed)}")


def review_edit_times(reviews):
    ids = [r["node_id"] for r in reviews]
    edits = {}
    for start in range(0, len(ids), 100):
        batch = ids[start:start + 100]
        args = [arg for node_id in batch for arg in ("-F", f"ids[]={node_id}")]
        nodes = gh("api", "graphql", "-f", """query=query($ids:[ID!]!){
          nodes(ids:$ids){... on PullRequestReview{id lastEditedAt}}
        }""", *args)["data"]["nodes"]
        found = {n["id"]: n["lastEditedAt"] for n in nodes if n and "id" in n}
        require(found.keys() == set(batch), "Incomplete review metadata")
        edits.update(found)
    return edits


def run(mode, number, head, base):
    require(mode in {"approve", "merge"} and re.fullmatch(r"[1-9][0-9]*", number), "Invalid request")
    require(all(re.fullmatch("[0-9a-f]{40}", s) for s in (head, base)), "Invalid revision")
    path = f"pulls/{number}"
    pr = gh("api", f"repos/{REPO}/{path}")
    check_pr(pr, head, base)
    files = pages(f"{path}/files")
    require(len(files) == pr["changed_files"] and files, "Incomplete diff")
    result = gh("api", "graphql", "-F", f"n={number}", "-f", """query=query($n:Int!){
      repository(owner:"KimBaebae",name:"RunningDiary"){pullRequest(number:$n){
        reviewDecision reviewThreads(first:100){pageInfo{hasNextPage} nodes{isResolved}}
        commits(last:1){nodes{commit{oid statusCheckRollup{contexts(first:100){
          pageInfo{hasNextPage} nodes{__typename ... on CheckRun{name status conclusion detailsUrl}
          ... on StatusContext{context state}}}}}}}
      }}}""")["data"]["repository"]["pullRequest"]
    threads = result["reviewThreads"]
    require(not threads["pageInfo"]["hasNextPage"] and all(t["isResolved"] for t in threads["nodes"]), "Open or unverified reviews")
    require(result["reviewDecision"] != "CHANGES_REQUESTED", "Changes requested")
    commit = result["commits"]["nodes"][0]["commit"]
    require(commit["oid"] == head, "Changed head")
    require(commit["statusCheckRollup"], "Missing CI and review status")
    contexts = commit["statusCheckRollup"]["contexts"]
    require(not contexts["pageInfo"]["hasNextPage"], "Incomplete checks")
    check_ci([f["filename"] for f in files], contexts["nodes"])
    statuses = pages(f"commits/{head}/statuses")
    review = next((s for s in statuses if s["context"] == "runningdiary/codex-review"), None)
    marker = f"PR #{number} base {base}"
    require(review and review["creator"]["login"] == OWNER and review["state"] == "success"
            and review["description"] == marker, "Missing current Codex review")
    reviews = pages(f"{path}/reviews")
    comments = pages(f"issues/{number}/comments")
    command = f"/merge {head}"
    bot = next((r for r in reversed(reviews) if r["user"]["login"] == "github-actions[bot]"
                and r["commit_id"] == head and r["body"].startswith(marker + "\n")), None)
    decisions = {}
    for r in reviews:
        if r["state"] in {"CHANGES_REQUESTED", "APPROVED"}:
            decisions[r["user"]["login"]] = r["state"]
    require("CHANGES_REQUESTED" not in decisions.values(), "Outstanding change request")
    edits = review_edit_times(reviews)
    feedback = [(c, c.get("updated_at") or "") for c in comments]
    feedback.extend((r, max(r.get("submitted_at") or "", edits[r["node_id"]] or "")) for r in reviews)
    for item, timestamp in feedback:
        if item.get("id") == (bot or {}).get("id") or (item.get("body") or "").strip() == command:
            continue
        require(timestamp <= review["created_at"], "New feedback requires review")
    check_pr(gh("api", f"repos/{REPO}/{path}"), head, base)
    if mode == "approve":
        require(os.getenv("GITHUB_ACTIONS") == "true" and os.getenv("GITHUB_SHA") == base, "Trusted main only")
        if bot and bot["state"] == "APPROVED" and bot["submitted_at"] >= review["created_at"]:
            return
        body = marker + "\nCodex 재검토와 CI 통과. 병합하려면 작성자가 아래 명령을 새 댓글로 남겨 주세요.\n\n`" + command + "`"
        gh("api", f"repos/{REPO}/{path}/reviews", "-f", "event=APPROVE", "-f", f"commit_id={head}", "-f", f"body={body}")
        return
    require(gh("api", "user")["login"] == OWNER, "Wrong merge account")
    require(bot and bot["state"] == "APPROVED" and bot["submitted_at"] >= review["created_at"], "Bot approval required")
    require(any(c["user"]["login"] == OWNER and c["body"].strip() == command
                and c["created_at"] == c["updated_at"] and c["created_at"] > bot["submitted_at"]
                for c in comments), "Waiting for owner approval")
    check_pr(gh("api", f"repos/{REPO}/{path}"), head, base)
    merged = gh("api", "-X", "PUT", f"repos/{REPO}/{path}/merge", "-f", "merge_method=squash", "-f", f"sha={head}")
    require(merged["merged"], "Merge failed")
    print(merged["sha"])


if __name__ == "__main__":
    run(*sys.argv[1:])
