@echo off
rem Launcher for the Grok status line.
rem Grok on Windows starts the configured command as a single program path, so arguments must live here.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.grok\statusline-usage.ps1"