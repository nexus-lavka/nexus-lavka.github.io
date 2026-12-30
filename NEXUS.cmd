@echo off
chcp 65001 >nul
title NEXUS
set "NEXUS_SELF=%~f0"
powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:NEXUS_SELF); try{ & ([scriptblock]::Create($t.Substring($t.IndexOf('#'+'PS#')))) }catch{ Write-Host ''; Write-Host ('  NEXUS: '+$_.Exception.Message) -ForegroundColor Red }"
echo.
pause
exit /b
#PS#
# NEXUS: ставит сборку в ваш лаунчер. Ничего не удаляет, чужие моды и миры не трогает.
# Откуда берёт файлы: maven.neoforged.net (NeoForge), cdn.modrinth.com (моды), nexus-lavka.github.io (наш мод). Каждый файл сверяется по отпечатку.
$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'
try{ [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor 3072 }catch{}
Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem,System.Net.Http
$Site='https://nexus-lavka.github.io'; $Addr='edu-consumers.tun.ply.gg'; $Neo='21.1.269'; $NeoSha='055acc0e97ab089923f47359a3d1395e11a5e571fe152ace0af1f27745d3696c'
$Data=$env:APPDATA; $U=New-Object Text.UTF8Encoding $false; $Tmp=Join-Path ([IO.Path]::GetTempPath()) 'nexus-setup'; [void][IO.Directory]::CreateDirectory($Tmp)
function Say($s,$c='Gray'){ Write-Host "  $s" -ForegroundColor $c }
function Hash($f,$a){ $h=[Security.Cryptography.HashAlgorithm]::Create($a); $s=[IO.File]::OpenRead($f); try{ ([BitConverter]::ToString($h.ComputeHash($s))).Replace('-','').ToLower() }finally{ $s.Dispose() } }
$Have=@{}; $Http=New-Object Net.Http.HttpClient; $Http.Timeout=[TimeSpan]::FromMinutes(20); $Http.DefaultRequestHeaders.Add('User-Agent','NEXUS-setup')
function Get-One($url,$to,$sha,$alg,$name){
  if((Test-Path -LiteralPath $to) -and (Hash $to $alg) -eq $sha){ return }
  [void][IO.Directory]::CreateDirectory((Split-Path $to)); $part="$to.part"; if($Have[$sha] -and (Test-Path -LiteralPath $Have[$sha])){ [IO.File]::Copy($Have[$sha],$to,$true); if((Hash $to $alg) -eq $sha){ return } }
  for($i=1;;$i++){ try{
    $r=$Http.GetAsync($url,[Net.Http.HttpCompletionOption]::ResponseHeadersRead).Result; if(-not $r.IsSuccessStatusCode){ throw "ответ $([int]$r.StatusCode)" }
    $all=$r.Content.Headers.ContentLength; $in=$r.Content.ReadAsStreamAsync().Result; $out=[IO.File]::Create($part); $b=New-Object byte[] 262144; $n=0; $was=-1
    try{ while(($k=$in.Read($b,0,$b.Length)) -gt 0){ $out.Write($b,0,$k); $n+=$k; if($all){ $p=[int](100*$n/$all); if($p -ne $was){ $was=$p; Write-Host ("`r  {0,3}%  {1}" -f $p,$name.PadRight(60).Substring(0,60)) -NoNewline } } } }finally{ $out.Dispose(); $in.Dispose() }
    Write-Host ''; if((Hash $part $alg) -ne $sha){ throw 'отпечаток не совпал' }; if(Test-Path -LiteralPath $to){ [IO.File]::Delete($to) }; [IO.File]::Move($part,$to); $Have[$sha]=$to; return
  }catch{ $e=$_.Exception; while($e.InnerException){ $e=$e.InnerException }; Write-Host ''; if($i -ge 4){ throw "не загрузился $name ($($e.Message)). Проверьте интернет и запустите ещё раз" }; Say "Повторяю: $($e.Message)" 'Yellow'; Start-Sleep ($i*2) } } }
function Find-Java {
  $l=@("$Data\KLauncher\runtime","$Data\.minecraft\runtime","$env:LOCALAPPDATA\Packages\Microsoft.4297127D64EC6_8wekyb3d8bbwe\LocalCache\Local\runtime","$Data\.tlauncher\jvms","$Data\.tlauncher\legacy","${env:ProgramFiles(x86)}\Minecraft Launcher\runtime","$env:ProgramFiles\Java","$env:ProgramFiles\Eclipse Adoptium","$Tmp\java")
  foreach($d in $l){ if($d -and (Test-Path -LiteralPath $d)){ foreach($f in Get-ChildItem -LiteralPath $d -Recurse -Filter release -File -ErrorAction SilentlyContinue){ $t=[IO.File]::ReadAllText($f.FullName); if($t -match 'JAVA_VERSION="(\d+)' -and [int]$matches[1] -ge 21){ foreach($n in 'java.exe','java'){ $j=Join-Path $f.DirectoryName "bin\$n"; if(Test-Path -LiteralPath $j){ return $j } } } } } }
  Say 'Java 21 не нашлась, беру её у Eclipse Adoptium'; $a=(Invoke-RestMethod 'https://api.adoptium.net/v3/assets/latest/21/hotspot?architecture=x64&image_type=jre&os=windows&vendor=eclipse')[0].binary.package
  $z="$Tmp\java.zip"; Get-One $a.link $z $a.checksum 'SHA256' 'Java 21'; [IO.Compression.ZipFile]::ExtractToDirectory($z,"$Tmp\java"); return (Get-ChildItem "$Tmp\java" -Recurse -Filter java.exe | Select-Object -First 1).FullName }
function Launchers {
  $l=@(Get-Process -Name 'KLauncher','TLauncher','MinecraftLauncher','Minecraft','LegacyLauncher' -ErrorAction SilentlyContinue)
  # TLauncher и Legacy Launcher сами работают на Java, поэтому видны только по окну и по папке
  foreach($p in @(Get-Process -Name 'java','javaw' -ErrorAction SilentlyContinue)){ $w=''; $f=''; try{ $w=[string]$p.MainWindowTitle }catch{ }; try{ $f=[string]$p.Path }catch{ }; if($w -match 'TLauncher|Legacy Launcher|TL Legacy|^Minecraft' -or $f -match '\\\.tlauncher\\|\\TLauncher\\|\\\.minecraft\\runtime|\\KLauncher\\runtime|LegacyLauncher'){ $l+=$p } }
  return $l }
function Close-Launcher {
  while($x=@(Launchers)){ $n=$x[0].ProcessName; if($n -match '^javaw?$'){ $n='TLauncher, Legacy Launcher или сам Minecraft' }; Say "Открыт лаунчер или игра: $n." 'Yellow'; Say 'Закройте полностью, и значок возле часов тоже: правой кнопкой, «Выход». Иначе NEXUS не появится в списке.' 'Yellow'; $a=Read-Host '  Закрыли? Нажмите Enter. Если не закрывается, напишите 1 и нажмите Enter'; if($a -eq '1'){ return } } }
# Папка игры, если её переносили: лаунчеры хранят её в своих настройках.
function Find-Moved {
  $o=@(); if(Test-Path -LiteralPath "$Data\.tlauncher"){ foreach($f in Get-ChildItem -LiteralPath "$Data\.tlauncher" -Recurse -Filter '*.properties' -File -ErrorAction SilentlyContinue | Select-Object -First 40){ try{ foreach($r in [IO.File]::ReadAllLines($f.FullName)){ if($r -match '^\s*minecraft\.gamedir\s*[=:]\s*(.+?)\s*$'){ $d=[regex]::Replace($matches[1],'\\u([0-9a-fA-F]{4})',{ param($q) [string][char][Convert]::ToInt32($q.Groups[1].Value,16) }); $d=[regex]::Replace($d,'\\(.)','$1').Replace('/','\').TrimEnd('\'); if($d -match '^[A-Za-z]:\\' -and (Test-Path -LiteralPath $d)){ $o+=$d } } } }catch{ } } }
  return $o }
# Открыть лаунчер самим: по ярлыку из меню Пуск или с рабочего стола, который поставил сам лаунчер.
function Open-Launcher($who){
  $names=if($who -eq 'KLauncher'){ 'KLauncher' }elseif($who -eq 'Legacy Launcher'){ 'Legacy Launcher','TL Legacy' }else{ 'TLauncher','Minecraft Launcher' }
  foreach($d in "$Data\Microsoft\Windows\Start Menu\Programs","$env:ProgramData\Microsoft\Windows\Start Menu\Programs",[Environment]::GetFolderPath('Desktop'),"$env:PUBLIC\Desktop"){ if(-not (Test-Path -LiteralPath $d)){ continue }; foreach($n in $names){ $l=Get-ChildItem -LiteralPath $d -Recurse -Filter "$n*.lnk" -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'ninstall|далить|далени' } | Select-Object -First 1; if($l){ try{ Start-Process -FilePath $l.FullName; return $true }catch{ } } } }
  return $false }
function Add-Neo($root){
  $cl="$root\libraries\net\neoforged\neoforge\$Neo\neoforge-$Neo-client.jar"; $vj="$root\versions\neoforge-$Neo\neoforge-$Neo.json"; if((Test-Path -LiteralPath $cl) -and (Test-Path -LiteralPath $vj)){ Say 'NeoForge уже стоит' 'Green'; return }
  $jar="$Tmp\neoforge-$Neo-installer.jar"; Get-One "https://maven.neoforged.net/releases/net/neoforged/neoforge/$Neo/neoforge-$Neo-installer.jar" $jar $NeoSha 'SHA256' 'NeoForge'
  $lp="$root\launcher_profiles.json"; if(-not (Test-Path -LiteralPath $lp)){ [IO.File]::WriteAllText($lp,'{"profiles":{}}',$U) }
  $j=Find-Java; Say 'Ставлю NeoForge. Это самое долгое, минуты две'; Push-Location $Tmp; $ErrorActionPreference='Continue'; try{ $o=& $j -jar $jar --install-client $root 2>&1; $code=$LASTEXITCODE }catch{ $o=$_; $code=1 }finally{ Pop-Location; $ErrorActionPreference='Stop' }
  if($code -ne 0 -or -not (Test-Path -LiteralPath $cl)){ [IO.File]::WriteAllText("$Tmp\neoforge.log",($o | Out-String),$U); throw "NeoForge не поставился. Подробности: $Tmp\neoforge.log" } }
function Add-Files($dir,$pack,$list){
  [void][IO.Directory]::CreateDirectory("$dir\mods"); $keep=@(); foreach($f in $list.files){ $n=$f.path.Substring(5); if($n -notmatch '^[A-Za-z0-9._+\-]+\.jar$' -or -not $f.downloads[0].StartsWith('https://cdn.modrinth.com/')){ throw 'список модов испорчен' }; $keep+=$n; Get-One $f.downloads[0] "$dir\mods\$n" $f.hashes.sha512 'SHA512' $n }
  $old="$dir\nexus-files.txt"; if(Test-Path -LiteralPath $old){ foreach($n in [IO.File]::ReadAllLines($old)){ if($n -match '^[A-Za-z0-9._+\-]+\.jar$' -and $keep -notcontains $n -and (Test-Path -LiteralPath "$dir\mods\$n")){ [IO.File]::Delete("$dir\mods\$n") } } }
  $root=[IO.Path]::GetFullPath($dir)+[IO.Path]::DirectorySeparatorChar; foreach($e in $pack.Entries){ if(-not $e.FullName.StartsWith('overrides/') -or $e.FullName.EndsWith('/')){ continue }; $p=[IO.Path]::GetFullPath((Join-Path $dir $e.FullName.Substring(10))); if(-not $p.StartsWith($root)){ throw 'сборка испорчена' }; if($e.Name -eq 'servers.dat' -and (Test-Path -LiteralPath $p)){ continue }; if($e.FullName -match '^overrides/mods/(.+\.jar)$'){ $keep+=$matches[1] }; [void][IO.Directory]::CreateDirectory((Split-Path $p)); [IO.Compression.ZipFileExtensions]::ExtractToFile($e,$p,$true) }
  foreach($x in Get-ChildItem "$dir\mods" -Filter 'nexus-*.jar'){ if($keep -notcontains $x.Name){ [IO.File]::Delete($x.FullName) } }; [IO.File]::WriteAllLines($old,[string[]]$keep,$U)
  $o="$dir\options.txt"; if(-not (Test-Path -LiteralPath $o)){ [IO.File]::WriteAllText($o,"lang:ru_ru`nonboardAccessibility:false`ntutorialStep:none`nskipMultiplayerWarning:true`njoinedFirstServer:true`n",$U) } }

Write-Host ''; Write-Host '  NEXUS: битва за город' -ForegroundColor Yellow; Write-Host '  Ставлю всё сам, 3-5 минут. Это окно не закрывайте.'; Write-Host ''; Close-Launcher
if(-not [Environment]::Is64BitOperatingSystem){ throw 'нужен 64-битный Windows' }
$t=@(); if(Test-Path -LiteralPath "$Data\KLauncher\game"){ $t+=@{n='KLauncher';k='kl';d="$Data\KLauncher\game"} }
$m="$Data\.minecraft"; if(Test-Path -LiteralPath $m){ $who='официальный лаунчер'; if(Test-Path -LiteralPath "$Data\.tlauncher"){ $who='TLauncher или официальный лаунчер' }; $t+=@{n=$who;k='mc';d=$m} }
$g="$Data\.tlauncher\legacy\Minecraft\game"; if(Test-Path -LiteralPath $g){ $t+=@{n='Legacy Launcher';k='mc';d=$g} }
foreach($d in Find-Moved){ if(-not @($t | Where-Object { $_.d.TrimEnd('\') -ieq $d }).Count){ $t=@(@{n="TLauncher или Legacy Launcher, папка $d";k='mc';d=$d})+$t } }
if(-not $t.Count){ throw "не нашёл лаунчер Minecraft. Поставьте любой, запустите в нём Minecraft один раз, закройте и откройте этот файл снова. Для Modrinth App, Prism и ATLauncher есть отдельный файл на $Site" }
$go=$t; if($t.Count -gt 1){ Say 'Нашёл несколько лаунчеров. Каким играете?' 'White'; for($i=0;$i -lt $t.Count;$i++){ Say "$($i+1). $($t[$i].n)" 'White' }; Say 'Не знаете? Просто нажмите Enter, поставлю во все.' 'White'; do{ $a=(Read-Host '  Номер или Enter').Trim() }until($a -eq '' -or ($a -match '^\d$' -and [int]$a -ge 1 -and [int]$a -le $t.Count)); if($a -ne ''){ $go=@($t[[int]$a-1]) } }
foreach($s in $go){ $free=(New-Object IO.DriveInfo ([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($s.d)))).AvailableFreeSpace; if($free -lt 2GB){ throw 'на диске меньше 2 ГБ свободного места' } }
$v=$Http.GetStringAsync("$Site/latest.json").Result | ConvertFrom-Json; if($v.version -notmatch '^[0-9.]+$' -or $v.pack -notmatch '^/[A-Za-z0-9._\-]+$'){ throw 'сайт ответил непонятно' }
$pf="$Tmp\nexus.mrpack"; Get-One "$Site$($v.pack)" $pf $v.sha256 'SHA256' "Сборка NEXUS $($v.version)"
$done=@(); $fail=''; foreach($s in $go){ try{ Say "Лаунчер: $($s.n)" 'Green'
Add-Neo $s.d
$pack=[IO.Compression.ZipFile]::OpenRead($pf); try{ $r=New-Object IO.StreamReader ($pack.GetEntry('modrinth.index.json').Open()),$U; $list=$r.ReadToEnd() | ConvertFrom-Json; $r.Dispose()
  if($s.k -eq 'kl'){ $dir="$($s.d)\instances\NEXUS"; Add-Files $dir $pack $list; [void][IO.Directory]::CreateDirectory("$dir\versions\NEXUS"); $r=New-Object IO.StreamReader ($pack.GetEntry('nexus/kl.json').Open()),$U; [IO.File]::WriteAllText("$dir\versions\NEXUS\NEXUS.json",$r.ReadToEnd(),$U); $r.Dispose(); $mt="$dir\.meta"; if((Test-Path -LiteralPath $mt) -and [IO.File]::ReadAllText($mt) -match '"modpackData":\s*null'){ [IO.File]::Delete($mt) }; if(-not (Test-Path -LiteralPath $mt)){ [IO.File]::WriteAllText($mt,('{"installedAt":"'+[DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ')+'","lastPlayed":null,"timePlayed":0,"loader":{"type":"neoforge","version":"neoforge-'+$Neo+'"},"modpackData":{"mods":[]}}'),$U) } }
  else{ Add-Files "$($s.d)\nexus" $pack $list; [void][IO.Directory]::CreateDirectory("$($s.d)\versions\NEXUS"); $r=New-Object IO.StreamReader ($pack.GetEntry('nexus/mc.json').Open()),$U; [IO.File]::WriteAllText("$($s.d)\versions\NEXUS\NEXUS.json",$r.ReadToEnd(),$U); $r.Dispose()
    foreach($n in 'launcher_profiles.json','launcher_profiles_microsoft_store.json'){ $f="$($s.d)\$n"; if(-not (Test-Path -LiteralPath $f)){ continue }; try{ $j=[IO.File]::ReadAllText($f) | ConvertFrom-Json; if(-not $j.profiles){ continue }; Copy-Item -LiteralPath $f "$f.nexus-backup" -Force; $now=[DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ'); $q=[pscustomobject]@{name='NEXUS';type='custom';lastVersionId='NEXUS';icon='TNT';javaArgs='-Xmx4G';created=$now;lastUsed=$now}; $j.profiles | Add-Member -NotePropertyName 'nexus' -NotePropertyValue $q -Force; [IO.File]::WriteAllText($f,($j | ConvertTo-Json -Depth 30),$U) }catch{ Say "Профиль в $n не записан, выберите версию NEXUS сами" 'Yellow' } } }
}finally{ $pack.Dispose() }
if($v.fix -match '^/nexus-[A-Za-z0-9.\-]+\.jar$'){ $dm=if($s.k -eq 'kl'){ "$($s.d)\instances\NEXUS\mods" }else{ "$($s.d)\nexus\mods" }; Get-One "$Site$($v.fix)" "$dm\nexus-$($v.version).jar" $v.fixSha 'SHA256' 'Свежее исправление NEXUS' }
$j=if($s.k -eq 'kl'){ "$($s.d)\instances\NEXUS\versions\NEXUS\NEXUS.json" }else{ "$($s.d)\versions\NEXUS\NEXUS.json" }; if(-not (Test-Path -LiteralPath $j)){ throw 'версия NEXUS не записалась' }; $done+=$s
}catch{ $fail=$_.Exception.Message; Say "Сюда не поставилось: $fail" 'Yellow' } }
if(-not $done.Count){ throw $fail }; $s=$done[0]
Write-Host ''; Say 'ГОТОВО!' 'Green'; $o=Open-Launcher $s.n
if($o){ Say 'Лаунчер открывается. Дальше два шага:' 'White' }else{ Say 'Откройте свой лаунчер. Дальше два шага:' 'White' }
Say '1. Выберите версию NEXUS и нажмите «Играть»' 'White'; Say '2. Придумайте пароль. Всё, вы в игре' 'White'; Write-Host ''; Say 'Не видно NEXUS в списке? Закройте лаунчер полностью, и значок возле часов, и откройте снова. В TLauncher нажмите кнопку обновления рядом со списком версий.' 'Yellow'; Say 'Адрес вводить не нужно, игра зайдёт на сервер сама. В следующий раз хватит одной кнопки «Играть».'; Say "На всякий случай адрес: $Addr"
