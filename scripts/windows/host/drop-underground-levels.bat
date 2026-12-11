@echo off
rem drop-underground-levels.bat REGION [dry] - remove a stopped region's cave levels once the cave and sea migrations emptied them (docs/rock-storeys.md)
setlocal
if "%~1"=="" (
  echo Usage: drop-underground-levels.bat REGION [dry]   ^(Save and stop it and run update.bat first^)
  exit /b 2
)
call "%~dp0_env.bat" || exit /b 2
if /i "%~2"=="dry" (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" drop-underground-levels --region "%~1" --dry
) else (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" drop-underground-levels --region "%~1"
)
exit /b %ERRORLEVEL%
