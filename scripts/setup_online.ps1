# NevadIA — preparación CON conexión (una sola vez). Después todo funciona sin internet.
# Descarga dependencias de Python, llama.cpp (CPU y Vulkan) y los modelos GGUF; construye la base desde los PDF.
# Uso:  powershell -ExecutionPolicy Bypass -File scripts\setup_online.ps1 [-Quality]   (-Quality agrega el modelo 4B)
param([switch]$Quality)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$llamaBuild = "b12776"

if (-not (Test-Path ".venv\Scripts\python.exe")) {
  if (Get-Command uv -ErrorAction SilentlyContinue) { uv venv .venv } else { py -3 -m venv .venv }
}
$py = ".venv\Scripts\python.exe"
if (Get-Command uv -ErrorAction SilentlyContinue) { uv pip install --python $py -r requirements.txt } else { & $py -m pip install -r requirements.txt }
# Copia de las ruedas para reinstalar sin conexión:  pip install --no-index --find-links vendor\wheels -r requirements.txt
& $py -m pip download -r requirements.txt -d vendor\wheels 2>$null | Out-Null

New-Item -ItemType Directory -Force runtime\downloads, models | Out-Null
foreach ($flavor in @("cpu", "vulkan")) {
  $zip = "runtime\downloads\llama-$flavor.zip"
  if (-not (Test-Path "runtime\llama-$flavor\llama-server.exe")) {
    Invoke-WebRequest "https://github.com/ggml-org/llama.cpp/releases/download/$llamaBuild/llama-$llamaBuild-bin-win-$flavor-x64.zip" -OutFile $zip
    Expand-Archive $zip -DestinationPath "runtime\llama-$flavor" -Force
  }
}
$models = @{ "Qwen3-1.7B-Q4_K_M.gguf" = "https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf" }
if ($Quality) { $models["Qwen3-4B-Instruct-2507-Q4_K_M.gguf"] = "https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/main/Qwen3-4B-Instruct-2507-Q4_K_M.gguf" }
foreach ($m in $models.Keys) {
  if (-not (Test-Path "models\$m")) { Write-Host "Descargando $m…"; Invoke-WebRequest $models[$m] -OutFile "models\$m" }
}
& $py -m nevadia.ingest
Write-Host "Listo. Desde ahora NevadIA funciona sin conexión: scripts\start.ps1"
