@echo off
cd /d "%~dp0..\frontend"
set "VITE_API_URL=http://localhost:8080/api/v1"
call npm.cmd run dev -- --port 5173 --strictPort > "%~dp0frontend.log" 2>&1
