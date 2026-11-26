# NevadIA — arranque 100 % sin conexión (Windows). Uso:  powershell -ExecutionPolicy Bypass -File scripts\start.ps1 [-Kiosk]
param([switch]$Kiosk)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$py = Join-Path $root ".venv\Scripts\python.exe"
if (-not (Test-Path $py)) { Write-Host "Falta el entorno .venv. Ejecuta primero scripts\setup_online.ps1 (con conexión) o copia la carpeta completa desde la memoria USB."; exit 1 }
if (-not (Test-Path (Join-Path $root "data\build\nevadia.db"))) {
  Write-Host "Construyendo la base de conocimiento desde los guiones (contexto\*.pdf)…"
  & $py -m nevadia.ingest
}
New-Item -ItemType Directory -Force (Join-Path $root "logs") | Out-Null
$server = Start-Process -FilePath $py -ArgumentList "-m", "nevadia.server" -WorkingDirectory $root -PassThru -WindowStyle Minimized `
  -RedirectStandardOutput (Join-Path $root "logs\server.out.log") -RedirectStandardError (Join-Path $root "logs\server.err.log")
Write-Host "Iniciando NevadIA (PID $($server.Id))…"
for ($i = 0; $i -lt 60; $i++) {
  try { Invoke-RestMethod -Uri "http://127.0.0.1:8000/api/status" -TimeoutSec 2 | Out-Null; break } catch { Start-Sleep -Milliseconds 500 }
}
$url = "http://127.0.0.1:8000/"
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($edge) {
  if ($Kiosk) { Start-Process $edge -ArgumentList "--kiosk", $url, "--edge-kiosk-type=fullscreen", "--no-first-run" }
  else { Start-Process $edge -ArgumentList "--app=$url", "--no-first-run" }
} else { Start-Process $url }
Write-Host "NevadIA listo en $url  (sin internet; para detener: Stop-Process -Id $($server.Id))"
