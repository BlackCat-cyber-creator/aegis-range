<#
.SYNOPSIS
  Small operator wrapper for the Redteam ARTEX stack (Docker Desktop + overlay).

.DESCRIPTION
  Run from anywhere: powershell -ExecutionPolicy Bypass -File .\scripts\artex.ps1 <command>

  build           Build artex, artex-runner, artex-worker and artex-egress-proxy from source
  up              Start the stack and wait for /api/health
  down            Stop the stack (named volumes and engagement data are kept)
  ps              Show container status
  logs            Show the last log lines of the artex service (-Lines N, default 120)
  token           Print the one-time setup token (first run only)
  health          Check /api/health and /api/ready
  doctor          Pre-flight audit: Docker, .env safety settings, stack, git state
  backup          Dump Postgres + copy data/keys/skills volumes to .\backups\<timestamp>
  check-upstream  Compare the pinned artex checkout with upstream releases and main
  help            Show this help
#>
param(
    [ValidateSet('build', 'up', 'down', 'ps', 'logs', 'token', 'health', 'doctor', 'backup', 'check-upstream', 'help')]
    [string]$Command = 'help',
    [int]$Lines = 120,
    [string]$BackupDir = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$repo = Join-Path $root 'artex'
Set-Location $repo

# Per-user Docker Desktop does not update PATH in already-open terminals.
$dockerBin = Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\resources\bin'
if ((Test-Path $dockerBin) -and -not (Get-Command docker -ErrorAction SilentlyContinue)) {
    $env:Path = "$dockerBin;$env:Path"
}

$overlay = @('-f', 'docker-compose.yml', '-f', 'docker-compose.desktop.yml')

function Get-DotEnv {
    param([string]$Path = (Join-Path $repo '.env'))
    $values = @{}
    if (-not (Test-Path $Path)) { return $values }
    foreach ($line in Get-Content -Path $Path) {
        if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
            $name = $Matches[1]
            $value = $Matches[2].Trim()
            if ($value.Length -ge 2 -and (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'")))) {
                $value = $value.Substring(1, $value.Length - 2)
            }
            $values[$name] = $value
        }
    }
    return $values
}

function Test-DockerDaemon {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        Write-Host '[FAIL] docker CLI not found. Install Docker Desktop or open a new terminal.' -ForegroundColor Red
        return $false
    }
    $null = & docker info --format '{{.ServerVersion}}' 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Host '[FAIL] Docker engine is not reachable. Start Docker Desktop and wait for "Engine running".' -ForegroundColor Red
        return $false
    }
    return $true
}

function Get-BindHost {
    $envValues = Get-DotEnv
    if ($envValues['ARTEX_BIND_ADDR']) { return $envValues['ARTEX_BIND_ADDR'] }
    return '127.0.0.1'
}

function Test-Health {
    param([string]$HostName = (Get-BindHost), [int]$TimeoutSec = 4)
    $result = @{ Ok = $false; Health = ''; Ready = ''; Error = '' }
    try {
        $health = Invoke-WebRequest -Uri "http://${HostName}:8787/api/health" -UseBasicParsing -TimeoutSec $TimeoutSec
        $ready = Invoke-WebRequest -Uri "http://${HostName}:8787/api/ready" -UseBasicParsing -TimeoutSec $TimeoutSec
        $result.Health = [string]$health.Content
        $result.Ready = [string]$ready.Content
        $result.Ok = ($health.StatusCode -eq 200 -and $ready.StatusCode -eq 200)
    } catch {
        $result.Error = $_.Exception.Message
    }
    return $result
}

function Show-Help {
    Get-Help $PSCommandPath -Detailed | Out-String | Write-Host
}

switch ($Command) {
    'help' { Show-Help }

    'build' {
        if (-not (Test-DockerDaemon)) { exit 1 }
        & docker compose build artex artex-runner
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        & docker compose --profile build-only build artex-worker artex-egress-proxy
        exit $LASTEXITCODE
    }

    'up' {
        if (-not (Test-DockerDaemon)) { exit 1 }
        & docker compose @overlay up -d
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        Write-Host 'Waiting for the console health checks...'
        $deadline = (Get-Date).AddSeconds(120)
        $healthy = $false
        while ((Get-Date) -lt $deadline) {
            $h = Test-Health
            if ($h.Ok) { $healthy = $true; break }
            Start-Sleep -Seconds 3
        }
        if ($healthy) {
            Write-Host ("ARTEX is up: http://{0}:8787  (recording proxy on :8788)" -f (Get-BindHost)) -ForegroundColor Green
            exit 0
        }
        Write-Host 'Stack started but health checks did not pass within 120s. Run: .\scripts\artex.ps1 logs' -ForegroundColor Yellow
        exit 1
    }

    'down' {
        if (-not (Test-DockerDaemon)) { exit 1 }
        & docker compose @overlay down
        if ($LASTEXITCODE -eq 0) { Write-Host 'Stopped. Named volumes (data, keys, skills, pgdata) were kept.' }
        exit $LASTEXITCODE
    }

    'ps' { & docker compose @overlay ps; exit $LASTEXITCODE }

    'logs' { & docker compose @overlay logs "--tail=$Lines" artex; exit $LASTEXITCODE }

    'token' { & docker compose @overlay logs artex | Select-String 'Setup token'; exit 0 }

    'health' {
        $h = Test-Health
        if ($h.Ok) {
            Write-Host ("[ OK ] /api/health {0}" -f $h.Health) -ForegroundColor Green
            Write-Host ("[ OK ] /api/ready  {0}" -f $h.Ready) -ForegroundColor Green
            exit 0
        }
        Write-Host ("[FAIL] Console not healthy at http://{0}:8787 - {1}" -f (Get-BindHost), $h.Error) -ForegroundColor Red
        exit 1
    }

    'doctor' {
        $fail = 0; $warn = 0
        function Ok($m)   { Write-Host "[ OK ] $m" -ForegroundColor Green }
        function Note($m) { Write-Host "[INFO] $m" }
        function Warn($m) { $script:warn++; Write-Host "[WARN] $m" -ForegroundColor Yellow }
        function Fail($m) { $script:fail++; Write-Host "[FAIL] $m" -ForegroundColor Red }

        $daemon = $false
        if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
            Fail 'docker CLI not found (install Docker Desktop or open a new terminal).'
        } else {
            Ok ("docker CLI {0}" -f ((& docker --version) -replace '^Docker version ','' -replace ',.*$',''))
            $sv = & docker info --format '{{.ServerVersion}}' 2>$null
            if ($LASTEXITCODE -eq 0) { $daemon = $true; Ok "Docker engine running (server $sv)" }
            else { Fail 'Docker engine not reachable. Start Docker Desktop, then re-run doctor.' }
        }

        $envPath = Join-Path $repo '.env'
        if (-not (Test-Path $envPath)) {
            Fail 'artex/.env missing.'
            $envValues = @{}
        } else {
            Ok 'artex/.env present'
            $envValues = Get-DotEnv $envPath

            if (($envValues['POSTGRES_PASSWORD'] | Measure-Object -Character).Characters -ge 16) { Ok 'POSTGRES_PASSWORD length OK' } else { Fail 'POSTGRES_PASSWORD is short or empty' }
            if (($envValues['ARTEX_RUNNER_TOKEN'] | Measure-Object -Character).Characters -ge 32) { Ok 'ARTEX_RUNNER_TOKEN length OK' } else { Fail 'ARTEX_RUNNER_TOKEN missing or shorter than 32 chars' }

            if ($envValues['ARTEX_BIND_ADDR'] -eq '127.0.0.1') { Ok 'Console bound to 127.0.0.1' } else { Warn ("ARTEX_BIND_ADDR is '{0}' (expected 127.0.0.1 unless you front it with a tunnel/reverse proxy)" -f $envValues['ARTEX_BIND_ADDR']) }
            if ($envValues['ARTEX_SANDBOX'] -eq 'required') { Ok 'ARTEX_SANDBOX=required' } else { Warn ("ARTEX_SANDBOX is '{0}' (expected required)" -f $envValues['ARTEX_SANDBOX']) }
            if ($envValues['ARTEX_NOISE_PROFILE'] -in @('quiet', 'balanced')) { Ok ("Noise profile: {0}" -f $envValues['ARTEX_NOISE_PROFILE']) } else { Warn ("ARTEX_NOISE_PROFILE is '{0}' (use quiet or balanced for client targets)" -f $envValues['ARTEX_NOISE_PROFILE']) }

            $budgetNames = 'ARTEX_TASK_BUDGET_TOKENS', 'ARTEX_TASK_BUDGET_TURNS', 'ARTEX_INTENT_BUDGET_TOKENS', 'ARTEX_INTENT_BUDGET_TURNS'
            $missingBudgets = @($budgetNames | Where-Object { -not $envValues[$_] -or $envValues[$_] -eq '0' })
            if ($missingBudgets.Count -eq 0) { Ok 'Task and intent budgets are set' } else { Warn ("No hard cap for: {0} (unbounded spend)" -f ($missingBudgets -join ', ')) }

            if ($envValues['ARTEX_SHARED_BROWSER'] -eq 'true') { Warn 'ARTEX_SHARED_BROWSER=true (keep off unless a manual login/2FA hand-off is needed)' } else { Ok 'Shared browser off by default' }

            & git -C $repo check-ignore -q .env
            if ($LASTEXITCODE -eq 0) { Ok 'artex/.env is gitignored' } else { Fail 'artex/.env is NOT gitignored' }

            $dirty = & git -C $repo status --porcelain
            if ([string]::IsNullOrWhiteSpace(($dirty -join ''))) { Ok ("artex checkout clean on branch '{0}'" -f (& git -C $repo rev-parse --abbrev-ref HEAD)) } else { Warn 'artex checkout has uncommitted changes' }
        }

        if ($daemon) {
            $running = @(& docker compose @overlay ps --status running --services 2>$null)
            if ($running -contains 'artex') {
                Ok 'artex container is running'
                $h = Test-Health
                if ($h.Ok) { Ok ("Health OK: {0}" -f $h.Health) } else { Fail ("Health check failed: {0}" -f $h.Error) }

                # The container only picks up .env changes when it is recreated.
                foreach ($name in @('ARTEX_TASK_BUDGET_TOKENS', 'ARTEX_TASK_BUDGET_TURNS', 'ARTEX_INTENT_BUDGET_TOKENS', 'ARTEX_INTENT_BUDGET_TURNS', 'ARTEX_NOISE_PROFILE')) {
                    $live = (& docker compose @overlay exec -T artex printenv $name 2>$null | Select-Object -First 1)
                    if ($envValues.ContainsKey($name) -and ([string]$live) -ne ([string]$envValues[$name]) -and -not ([string]::IsNullOrEmpty($envValues[$name]) -and [string]::IsNullOrEmpty($live))) {
                        Warn ("$name in the running container ('$live') differs from .env ('$($envValues[$name])'). Run: .\scripts\artex.ps1 up")
                    }
                }
            } else {
                Warn 'Stack is not running (run: .\scripts\artex.ps1 up)'
            }
            $missingImages = @('artex:local', 'artex-runner:local', 'artex-worker:local', 'artex-egress-proxy:local' | Where-Object { -not (& docker image inspect $_ 2>$null) })
            if ($missingImages.Count -eq 0) { Ok 'Local images built (artex, runner, worker, egress-proxy)' } else { Warn ("Missing local images: {0} (run: .\scripts\artex.ps1 build)" -f ($missingImages -join ', ')) }
        }

        Write-Host ''
        if ($fail -gt 0) { Write-Host "doctor: $fail failure(s), $warn warning(s)" -ForegroundColor Red; exit 1 }
        Write-Host "doctor: OK ($warn warning(s))" -ForegroundColor Green
        exit 0
    }

    'backup' {
        if (-not (Test-DockerDaemon)) { exit 1 }
        $running = @(& docker compose @overlay ps --status running --services 2>$null)
        if (($running -notcontains 'postgres') -or ($running -notcontains 'artex')) {
            Write-Host '[FAIL] postgres and artex must be running. Start the stack with: .\scripts\artex.ps1 up' -ForegroundColor Red
            exit 1
        }
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        if ([string]::IsNullOrWhiteSpace($BackupDir)) { $BackupDir = Join-Path $root "backups\$stamp" }
        New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null

        Write-Host 'Dumping PostgreSQL...'
        & docker compose @overlay exec -T postgres sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" | gzip -c > /tmp/artex-backup.sql.gz'
        if ($LASTEXITCODE -ne 0) { Write-Host '[FAIL] pg_dump failed' -ForegroundColor Red; exit 1 }
        & docker compose @overlay cp "postgres:/tmp/artex-backup.sql.gz" (Join-Path $BackupDir 'artex-db.sql.gz')
        if ($LASTEXITCODE -ne 0) { Write-Host '[FAIL] copy of database dump failed' -ForegroundColor Red; exit 1 }
        $null = & docker compose @overlay exec -T postgres rm -f /tmp/artex-backup.sql.gz

        foreach ($vol in 'data', 'keys', 'skills') {
            Write-Host "Copying /app/$vol ..."
            & docker compose @overlay cp "artex:/app/$vol" (Join-Path $BackupDir $vol)
            if ($LASTEXITCODE -ne 0) { Write-Host "[FAIL] copy of /app/$vol failed" -ForegroundColor Red; exit 1 }
        }

        $readme = @'
ARTEX backup (database dump + /app/data, /app/keys, /app/skills).

CONTAINS SECRETS: keys/secret.key decrypts the LLM keys, MCP env and task credentials stored in
the database; data/ holds captured traffic and engagement evidence. Store encrypted, never commit.

Restore into an EMPTY database from artex/ with the stack's postgres + artex running:
  1. Database:
     docker compose -f docker-compose.yml -f docker-compose.desktop.yml cp .\artex-db.sql.gz postgres:/tmp/artex-db.sql.gz
     docker compose -f docker-compose.yml -f docker-compose.desktop.yml exec -T postgres sh -c 'gunzip -c /tmp/artex-db.sql.gz | psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
  2. Volumes:
     docker compose -f docker-compose.yml -f docker-compose.desktop.yml cp .\keys/. artex:/app/keys
     docker compose -f docker-compose.yml -f docker-compose.desktop.yml cp .\data/. artex:/app/data
     docker compose -f docker-compose.yml -f docker-compose.desktop.yml cp .\skills/. artex:/app/skills
  3. Restart: .\scripts\artex.ps1 down ; .\scripts\artex.ps1 up
'@
        Set-Content -Path (Join-Path $BackupDir 'RESTORE.txt') -Value $readme -Encoding ASCII

        $size = [math]::Round(((Get-ChildItem -Recurse -File $BackupDir | Measure-Object Length -Sum).Sum / 1MB), 1)
        Write-Host ("Backup written to {0} ({1} MB). It contains secrets - store it encrypted." -f $BackupDir, $size) -ForegroundColor Green
        exit 0
    }

    'check-upstream' {
        $envValues = Get-DotEnv (Join-Path $repo '.env')
        $pin = $envValues['ARTEX_VERSION']
        if ([string]::IsNullOrWhiteSpace($pin)) { $pin = (& git -C $repo describe --tags --abbrev=0 2>$null) }
        if ([string]::IsNullOrWhiteSpace($pin)) { $pin = 'v0.7.2' }
        $remoteUrl = (& git -C $repo remote get-url origin 2>$null)
        $slug = 'BaaRai/ARTEX'
        if ($remoteUrl -match 'github\.com[:/]([^/]+/[^/.]+)') { $slug = $Matches[1] }
        Write-Host ("Local pin: {0} (checkout {1} on branch '{2}')" -f $pin, (& git -C $repo rev-parse --short HEAD), (& git -C $repo rev-parse --abbrev-ref HEAD))

        $headers = @{ 'User-Agent' = 'redteam-artex-wrapper' }
        try {
            $latest = Invoke-RestMethod -Uri "https://api.github.com/repos/$slug/releases/latest" -Headers $headers -TimeoutSec 20
            if ($latest.tag_name -eq $pin) { Write-Host ("[ OK ] {0} is the latest tagged release." -f $pin) -ForegroundColor Green }
            else { Write-Host ("[WARN] Newer tagged release available: {0} (published {1}) - {2}" -f $latest.tag_name, ([string]$latest.published_at).Substring(0, 10), $latest.html_url) -ForegroundColor Yellow }

            $cmp = Invoke-RestMethod -Uri "https://api.github.com/repos/$slug/compare/${pin}...main" -Headers $headers -TimeoutSec 20
            if ($cmp.ahead_by -gt 0) {
                $sec = @($cmp.commits | Where-Object { ((($_.commit.message -split "`n")[0]) -match 'fix\(security\)|security:|harden|landlock|sandbox.*(refuse|enforce|isolat)') })
                Write-Host ("[INFO] main is {0} commits ahead of {1}; {2} look security-related:" -f $cmp.ahead_by, $pin, $sec.Count)
                foreach ($c in $sec) { Write-Host ("   {0} {1}" -f $c.sha.Substring(0, 7), (($c.commit.message -split "`n")[0])) }
                Write-Host 'Upgrade when a release is cut (see README "Staying current"); do not run unreleased main in client work without review.'
            } else {
                Write-Host ("[ OK ] Nothing on main ahead of {0}." -f $pin) -ForegroundColor Green
            }
        } catch {
            Write-Host ("[WARN] GitHub lookup failed: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
            Write-Host 'Manual check: git -C artex ls-remote --tags origin'
        }
        exit 0
    }
}
