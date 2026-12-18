# Mariner diagnostics V5-B: builds the branch mariner-4.8-diagB, runs sw_resolve_colors.gd with MARINER_VR_DEBUG=0 and
# MARINER_VR_LOG=1 (every resolve draw: pipeline, ubershader; log: <fork>\colors_0.txt), then switches back to master and rebuilds it.
#   powershell -ExecutionPolicy Bypass -File <fork>\mariner\tests\v5\bench\run_vr_debug.ps1
$ErrorActionPreference = "Stop"
$fork = (Resolve-Path "$PSScriptRoot\..\..\..\..").Path
$godot = "$fork\bin\godot.windows.editor.x86_64.console.exe"
Set-Location $fork
git fetch "$fork\mariner\mariner-4.8-diagB.bundle" "mariner-4.8-diagB:mariner-4.8-diagB"
if ($LASTEXITCODE -ne 0) { throw "git fetch failed" }
git switch mariner-4.8-diagB
if ($LASTEXITCODE -ne 0) { throw "git switch failed" }
try {
	& "$fork\mariner\build_windows.bat" editor
	if ($LASTEXITCODE -ne 0) { throw "build failed" }
	Set-Location "$fork\mariner\tests\v5"
	$env:MARINER_VR_LOG = "1"
	foreach ($m in 0) {
		$env:MARINER_VR_DEBUG = "$m"
		Write-Host "MARINER_VR_DEBUG=$m"
		& $godot --path . --rendering-driver vulkan -s bench/sw_resolve_colors.gd *> "$fork\colors_$m.txt"
		Select-String -Path "$fork\colors_$m.txt" -Pattern "sw_resolve_colors:" | ForEach-Object { Write-Host $_.Line }
	}
	Remove-Item Env:\MARINER_VR_DEBUG
	Remove-Item Env:\MARINER_VR_LOG
} finally {
	Set-Location $fork
	git switch master
	& "$fork\mariner\build_windows.bat" editor
}
Write-Host "done: $fork\colors_0.txt"
