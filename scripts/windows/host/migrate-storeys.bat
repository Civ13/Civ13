@echo off
rem migrate-storeys.bat REGION [dry] - move what stands on a stopped region's upper building levels down onto storeys (docs/storey-migration.md)
setlocal
if "%~1"=="" (
  echo Usage: migrate-storeys.bat REGION [dry]   ^(Save and stop it and run update.bat first^)
  exit /b 2
)
call "%~dp0_env.bat" || exit /b 2
if /i "%~2"=="dry" (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" migrate-storeys --region "%~1" --dry
) else (
  %CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" migrate-storeys --region "%~1"
)
exit /b %ERRORLEVEL%
