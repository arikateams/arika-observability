#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 OWNER/REPO BRANCH [OUTPUT.json]"
}

if [ "$#" -lt 2 ]; then
  usage
  exit 1
fi

REPOSITORY="$1"
BRANCH="$2"
OUTPUT="${3:-dora-metrics.json}"

if ! command -v gh >/dev/null 2>&1; then
  echo "GitHub CLI is required."
  exit 1
fi

RUNS="$(gh run list --repo "$REPOSITORY" --branch "$BRANCH" --limit 100 --json databaseId,createdAt,startedAt,updatedAt,status,conclusion,headSha)"

python3 - "$RUNS" "$OUTPUT" "$REPOSITORY" "$BRANCH" <<'PY'
import json
import sys
from datetime import datetime
from statistics import median

runs_raw, output, repository, branch = sys.argv[1:]
runs = json.loads(runs_raw)

def parse(value):
    return datetime.fromisoformat(value.replace("Z", "+00:00"))

successful = [
    run for run in runs
    if run.get("conclusion") == "success"
]
failed = [
    run for run in runs
    if run.get("conclusion") == "failure"
]

deployment_lead_seconds = []
for run in successful:
    sha = run.get("headSha")
    if not sha:
        continue
    # The workflow run's commit and deployment timestamps are compared by the
    # caller when commit metadata is available through `gh api`.
    created = run.get("createdAt")
    updated = run.get("updatedAt")
    if created and updated:
        deployment_lead_seconds.append(
            (parse(updated) - parse(created)).total_seconds()
        )

mttr_seconds = []
ordered = sorted(runs, key=lambda run: parse(run["createdAt"]))
for index, run in enumerate(ordered):
    if run.get("conclusion") != "failure":
        continue
    failure_time = parse(run["createdAt"])
    for later in ordered[index + 1:]:
        if later.get("conclusion") == "success" and parse(later["createdAt"]) >= failure_time:
            mttr_seconds.append(
                (parse(later["createdAt"]) - failure_time).total_seconds()
            )
            break

completed = successful + failed
change_failure_rate = (
    len(failed) / len(completed) if completed else 0
)

payload = {
    "repository": repository,
    "branch": branch,
    "window_runs": len(runs),
    "deployment_frequency": len(successful),
    "successful_deployments": len(successful),
    "failed_deployments": len(failed),
    "change_failure_rate": round(change_failure_rate, 4),
    "lead_time_seconds_median": (
        round(median(deployment_lead_seconds), 2)
        if deployment_lead_seconds else None
    ),
    "mttr_seconds_median": (
        round(median(mttr_seconds), 2) if mttr_seconds else None
    ),
    "method": "GitHub Actions workflow conclusions and timestamps",
    "limitations": [
        "Lead time is measured from workflow creation to successful completion.",
        "Commit-to-merge lead time requires source PR merge metadata.",
        "MTTR pairs a failed run with the next successful run.",
    ],
}

with open(output, "w", encoding="utf-8") as handle:
    json.dump(payload, handle, indent=2)

print(json.dumps(payload, indent=2))
PY
