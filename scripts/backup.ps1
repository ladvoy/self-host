# pg_dump the compose database into backups/. Does not print connection secrets.
$ErrorActionPreference = "Stop"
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

Import-DotEnv ".env"
New-Item -ItemType Directory -Force -Path "backups" | Out-Null
$user = if ($env:POSTGRES_USER) { $env:POSTGRES_USER } else { "brain" }
$db = if ($env:POSTGRES_DB) { $env:POSTGRES_DB } else { "brain" }
$stamp = [DateTime]::UtcNow.ToString("yyyyMMddTHHmmssZ")
$out = Join-Path $Root "backups\brain-$stamp.sql"

& docker compose exec -T db pg_dump -U $user -d $db --no-owner -f /tmp/ladvoy-backup.sql
if ($LASTEXITCODE -ne 0) { throw "pg_dump failed ($LASTEXITCODE)" }
& docker compose cp "db:/tmp/ladvoy-backup.sql" $out
if ($LASTEXITCODE -ne 0) { throw "copy of dump failed ($LASTEXITCODE)" }
& docker compose exec -T db rm -f /tmp/ladvoy-backup.sql | Out-Null
Write-Host "Wrote backups/brain-$stamp.sql"
