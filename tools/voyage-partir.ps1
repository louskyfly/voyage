param(
  [int]$Limit = 12,
  [int]$MessagesPerSession = 80,
  [string]$OutDir = "",
  [switch]$NoOpen,
  [switch]$NoCloud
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

function Get-JsonUtf8([string]$uri) {
  $response = Invoke-WebRequest -Uri $uri -UseBasicParsing -TimeoutSec 30
  $bytes = $response.RawContentStream.ToArray()
  $text = [System.Text.Encoding]::UTF8.GetString($bytes)
  return $text | ConvertFrom-Json
}

function Push-CloudSnapshot([string]$snapshotPath) {
  $previousEap = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  try {
    $repo = "louskyfly/voyage-data"
    $cloudDir = Join-Path $env:USERPROFILE "Documents\voyage-data"
    $gh = Get-Command gh -ErrorAction SilentlyContinue
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $gh -or -not $git) {
      Write-Warning "gh/git absents : instantane laisse uniquement dans OneDrive."
      return
    }

    if (-not (Test-Path (Join-Path $cloudDir ".git"))) {
      gh repo clone $repo $cloudDir 2>&1 | Out-Null
    }
    if (-not (Test-Path (Join-Path $cloudDir ".git"))) {
      Write-Warning "Depot cloud inaccessible : instantane laisse uniquement dans OneDrive."
      return
    }

    git -C $cloudDir pull --ff-only 2>&1 | Out-Null
    Copy-Item $snapshotPath (Join-Path $cloudDir "snapshot.json") -Force
    git -C $cloudDir add snapshot.json 2>&1 | Out-Null
    git -C $cloudDir -c user.name="Voyage" -c user.email="voyage@local" commit -m ("Snapshot " + (Get-Date).ToUniversalTime().ToString("o")) 2>&1 | Out-Null
    git -C $cloudDir push 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) {
      Write-Host "Depot cloud mis a jour." -ForegroundColor Green
    } else {
      Write-Warning "Push cloud impossible : instantane laisse uniquement dans OneDrive."
    }
  } finally {
    $ErrorActionPreference = $previousEap
  }
}

if (-not $OutDir) {
  $outRoot = Join-Path $env:USERPROFILE "OneDrive"
  if (-not (Test-Path $outRoot)) { $outRoot = Join-Path $env:USERPROFILE "Documents" }
  $OutDir = Join-Path $outRoot "Voyage"
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$port = Get-OpenChamberPort
$base = "http://127.0.0.1:$port"

Write-Host "Lecture des discussions recentes..."

$all = $null
try {
  $all = (Get-JsonUtf8 "$base/api/session?limit=40").data
} catch {
  Write-Host ""
  Write-Host "OpenChamber ne repond pas sur le port $port." -ForegroundColor Red
  Write-Host "Ouvre OpenChamber sur le PC, puis relance Partir."
  exit 1
}
$sessions = $all |
  Where-Object { -not $_.parentID -and $_.title } |
  Sort-Object { [double]$_.time.updated } -Descending |
  Select-Object -First $Limit

$result = @()
$totalMessages = 0

foreach ($session in $sessions) {
  try {
    $page = Get-JsonUtf8 "$base/api/session/$($session.id)/message?limit=$MessagesPerSession"
    $rawMessages = $page.data | Sort-Object { [double]$_.time.created }

    $messages = @()
    foreach ($message in $rawMessages) {
      if ($message.type -notin @("user", "assistant")) { continue }

      $texts = @()
      if ($message.text) { $texts += [string]$message.text }
      foreach ($part in @($message.content)) {
        if ($part.type -eq "text" -and $part.text) { $texts += [string]$part.text }
      }
      $text = ($texts -join "`n`n").Trim()
      if (-not $text) { continue }
      if ($text.Length -gt 6000) { $text = $text.Substring(0, 6000) + "`n[...]" }

      $messages += [ordered]@{
        role = $message.type
        text = $text
        time = [long]$message.time.created
      }
    }

    if ($messages.Count -eq 0) { continue }
    $totalMessages += $messages.Count

    $result += [ordered]@{
      id        = [string]$session.id
      title     = [string]$session.title
      directory = [string]$session.location.directory
      agent     = [string]$session.agent
      model     = [ordered]@{
        providerID = [string]$session.model.providerID
        modelID    = [string]$session.model.id
        variant    = [string]$session.model.variant
      }
      updatedAt = [long]$session.time.updated
      messages  = $messages
    }
  } catch {
    Write-Warning "Discussion ignoree ($($session.title)) : $($_.Exception.Message)"
  }
}

$snapshot = [ordered]@{
  app         = "openchamber-voyage"
  version     = 1
  generatedAt = (Get-Date).ToUniversalTime().ToString("o")
  sessions    = $result
}

$path = Join-Path $OutDir "snapshot.json"
$json = $snapshot | ConvertTo-Json -Depth 12
[System.IO.File]::WriteAllText($path, $json, (New-Object System.Text.UTF8Encoding($false)))

Write-Host ""
Write-Host "Instantane pret :" -ForegroundColor Green
Write-Host "  $path"
Write-Host ("  {0} discussions, {1} messages" -f $result.Count, $totalMessages)
Write-Host ""

if (-not $NoCloud) { Push-CloudSnapshot $path }

Write-Host "Sur l'iPad : ouvre Voyage ; l'instantane se recupere tout seul (cloud)."
Write-Host "Sans cloud : Importer snapshot.json depuis OneDrive."

if (-not $NoOpen) { Start-Process explorer.exe $OutDir }
