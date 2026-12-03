@echo off
cd /d "%~dp0..\backend"
call .\mvnw.cmd spring-boot:run > "%~dp0backend.log" 2>&1
