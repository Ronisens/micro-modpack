@echo off
setlocal
rem ============================================================
rem  Micro Modpack post-sync.
rem  sync.bat downloads this file fresh from the repo after every
rem  successful sync and runs it in its own cmd. Its result is
rem  ignored, so it can never stop a launch. Change it in the
rem  repo and every player gets the change on their next launch
rem  (no new .mrpack). Output goes to sync.log. GitHub's raw
rem  links can take ~5 minutes to show a new version.
rem  PACK_URL comes from sync.bat.
rem ============================================================
cd /d "%~dp0"
if not defined PACK_URL set "PACK_URL=https://raw.githubusercontent.com/Ronisens/micro-modpack/main/pack.toml"
set "REPO_URL=%PACK_URL:pack.toml=%"

call :dh_settings_reset
exit /b 0

rem ---- Distant Horizons settings reset -----------------------
rem  config\DistantHorizons.toml is "preserve" in the pack, so
rem  players keep their own DH settings. Only when the DH version
rem  changes does this replace that ONE file with the repo's copy.
rem  LOD data (Distant_Horizons_server_data) is never touched.
rem  The DH version seen last time is kept in dh-version.txt.
:dh_settings_reset
set "DH_CFG=config\DistantHorizons.toml"
set "DH_STAMP=dh-version.txt"
set "DH_JAR="
for %%F in ("mods\DistantHorizons*.jar") do set "DH_JAR=%%~nxF"
if not defined DH_JAR (
  echo [post-sync] Distant Horizons jar not found - skipping the DH check
  exit /b 0
)
set "DH_OLD="
if exist "%DH_STAMP%" set /p DH_OLD=<"%DH_STAMP%"
if not defined DH_OLD (
  echo [post-sync] First DH check - remembering this DH version
  > "%DH_STAMP%" echo %DH_JAR%
  exit /b 0
)
if /i "%DH_OLD%"=="%DH_JAR%" (
  echo [post-sync] DH version unchanged - keeping DH settings
  exit /b 0
)
echo [post-sync] DH version changed: %DH_OLD% -^> %DH_JAR%
curl -fsSL -o "%DH_CFG%.new" "%REPO_URL%config/DistantHorizons.toml"
if errorlevel 1 (
  echo [post-sync] Could not download the pack's DH settings - will retry next launch
  if exist "%DH_CFG%.new" del "%DH_CFG%.new"
  exit /b 0
)
move /y "%DH_CFG%.new" "%DH_CFG%" >nul
if errorlevel 1 (
  echo [post-sync] Could not replace the DH settings file - will retry next launch
  exit /b 0
)
> "%DH_STAMP%" echo %DH_JAR%
echo [post-sync] DH settings reset to the pack's version
exit /b 0
