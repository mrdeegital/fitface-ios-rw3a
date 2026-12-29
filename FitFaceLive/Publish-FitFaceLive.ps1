<#
.SYNOPSIS
    Pushes FitFaceLive/ to your GitHub repository so GitHub Actions (macos-15, Xcode 16)
    builds FitFace-Live.ipa for SideStore on iPhone 12. Stores zero tokens or credentials.
#>
param(
    [string]$RemoteUrl = ""
)

$ErrorActionPreference = "Stop"
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
Write-Host "============================================================" -ForegroundColor Yellow
Write-Host "  FitFace Live — Publish to GitHub for SideStore IPA Build" -ForegroundColor Yellow
Write-Host "============================================================" -ForegroundColor Yellow

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Error "Git is not installed. Install Git for Windows first."
}

if ([string]::IsNullOrWhiteSpace($RemoteUrl)) {
    Write-Host ""
    Write-Host "You can push to a new repo (e.g. fitface-live-rw3a) or a branch of fitface-ios-rw3a."
    $RemoteUrl = Read-Host "Paste your GitHub repository URL"
}
if ([string]::IsNullOrWhiteSpace($RemoteUrl)) {
    Write-Host "Cancelled." -ForegroundColor Gray
    exit 0
}

Push-Location $dir
try {
    if (-not (Test-Path ".git")) {
        git init -b main
    }
    git add -A
    if (git status --porcelain) {
        git commit -m "FitFace Live v2.2.0: FitFace iOS + Live Navigation (ANCS test + firmware wake screen)"
    }
    $hasOrigin = git remote | Select-String -SimpleMatch "origin"
    if ($hasOrigin) { git remote set-url origin $RemoteUrl } else { git remote add origin $RemoteUrl }
    git push -u origin main
    Write-Host ""
    Write-Host "Done! Open your repo's Actions tab to download FitFace-Live.ipa," -ForegroundColor Green
    Write-Host "then install it in SideStore on your iPhone 12 (with StosVPN active)." -ForegroundColor Green
} finally {
    Pop-Location
}
