@echo off
REM Génère les xml de _gamemedia\_bezelsconfig à partir des lay MAME et cfg RetroArch
REM Double-cliquez sur ce fichier pour l'exécuter

echo ========================================
echo Generation des configurations de bezels
echo ========================================
echo.
echo 1 = Test (rien n'est cree, rapport et planches seulement)
echo 2 = Creer les xml manquants (les xml existants ne sont jamais touches)
echo.
choice /c 12 /n /m "Votre choix (1 ou 2) : "
set "MODE="
if errorlevel 2 (set "MODE=--creer") else (set "MODE=")

python "%~dp0generer_bezelsconfig.py" %MODE%

echo.
pause
