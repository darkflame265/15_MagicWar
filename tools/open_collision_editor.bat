@echo off
cd /d "%~dp0.."
python tools\collision_editor.py
if errorlevel 1 pause
