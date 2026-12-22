<#
.SYNOPSIS
  Bootstrap Aegis Range: fetch the pinned upstream ARTEX checkout and write a guarded .env.

.DESCRIPTION
  Run once from the wrapper root (or anywhere):
    powershell -ExecutionPolicy Bypass -File .\scripts\setup.ps1

  The script:
    1. Clones https://github.com/BaaRai/ARTEX.git into .\artex at the requested release tag
       (default v0.7.2) when the checkout is not present yet.
    2. Copies .env.example -> .env when .env is missing, then fills:
         - fresh random POSTGRES_PASSWORD (48 hex chars) and ARTEX_RUNNER_TOKEN (64 hex chars)
         - ARTEX_BIND_ADDR=127.0.0.1, ARTEX_SANDBOX=required, ARTEX_NOISE_PROFILE=balanced
         - hard task/intent token and turn budgets
         - ARTEX_VERSION / ARTEX_REVISION from the checkout
    3. Verifies that .env is gitignored in the upstream checkout.

  Existing .env files are kept. Use -Force to regenerate a guarded .env on a FRESH install
  (rotating secrets against an existing database volume will break the stack).

.PARAMETER Version
  Upstream release tag or branch to clone (default: v0.7.2).

.PARAMETER Force
  Overwrite an existing artex\.env with freshly generated values (fresh installs only).
#>
param(
    [string]$Version = 'v0.7.2',
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$repo = Join-Path $root 'artex'
$envPath = Join-Path $repo '.env'
$examplePath = Join-Path $repo '.env.example'
$upstream = 'https://github.com/BaaRai/ARTEX.git'

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host '[FAIL] git not found. Install Git and open a new terminal.' -ForegroundColor Red
    exit 1
}

# 1. Upstream checkout (source of truth for the engine)
if (-not (Test-Path (Join-Path $repo 'docker-compose.yml'))) {
    Write-Host ("Cloning {0} at {1} into .\artex ..." -f $upstream, $Version)
    & git clone --depth 1 --branch $Version $upstream $repo
    if ($LASTEXITCODE -ne 0) {
        Write-Host '[FAIL] git clone failed. Check the tag/branch name and your network.' -ForegroundColor Red
        exit $LASTEXITCODE
    }
} else {
    Write-Host '[ OK ] artex checkout already present'
}

if (-not (Test-Path $examplePath)) {
    Write-Host '[FAIL] artex\.env.example not found in the checkout.' -ForegroundColor Red
    exit 1
}

function New-RandomHex {
    param([int]$Bytes)
    $buf = New-Object byte[] $Bytes
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($buf) } finally { $rng.Dispose() }
    return ([System.BitConverter]::ToString($buf) -replace '-', '').ToLowerInvariant()
}

function Set-EnvValue {
    param(
        [System.Collections.Generic.List[string]]$Lines,
        [string]$Key,
        [string]$Value
    )
    $pattern = '^\s*#?\s*' + [regex]::Escape($Key) + '='
    $replaced = $false
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i] -match $pattern) {
            if (-not $replaced) {
                $Lines[$i] = "$Key=$Value"
                $replaced = $true
            } else {
                $Lines.RemoveAt($i)
                $i--
            }
        }
    }
    if (-not $replaced) { $Lines.Add("$Key=$Value") }
}

# 2. Guarded .env
if ((Test-Path $envPath) -and -not $Force) {
    Write-Host '[ OK ] artex\.env already exists (kept; pass -Force to regenerate on a fresh install)'
} else {
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in (Get-Content -Path $examplePath)) { $lines.Add([string]$line) }

    $version = $Version
    $revision = ''
    if (Test-Path (Join-Path $repo '.git')) {
        $described = & git -C $repo describe --tags --always 2>$null
        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($described)) {
            $version = ([string]$described).Trim()
        }
        $rev = & git -C $repo rev-parse HEAD 2>$null
        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($rev)) {
            $revision = ([string]$rev).Trim()
        }
    }

    Set-EnvValue $lines 'POSTGRES_PASSWORD' (New-RandomHex 24)
    Set-EnvValue $lines 'ARTEX_RUNNER_TOKEN' (New-RandomHex 32)
    Set-EnvValue $lines 'ARTEX_BIND_ADDR' '127.0.0.1'
    Set-EnvValue $lines 'ARTEX_SANDBOX' 'required'
    Set-EnvValue $lines 'ARTEX_NOISE_PROFILE' 'balanced'
    Set-EnvValue $lines 'ARTEX_TASK_BUDGET_TOKENS' '4000000'
    Set-EnvValue $lines 'ARTEX_TASK_BUDGET_TURNS' '250'
    Set-EnvValue $lines 'ARTEX_INTENT_BUDGET_TOKENS' '500000'
    Set-EnvValue $lines 'ARTEX_INTENT_BUDGET_TURNS' '50'
    Set-EnvValue $lines 'ARTEX_VERSION' $version
    if ($revision) { Set-EnvValue $lines 'ARTEX_REVISION' $revision }

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllLines($envPath, $lines, $utf8NoBom)
    Write-Host '[ OK ] artex\.env written with random secrets and guarded defaults' -ForegroundColor Green
}

# 3. Make sure the generated secrets stay out of git
if (Test-Path (Join-Path $repo '.git')) {
    & git -C $repo check-ignore -q .env
    if ($LASTEXITCODE -eq 0) {
        Write-Host '[ OK ] artex\.env is gitignored'
    } else {
        Write-Host '[WARN] artex\.env is NOT gitignored by the checkout. Do not commit it.' -ForegroundColor Yellow
    }
}

Write-Host ''
Write-Host 'Defaults applied (checked again by doctor):' -ForegroundColor Cyan
Write-Host '  POSTGRES_PASSWORD / ARTEX_RUNNER_TOKEN  generated (hidden)'
Write-Host '  ARTEX_BIND_ADDR=127.0.0.1   ARTEX_SANDBOX=required   ARTEX_NOISE_PROFILE=balanced'
Write-Host '  Budgets: 4,000,000 tokens / 250 turns per task, 500,000 tokens / 50 turns per intent'
Write-Host ''
Write-Host 'Next steps:'
Write-Host '  powershell -ExecutionPolicy Bypass -File .\scripts\artex.ps1 doctor'
Write-Host '  powershell -ExecutionPolicy Bypass -File .\scripts\artex.ps1 build'
Write-Host '  powershell -ExecutionPolicy Bypass -File .\scripts\artex.ps1 up'
Write-Host '  powershell -ExecutionPolicy Bypass -File .\scripts\artex.ps1 token'
Write-Host 'Then open http://127.0.0.1:8787 and enter the one-time setup token.'
exit 0
