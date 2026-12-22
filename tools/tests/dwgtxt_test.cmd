@echo off
rem Kiem tra DWGTXT.lsp bang AutoCAD khong giao dien. Ma thoat 0 = PASS.
setlocal
if not defined ACCORE set "ACCORE=C:\Program Files\Autodesk\AutoCAD 2027\accoreconsole.exe"
set "DWGTXT_DIR=%~dp0.."
set "DWGTXT_DIR=%DWGTXT_DIR:\=/%"
set "SCR=%TEMP%\dwgtxt_test.scr"
set "RES=%TEMP%\dwgtxt_test.result"
if exist "%RES%" del "%RES%"
rem accoreconsole tao thu muc ErrorReports o thu muc hien hanh
cd /d "%TEMP%"
> "%SCR%" echo (setvar "SECURELOAD" 0)
>>"%SCR%" echo (load (strcat (getenv "DWGTXT_DIR") "/tests/dwgtxt_test.lsp"))
>>"%SCR%" echo _.QUIT _Y
"%ACCORE%" /s "%SCR%" /l en-US > "%TEMP%\dwgtxt_test.raw" < nul
if not exist "%RES%" echo FAIL khong chay duoc, xem "%TEMP%\dwgtxt_test.raw" & exit /b 1
type "%RES%"
findstr /c:"DWGTXT TEST: PASS" "%RES%" > nul
