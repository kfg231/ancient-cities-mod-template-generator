@echo off
setlocal
set "ACMOD_SELF=%~f0"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:ACMOD_SELF,[Text.Encoding]::UTF8); & ([scriptblock]::Create($t.Substring($t.IndexOf('#PS'+'_BEGIN'))))"
set "ACMOD_RC=%errorlevel%"
echo.
pause
exit /b %ACMOD_RC%
#PS_BEGIN
$ErrorActionPreference = 'Stop'
$script:ja = @((Get-UICulture), (Get-Culture)).TwoLetterISOLanguageName -contains 'ja'

# 表示言語の切り替え (日本語環境以外では英語)
function L($jaText, $enText) { if ($script:ja) { $jaText } else { $enText } }

# 入力を求める。$check はエラー文を返すと再入力になる
function Ask($prompt, $default, [scriptblock]$check) {
  for ($i = 0; $i -lt 10; $i++) {
    $label = if ($default) { "$prompt [$default]" } else { $prompt }
    $v = "$(Read-Host $label)".Trim()
    if (-not $v) { $v = "$default" }
    $err = & $check $v
    if (-not $err) { return $v }
    Write-Host "  $err" -ForegroundColor Yellow
  }
  throw (L '入力の失敗が続いたため中止しました。' 'Too many invalid inputs.')
}

function Test-Text($v) {
  if ($v -match '["\\\x00-\x1f]') { L '" と \ は使えません。' 'The characters " and \ are not allowed.' }
}

# タイトルはフォルダ名にも使う
function Test-Title($v) {
  if (-not $v) { return (L '入力してください。' 'Please enter a value.') }
  if ($v.Length -gt 32) { return (L '32文字以内にしてください。' 'Use 32 characters or fewer.') }
  if ($v.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or $v -match '^\.|\.$' -or
      $v -match '^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$') {
    return (L 'フォルダ名に使えない名前です。' 'This cannot be used as a folder name.')
  }
  if (Test-Path -LiteralPath (Join-Path $script:modRoot $v)) {
    return (L '同じ名前のmodが既にあります。別の名前にしてください。' 'A mod with this name already exists. Choose another name.')
  }
}

function Get-DataDir($gameDir) {
  if (-not $gameDir) { return }
  $d = Join-Path $gameDir 'Ancient\Data\Ancient'
  if (Test-Path -LiteralPath (Join-Path $d 'State\ModGeneric.jpg')) { $d }
}

# Steamの全ライブラリからゲームを探し、なければ場所を聞く
function Find-Data {
  $steam = @()
  foreach ($k in @(@('HKCU:\Software\Valve\Steam','SteamPath'),
                   @('HKLM:\SOFTWARE\WOW6432Node\Valve\Steam','InstallPath'),
                   @('HKLM:\SOFTWARE\Valve\Steam','InstallPath'))) {
    $p = (Get-ItemProperty -Path $k[0] -ErrorAction SilentlyContinue).($k[1])
    if ($p) { $steam += $p }
  }
  $libs = @($steam)
  foreach ($s in $steam) {
    $vdf = [IO.Path]::Combine($s, 'steamapps\libraryfolders.vdf')
    if ([IO.File]::Exists($vdf)) {
      $libs += [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"') |
        ForEach-Object { $_.Groups[1].Value -replace '\\\\', '\' }
    }
  }
  foreach ($l in $libs) {
    # 取り外されたドライブでも例外にならないよう .NET で確認する
    $g = [IO.Path]::Combine($l, 'steamapps\common\Ancient Cities')
    if ([IO.Directory]::Exists($g)) { $d = Get-DataDir $g; if ($d) { return $d } }
  }
  Write-Host (L 'ゲームの場所を自動で見つけられませんでした。' 'Could not find the game automatically.')
  Write-Host (L 'Steamでゲームを右クリック > 管理 > ローカルファイルを閲覧 で開くフォルダを入力してください。' 'In Steam: right-click the game > Manage > Browse local files, then enter that folder.')
  $g = Ask (L 'ゲームのフォルダ' 'Game folder') '' {
    param($v)
    if (-not $v -or -not (Test-Path -LiteralPath $v.Trim('"')) -or -not (Get-DataDir $v.Trim('"'))) {
      L 'Ancient Citiesのフォルダではありません。' 'This is not the Ancient Cities folder.'
    }
  }
  Get-DataDir $g.Trim('"')
}

# 同梱modと同じ GameVersion を使う
function Get-GameVersion($data) {
  foreach ($f in Get-ChildItem -Path (Join-Path $data 'Mod\*\Index.art') -ErrorAction SilentlyContinue) {
    $m = [regex]::Match([IO.File]::ReadAllText($f.FullName), 'Name:"GameVersion"\s+Value:"([^"]+)"')
    if ($m.Success) { return $m.Groups[1].Value }
  }
  '22'
}

# ゲームのテキストは UTF-16LE (BOM付き)
function Write-Game($path, $text) {
  [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
  [IO.File]::WriteAllText($path, $text, [Text.Encoding]::Unicode)
}

# SteamModId は書かない。0,0 があるとゲームのmodリストに表示されない (公開時にゲームが追加する)
function New-IndexText($title, $desc, $change, $type, $content, $version) {
  $rows = @(@('String','Changelog',$change), @('String','Content',$content),
            @('String','Description',$desc), @('String','GameVersion',$version),
            @('String','Title',$title), @('String','Type',$type))
  $out = "`r`n"
  foreach ($r in $rows) {
    $out += "$($r[0]):`r`n{`r`n`tName:`"$($r[1])`"`r`n"
    if ($null -ne $r[2]) { $out += "`tValue:`"$($r[2])`"`r`n" }
    $out += "}`r`n`r`n"
  }
  $out
}

# 一時フォルダに作り、全部成功したときだけ正式な名前にする
function Publish-Mod($title, [scriptblock]$build) {
  [void][IO.Directory]::CreateDirectory($script:modRoot)
  $tmp = Join-Path $script:modRoot ('_tmp_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
  $dest = Join-Path $script:modRoot $title
  try {
    [void][IO.Directory]::CreateDirectory($tmp)
    & $build $tmp
    [IO.Directory]::Move($tmp, $dest)
  } finally {
    if ([IO.Directory]::Exists($tmp)) { [IO.Directory]::Delete($tmp, $true) }
  }
  $dest
}

try {
  # ACMOD_OUT は動作確認用の保存先変更。通常は「ドキュメント」の実際の場所を使う
  $script:modRoot = if ($env:ACMOD_OUT) { $env:ACMOD_OUT } else {
    Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Uncasual Games\Ancient Cities\Mod'
  }
  Write-Host (L '=== Ancient Cities 通常modテンプレート作成 ===' '=== Ancient Cities generic mod template ===')
  $data = Find-Data
  Write-Host "$(L 'ゲーム' 'Game'): $data"
  Write-Host "$(L '保存先' 'Output'): $script:modRoot`n"

  $title  = Ask (L 'mod名 (32文字以内)' 'Mod title (max 32 chars)') '' { param($v) Test-Title $v }
  $desc   = Ask (L '説明' 'Description') $title { param($v) Test-Text $v }
  $change = Ask (L '変更履歴' 'Changelog') 'V 1.0' { param($v) Test-Text $v }

  $dest = Publish-Mod $title {
    param($tmp)
    [void][IO.Directory]::CreateDirectory((Join-Path $tmp 'Ancient'))
    [IO.File]::Copy((Join-Path $data 'State\ModGeneric.jpg'), (Join-Path $tmp 'Thumbnail.jpg'))
    Write-Game (Join-Path $tmp 'Index.art') (New-IndexText $title $desc $change 'Generic' $null (Get-GameVersion $data))
  }
  Write-Host "`n$(L '作成しました' 'Created'): $dest" -ForegroundColor Green
  Write-Host (L '差し替えるファイルを、Ancientフォルダの中にゲーム本体と同じ階層で置いてください。' 'Put replacement files in the Ancient folder, using the same paths as the game data.')
} catch {
  Write-Host "`n$(L 'エラー' 'Error'): $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}
exit 0
