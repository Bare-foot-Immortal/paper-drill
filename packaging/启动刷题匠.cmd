@echo off
rem  PaperDrill fallback launcher (v1.3.8)
rem  Use this only if the app must stay in a user folder such as Desktop.
rem  Some security policies only trust programs in standard install locations
rem  (System32 / Program Files / %LOCALAPPDATA%) and block others from writing
rem  %TEMP% / %APPDATA%. The onefile exe must extract itself to %TEMP%, so
rem  it fails there with "Could not create temporary directory!".
rem  This launcher keeps TEMP and APPDATA inside the program folder instead.
rem ============================================================
setlocal
set "BASE=%~dp0"
set "TEMP=%BASE%PaperDrillData\temp"
set "TMP=%TEMP%"
set "APPDATA=%BASE%PaperDrillData\appdata"
if not exist "%TEMP%" mkdir "%TEMP%"
if not exist "%APPDATA%" mkdir "%APPDATA%"
start "" "%BASE%PaperDrill.exe"
endlocal
exit /b 0
