@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "H360_FILE=%~f0"
set "H360_MODE=menu"
if not "%~1"=="" set "H360_MODE=help"
if /i "%~1"=="/check" set "H360_MODE=check"
cd /d "%SystemRoot%\System32" || exit /b 4
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command "try { $s=[IO.File]::ReadAllText($env:H360_FILE,[Text.Encoding]::UTF8); & ([scriptblock]::Create(($s -split '(?m)^# BEGIN-PS\r?$',2)[1])) } catch { Write-Host $_.Exception.Message; exit 4 }"
set "rc=%errorlevel%"
if /i "%H360_MODE%"=="menu" if not "%rc%"=="0" pause
exit /b %rc%
# BEGIN-PS
$ErrorActionPreference='Stop'
$title='360 Total Security'
$wg=Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
$fix='https://support.microsoft.com/en-au/windows/deployment/install-upgrade/fix-problems-that-block-programs-from-being-installed-or-removed'
$guide='https://www.360totalsecurity.com/en/support/how-to/uninstall/'
$lastCode=$null

function Get-CommandState([string]$line) {
    if ([string]::IsNullOrWhiteSpace($line)) { return 'Empty' }
    $line=[Environment]::ExpandEnvironmentVariables($line.Trim())
    if ($line -match '^(?:"([a-z]:\\[^"]+\.exe)"|([a-z]:\\[^\s"]+\.exe))(?:\s|$)') {
        $path=$Matches[1]
        if (!$path) { $path=$Matches[2] }
        try {
            if ([IO.DriveInfo]::new($path.Substring(0,3)).DriveType -ne 'Fixed') { return 'Unknown' }
            if (Test-Path -LiteralPath $path -PathType Leaf) { return 'Present' }
            return 'Missing'
        } catch { return 'Unknown' }
    }
    return 'Unknown'
}

function Get-Snapshot {
    $apps=@()
    $errors=0
    $folders=0
    $views=@('Registry32')
    if ([Environment]::Is64BitOperatingSystem) { $views+='Registry64' }
    foreach ($view in $views) {
        foreach ($scope in 'LocalMachine','CurrentUser') {
            $base=$list=$null
            try {
                $base=[Microsoft.Win32.RegistryKey]::OpenBaseKey($scope,$view)
                $list=$base.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')
                if (!$list) { continue }
                foreach ($id in $list.GetSubKeyNames()) {
                    $key=$null
                    try {
                        $key=$list.OpenSubKey($id)
                        if (!$key) { continue }
                        if ($key.GetValue('DisplayName') -ne $title) { continue }
                        $ver=[string]$key.GetValue('DisplayVersion')
                        if ($ver -notmatch '^[0-9.]{1,32}$') { $ver='?' }
                        $apps+=[pscustomobject]@{Version=$ver; State=Get-CommandState $key.GetValue('UninstallString')}
                    } catch { $errors++ } finally { if ($key) { $key.Dispose() } }
                }
            } catch { $errors++ } finally {
                if ($list) { $list.Dispose() }
                if ($base) { $base.Dispose() }
            }
        }
    }
    $dirs=@($env:ProgramW6432,$env:ProgramFiles,[Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) | Where-Object { $_ } | Sort-Object -Unique
    foreach ($dir in $dirs) {
        try { if (Test-Path -LiteralPath (Join-Path $dir '360') -PathType Container) { $folders++ } }
        catch { $errors++ }
    }
    [pscustomobject]@{Apps=$apps;Errors=$errors;Folders=$folders}
}

function Get-Result($s) {
    if ($s.Errors) { return 4 }
    if (@($s.Apps | Where-Object { $_.State -in 'Missing','Empty' }).Count) { return 3 }
    if ($s.Apps.Count) { return 2 }
    return 0
}

function Format-Report($s,$code) {
    '360 Uninstall Helper 1.0 | '+(Get-Date -Format 'yyyy-MM-dd HH:mm')
    'Windows: '+[Environment]::OSVersion.Version.ToString()
    if ($null -ne $code) {
        'WinGet: '+$code+' (0x'+([int]$code).ToString('X8')+')'
        if ($code -ne 0) { 'Сбой или отмена. Если мастер не открылся, выберите 3 или 4.' }
        else { 'Мастер вернул 0. Перезагрузите ПК и повторите проверку.' }
    }
    foreach ($app in $s.Apps) {
        '360 Total Security | версия '+$app.Version
        switch ($app.State) {
            Empty   { 'Нет команды удаления. Откройте помощь Microsoft [4].' }
            Missing { 'Файл мастера по зарегистрированному пути не найден. См. [4].' }
            Present { 'Файл мастера найден. Запуск через WinGet доступен в пункте 1 при наличии WinGet.' }
            default { 'Путь нельзя однозначно проверить. Попробуйте панель Windows [3].' }
        }
    }
    if ($s.Errors) { 'Проверка неполная. Ошибок чтения: '+$s.Errors }
    elseif (!$s.Apps.Count) { 'Точного имени в списке установленных программ нет. Полное удаление не подтверждено.' }
    if ($s.Folders) { 'Есть общая папка 360 в Program Files. Она может принадлежать другому продукту.' }
    'После удаления проверьте активную защиту в «Безопасности Windows».'
}

function Show-Report($s) {
    $lines=@(Format-Report $s $lastCode)
    $lines | ForEach-Object { Write-Host $_ }
    try {
        $file=Join-Path ([IO.Path]::GetTempPath()) ('360Helper-'+[guid]::NewGuid().ToString('N')+'.txt')
        [IO.File]::WriteAllLines($file,[string[]]$lines,[Text.Encoding]::UTF8)
        Write-Host "Отчёт: $file" -ForegroundColor DarkCyan
    } catch { Write-Host 'Отчёт не сохранён. Проверьте доступ к TEMP.' -ForegroundColor Yellow }
}

function Invoke-Wizard {
    $s=Get-Snapshot
    Show-Report $s
    if ((Get-Result $s) -ne 2) { Write-Host 'Автозапуск пропущен. Для ручной проверки выберите 3 или 4.'; return }
    if (!(Test-Path -LiteralPath $wg)) { Write-Host 'WinGet не найден. Выберите 3.'; return }
    if ((Read-Host 'Запустить штатный мастер 360 Total Security? [Y/Д]') -notin @('Y','Д')) { Write-Host 'Отменено.'; return }
    $script:lastCode=$null
    & $wg uninstall --name $title --exact --interactive --source winget
    $script:lastCode=[int]$LASTEXITCODE
    Show-Report (Get-Snapshot)
}

function Test-PlainPath([string]$path) {
    $p=[IO.Path]::GetFullPath($path)
    while ($p) {
        try {
            if ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint) { return $false }
        } catch [IO.FileNotFoundException] {
        } catch [IO.DirectoryNotFoundException] {
        } catch { return $false }
        $p=[IO.Path]::GetDirectoryName($p)
    }
    return $true
}

function Test-Orphan([string]$file) {
    if ([IO.Path]::GetFileName($file) -ne '360 Total Security.lnk') { return $false }
    if (!(Test-PlainPath $file) -or ![IO.File]::Exists($file)) { return $false }
    $shell=New-Object -ComObject WScript.Shell
    $target=$shell.CreateShortcut($file).TargetPath
    if ($target -notmatch '^[a-z]:\\.+\\360\\(?:Total Security|360 Total Security)\\[^\\]+\.exe$') { return $false }
    if ((Get-CommandState ('"'+$target+'"')) -ne 'Missing') { return $false }
    return (Test-PlainPath $target)
}

function Get-Leftovers {
    $desktop=[Environment]::GetFolderPath('DesktopDirectory')
    $programs=[Environment]::GetFolderPath('Programs')
    $roots=@($desktop,$programs)
    if ($programs) { $roots+=Join-Path $programs $title }
    foreach ($root in $roots) {
        if (!$root -or $root -notmatch '^[a-z]:\\') { continue }
        $link=Join-Path $root ($title+'.lnk')
        if (Test-Orphan $link) { [pscustomobject]@{Kind='Link';Path=$link} }
    }
    $bases=@($programs,[Environment]::GetFolderPath('LocalApplicationData'),[Environment]::GetFolderPath('ApplicationData'))
    foreach ($dir in $bases) {
        if (!$dir -or $dir -notmatch '^[a-z]:\\') { continue }
        $path=Join-Path $dir $title
        if ((Test-PlainPath $path) -and [IO.Directory]::Exists($path) -and [IO.Directory]::GetFileSystemEntries($path).Length -eq 0) {
            [pscustomobject]@{Kind='Empty';Path=$path}
        }
    }
}

function Invoke-Tidy {
    if ((Get-Result (Get-Snapshot)) -ne 0) {
        Write-Host 'Очистка недоступна. Осталась запись 360 или проверка неполная. Выберите 2.'
        return
    }
    $items=@(Get-Leftovers)
    if (!$items.Count) { Write-Host 'Подходящих пустых папок и нерабочих ярлыков нет.'; return }
    foreach ($item in $items) { Write-Host ('  '+$item.Path) }
    Write-Host 'Восстановление через Корзину Windows. Продолжайте только после удаления 360 и перезагрузки.'
    if ((Read-Host 'Переместить перечисленные объекты в Корзину? Введите ДА') -ne 'ДА') { return }
    Add-Type -AssemblyName Microsoft.VisualBasic
    $done=0
    foreach ($item in $items) {
        if ((Get-Result (Get-Snapshot)) -ne 0) { Write-Host 'Состояние изменилось. Остановка.'; break }
        $valid=@(Get-Leftovers | Where-Object { $_.Path -eq $item.Path -and $_.Kind -eq $item.Kind })
        if ($valid.Count -ne 1) { Write-Host ('Пропуск: '+$item.Path); continue }
        if ($item.Kind -eq 'Link') {
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($item.Path,'AllDialogs','SendToRecycleBin','ThrowException')
        } elseif ($item.Kind -eq 'Empty') {
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($item.Path,'AllDialogs','SendToRecycleBin','ThrowException')
        }
        if (!(Test-Path -LiteralPath $item.Path)) { $done++ }
    }
    Write-Host "Убрано объектов: $done из $($items.Count)."
}

# END-FUNCTIONS
if ($env:H360_MODE -eq 'check') {
    $state=Get-Snapshot
    Show-Report $state
    exit (Get-Result $state)
}
if ($env:H360_MODE -ne 'menu') { Write-Host '360Helper.cmd [/check]'; exit 1 }
while ($true) {
    Write-Host "`n360 Uninstall Helper   1.0   /   SashaStudios" -ForegroundColor Cyan
    Write-Host '  1  Проверить и запустить мастер 360 Total Security'
    Write-Host '  2  Только диагностика и отчёт'
    Write-Host '  3  Открыть список программ Windows'
    Write-Host '  4  Помощь Microsoft при ошибке удаления'
    Write-Host '  5  Инструкция 360'
    Write-Host '  6  Проверить остатки после перезагрузки и выбрать очистку'
    Write-Host '  0  Выход'
    try {
        switch (Read-Host 'Выбор') {
            '1' { Invoke-Wizard }
            '2' { Show-Report (Get-Snapshot) }
            '3' { Start-Process "$env:SystemRoot\System32\control.exe" -ArgumentList 'appwiz.cpl' }
            '4' { Start-Process $fix }
            '5' { Start-Process $guide }
            '6' { Invoke-Tidy }
            '0' { exit 0 }
            default { Write-Host 'Введите цифру от 0 до 6.' }
        }
    } catch { Write-Host $_.Exception.Message -ForegroundColor Yellow }
}
