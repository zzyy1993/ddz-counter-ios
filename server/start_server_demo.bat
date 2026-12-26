@echo off
chcp 65001 >nul
cd /d "%~dp0"
set "DSH_PY=%USERPROFILE%\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe"
if exist "%DSH_PY%" goto use_dsh
where py >nul 2>nul
if %errorlevel%==0 goto use_py
where python >nul 2>nul
if %errorlevel%==0 goto use_python
echo 没有找到 Python。请先安装 Python 3.11 或更高版本。
pause
exit /b 1

:use_dsh
"%DSH_PY%" ddz_server.py --demo %*
goto end

:use_py
py -3 ddz_server.py --demo %*
goto end

:use_python
python ddz_server.py --demo %*

:end
pause
