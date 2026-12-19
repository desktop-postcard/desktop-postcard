# Re-records every screenshot after a UI change and puts the finished files into this checkout.
#
#   Run: pwsh scripts/screenshots.ps1
#
# Pushes the current branch, runs the Screenshots workflow on it (a macOS runner with a 2880 x 1800
# Retina display, the app seeded with the stand-in wallpapers, light and dark mode), waits, and
# unpacks the result over the repo:
#   site/images/guide/{menu,source}-{light,dark}.webp   user guide and README
# Review the changes with git diff, then commit them like any other change.

$ErrorActionPreference = 'Stop'

Set-Location (Join-Path $PSScriptRoot '..')

$branch = git branch --show-current
if (-not $branch) { throw 'Not on a branch.' }
if (git status --porcelain) { throw 'Working tree has uncommitted changes; commit them first.' }

git push --quiet origin HEAD
$sha = git rev-parse HEAD
gh workflow run screenshots.yml --ref $branch
Write-Host "Started Screenshots on $branch; waiting for it..."

$runId = $null
for ($i = 0; $i -lt 30 -and -not $runId; $i++) {
    Start-Sleep -Seconds 5
    $runId = gh run list --workflow screenshots.yml --commit $sha --event workflow_dispatch --limit 1 --json databaseId --jq '.[0].databaseId'
}
if (-not $runId) { throw 'Screenshots workflow run did not start.' }

gh run watch $runId --exit-status
if ($LASTEXITCODE -ne 0) { throw "Screenshots workflow failed: gh run view $runId --log-failed" }

# gh run download won't overwrite existing files, so unpack into a temporary folder and copy from there.
$tmp = Join-Path ([IO.Path]::GetTempPath()) "screenshots-$runId"
Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
gh run download $runId --name screenshots-finished --dir $tmp
if ($LASTEXITCODE -ne 0) { throw 'Could not download the finished screenshots.' }
Copy-Item -Recurse -Force (Join-Path $tmp '*') .
Remove-Item -Recurse -Force $tmp
git status --short -- site/images/guide
Write-Host 'Done. The raw captures are in the run''s "screenshots" artifact for a day.'
