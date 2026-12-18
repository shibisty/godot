@echo off
rem Build the Mariner Godot fork on Windows with MSVC. This script lives in <fork>\mariner\ and builds the fork
rem it is in (the folder above), whatever branch is checked out there.
rem Needs: Git, Python 3 (python in PATH), SCons (pip install scons),
rem        Visual Studio 2022 Build Tools with "Desktop development with C++".
rem Run: double-click. "build_windows.bat editor" - editor only.
rem "build_windows.bat tests" - editor only, built with unit tests (tests=yes), then runs the Mariner
rem        engine tests (--test --test-case="*Mariner*"); result in mariner\tests.log.
rem Full log: mariner\build.log
rem Output: mariner\bin\godot.windows.editor.x86_64.exe (+ console) and export templates,
rem         plus the NVIDIA Streamline (DLSS, Frame Generation, Reflex) runtime DLLs next to them (patches E2, E3).
rem Optional (patch E2b, GPU crash dumps): put NVIDIA_Nsight_Aftermath_SDK_*.zip (Windows x64, from
rem developer.nvidia.com/nsight-aftermath, needs a free NVIDIA account) into mariner\deps.
setlocal enabledelayedexpansion
set ROOT=%~dp0
for %%I in ("%ROOT%..") do set SRC=%%~fI
set LOG=%ROOT%build.log
echo Mariner Godot build %DATE% %TIME% > "%LOG%"

call :step "Checking tools"
where git >> "%LOG%" 2>&1 || (call :err "git not found in PATH" & goto :fail)
where python >> "%LOG%" 2>&1 || (call :err "python not found in PATH (install Python 3, tick 'Add to PATH')" & goto :fail)
python --version >> "%LOG%" 2>&1
python -m SCons --version >> "%LOG%" 2>&1 || (
  echo SCons not found - installing with pip...
  python -m pip install scons >> "%LOG%" 2>&1 || (call :err "pip install scons failed" & goto :fail)
)
set VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe
if not exist "%VSWHERE%" (call :err "Visual Studio Installer not found - install VS 2022 Build Tools with C++" & goto :fail)
"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath >> "%LOG%" 2>&1
for /f "usebackq delims=" %%I in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set VSPATH=%%I
if "%VSPATH%"=="" (call :err "MSVC C++ tools not found - in VS Installer add 'Desktop development with C++'" & goto :fail)
echo MSVC: %VSPATH%

call :step "Godot source (the fork above mariner\ = github.com/shibisty/godot)"
if not exist "%SRC%\SConstruct" (call :err "no Godot source in %SRC% - mariner\ must be inside the fork" & goto :fail)
cd /d "%SRC%" || goto :fail
echo   %SRC%
git log -1 --format="  %%h %%s" 2>> "%LOG%"
git log -1 --format="%%H %%s" >> "%LOG%" 2>&1
git status -sb >> "%LOG%" 2>&1

call :step "D3D12 dependencies"
set DEPS=%LOCALAPPDATA%\Godot\build_deps
rem Mesa NIR must be the ray tracing build (godot-nir-static raytracing-rel, patch E5d), DXC must be there (E7b):
rem reinstall everything when one of them is missing.
set NEED_DEPS=0
if not exist "%DEPS%\mesa-x86_64-msvc" set NEED_DEPS=1
if exist "%DEPS%\mesa-x86_64-msvc" (
  findstr /c:"dxil_runtime_data_resource" "%DEPS%\mesa-x86_64-msvc\godot-mesa\src\microsoft\compiler\dxil_container.h" >nul 2>&1 || set NEED_DEPS=1
)
if not exist "%DEPS%\dxc\bin\x64\dxcompiler.dll" set NEED_DEPS=1
if "!NEED_DEPS!"=="1" (
  echo   installing Mesa NIR ^(raytracing-rel^), PIX, Agility SDK, DXC...
  python misc\scripts\install_d3d12_sdk_windows.py >> "%LOG%" 2>&1
  if not exist "%DEPS%\mesa-x86_64-msvc" (
    echo   download failed - using mariner\deps\godot-nir-static-x86_64-msvc-release.zip
    if not exist "%DEPS%" mkdir "%DEPS%"
    python -c "import shutil,sys; shutil.unpack_archive(sys.argv[1], sys.argv[2])" "%ROOT%deps\godot-nir-static-x86_64-msvc-release.zip" "%DEPS%\mesa-x86_64-msvc" >> "%LOG%" 2>&1 || (call :err "no Mesa NIR for D3D12" & goto :fail)
  )
)

call :step "NVIDIA Nsight Aftermath SDK (optional)"
python "%ROOT%fetch_aftermath.py" headers "%ROOT%deps" "%SRC%" >> "%LOG%" 2>&1
if errorlevel 1 (
  echo   not found - building without GPU crash dumps, see mariner\README.md
) else (
  echo   headers copied to thirdparty\aftermath\include
)

call :step "Building editor (this takes a while)"
rem No BUILD_NAME needed: the fork tags every build as "mariner" (OS.has_feature("mariner"), version build name).
set JOBS=%NUMBER_OF_PROCESSORS%
set TESTS_OPT=
if /i "%1"=="tests" set TESTS_OPT=tests=yes
python -m SCons platform=windows target=editor d3d12=yes vulkan=yes production=yes use_aftermath=yes %TESTS_OPT% -j%JOBS% >> "%LOG%" 2>&1 || (call :err "editor build failed" & goto :fail)
if "%1"=="editor" goto :copy
if /i "%1"=="tests" goto :tests
call :step "Building export templates"
python -m SCons platform=windows target=template_release d3d12=yes vulkan=yes production=yes use_aftermath=yes -j%JOBS% >> "%LOG%" 2>&1 || (call :err "template_release build failed" & goto :fail)
python -m SCons platform=windows target=template_debug d3d12=yes vulkan=yes production=yes use_aftermath=yes -j%JOBS% >> "%LOG%" 2>&1 || (call :err "template_debug build failed" & goto :fail)
goto :copy

rem Unit tests (doctest) of the Mariner engine patches - only in a tests=yes build.
:tests
call :step "Mariner engine tests"
set TESTS_FAILED=
bin\godot.windows.editor.x86_64.console.exe --test --headless --test-case="*Mariner*" > "%ROOT%tests.log" 2>&1
if errorlevel 1 set TESTS_FAILED=1
type "%ROOT%tests.log" >> "%LOG%"
findstr /l /b /c:"[doctest] test cases" /c:"[doctest] assertions" "%ROOT%tests.log"
if defined TESTS_FAILED (
  echo   TESTS FAILED - details in mariner\tests.log
  echo ERROR: Mariner engine tests failed >> "%LOG%"
) else (
  echo   TESTS PASSED
  echo Mariner engine tests passed >> "%LOG%"
)

:copy
if not exist "%ROOT%bin" mkdir "%ROOT%bin"
set COPYFAIL=
for %%F in (bin\godot.windows.editor.x86_64*.exe bin\godot.windows.template_*.x86_64*.exe) do (
  copy /y "%%F" "%ROOT%bin\" >nul 2>&1 || set COPYFAIL=1
)
if defined COPYFAIL (
  echo WARNING: some executables in mariner\bin are in use and were NOT replaced - close Godot and the game, run the build again
  echo WARNING: executables in mariner\bin were not replaced ^(in use^) >> "%LOG%"
)

rem DLSS (patch E2), DLSS Frame Generation + Reflex (patch E3): pinned Streamline SDK release from GitHub (cached in
rem mariner\deps), production DLLs only. Without them the engine still works, the features are reported as unavailable.
call :step "NVIDIA Streamline runtime (DLSS, Frame Generation, Reflex)"
python "%ROOT%fetch_streamline.py" "%ROOT%deps" "%ROOT%bin" >> "%LOG%" 2>&1
if errorlevel 1 (
  echo WARNING: Streamline DLLs were not copied - DLSS will be unavailable, see mariner\build.log
  echo WARNING: Streamline DLLs were not copied >> "%LOG%"
) else (
  echo   sl.interposer.dll, sl.common.dll, sl.dlss.dll, nvngx_dlss.dll
  echo   sl.dlss_g.dll, nvngx_dlssg.dll, sl.reflex.dll, sl.pcl.dll, NvLowLatencyVk.dll
)
python "%ROOT%fetch_aftermath.py" dll "%ROOT%deps" "%ROOT%bin" >> "%LOG%" 2>&1
if not errorlevel 1 echo   GFSDK_Aftermath_Lib.x64.dll
echo.
if defined TESTS_FAILED echo WARNING: Mariner engine tests FAILED - see mariner\tests.log
echo Done: %ROOT%bin
echo Done >> "%LOG%"
pause
exit /b 0

:step
echo.
echo == %~1
echo == %~1 >> "%LOG%"
exit /b 0

:err
echo ERROR: %~1
echo ERROR: %~1 >> "%LOG%"
exit /b 0

:fail
echo.
echo BUILD FAILED - details in %LOG% (last lines below)
powershell -NoProfile -Command "Get-Content -Tail 25 '%LOG%'"
pause
exit /b 1
