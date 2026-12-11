@echo off
rem migrate-caves.bat REGION [dry] - move what is on a stopped region's cave levels onto rock storeys of the surface (docs/rock-storeys.md)
setlocal
if "%~1"=="" (
  echo Usage: migrate-caves.bat REGION [dry]   ^(Save and stop it and run update.bat first^)
  exit /b 2
)
call "%~dp0_env.bat" || exit /b 2
if /i "%~2"=="dry" (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" migrate-caves --region "%~1" --dry
) else (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" migrate-caves --region "%~1"
)
exit /b %ERRORLEVEL%
