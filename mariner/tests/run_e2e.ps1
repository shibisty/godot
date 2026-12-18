# Mariner engine e2e on the PC: every scene of mariner/tests/*/ (mariner\ = in the fork, Documents\godot) with the engine build, results in files.
#   powershell -ExecutionPolicy Bypass -File mariner\tests\run_e2e.ps1                 # all
#   powershell -ExecutionPolicy Bypass -File mariner\tests\run_e2e.ps1 -Only e20,f,m   # some folders
#   ... -Godot C:\path\godot.windows.editor.x86_64.console.exe  -Timeout 900  -NoImport
#   ... -Driver d3d12 -Only e12,e20   # E5d: the scenes on D3D12 (Forward+ ones; post.gd keeps its own drivers)
#   ... -Method mobile -Only aa       # AA4: the ordinary scenes with another renderer (--rendering-method)
#   ... -Shots                        # also the pictures: every frame a scene reads back -> _runs\<run>\shots\<scene>\
#                                     # (MARINER_SHOTS; for the feature table of mariner\README.md)
# Output: mariner\tests\_runs\<date_time>\ - a log per scene and summary.txt (also printed). Exit code 0 - all ok.
# A scene passes when it prints "<name>_check ok" (some: "... PASS"), lambda_exit - when it exits with code 0, and
# multimesh_leak - also without "were leaked" at exit. Scenes open a window (GPU frames), do not touch the PC meanwhile.
param(
	[string]$Godot = "",
	[string[]]$Only = @(),
	[string]$Driver = "vulkan",
	[string]$Method = "",
	[int]$Timeout = 600,
	[switch]$NoImport,
	[switch]$Shots
)

$ErrorActionPreference = "Stop"
# -File passes "-Only e20,f,m" as one string
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ -ne "" })
$tests = $PSScriptRoot
if ($Godot -eq "") {
	$Godot = Join-Path $tests "..\..\bin\godot.windows.editor.x86_64.console.exe"
}
$Godot = (Resolve-Path $Godot).Path
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$out = Join-Path $tests "_runs\$stamp"
New-Item -ItemType Directory -Force -Path $out | Out-Null
$results = New-Object System.Collections.ArrayList

function Run-Godot([string]$dir, [string[]]$gargs, [string]$tag) {
	$log = Join-Path $out "$tag.log"
	$err = Join-Path $out "$tag.err.log"
	if ($Shots) {
		$env:MARINER_SHOTS = Join-Path $out "shots\$tag"
	} else {
		Remove-Item Env:\MARINER_SHOTS -ErrorAction SilentlyContinue
	}
	$p = Start-Process -FilePath $Godot -ArgumentList $gargs -WorkingDirectory $dir -NoNewWindow -PassThru `
		-RedirectStandardOutput $log -RedirectStandardError $err
	$null = $p.Handle    # PowerShell 5: keeps ExitCode readable after exit
	$timedOut = -not $p.WaitForExit($Timeout * 1000)
	if ($timedOut) {
		try { $p.Kill() } catch {}
		Start-Sleep -Seconds 2
	}
	$text = ""
	if (Test-Path $log) { $text += [IO.File]::ReadAllText($log) }
	if (Test-Path $err) { $text += "`n" + [IO.File]::ReadAllText($err) }
	[IO.File]::WriteAllText($log, $text)
	Remove-Item $err -ErrorAction SilentlyContinue
	$code = -1
	if (-not $timedOut) { $code = $p.ExitCode }
	return @{ text = $text; code = $code; timeout = $timedOut; log = $log }
}

function Add-Result([string]$name, [string]$status, [string]$detail, $r) {
	$errs = 0
	$valid = 0
	if ($r) {
		$errs = ([regex]::Matches($r.text, "(?m)^ERROR:")).Count
		$valid = ([regex]::Matches($r.text, "VUID-|Validation Error")).Count
	}
	[void]$results.Add([pscustomobject]@{ Scene = $name; Result = $status; Errors = $errs; Validation = $valid; Detail = $detail })
	$color = "Green"
	if ($status -ne "ok") { $color = "Red" }
	Write-Host ("{0,-34} {1,-8} {2}" -f $name, $status, $detail) -ForegroundColor $color
}

function Check-Line([string]$text) {
	# last "<name>_check ..." line (or "... PASS/FAIL")
	$m = [regex]::Matches($text, "(?m)^\S*_check\s+(.*)$")
	if ($m.Count -eq 0) { return $null }
	return $m[$m.Count - 1].Groups[1].Value.Trim()
}

function Scene-Status($r) {
	if ($r.timeout) { return @("timeout", "no result in $Timeout s") }
	# A script error fails the scene even if a check line was printed (a coroutine stopped by the error returns to its
	# caller, which may still print "ok").
	$se = [regex]::Match($r.text, "(?m)^SCRIPT ERROR:\s*(.*)$")
	if ($se.Success) { return @("FAIL", "script error: " + $se.Groups[1].Value.Trim()) }
	$c = Check-Line $r.text
	if ($null -eq $c) { return @("noresult", "exit code $($r.code), no *_check line (see log)") }
	if ($c -match "^(ok|PASS)\b") { return @("ok", $c) }
	return @("FAIL", $c)
}

$dirs = Get-ChildItem -Path $tests -Directory | Where-Object { $_.Name -ne "_runs" -and (Test-Path (Join-Path $_.FullName "project.godot")) }
if ($Only.Count -gt 0) {
	$dirs = $dirs | Where-Object { $Only -contains $_.Name }
}
Write-Host "Godot: $Godot"
Write-Host "Driver: $Driver"
Write-Host "Output: $out"
if ($Shots) { Write-Host "Shots: $(Join-Path $out 'shots')" }
# The engine build older than the newest patch in mariner\patches: the scenes would test the previous engine.
$stale = ""
$patchDir = Join-Path $tests "..\patches"
if (Test-Path $patchDir) {
	$newest = Get-ChildItem -Path $patchDir -Filter *.patch | Sort-Object LastWriteTime | Select-Object -Last 1
	$built = (Get-Item $Godot).LastWriteTime
	if ($newest -and $newest.LastWriteTime -gt $built) {
		$stale = "WARNING: the engine build ($($built.ToString('yyyy-MM-dd HH:mm'))) is older than $($newest.Name) ($($newest.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))) - rebuild first"
		Write-Host $stale -ForegroundColor Yellow
	}
}
try { & $Godot --version 2>$null | Out-File (Join-Path $out "version.txt") } catch {}

foreach ($d in $dirs) {
	$dir = $d.FullName
	if (-not $NoImport) {
		Write-Host "-- import $($d.Name)"
		$null = Run-Godot $dir @("--headless", "--path", ".", "--import") "$($d.Name)__import"
	}
	foreach ($s in (Get-ChildItem -Path $dir -Filter *.gd | Sort-Object Name)) {
		$name = "$($d.Name)/$($s.Name)"
		$tag = "$($d.Name)_$($s.BaseName)"
		switch ($s.Name) {
			"post.gd" {
				# E23: all three renderers (GT7 only on Mobile / Compatibility)
				$r = Run-Godot $dir @("--path", ".", "--rendering-driver", "vulkan", "-s", "post.gd") $tag
				$st = Scene-Status $r; Add-Result "$name (Forward+)" $st[0] $st[1] $r
				$r = Run-Godot $dir @("--path", ".", "--rendering-driver", "vulkan", "--rendering-method", "mobile", "-s", "post.gd", "--", "gt7") "${tag}_mobile"
				$st = Scene-Status $r; Add-Result "$name (Mobile, GT7)" $st[0] $st[1] $r
				$r = Run-Godot $dir @("--path", ".", "--rendering-driver", "opengl3", "--rendering-method", "gl_compatibility", "-s", "post.gd", "--", "gt7") "${tag}_compat"
				$st = Scene-Status $r; Add-Result "$name (Compatibility, GT7)" $st[0] $st[1] $r
			}
			"shading.gd" {
				# M1-M3: the overrides are read at start-up - first run with them off, second (defaults) compares
				$cfg = Join-Path $dir "override.cfg"
				Set-Content -Path $cfg -Encoding ASCII -Value "[rendering]`r`n`r`nshading/overrides/multiscatter_diffuse=false`r`nshading/overrides/micro_shadowing=false`r`nshading/overrides/multi_bounce_ao=false`r`nlights_and_shadows/multi_bounce_occlusion/enabled=false"
				try {
					$null = Run-Godot $dir @("--path", ".", "--rendering-driver", $Driver, "-s", "shading.gd") "${tag}_off"
				} finally {
					Remove-Item $cfg -ErrorAction SilentlyContinue
				}
				$r = Run-Godot $dir @("--path", ".", "--rendering-driver", $Driver, "-s", "shading.gd") $tag
				$st = Scene-Status $r; Add-Result $name $st[0] $st[1] $r
			}
			"lambda_exit.gd" {
				# E9: a lambda in a pending readback at quit must not crash (3 runs)
				$bad = 0
				for ($i = 1; $i -le 3; $i++) {
					$r = Run-Godot $dir @("--path", ".", "--rendering-driver", $Driver, "-s", "lambda_exit.gd") "${tag}_$i"
					if ($r.timeout -or $r.code -ne 0) { $bad++ }
				}
				if ($bad -eq 0) { Add-Result $name "ok" "3 of 3 exits clean" $r } else { Add-Result $name "FAIL" "$bad of 3 runs crashed or hung" $r }
			}
			default {
				$margs = @()
				if ($Method -ne "") { $margs = @("--rendering-method", $Method) }
				$r = Run-Godot $dir (@("--path", ".", "--rendering-driver", $Driver) + $margs + @("-s", $s.Name)) $tag
				$st = Scene-Status $r
				if ($s.Name -eq "multimesh_leak.gd" -and $st[0] -eq "ok" -and $r.text -match "were leaked") {
					$st = @("FAIL", "RD buffers leaked at exit")
				}
				Add-Result $name $st[0] $st[1] $r
			}
		}
	}
}

$okCount = @($results | Where-Object { $_.Result -eq "ok" }).Count
$summary = @()
$summary += "Mariner e2e $stamp - $okCount of $($results.Count) ok"
$summary += "Godot: $Godot ($Driver$(if ($Method -ne '') { ', ' + $Method }))"
if ($stale -ne "") { $summary += $stale }
$summary += ""
$summary += ($results | Format-Table -AutoSize -Wrap | Out-String -Width 240)
$summary += "Logs: $out"
if ($Shots) {
	$shotDir = Join-Path $out "shots"
	$count = 0
	if (Test-Path $shotDir) { $count = @(Get-ChildItem -Path $shotDir -Recurse -Filter *.png).Count }
	$summary += "Shots: $count pictures in $shotDir"
	Remove-Item Env:\MARINER_SHOTS -ErrorAction SilentlyContinue
}
$summary | Out-File -Encoding UTF8 (Join-Path $out "summary.txt")
Write-Host ""
Write-Host "$okCount of $($results.Count) ok. Summary: $(Join-Path $out 'summary.txt')"
if ($okCount -eq $results.Count) { exit 0 } else { exit 1 }
