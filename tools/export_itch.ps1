# Exports TapFish to HTML5 (Single-Threaded WebGL2) and packages build/TapFish-itch-web.zip for itch.io.
$ErrorActionPreference = 'Stop'

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$GodotExe = "C:\Users\ganru\Documents\Godot\Godot_v4.6.2-stable_win64_console.exe"
$TemplateDir = Join-Path $env:APPDATA "Godot\export_templates\4.6.2.stable"
$WebDir = Join-Path $ProjectRoot "build\web"
$ZipPath = Join-Path $ProjectRoot "build\TapFish-itch-web.zip"

if (-not (Test-Path $GodotExe)) {
    Write-Error "Godot 4.6.2 console binary not found at: $GodotExe"
    exit 1
}

if (-not (Test-Path (Join-Path $TemplateDir "web_nothreads_release.zip"))) {
    Write-Host ""
    Write-Host "Godot 4.6.2 export templates are not installed yet." -ForegroundColor Yellow
    Write-Host "Install them in 1 click inside Godot Editor:"
    Write-Host "  1. Open Godot 4.6.2 -> Editor -> Manage Export Templates..."
    Write-Host "  2. Click 'Download and Install' for 4.6.2.stable"
    Write-Host "  3. Re-run: .\tools\export_itch.ps1"
    Write-Host ""
    exit 1
}

if (Test-Path $WebDir) { Remove-Item -Recurse -Force $WebDir }
New-Item -ItemType Directory -Force -Path $WebDir | Out-Null
if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }

Write-Host "Exporting TapFish Web (itch.io HTML5)..." -ForegroundColor Cyan
& $GodotExe --headless --path $ProjectRoot --export-release "Web (itch.io HTML5)" (Join-Path $WebDir "index.html")
if ($LASTEXITCODE -ne 0) {
    Write-Error "Godot web export failed (exit code $LASTEXITCODE)."
    exit $LASTEXITCODE
}

Write-Host "Packaging $ZipPath (with index.html at root)..." -ForegroundColor Cyan
Compress-Archive -Path (Join-Path $WebDir "*") -DestinationPath $ZipPath -Force

$sizeMB = [math]::Round((Get-Item $ZipPath).Length / 1MB, 2)
Write-Host "Done! Ready to upload to itch.io: $ZipPath ($sizeMB MB)" -ForegroundColor Green
