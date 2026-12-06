@echo off
setlocal
rem ============================================================
rem  Micro Modpack sync  -  runs before Minecraft launches.
rem  Modrinth pre-launch hook:  wscript //nologo sync.js
rem  (sync.js runs this file with no window and passes the exit
rem  code back: 0 = launch, anything else = don't launch).
rem  Lives in the instance folder. Output goes to sync.log.
rem ============================================================
cd /d "%~dp0"
call :main > "%~dp0sync.log" 2>&1
exit /b %errorlevel%

:main
set "PACK_URL=https://raw.githubusercontent.com/Ronisens/micro-modpack/main/pack.toml"
set "BOOTSTRAP_URL=https://github.com/packwiz/packwiz-installer-bootstrap/releases/latest/download/packwiz-installer-bootstrap.jar"
set "INSTALLER_URL=https://github.com/packwiz/packwiz-installer/releases/latest/download/packwiz-installer.jar"
set "POPUP=powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File popups.ps1"
echo [sync] %date% %time%
echo [sync] Instance folder: %CD%

rem ---- 0) The hook ran, so remove the "hook missing" tripwire mod that
rem      ships in the .mrpack (it stops the game if this script never runs).
if exist "mods\micro-modpack-hook-check.jar" (
  del "mods\micro-modpack-hook-check.jar" && echo [sync] Removed the hook-check tripwire
)

rem ---- 1) Tailscale. Missing: popup (download / continue / cancel).
rem      Service stopped: popup, then one Windows admin prompt to start it
rem      (and set it to start with Windows again); No = launch without it.
rem      Not signed in: sign-in popup (launch / cancel). Signed in but off:
rem      tailscale up, giving up after 15 s. Once connected: unattended mode
rem      on, so it stays connected without the tray app. Never blocks the
rem      launch by itself.
call :find_tailscale
if not defined TS (
  echo [sync] Tailscale not installed - showing the popup
  %POPUP% -Kind tailscale
  if errorlevel 1 (
    echo [sync] Player canceled the launch from the Tailscale popup
    %POPUP% -Kind cancelled
    exit /b 1
  )
  call :find_tailscale
)
if not defined TS (
  echo [sync] Continuing without Tailscale
) else (
  call :tailscale_connect
  if errorlevel 1 (
    echo [sync] Player canceled the launch from the sign-in popup
    %POPUP% -Kind cancelled
    exit /b 1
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
  goto :failed
)
echo [sync] Java: %JAVA%

rem ---- 3) Get the packwiz jars once, straight from GitHub release downloads.
rem      (The bootstrap's own update check uses the GitHub API, which is
rem       rate-limited to 60 requests/hour per internet connection, so we skip it.)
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
    goto :failed
  )
)
if not exist "packwiz-installer.jar" (
  echo [sync] Downloading packwiz-installer.jar
  curl -fsSL -o packwiz-installer.jar "%INSTALLER_URL%"
  if errorlevel 1 (
    echo [sync] ERROR: could not download packwiz-installer
    goto :failed
  )
)

rem ---- 4) Sync the pack. A failure here stops the launch.
"%JAVA%" -jar packwiz-installer-bootstrap.jar --bootstrap-no-update -s client "%PACK_URL%"
if errorlevel 1 (
  rem packwiz always asks Quit / Continue on a failure, so exit 1 here
  rem means the player chose Quit.
  echo [sync] Player clicked Quit in packwiz - launch canceled %time%
  %POPUP% -Kind cancelled
  exit /b 1
)
rem ---- 5) Post-sync: download scripts/post-sync.bat from the repo and run
rem      it, so script changes reach every player without a new .mrpack.
rem      It runs in its own cmd and its result is ignored, so it can never
rem      stop the launch. If the download fails, this step is skipped.
set "POSTSYNC_URL=%PACK_URL:pack.toml=scripts/post-sync.bat%"
if exist "post-sync.bat" del "post-sync.bat"
curl -fsSL -o post-sync.bat "%POSTSYNC_URL%"
if errorlevel 1 (
  echo [sync] Could not download post-sync.bat - skipping it
  if exist "post-sync.bat" del "post-sync.bat"
) else (
  cmd /d /c post-sync.bat
  echo [sync] post-sync.bat finished
)

echo [sync] Done %date% %time%
exit /b 0

:failed
rem Explain the launch stop before Modrinth shows its own error.
echo [sync] Launch cancelled %time%
%POPUP% -Kind syncfailed
exit /b 1

:tailscale_connect
rem Exit 1 only if the player clicked Cancel launch in the sign-in popup.
call :tailscale_service
"%TS%" status >nul 2>nul
if not errorlevel 1 (
  echo [sync] Tailscale already connected
  goto :tailscale_unattended
)
set "TS_LOGGEDOUT="
"%TS%" status 2>&1 | findstr /i /c:"Logged out" >nul && set "TS_LOGGEDOUT=1"
if defined TS_LOGGEDOUT (
  echo [sync] Tailscale is not signed in - showing the sign-in popup
  %POPUP% -Kind tailscalelogin
  if errorlevel 1 exit /b 1
  echo [sync] Player clicked Launch game in the sign-in popup
  "%TS%" status >nul 2>nul
  if errorlevel 1 (
    echo [sync] Still not connected to Tailscale - continuing anyway
    exit /b 0
  )
  goto :tailscale_unattended
)
echo [sync] Tailscale is off - running tailscale up (gives up after 15 s)
"%TS%" up --timeout=15s
if errorlevel 1 (
  echo [sync] tailscale up failed or timed out - continuing anyway
) else (
  echo [sync] Tailscale connected
)
rem Even after a timeout Tailscale keeps connecting in the background,
rem so still turn on unattended mode.

:tailscale_unattended
rem Windows only keeps Tailscale connected while its tray app is open,
rem unless unattended mode is on. Turn it on every launch (harmless if it
rem already is), so the background service alone keeps players connected.
"%TS%" set --unattended=true >nul 2>nul
if errorlevel 1 (
  echo [sync] Could not turn on Tailscale unattended mode - continuing anyway
) else (
  echo [sync] Tailscale unattended mode is on
)
exit /b 0

:tailscale_service
rem The Tailscale Windows service normally starts with Windows. If it was
rem stopped, starting it needs admin rights: explain with our popup, then
rem one Windows prompt (it shows "Windows Command Processor"). Also sets
rem the service back to start with Windows. Never stops the launch.
sc query Tailscale >nul 2>nul
if errorlevel 1 exit /b 0
sc query Tailscale | find "RUNNING" >nul
if not errorlevel 1 exit /b 0
echo [sync] The Tailscale service is stopped - asking to turn it on
%POPUP% -Kind tailscaleservice
if errorlevel 1 (
  echo [sync] Player skipped turning on the Tailscale service
  exit /b 0
)
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "try { Start-Process -FilePath cmd.exe -ArgumentList '/c sc config Tailscale start= auto & sc start Tailscale' -Verb RunAs -WindowStyle Hidden -Wait -ErrorAction Stop; exit 0 } catch { exit 1 }"
if errorlevel 1 (
  echo [sync] Windows permission was declined - continuing without Tailscale
  exit /b 0
)
echo [sync] Started the Tailscale service - waiting for it (up to 10 s)
for /l %%i in (1,1,10) do (
  "%TS%" status 2>&1 | findstr /i /c:"failed to connect" >nul || exit /b 0
  ping -n 2 127.0.0.1 >nul
)
echo [sync] The Tailscale service is still not answering - continuing anyway
exit /b 0

:find_tailscale
set "TS="
where tailscale >nul 2>nul && set "TS=tailscale"
if not defined TS if exist "%ProgramFiles%\Tailscale\tailscale.exe" set "TS=%ProgramFiles%\Tailscale\tailscale.exe"
exit /b 0
