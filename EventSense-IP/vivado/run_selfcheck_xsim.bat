@echo off
setlocal
set VIVADO_BIN=C:\AMDDesignTools\2026.1\Vivado\bin
pushd "%~dp0.."

if defined EVENTSENSE_PYTHON (
    "%EVENTSENSE_PYTHON%" sim\export_rtl_expected.py
) else (
    py -3 --version >nul 2>&1
    if not errorlevel 1 (
        py -3 sim\export_rtl_expected.py
    ) else (
        python --version >nul 2>&1
        if errorlevel 1 (
            echo ERROR: Python 3 not found. Set EVENTSENSE_PYTHON to python.exe.
            exit /b 1
        )
        python sim\export_rtl_expected.py
    )
)
if errorlevel 1 exit /b %errorlevel%

call "%VIVADO_BIN%\xvlog.bat" rtl\moving_average.v rtl\baseline_tracker.v rtl\event_detector.v rtl\eventsense_top.v tb\tb_eventsense_selfcheck.v
if errorlevel 1 exit /b %errorlevel%

call "%VIVADO_BIN%\xelab.bat" tb_eventsense_selfcheck -s tb_eventsense_selfcheck
if errorlevel 1 exit /b %errorlevel%

call "%VIVADO_BIN%\xsim.bat" tb_eventsense_selfcheck -runall
set RESULT=%errorlevel%

popd
exit /b %RESULT%
