#!/bin/bash
# Stops a release unless the repository's "release" environment needs an approval. The publish job in
# release.yml uses that environment, but GitHub creates a missing one by itself, without any rules, and
# then the job would publish unasked. Needs GH_TOKEN with "actions: read".
set -euo pipefail

RULES=$(gh api "repos/$GITHUB_REPOSITORY/environments/release" --jq '[.protection_rules[].type] | join(" ")')
echo "The release environment's rules: $RULES"
if [[ " $RULES " != *" required_reviewers "* ]]; then
  echo "::error::The release environment has no required reviewer, so nothing is published (see CLAUDE.md, Releases)"
  exit 1
fi
