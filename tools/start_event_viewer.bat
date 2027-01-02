@echo off
rem Shows the event database in your browser. Close the window to stop.
set PY=python
where py >nul 2>nul && set PY=py -3
%PY% "%~dp0event_viewer.py" %*
pause
