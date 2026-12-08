@echo off
REM Script batch pour lancer la régénération de la liste des jeux verticaux
REM Double-cliquez sur ce fichier pour l'exécuter

echo ========================================
echo Generation de la liste des jeux verticaux
echo ========================================
echo.
echo 1 = Test (rien n'est cree, rapport seulement)
echo 2 = Creer les fichiers manquants
echo.
choice /c 12 /n /m "Votre choix (1 ou 2) : "
set "MODE="
if errorlevel 2 (set "MODE=") else (set "MODE=-WhatIf")

REM Obtenir le chemin du script
set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%Generer-Tatelist.ps1"

REM Vérifier que le script PowerShell existe
if not exist "%PS_SCRIPT%" (
    echo ERREUR: Le script PowerShell est introuvable:
    echo %PS_SCRIPT%
    pause
    exit /b 1
)

echo.
REM Pour ajouter la source MAME : ajouter -MameListXml "chemin\mame.xml" a la ligne suivante
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" %MODE%

if errorlevel 1 (
    echo.
    echo ========================================
    echo ERREUR lors de l'execution du script
    echo ========================================
) else (
    echo.
    echo ========================================
    echo Execution terminee
    echo ========================================
)

echo.
pause
