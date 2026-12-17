@echo off
setlocal
pushd "%~dp0.."
call flutter run -d chrome --web-hostname localhost --web-port 7357 %*
set "web_exit_code=%errorlevel%"
popd
exit /b %web_exit_code%
