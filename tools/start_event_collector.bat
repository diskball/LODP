@echo off
rem Stores LODP events in the database while DCS runs. Close the window to stop.
set PY=python
where py >nul 2>nul && set PY=py -3
%PY% "%~dp0event_collector.py" %*
pause
