#!/usr/bin/env pwsh
# Windows / PowerShell equivalent of extension/build-wasm.sh.
# Builds the browser-wasm bundle into extension/dist/.

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $RepoRoot

if (-not (Get-Command wasm-pack -ErrorAction SilentlyContinue)) {
    Write-Error "wasm-pack is required. Install it with 'cargo install wasm-pack' or from https://rustwasm.github.io/wasm-pack/installer/"
    exit 1
}

$S2TData   = Join-Path $RepoRoot "src\engine\s2t_data.rs"
$OpenCCDir = Join-Path $RepoRoot "data\opencc"
$S2TStamp  = Join-Path $OpenCCDir ".tables-generated"
$GenScript = Join-Path $RepoRoot "scripts\gen-s2t-tables.py"
$CargoToml = Join-Path $RepoRoot "Cargo.toml"

# Mirrors the Makefile's $(S2T_STAMP) rule: regenerate when s2t_data.rs or the
# stamp is missing, or when the generator or Cargo.toml is newer than the stamp.
$stale = -not (Test-Path $S2TData) -or -not (Test-Path $S2TStamp)
if (-not $stale) {
    $stampTime = (Get-Item $S2TStamp).LastWriteTimeUtc
    $stale = ((Get-Item $GenScript).LastWriteTimeUtc -gt $stampTime) -or
             ((Get-Item $CargoToml).LastWriteTimeUtc -gt $stampTime)
}

if ($stale) {
    $python = Get-Command python -ErrorAction SilentlyContinue
    if (-not $python) {
        $python = Get-Command python3 -ErrorAction SilentlyContinue
    }
    if (-not $python) {
        Write-Error "Python is required to generate $S2TData. Install Python 3 and re-run."
        exit 1
    }
    & $python.Source $GenScript
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & rustfmt $S2TData
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    New-Item -ItemType Directory -Force -Path $OpenCCDir | Out-Null
    if (Test-Path $S2TStamp) {
        (Get-Item $S2TStamp).LastWriteTimeUtc = [DateTime]::UtcNow
    } else {
        New-Item -ItemType File -Path $S2TStamp | Out-Null
    }
}

$wasmTargets = (& rustup target list --installed) -split "`r?`n"
if ($wasmTargets -notcontains "wasm32-unknown-unknown") {
    & rustup target add wasm32-unknown-unknown
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

& wasm-pack build "$RepoRoot" `
    --target web `
    --out-dir extension/dist `
    --out-name zhtw_mcp_wasm `
    --no-opt `
    --no-default-features `
    --features browser-wasm
exit $LASTEXITCODE
