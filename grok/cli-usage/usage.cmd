@echo off
rem usage - Grok / Cursor agent plan usage with a used/remaining bar (one word, any cmd window)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.local\bin\agent-usage-bar.ps1"
exit /b %errorlevel%