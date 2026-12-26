@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul
cd /d "%SystemRoot%\System32" || exit /b 1
set "wg=%LOCALAPPDATA%\Microsoft\WindowsApps\winget.exe"
set "log=%TEMP%\360Helper-%RANDOM%-%RANDOM%.txt"
echo 360 Uninstall Helper   0.1   /   SashaStudios
echo.
echo 1  Запустить мастер удаления 360 Total Security
echo 2  Проверить установку после перезагрузки
echo 3  Помощь при сбое удаления
echo 0  Выход
choice.exe /c 1230 /n /m "Выберите пункт [1/2/3/0] "
if errorlevel 4 exit /b 0
if errorlevel 3 goto help
if errorlevel 2 goto check
if not errorlevel 1 exit /b 0
if not exist "%wg%" goto panel
choice.exe /c YN /m "Открыть мастер удаления 360 Total Security?"
if not "%errorlevel%"=="1" exit /b 0
"%wg%" uninstall --name "360 Total Security" --exact --interactive --source winget
set "rc=%errorlevel%"
echo Код WinGet: %rc%
>>"%log%" echo WinGet exit code: %rc%
if not "%rc%"=="0" echo Если мастер не открылся, см. пункт 3. При отмене повторите запуск по готовности.
if "%rc%"=="0" echo После завершения мастера перезагрузите ПК и выберите пункт 2.
:check
echo Проверяю запись Windows и стандартные каталоги...
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop';try{$found=0;foreach($root in 'HKLM:\SOFTWARE','HKLM:\SOFTWARE\WOW6432Node','HKCU:\SOFTWARE'){$p=$root+'\Microsoft\Windows\CurrentVersion\Uninstall';if(Test-Path -LiteralPath $p){foreach($k in Get-ChildItem -LiteralPath $p){if($k.GetValue('DisplayName') -eq '360 Total Security'){$found++;'360 Total Security: '+$k.GetValue('DisplayVersion');if(!$k.GetValue('UninstallString')){'Отсутствует команда удаления.'}}}}};if(!$found){'Точное название в проверенных разделах не найдено.'};foreach($base in (@($env:ProgramW6432,$env:ProgramFiles,${env:ProgramFiles(x86)}) | Sort-Object -Unique)){if($base -and (Test-Path -LiteralPath ($base+'\360'))){'Обнаружена папка '+$base+'\360. Она может принадлежать другим продуктам.'}}}catch{'Ошибка проверки: '+$_.Exception.Message;exit 1}" >>"%log%" 2>&1
if errorlevel 1 echo Диагностика не завершена.
if exist "%log%" type "%log%"
if exist "%log%" echo Отчёт: "%log%"
echo Проверка не гарантирует удаления всех файлов.
echo Проверьте активную защиту в приложении «Безопасность Windows».
goto finish
:panel
echo Откроется панель управления. Выберите 360 Total Security в списке Windows.
control.exe appwiz.cpl
goto finish
:help
echo Если мастер завис, сохраните работу и перезагрузите ПК.
echo Если отсутствует команда удаления, воспользуйтесь справкой Microsoft.
echo 1  Справка Microsoft по сбоям удаления
echo 2  Инструкция 360
echo 3  Программы и компоненты Windows
echo 0  Выход
choice.exe /c 1230 /n /m "Выберите пункт [1/2/3/0] "
if errorlevel 4 exit /b 0
if errorlevel 3 goto panel
if errorlevel 2 goto vendor
if not errorlevel 1 exit /b 0
start "" "https://support.microsoft.com/en-au/windows/deployment/install-upgrade/fix-problems-that-block-programs-from-being-installed-or-removed"
exit /b 0
:vendor
start "" "https://www.360totalsecurity.com/en/support/how-to/uninstall/"
exit /b 0
:finish
pause
endlocal
