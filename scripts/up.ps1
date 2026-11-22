# Bring up the core (db, brain, web-ui). Build the butler image.
# Start butler only when TELEGRAM_BOT_TOKEN is set in .env.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

function Import-DotEnv([string]$Path) {
  if (-not (Test-Path -LiteralPath $Path)) { return }
  Get-Content -LiteralPath $Path | ForEach-Object {
    $line = $_.Trim()
    if ($line -eq "" -or $line.StartsWith("#")) { return }
    $eq = $line.IndexOf("=")
    if ($eq -lt 1) { return }
    $k = $line.Substring(0, $eq).Trim()
    $v = $line.Substring($eq + 1).Trim()
    Set-Item -Path "Env:$k" -Value $v
  }
}

if (-not (Test-Path -LiteralPath ".env")) {
  Copy-Item ".env.example" ".env"
  Write-Host "Created .env from .env.example. Change SESSION_SECRET before this host is reachable beyond your machine."
}
Import-DotEnv ".env"
New-Item -ItemType Directory -Force -Path ".secrets", "backups" | Out-Null

$sw = [Diagnostics.Stopwatch]::StartNew()

Write-Host "Starting database, migrations, and brain..."
docker compose up -d --build brain
if ($LASTEXITCODE -ne 0) { throw "brain compose up failed ($LASTEXITCODE)" }

$brainPort = if ($env:BRAIN_PUBLISH_PORT) { $env:BRAIN_PUBLISH_PORT } else { "8080" }
$healthy = $false
for ($i = 0; $i -lt 90; $i++) {
  try {
    $h = Invoke-RestMethod -Uri "http://127.0.0.1:$brainPort/healthz" -TimeoutSec 3
    if ($h.status -eq "ok" -and $h.db -eq "ok") { $healthy = $true; break }
  } catch { }
  Start-Sleep -Seconds 2
}
if (-not $healthy) { throw "brain did not report db=ok on 127.0.0.1:$brainPort" }

$secrets = Join-Path $Root ".secrets\project.env"
if (-not (Test-Path -LiteralPath $secrets)) {
  $slug = if ($env:PROJECT_SLUG) { $env:PROJECT_SLUG } else { "home" }
  $name = if ($env:PROJECT_NAME) { $env:PROJECT_NAME } else { "Home" }
  if ($slug -match '[^a-z0-9-]' -or $name -match '"') {
    throw "PROJECT_SLUG must be lowercase letters, digits, and hyphens; PROJECT_NAME must not contain quotes."
  }
  $body = '{"slug":"' + $slug + '","name":"' + $name + '"}'
  try {
    $proj = Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$brainPort/v1/projects" -ContentType "application/json" -Body $body
  } catch {
    throw "POST /v1/projects failed. If this slug already exists, restore .secrets/project.env or remove the db volume. $($_.Exception.Message)"
  }
  $admin = $proj.PSObject.Properties["admin_token"].Value
  $ctx = $proj.PSObject.Properties["context_token"].Value
  $gotSlug = $proj.PSObject.Properties["slug"].Value
  if (-not $admin -or -not $ctx -or -not $gotSlug) { throw "project response did not include slug and both tokens" }
  $text = "BRAIN_PROJECT_ID=$gotSlug`nBRAIN_ADMIN_TOKEN=$admin`nBRAIN_CONTEXT_TOKEN=$ctx`n"
  $utf8 = New-Object System.Text.UTF8Encoding $false
  [System.IO.File]::WriteAllText($secrets, $text, $utf8)
  Write-Host "Wrote .secrets/project.env. The brain shows these tokens once; keep the file."
} else {
  Write-Host ".secrets/project.env already present; not creating another project."
}

Write-Host "Starting web-ui..."
docker compose --profile ui up -d --build web
if ($LASTEXITCODE -ne 0) { throw "web compose up failed ($LASTEXITCODE)" }

Write-Host "Building butler image..."
docker compose --profile telegram build butler
if ($LASTEXITCODE -ne 0) { throw "butler build failed ($LASTEXITCODE)" }

$token = $env:TELEGRAM_BOT_TOKEN
if ($token -and $token.Trim() -ne "") {
  Write-Host "Starting butler..."
  docker compose --profile telegram up -d butler
  if ($LASTEXITCODE -ne 0) { throw "butler compose up failed ($LASTEXITCODE)" }
} else {
  Write-Host "TELEGRAM_BOT_TOKEN is empty. Butler image is built and the container is not started."
}

& (Join-Path $PSScriptRoot "smoke.ps1")
Write-Host ("Core ready in {0:n0}s. First build includes image pulls; the 10-minute promise is for a machine that already has the images." -f $sw.Elapsed.TotalSeconds)
