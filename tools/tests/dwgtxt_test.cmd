@echo off
rem Kiem tra DWGTXT.lsp bang AutoCAD khong giao dien. Ma thoat 0 = PASS.
setlocal
rem Khong dat bien ACCORE thi lay phien ban AutoCAD moi nhat trong Program Files
if not defined ACCORE for /d %%D in ("%ProgramFiles%\Autodesk\AutoCAD 20*") do if exist "%%~D\accoreconsole.exe" set "ACCORE=%%~D\accoreconsole.exe"
if not defined ACCORE echo FAIL khong tim thay accoreconsole.exe, hay dat bien ACCORE & exit /b 1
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
