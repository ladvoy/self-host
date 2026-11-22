# Core is up: brain db=ok, admin token works, /signin is 200.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

function Import-DotEnv([string]$Path) {
  if (-not (Test-Path -LiteralPath $Path)) { throw "missing $Path" }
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

Import-DotEnv ".env"
Import-DotEnv ".secrets\project.env"

$brainPort = if ($env:BRAIN_PUBLISH_PORT) { $env:BRAIN_PUBLISH_PORT } else { "8080" }
$webPort = if ($env:WEB_PUBLISH_PORT) { $env:WEB_PUBLISH_PORT } else { "3000" }

$health = $null
for ($i = 0; $i -lt 30; $i++) {
  try {
    $health = Invoke-RestMethod -Uri "http://127.0.0.1:$brainPort/healthz" -TimeoutSec 3
    if ($health.status -eq "ok" -and $health.db -eq "ok") { break }
  } catch { }
  Start-Sleep -Seconds 2
}
if (-not $health -or $health.db -ne "ok") { throw "GET /healthz did not report db=ok" }
Write-Host "brain /healthz db=ok"

$slug = $env:BRAIN_PROJECT_ID
if (-not $slug -or -not $env:BRAIN_ADMIN_TOKEN -or -not $env:BRAIN_CONTEXT_TOKEN) {
  throw ".secrets/project.env is missing BRAIN_PROJECT_ID, BRAIN_ADMIN_TOKEN, or BRAIN_CONTEXT_TOKEN"
}
$headers = @{ Authorization = "Bearer $($env:BRAIN_ADMIN_TOKEN)" }
$project = Invoke-RestMethod -Uri "http://127.0.0.1:$brainPort/v1/projects/$slug" -Headers $headers
if ($project.slug -ne $slug) { throw "GET /v1/projects/$slug returned an unexpected slug" }
Write-Host "brain project $slug accepts the saved admin token"

$signin = $null
for ($i = 0; $i -lt 30; $i++) {
  try {
    $signin = Invoke-WebRequest -Uri "http://127.0.0.1:$webPort/signin" -UseBasicParsing -TimeoutSec 5
    if ($signin.StatusCode -eq 200) { break }
  } catch { }
  Start-Sleep -Seconds 2
}
if (-not $signin -or $signin.StatusCode -ne 200) { throw "GET /signin did not return 200" }
if ($signin.Content -notmatch "Sign in") { throw "GET /signin body has no Sign in heading" }
Write-Host "web-ui /signin 200"
