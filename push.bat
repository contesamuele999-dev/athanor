@echo off
rem Salva tutte le modifiche e le invia a GitHub; Netlify pubblica da solo.
cd /d "%~dp0"

git add -A || goto errore
git diff --cached --quiet && goto invia

git status --short
echo.
set "msg="
set /p "msg=Descrizione delle modifiche (Invio = Aggiornamento): "
if not defined msg set "msg=Aggiornamento"
set "msg=%msg:"='%"
git commit -m "%msg%" || goto errore

:invia
git push -u origin HEAD || goto errore
echo.
echo Fatto: modifiche inviate.
pause
exit /b 0

:errore
echo.
echo Qualcosa non ha funzionato: leggi il messaggio qui sopra.
pause
exit /b 1
