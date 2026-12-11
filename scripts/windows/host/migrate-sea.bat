@echo off
rem migrate-sea.bat REGION [dry] - move a stopped region's sea layer (Gaia) onto the water storeys and close it (docs/rock-storeys.md)
setlocal
if "%~1"=="" (
  echo Usage: migrate-sea.bat REGION [dry]   ^(Save and stop it and run update.bat first^)
  exit /b 2
)
call "%~dp0_env.bat" || exit /b 2
if /i "%~2"=="dry" (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" migrate-sea --region "%~1" --dry
) else (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" migrate-sea --region "%~1"
)
exit /b %ERRORLEVEL%
