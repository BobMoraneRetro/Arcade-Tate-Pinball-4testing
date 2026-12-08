@echo off
REM Ouvre l'interface de génération de la liste des jeux verticaux
REM Double-cliquez sur ce fichier pour l'exécuter

set "PS_SCRIPT=%~dp0Interface-Tatelist.ps1"

if not exist "%PS_SCRIPT%" (
    echo ERREUR: Le script PowerShell est introuvable:
    echo %PS_SCRIPT%
    pause
    exit /b 1
)

start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%PS_SCRIPT%"
