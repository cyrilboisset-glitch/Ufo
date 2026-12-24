@echo off
rem Rendu simplifie (mode Compatibilite) pour les ordinateurs modestes.
start "" "%~dp0VIGIE.exe" --rendering-method gl_compatibility --rendering-driver opengl3
