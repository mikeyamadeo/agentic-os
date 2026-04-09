$ErrorActionPreference = "Stop"

$REPO_DIR = Join-Path $env:USERPROFILE ".claude\aos"
$SKILLS_DIR = Join-Path $env:USERPROFILE ".claude\skills"

Write-Host ""
Write-Host "  --- aos ----------------------------------------"
Write-Host ""

# Check prerequisites
$missing = @()
if (Get-Command claude -ErrorAction SilentlyContinue) { Write-Host "  + claude" } else { Write-Host "  x claude -- https://claude.ai/download"; $missing += "claude" }
if (Get-Command git -ErrorAction SilentlyContinue) { Write-Host "  + git" } else { Write-Host "  x git -- https://git-scm.com/download/win"; $missing += "git" }
if (Get-Command just -ErrorAction SilentlyContinue) { Write-Host "  + just" } else { Write-Host "  x just -- winget install Casey.Just"; $missing += "just" }

if ($missing.Count -gt 0) {
    Write-Host ""
    Write-Host "  Install missing tools and re-run."
    Write-Host ""
    exit 1
}

# Guard against installing in home directory
if ((Get-Location).Path -eq $env:USERPROFILE) {
    Write-Host ""
    Write-Host "  x You're in your home directory."
    Write-Host "    cd to where you want your workspace, then re-run."
    Write-Host ""
    exit 1
}

# Clone or pull
if (Test-Path (Join-Path $REPO_DIR ".git")) {
    $null = git -C $REPO_DIR pull --ff-only --quiet 2>&1
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  * Already installed -- updated"
    } else {
        Write-Host "  ! Update failed (local changes?). Installed version unchanged."
    }
} else {
    $parent = Split-Path $REPO_DIR -Parent
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    git clone https://github.com/mikeyamadeo/agentic-os.git $REPO_DIR --quiet
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  x Clone failed. Check network/auth."
        exit 1
    }
    Write-Host "  + Installed to ~/.claude/aos"
}

# Link skills (junction = no admin required, unlike symlinks)
if (-not (Test-Path $SKILLS_DIR)) { New-Item -ItemType Directory -Path $SKILLS_DIR -Force | Out-Null }
# Clean up stale junctions from pre-rename layout
foreach ($old in @("library", "workspace")) {
    $oldTarget = Join-Path $SKILLS_DIR $old
    if (Test-Path $oldTarget) { Remove-Item $oldTarget -Force -Recurse }
}
foreach ($skill in @("aos", "aos-issue", "aos-library")) {
    $target = Join-Path $SKILLS_DIR $skill
    $source = Join-Path $REPO_DIR "skills\$skill"

    # Skip real directories (not junctions/symlinks)
    if ((Test-Path $target) -and (Get-Item $target).PSIsContainer) {
        if (-not ((Get-Item $target).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            Write-Host "  ! ~/.claude/skills/$skill is a directory -- skipping"
            continue
        }
    }

    if (Test-Path $target) { Remove-Item $target -Force -Recurse }

    try {
        New-Item -ItemType Junction -Path $target -Target $source -ErrorAction Stop | Out-Null
    } catch {
        Copy-Item -Path $source -Destination $target -Recurse
    }
}
Write-Host "  + Skills linked"

# Write starter justfile
if (-not (Test-Path "justfile")) {
    $justContent = @"
set dotenv-load := true
set windows-shell := ["powershell.exe", "-NoLogo", "-Command"]

# List available commands
default:
    @just --list

# Set up workspace (guided)
install:
    claude --dangerously-skip-permissions --model opus "/aos"

# Update aos to latest version
update:
    git -C ~/.claude/aos pull --ff-only && echo "Updated. Restart your session."
"@
    [IO.File]::WriteAllText((Join-Path (Get-Location) "justfile"), $justContent)
    Write-Host "  + Wrote justfile"
} else {
    Write-Host "  * justfile exists -- skipping"
}

Write-Host ""
Write-Host "  -- next step -------------------------------------"
Write-Host ""
Write-Host "  Run from this directory:"
Write-Host ""
Write-Host "    just install"
Write-Host ""
