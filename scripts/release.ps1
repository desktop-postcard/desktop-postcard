# Publishes a GitHub release for the version in project.yml and copies it to a local folder.
#
#   1. Bump MARKETING_VERSION (and CURRENT_PROJECT_VERSION) in project.yml and commit.
#   2. Run: pwsh scripts/release.ps1
#
# Pushes the commit, waits for the Tests workflow to pass on it, then tags v<version> and pushes
# the tag. The Release workflow builds and signs, then waits: approve or reject it with the command
# this prints, only on the owner's yes or no for this version. Once it has published, this downloads
# DesktopPostcard-<version>.dmg, DesktopPostcard-<version>.zip and SHA256SUMS.txt into
# <copy folder>\<version>\Mac, and writes a source zip into <copy folder>\<version>\Source.
#
# The copy folder is read from `.release-folder` in the repo root (git-ignored, one line
# with a full path). Without that file the release is only published on GitHub.

$ErrorActionPreference = 'Stop'

Set-Location (Join-Path $PSScriptRoot '..')

$CopyFolder = $null
if (Test-Path .release-folder) {
    $CopyFolder = (Get-Content .release-folder -TotalCount 1).Trim()
}

$match = Select-String -Path project.yml -Pattern 'MARKETING_VERSION:\s*"([^"]+)"'
if (-not $match) { throw 'MARKETING_VERSION not found in project.yml' }
$version = $match.Matches[0].Groups[1].Value
$tag = "v$version"

if ((git branch --show-current) -ne 'main') { throw 'Releases come from main: switch to main first.' }
if (git status --porcelain) { throw 'Working tree has uncommitted changes; commit them first.' }
git fetch --tags --quiet
if (git tag --list $tag) { throw "Tag $tag already exists. Bump MARKETING_VERSION in project.yml first." }

# Without a required reviewer the Release workflow stops before it signs anything.
$rules = gh api 'repos/{owner}/{repo}/environments/release' --jq '.protection_rules[].type'
if ($LASTEXITCODE -ne 0 -or $rules -notcontains 'required_reviewers') {
    throw "The repository has no 'release' environment with a required reviewer (see CLAUDE.md, Releases)."
}

git push --quiet origin HEAD
if ($LASTEXITCODE -ne 0) { throw 'Could not push main (is it behind origin/main?), so nothing was tagged.' }

# Release only a commit whose tests passed: the Release workflow runs none itself.
$head = git rev-parse HEAD
$testsId = $null
for ($i = 0; $i -lt 30 -and -not $testsId; $i++) {
    $testsId = gh run list --workflow tests.yml --commit $head --limit 1 --json databaseId --jq '.[0].databaseId'
    if (-not $testsId) { Start-Sleep -Seconds 5 }
}
if (-not $testsId) { throw "No Tests run for $head; start one with: gh workflow run tests.yml --ref main" }
Write-Host "Waiting for Tests on $head..."
gh run watch $testsId --exit-status
if ($LASTEXITCODE -ne 0) { throw "Tests failed on $head, so nothing was tagged: gh run view $testsId --log-failed" }

git tag -a $tag -m "Desktop Postcard $version"
git push --quiet origin $tag
if ($LASTEXITCODE -ne 0) { throw "Could not push $tag." }
Write-Host "Pushed $tag; waiting for the Release workflow..."

$sha = git rev-list -n 1 $tag
$runId = $null
for ($i = 0; $i -lt 30 -and -not $runId; $i++) {
    Start-Sleep -Seconds 5
    $runId = gh run list --workflow release.yml --commit $sha --limit 1 --json databaseId --jq '.[0].databaseId'
}
if (-not $runId) { throw 'Release workflow run did not start.' }

# Build and sign, then the approval, which can take as long as it needs, then publish.
# Stops waiting once the release is published: Homebrew and the update feed can take hours to get a Mac.
$told = $false
$failures = 0
$ended = 0
$published = $false
while ($true) {
    $run = gh run view $runId --json status,conclusion,url 2>$null | ConvertFrom-Json
    if (-not $run) {
        if (++$failures -ge 20) { throw "GitHub hasn't answered for 5 minutes. $tag is pushed; look at run $runId." }
        Start-Sleep -Seconds 15
        continue
    }
    $failures = 0
    # GitHub makes the release as a draft, uploads the files, then publishes it, so a draft doesn't count yet.
    $release = gh release view $tag --json isDraft 2>$null | ConvertFrom-Json
    $published = $null -ne $release -and -not $release.isDraft
    if ($published) { break }
    # Asked a few more times once the run has ended, in case GitHub didn't answer.
    if ($run.status -eq 'completed' -and ++$ended -ge 4) { break }
    if ($run.status -eq 'waiting' -and -not $told) {
        $told = $true
        $environment = gh api 'repos/{owner}/{repo}/environments/release' --jq '.id'
        Write-Host "$tag is built and signed, and nothing is published yet: $($run.url)"
        Write-Host "Only on the owner's answer for this version (state=approved or state=rejected):"
        Write-Host "  gh api -X POST 'repos/{owner}/{repo}/actions/runs/$runId/pending_deployments' -F 'environment_ids[]=$environment' -f state=approved -f comment='$tag'"
    }
    Start-Sleep -Seconds 15
}
if (-not $published) { throw "$tag isn't published, the Release workflow ended with '$($run.conclusion)': $($run.url)" }
if ($run.status -ne 'completed') {
    Write-Host "$tag is published. Homebrew and the update feed are still on their way: $($run.url)"
}
elseif ($run.conclusion -ne 'success') {
    # A job "cancelled" without any steps got no free Mac from GitHub.
    Write-Warning "$tag is published. Check that Homebrew and the update feed finish too: $($run.url). If one fails: gh run rerun $runId --failed"
}

if (-not $CopyFolder) {
    Write-Host "Release $tag published. No .release-folder file, so nothing was copied locally."
    exit 0
}

# Layout: <version>\Mac\<app>-<version>.dmg, .zip and SHA256SUMS.txt,
# and <version>\Source\<app>-<version>-source.zip
$versionFolder = Join-Path $CopyFolder $version
$macFolder = Join-Path $versionFolder 'Mac'
$sourceFolder = Join-Path $versionFolder 'Source'
New-Item -ItemType Directory -Force $macFolder, $sourceFolder | Out-Null

foreach ($asset in "DesktopPostcard-$version.dmg", "DesktopPostcard-$version.zip", 'SHA256SUMS.txt') {
    gh release download $tag --pattern $asset --dir $macFolder --clobber
    if ($LASTEXITCODE -ne 0) { throw "Could not download $asset from release $tag" }
}

# Check the copies against the release's checksums, so a bad download or copy fails loudly.
$sums = Get-Content (Join-Path $macFolder 'SHA256SUMS.txt')
foreach ($asset in "DesktopPostcard-$version.dmg", "DesktopPostcard-$version.zip") {
    $line = $sums | Where-Object { ($_ -split '\s+', 2)[1] -eq $asset }
    if (-not $line) { throw "SHA256SUMS.txt has no line for $asset" }
    $expected = ($line -split '\s+', 2)[0]
    $actual = (Get-FileHash -Algorithm SHA256 (Join-Path $macFolder $asset)).Hash
    if ($actual -ne $expected) {
        # Leave no bad copy behind: remove this version's Mac files, then stop.
        Remove-Item -Force (Join-Path $macFolder '*')
        throw "$asset doesn't match SHA256SUMS.txt, so the copies in $macFolder were removed. Download them again: gh release download $tag --dir `"$macFolder`""
    }
}
Write-Host 'Checksums match.'

$sourceZip = Join-Path $sourceFolder "DesktopPostcard-$version-source.zip"
git archive --format zip --prefix "DesktopPostcard-$version/" -o $sourceZip $tag
if ($LASTEXITCODE -ne 0) { throw 'Could not create the source zip' }

Write-Host "Release $tag published; saved to $versionFolder"
