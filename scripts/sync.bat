@echo off
setlocal
rem ============================================================
rem  Micro Modpack sync  -  runs before Minecraft launches
rem  (Modrinth App pre-launch hook: wscript //nologo sync.js, which runs
rem  this file with no window). Lives in the instance folder.
rem  Output goes to sync.log next to this file.
rem ============================================================
cd /d "%~dp0"
call :main > "%~dp0sync.log" 2>&1
exit /b %errorlevel%

:main
set "PACK_URL=https://raw.githubusercontent.com/Ronisens/micro-modpack/main/pack.toml"
set "BOOTSTRAP_URL=https://github.com/packwiz/packwiz-installer-bootstrap/releases/latest/download/packwiz-installer-bootstrap.jar"
echo [sync] %date% %time%
echo [sync] Instance folder: %CD%

rem ---- 1) Tailscale: connect if it isn't already. Never blocks the launch.
set "TS="
where tailscale >nul 2>nul && set "TS=tailscale"
if not defined TS if exist "%ProgramFiles%\Tailscale\tailscale.exe" set "TS=%ProgramFiles%\Tailscale\tailscale.exe"
if not defined TS (
  echo [sync] Tailscale not installed - showing the warning popup
  if exist "tailscale-missing.ps1" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "tailscale-missing.ps1"
  echo [sync] Continuing without Tailscale
) else (
  "%TS%" status >nul 2>nul
  if errorlevel 1 (
    echo [sync] Tailscale is off - running tailscale up
    "%TS%" up || echo [sync] tailscale up failed - continuing anyway
  ) else (
    echo [sync] Tailscale already connected
  )
)

rem ---- 2) Find Java: the launcher's, then Modrinth's own copies, then PATH.
set "JAVA="
if defined INST_JAVA if exist "%INST_JAVA%" set "JAVA=%INST_JAVA%"
if not defined JAVA (
  for /d %%D in ("%APPDATA%\ModrinthApp\meta\java_versions\*") do (
    if exist "%%D\bin\java.exe" set "JAVA=%%D\bin\java.exe"
    for /d %%E in ("%%D\*") do if exist "%%E\bin\java.exe" set "JAVA=%%E\bin\java.exe"
  )
)
if not defined JAVA where java >nul 2>nul && set "JAVA=java"
if not defined JAVA (
  echo [sync] ERROR: no Java found
  exit /b 1
)
echo [sync] Java: %JAVA%

rem ---- 3) Get the packwiz jars once, straight from GitHub release downloads.
rem      (The bootstrap's own update check uses the GitHub API, which is
rem       rate-limited to 60 requests/hour per internet connection, so we skip it.)
set "INSTALLER_URL=https://github.com/packwiz/packwiz-installer/releases/latest/download/packwiz-installer.jar"
for %%F in (packwiz-installer-bootstrap.jar packwiz-installer.jar) do (
  if exist "%%F" if %%~zF LSS 10000 (
    echo [sync] Removing broken %%F
    del "%%F"
  )
)
if not exist "packwiz-installer-bootstrap.jar" (
  echo [sync] Downloading packwiz-installer-bootstrap.jar
  curl -fsSL -o packwiz-installer-bootstrap.jar "%BOOTSTRAP_URL%"
  if errorlevel 1 (
    echo [sync] ERROR: could not download the packwiz bootstrap
    exit /b 1
  )
)
if not exist "packwiz-installer.jar" (
  echo [sync] Downloading packwiz-installer.jar
  curl -fsSL -o packwiz-installer.jar "%INSTALLER_URL%"
  if errorlevel 1 (
    echo [sync] ERROR: could not download packwiz-installer
    exit /b 1
  )
)

rem ---- 4) Sync the pack. A failure here stops the launch.
"%JAVA%" -jar packwiz-installer-bootstrap.jar --bootstrap-no-update -s client "%PACK_URL%"
if errorlevel 1 (
  echo [sync] ERROR: modpack sync failed %time%
  exit /b 1
)
echo [sync] Done %date% %time%
exit /b 0
