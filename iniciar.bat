@echo off
chcp 65001 >nul
title TikTok Auto Lives
cd /d "%~dp0"

where node >nul 2>nul
if errorlevel 1 (
  echo Node.js nao encontrado. Instale a versao LTS em https://nodejs.org e rode de novo.
  pause
  exit /b 1
)

if not exist "node_modules\" echo Instalando dependencias, so na primeira vez...
rem sempre confere as dependencias: atualizacoes da conexao com o TikTok chegam por aqui
call npm.cmd install --no-audit --no-fund
if errorlevel 1 (
  echo Falha ao instalar dependencias.
  pause
  exit /b 1
)

start "" http://localhost:3000
call npm.cmd start
pause
