param(
  [string]$InDir = "",
  [switch]$DryRun,
  [switch]$NoCloud,
  [switch]$CloudOnly
)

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

if (-not $InDir) {
  $root = Join-Path $env:USERPROFILE "OneDrive"
  if (-not (Test-Path $root)) { $root = Join-Path $env:USERPROFILE "Documents" }
  $InDir = Join-Path $root "Voyage"
}

$cloudDir = Join-Path $env:USERPROFILE "Documents\voyage-data"
$cloudFile = Join-Path $cloudDir "prompts.json"
$payload = $null
$source = ""
$file = $null

if (-not $NoCloud) {
  $previousEap = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  try {
    if (-not (Test-Path (Join-Path $cloudDir ".git"))) {
      $gh = Get-Command gh -ErrorAction SilentlyContinue
      if ($gh) {
        gh repo clone louskyfly/voyage-data $cloudDir 2>&1 | Out-Null
      }
    }
    if (Test-Path (Join-Path $cloudDir ".git")) {
      git -C $cloudDir pull --ff-only 2>&1 | Out-Null
      if (Test-Path $cloudFile) {
        try {
          $candidate = Get-Content $cloudFile -Raw -Encoding UTF8 | ConvertFrom-Json
          if (@($candidate.prompts).Count -gt 0) {
            $payload = $candidate
            $source = "cloud"
          }
        } catch {
          Write-Warning "prompts.json du depot cloud illisible : $($_.Exception.Message)"
        }
      }
    }
  } finally {
    $ErrorActionPreference = $previousEap
  }
}

if (-not $payload -and $CloudOnly) {
  Write-Host "Aucun prompt cloud en attente."
  exit 0
}

if (-not $payload) {
  $file = Get-ChildItem -Path $InDir -Filter "prompts-voyage-*.json" -File -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

  if (-not $file) {
    Write-Host "Aucun prompt en attente (ni cloud, ni fichier dans $InDir)." -ForegroundColor Yellow
    exit 0
  }

  $payload = Get-Content $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
  $source = "file"
}

$prompts = @($payload.prompts)
if ($prompts.Count -eq 0) {
  Write-Host "Aucun prompt a envoyer." -ForegroundColor Yellow
  exit 0
}

$port = Get-OpenChamberPort
$base = "http://127.0.0.1:$port"
$queued = 0
$failed = 0

if (-not $DryRun) {
  try {
    $probe = Invoke-WebRequest -Uri "$base/api/session?limit=1" -UseBasicParsing -TimeoutSec 3
    if ($probe.StatusCode -ne 200) { exit 0 }
  } catch {
    Write-Host "OpenChamber ne repond pas : prompts conserves pour plus tard."
    exit 0
  }
}

Write-Host "Source : $source ($($prompts.Count) prompt(s))"

foreach ($prompt in $prompts) {
  $sessionId = [string]$prompt.sessionId
  $directory = [string]$prompt.directory
  $text = [string]$prompt.text
  $model = $prompt.model
  $agent = [string]$prompt.agent

  if (-not $sessionId -or -not $directory -or -not $text.Trim()) {
    Write-Warning "Prompt incomplet ignore ($($prompt.title))."
    $failed++
    continue
  }
  if (-not $model -or -not $model.providerID -or -not $model.modelID) {
    Write-Warning "Modele manquant pour '$($prompt.title)' : relance Partir pour regenerer l'instantane."
    $failed++
    continue
  }

  $sendConfig = [ordered]@{
    providerID = [string]$model.providerID
    modelID    = [string]$model.modelID
  }
  if ($model.variant) { $sendConfig.variant = [string]$model.variant }
  if ($agent) { $sendConfig.agent = $agent }

  $body = [ordered]@{
    directory = $directory
    item      = [ordered]@{
      content    = $text
      text       = $text
      sendConfig = $sendConfig
    }
  }

  if ($DryRun) {
    Write-Host ("[dry-run] {0} -> {1} ({2})" -f $prompt.title, $sessionId, $text.Length)
    $queued++
    continue
  }

  try {
    $json = $body | ConvertTo-Json -Depth 8
    Invoke-RestMethod -Uri "$base/api/message-queue/sessions/$sessionId/items" `
      -Method Post -ContentType "application/json; charset=utf-8" `
      -Body ([System.Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec 30 | Out-Null
    Write-Host "En attente d'envoi : $($prompt.title)" -ForegroundColor Green
    $queued++
  } catch {
    Write-Warning "Echec pour '$($prompt.title)' : $($_.Exception.Message)"
    $failed++
  }
}

if (-not $DryRun -and $queued -gt 0 -and $failed -eq 0) {
  if ($source -eq "cloud") {
    $previousEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
      $empty = '{"app":"openchamber-voyage","version":1,"prompts":[]}'
      [System.IO.File]::WriteAllText($cloudFile, $empty, (New-Object System.Text.UTF8Encoding($false)))
      git -C $cloudDir add prompts.json 2>&1 | Out-Null
      git -C $cloudDir -c user.name="Voyage" -c user.email="voyage@local" commit -m "Voyage: prompts envoyes" 2>&1 | Out-Null
      git -C $cloudDir push 2>&1 | Out-Null
      Write-Host "Depot cloud vide (les prompts sont en file d'attente)." -ForegroundColor Green
    } catch {
      Write-Warning "Impossible de vider le depot cloud : $($_.Exception.Message)"
    } finally {
      $ErrorActionPreference = $previousEap
    }
  } else {
    $sentDir = Join-Path $InDir "sent"
    New-Item -ItemType Directory -Force -Path $sentDir | Out-Null
    $stamp = Get-Date -Format "yyyy-MM-dd-HHmmss"
    $target = Join-Path $sentDir ("{0}-sent-{1}.json" -f $file.BaseName, $stamp)
    Move-Item -LiteralPath $file.FullName -Destination $target -Force
    Write-Host "Fichier archive : $target"
  }
} elseif (-not $DryRun -and $failed -gt 0) {
  Write-Host "Des prompts ont echoue : la source est conservee pour reessayer." -ForegroundColor Yellow
}

Write-Host ""
Write-Host ("Termine : {0} prompt(s) en file d'attente, {1} echec(s)." -f $queued, $failed)
if ($queued -gt 0 -and -not $DryRun) {
  Write-Host "Ouvre OpenChamber : les prompts partiront quand chaque discussion sera libre."
}
