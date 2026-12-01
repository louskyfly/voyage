$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

function Get-OpenChamberPort {
  $settingsPath = Join-Path $env:USERPROFILE ".config\openchamber\settings.json"
  if (Test-Path $settingsPath) {
    try {
      $settings = Get-Content $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
      if ($settings.desktopLocalPort) { return [int]$settings.desktopLocalPort }
    } catch { }
  }
  return 57123
}

$port = Get-OpenChamberPort
$base = "http://127.0.0.1:$port"

try {
  $probe = Invoke-WebRequest -Uri "$base/api/session?limit=1" -UseBasicParsing -TimeoutSec 3
  if ($probe.StatusCode -ne 200) { exit 0 }
} catch {
  exit 0
}

$temp = Join-Path $env:TEMP "voyage-sync"
New-Item -ItemType Directory -Force -Path $temp | Out-Null

$partir = Join-Path $PSScriptRoot "voyage-partir.ps1"
& $partir -Limit 12 -MessagesPerSession 80 -OutDir $temp -NoOpen -NoCloud 2>&1 | Out-Null

$newFile = Join-Path $temp "snapshot.json"
if (-not (Test-Path $newFile)) { exit 0 }

$cloudDir = Join-Path $env:USERPROFILE "Documents\voyage-data"
$previousEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
try {
  $gh = Get-Command gh -ErrorAction SilentlyContinue
  if (-not (Test-Path (Join-Path $cloudDir ".git"))) {
    if ($gh) { gh repo clone louskyfly/voyage-data $cloudDir 2>&1 | Out-Null }
  }
  if (-not (Test-Path (Join-Path $cloudDir ".git"))) { exit 0 }

  git -C $cloudDir pull --ff-only 2>&1 | Out-Null
  $cloudFile = Join-Path $cloudDir "snapshot.json"
  $changed = $true
  if (Test-Path $cloudFile) {
    try {
      $new = Get-Content $newFile -Raw -Encoding UTF8 | ConvertFrom-Json
      $old = Get-Content $cloudFile -Raw -Encoding UTF8 | ConvertFrom-Json
      $newJson = ($new.sessions | ConvertTo-Json -Depth 12 -Compress)
      $oldJson = ($old.sessions | ConvertTo-Json -Depth 12 -Compress)
      if ($newJson -eq $oldJson) { $changed = $false }
    } catch {
      $changed = $true
    }
  }
  if (-not $changed) { exit 0 }

  Copy-Item $newFile $cloudFile -Force
  git -C $cloudDir add snapshot.json 2>&1 | Out-Null
  git -C $cloudDir -c user.name="Voyage" -c user.email="voyage@local" commit -m ("Sync " + (Get-Date).ToUniversalTime().ToString("o")) 2>&1 | Out-Null
  git -C $cloudDir push 2>&1 | Out-Null
} finally {
  $ErrorActionPreference = $previousEap
}
