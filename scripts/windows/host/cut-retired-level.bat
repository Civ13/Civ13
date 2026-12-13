@echo off
rem cut-retired-level.bat REGION [dry] - move a stopped region's save from before its map lost the retired cave level onto the one-level map (docs/retired-level-cut.md)
setlocal
if "%~1"=="" (
  echo Usage: cut-retired-level.bat REGION [dry]   ^(Save and stop it and run update.bat first^)
  exit /b 2
)
call "%~dp0_env.bat" || exit /b 2
if /i "%~2"=="dry" (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" cut-retired-level --region "%~1" --dry
) else (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" cut-retired-level --region "%~1"
)
exit /b %ERRORLEVEL%
