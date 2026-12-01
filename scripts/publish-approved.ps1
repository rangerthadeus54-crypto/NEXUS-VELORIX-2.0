[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string[]]$Files,

  [Parameter(Mandatory = $true)]
  [string]$CommitMessage,

  [switch]$SkipValidation
)

Set-Location (Split-Path -Parent $PSScriptRoot)

$blockedPatterns = @(
  '^backend/',
  '^supabase/',
  '^src/auth/',
  '^src/api/',
  '^src/pages/OwnerAdminPage',
  '\.env($|\.)'
)

foreach ($file in $Files) {
  $normalized = $file.Replace('\', '/').TrimStart('./')
  if (-not (Test-Path -LiteralPath $normalized)) {
    throw "Approved file does not exist: $normalized"
  }
  foreach ($pattern in $blockedPatterns) {
    if ($normalized -match $pattern) {
      throw "Publishing this file is blocked by the safe frontend-only workflow: $normalized"
    }
  }
}

if (-not $SkipValidation) {
  npm.cmd run validate
  if ($LASTEXITCODE -ne 0) {
    throw "Validation failed. No files were staged or committed."
  }
}

$existingStaged = @(git diff --cached --name-only)
if ($existingStaged.Count -gt 0) {
  $unexpectedExisting = @($existingStaged | Where-Object { $_ -notin $Files })
  if ($unexpectedExisting.Count -gt 0) {
    throw "Unrelated files are already staged. Existing staged changes were preserved and the publish stopped."
  }
}

$untrackedApproved = @($Files | Where-Object { Test-Path -LiteralPath $_ })
git add -- @($Files)
if ($LASTEXITCODE -ne 0) {
  throw "Git staging failed."
}

$stagedFiles = @(git diff --cached --name-only)
$unexpectedStaged = @($stagedFiles | Where-Object { $_ -notin $Files })
if ($unexpectedStaged.Count -gt 0) {
  throw "The staged set changed unexpectedly. Staging stopped and existing staged changes were preserved."
}

Write-Host "`nExact staged files:"
$stagedFiles | ForEach-Object { Write-Host "  $_" }
Write-Host "`nComplete staged diff:"
git --no-pager diff --cached

$approval = Read-Host "`nType APPROVE to commit and push to origin/main"
if ($approval -ne 'APPROVE') {
  Write-Host "Approval was not granted. The approved files remain staged, and nothing was committed or pushed."
  exit 2
}

$branch = git branch --show-current
if ($branch -ne 'main') {
  throw "The active branch is '$branch', not production branch 'main'."
}

git commit -m $CommitMessage -m 'Co-authored-by: Copilot <223556219+Copilot@users.noreply.github.com>'
if ($LASTEXITCODE -ne 0) {
  throw "Commit failed."
}

git push origin main
if ($LASTEXITCODE -ne 0) {
  throw "Push failed."
}

$commit = git rev-parse HEAD
Write-Host "`nPushed commit: $commit"
git ls-remote origin refs/heads/main
