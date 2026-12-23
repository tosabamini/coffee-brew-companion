# set_google_key.ps1 - カフェ記録のお店検索に使う Google のキーを入れる（set_google_key.bat から起動）
#   1. キーを貼り付けてもらう（画面には表示しない）
#   2. Google Places API に1回だけ問い合わせて、キーが使えるか確かめる（使えなければ書き込まない）
#      ※ この1回は無料枠（月5,000回）の中から1回分として数えられます
#   3. coffee_brew_smartphoneapp\lib\config\places_key.json に書き込む（Git に入らないファイル）
#   4. 続けて APK をビルドして QRDL で配るか聞く
# キーは画面・ログ・Git に出さない。Windows PowerShell 5.1 で動作（追加インストール不要）

$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
try { $Host.UI.RawUI.WindowTitle = 'Google のキーを入れる（カフェ記録）' } catch {}

$Root     = Split-Path -Parent $MyInvocation.MyCommand.Path
$CfgRel   = 'coffee_brew_smartphoneapp/lib/config/places_key.json'
$Cfg      = Join-Path $Root ($CfgRel -replace '/', '\')
$BuildPs1 = Join-Path $Root 'build_apk_qrdl.ps1'
$Utf8     = New-Object Text.UTF8Encoding($false)

function Say([string]$t, [string]$c = 'Gray') { Write-Host $t -ForegroundColor $c }
function Hide-Key([string]$s) { return [regex]::Replace("$s", 'AIza[A-Za-z0-9_\-]+', '（キー）') }
function Ask-YesNo([string]$q) {
    while ($true) {
        $a = (Read-Host "$q (Y/N)").Trim().ToUpper()
        if ($a -eq 'Y') { return $true }
        if ($a -eq 'N') { return $false }
    }
}

# ---------- Git に載らないことを確かめる ----------
function Test-NotInGit {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        $gi = Join-Path $Root '.gitignore'
        if ((Test-Path -LiteralPath $gi) -and ((Get-Content -LiteralPath $gi -Encoding UTF8) -contains $CfgRel)) { return $true }
        Say 'places_key.json が .gitignore に入っていることを確かめられませんでした。中止します。' Red
        return $false
    }
    & git -C $Root ls-files --error-unmatch -- $CfgRel 1>$null 2>$null
    if ($LASTEXITCODE -eq 0) {
        Say 'places_key.json が Git に登録されています。キーがコミットに入るため、中止します。' Red
        return $false
    }
    & git -C $Root check-ignore -q -- $CfgRel 1>$null 2>$null
    if ($LASTEXITCODE -ne 0) {
        Say 'places_key.json が .gitignore の対象になっていません。キーがコミットに入るおそれがあるため、中止します。' Red
        return $false
    }
    return $true
}

# ---------- キーを受け取る（画面には何も出さない） ----------
function Read-Secret {
    $ss = New-Object Security.SecureString
    try {
        while ($true) {
            $k = [Console]::ReadKey($true)
            if ($k.Key -eq [ConsoleKey]::Enter) { if ($ss.Length -gt 0) { break } else { continue } }
            if ($k.Key -eq [ConsoleKey]::Backspace) { if ($ss.Length -gt 0) { $ss.RemoveAt($ss.Length - 1) }; continue }
            if ($k.Key -eq [ConsoleKey]::Escape) { $ss.Clear(); continue }
            if ([int]$k.KeyChar -ge 0x20) { $ss.AppendChar($k.KeyChar) }
        }
    } catch {
        $ss = Read-Host -AsSecureString 'キー'
    }
    Write-Host ''
    $p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($ss)
    try { $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p); $ss.Dispose() }
    return ($plain -replace '\s', '').Trim("'", '"')
}

# ---------- キーが使えるか確かめる（東京駅の近くのカフェを1件だけ探す） ----------
function Test-PlacesKey([string]$key) {
    Add-Type -AssemblyName System.Net.Http
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $client = New-Object System.Net.Http.HttpClient
    $client.Timeout = [TimeSpan]::FromSeconds(30)
    try {
        $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, 'https://places.googleapis.com/v1/places:searchNearby')
        [void]$req.Headers.TryAddWithoutValidation('X-Goog-Api-Key', $key)
        [void]$req.Headers.TryAddWithoutValidation('X-Goog-FieldMask', 'places.id,places.displayName')
        $body = '{"includedTypes":["cafe"],"maxResultCount":1,"locationRestriction":{"circle":{"center":{"latitude":35.6812,"longitude":139.7671},"radius":500.0}}}'
        $req.Content = New-Object System.Net.Http.StringContent($body, [Text.Encoding]::UTF8, 'application/json')
        $res = $client.SendAsync($req).GetAwaiter().GetResult()
        $text = $res.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        $msg = ''
        try { $j = $text | ConvertFrom-Json; $msg = "$($j.error.message)" } catch {}
        return @{ Status = [int]$res.StatusCode; Message = (Hide-Key $msg) }
    } catch {
        return @{ Status = 0; Message = (Hide-Key $_.Exception.GetBaseException().Message) }
    } finally {
        $client.Dispose()
    }
}

# ================= ここから =================
Say ''
Say '=== Google のキーを入れる（カフェ記録のお店検索） ===' Cyan
Say "書き込むファイル: $Cfg"
Say ''
if (-not (Test-NotInGit)) { exit 1 }

$done = $false
while (-not $done) {
    Say 'Google のキー（AIza で始まる文字列）を貼り付けて Enter を押してください。入力した文字は表示されません。' White
    Say '  やめるときは何も入れずにウィンドウを閉じてください。' DarkGray
    $key = Read-Secret
    Say ("受け取りました（{0} 文字）" -f $key.Length) DarkGray

    if ($key -notmatch '^AIza[A-Za-z0-9_\-]{30,}$') {
        Say 'キーの形ではありません（AIza で始まる英数字のはず）。書き込みません。' Red
        $key = $null
        if (Ask-YesNo 'もう一度入力しますか？') { continue } else { break }
    }

    Say 'キーが使えるか確かめています（お店を1件だけ探します。無料枠の1回分）...' DarkGray
    $r = Test-PlacesKey $key
    $write = $false
    switch ($r.Status) {
        200 { Say 'キーは使えます。' Green; $write = $true }
        429 { Say 'キーは有効です（1日の上限に達しているため、今日はこれ以上探せません）。' Yellow; $write = $true }
        400 { Say "このキーは使えません: $($r.Message)。書き込みません。" Red }
        403 {
            if ($r.Message -match 'billing|Billing') { Say "請求先アカウントがプロジェクトにつながっていません: $($r.Message)。書き込みません。" Red }
            elseif ($r.Message -match 'not been used|disabled|SERVICE_DISABLED') { Say "Places API (New) が有効になっていません: $($r.Message)。書き込みません。" Red }
            else { Say "このキーでは Places API (New) を使えません（キーの制限を確かめてください）: $($r.Message)。書き込みません。" Red }
        }
        0   { Say "Google につながりませんでした: $($r.Message)。書き込みません。" Red }
        default { Say "確かめられませんでした（$($r.Status)）: $($r.Message)。書き込みません。" Red }
    }

    if ($write) {
        $tmp = "$Cfg.tmp-" + [guid]::NewGuid().ToString('N')
        try {
            [IO.File]::WriteAllText($tmp, '{"GOOGLE_PLACES_KEY": "' + $key + '"}', $Utf8)
            Move-Item -LiteralPath $tmp -Destination $Cfg -Force -ErrorAction Stop
            Say 'places_key.json に書き込みました。' Green
            $done = $true
            try { if ((Get-Clipboard -Raw) -match [regex]::Escape($key)) { Set-Clipboard -Value ' '; Say 'クリップボードに残っていたキーを消しました。' DarkGray } } catch {}
        } catch {
            Say '書き込みに失敗しました。もう一度実行してください。' Red
        } finally {
            if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        }
    }
    $key = $null
    if (-not $done) { if (-not (Ask-YesNo 'もう一度入力しますか？')) { break } }
}
$key = $null
[GC]::Collect()

if (-not $done) { Say ''; Say 'キーは書き込んでいません。' Yellow; exit 1 }

Say ''
Say 'アプリに反映するには APK を作り直してスマホに入れ直す必要があります。' White
if (Ask-YesNo '続けて APK をビルドして、QRDL でスマホに配りますか？') {
    if (Test-Path -LiteralPath $BuildPs1) { & powershell -NoProfile -ExecutionPolicy Bypass -File $BuildPs1 }
    else { Say "ビルド用のスクリプトが見つかりません: $BuildPs1" Red }
} else {
    Say "あとでビルドするときは $(Join-Path $Root 'build_apk_qrdl.bat') をダブルクリックしてください。"
}
