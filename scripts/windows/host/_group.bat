@echo off
rem Runs one shard_group.py action: _group.bat ACTION [REGION] [--skip-warning]
rem ("-" as REGION means every region, for passing --skip-warning without one).
setlocal
call "%~dp0_env.bat" || exit /b 2
set "REGION_ARG="
if not "%~2"=="" if not "%~2"=="-" set "REGION_ARG=--region %~2"
set "EXTRA_ARG="
if /i "%~3"=="--skip-warning" set "EXTRA_ARG=--skip-warning"
%CIV13_PYTHON% -I -B "%CIV13_SHARD%" --config "%CIV13_GROUP%" %~1 %REGION_ARG% %EXTRA_ARG%
exit /b %ERRORLEVEL%
