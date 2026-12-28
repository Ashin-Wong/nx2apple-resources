# 网盘分享链接自检脚本
# 用法：pwsh -File check-links.ps1                                   # 默认读同目录 links.json
#      pwsh -File check-links.ps1 -JsonPath "D:\xxx\links.json"      # 检查指定文件
#      pwsh -File check-links.ps1 -WriteBack                          # 把状态写回 links.json（status / statusText / checkedAt）
# 结果：每行一个链接的状态 + 末尾汇总；全部正常时退出码 0，否则 1

param(
    [string]$JsonPath = (Join-Path $PSScriptRoot 'links.json'),
    [switch]$WriteBack   # 把检测结果写回 links.json（status / statusText / checkedAt）
)

$ErrorActionPreference = 'SilentlyContinue'
$UA = @{
    'User-Agent' = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0 Safari/537.36'
}

# 用 curl 取状态码与最终地址，避免百度返回压缩内容导致解析失败
function Get-HttpStatus {
    param([string]$Url)
    $out = & curl.exe -s -o NUL -L --max-time 25 `
        -A 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/122.0' `
        -w '%{http_code}|%{url_effective}' $Url 2>$null
    if (-not $out) { return $null }
    $parts = $out -split '\|', 2
    if ($parts.Count -lt 2) { return $null }
    return @{ code = [int]$parts[0]; final = $parts[1] }
}

function Test-BaiduLink {
    param([string]$Url)
    $s = Get-HttpStatus -Url $Url
    if (-not $s) { return @{ ok = $false; text = '请求失败（无响应）' } }
    if ($s.code -eq 404) { return @{ ok = $false; text = '失效（404，链接不存在）' } }
    if ($s.final -match '/share/error') { return @{ ok = $false; text = '失效（跳到错误页）' } }
    if ($s.code -le 0) { return @{ ok = $false; text = '请求失败（连接异常）' } }
    if ($s.final -match '/share/init') { return @{ ok = $true; text = '正常（存在，需提取码）' } }
    if ($s.code -ge 200 -and $s.code -lt 400) { return @{ ok = $true; text = "正常（HTTP $($s.code)）" } }
    return @{ ok = $false; text = "异常（HTTP $($s.code)）" }
}

function Test-QuarkLink {
    param([string]$Url)
    $m = [regex]::Match($Url, '/s/([0-9a-zA-Z]+)')
    if (-not $m.Success) { return @{ ok = $false; text = '链接格式无法识别' } }
    $pwdId = $m.Groups[1].Value

    $pw = ''
    $m2 = [regex]::Match($Url, '[?&]pwd=([^&#]+)')
    if ($m2.Success) { $pw = $m2.Groups[1].Value }

    $body = @{ pwd_id = $pwdId; passcode = $pw } | ConvertTo-Json -Compress
    $hdr = $UA.Clone()
    $hdr['Referer'] = 'https://pan.quark.cn/'
    $hdr['Content-Type'] = 'application/json'

    try {
        $r = Invoke-WebRequest -Uri 'https://drive-pc.quark.cn/1/clouddrive/share/sharepage/token?pr=ucpro&fr=pc' `
            -Method Post -Body $body -Headers $hdr -TimeoutSec 25 -SkipHttpErrorCheck
        $j = $r.Content | ConvertFrom-Json
    } catch {
        return @{ ok = $false; text = "请求失败：$($_.Exception.Message)" }
    }

    switch ($j.code) {
        0     { return @{ ok = $true;  text = '正常（可访问）' } }
        41006 { return @{ ok = $false; text = '失效（分享不存在或已被取消）' } }
        41007 { return @{ ok = $false; text = '异常（提取码错误）' } }
        41008 { return @{ ok = $false; text = '需补提取码（链接有效，但当前无码打不开）' } }
        41004 { return @{ ok = $false; text = '失效（分享已过期或被删除）' } }
        default { return @{ ok = $false; text = "未知（code=$($j.code) $($j.message)）" } }
    }
}

function Test-GenericLink {
    param([string]$Url)
    $s = Get-HttpStatus -Url $Url
    if (-not $s) { return @{ ok = $false; text = '请求失败（无响应）' } }
    if ($s.code -ge 200 -and $s.code -lt 400) { return @{ ok = $true; text = "可访问（HTTP $($s.code)）" } }
    return @{ ok = $false; text = "异常（HTTP $($s.code)）" }
}

if (-not (Test-Path -LiteralPath $JsonPath)) {
    Write-Host "找不到文件：$JsonPath" -ForegroundColor Red
    exit 2
}

$data = Get-Content -LiteralPath $JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
$links = @($data.links)

Write-Host ""
Write-Host "链接自检：$([IO.Path]::GetFileName($JsonPath))  （共 $($links.Count) 条）" -ForegroundColor Cyan
Write-Host ("-" * 66)

$bad = 0
foreach ($item in $links) {
    $url = [string]$item.url
    $host_ = ([Uri]$url).Host

    switch -Wildcard ($host_) {
        'pan.baidu.com' { $res = Test-BaiduLink -Url $url }
        'pan.quark.cn'  { $res = Test-QuarkLink  -Url $url }
        default         { $res = Test-GenericLink -Url $url }
    }

    # 状态三档：ok 正常 / warn 链接在但需补提取码 / invalid 失效
    $state = if ($res.ok) { 'ok' }
             elseif ($res.text -like '需补提取码*') { 'warn' }
             else { 'invalid' }
    $item | Add-Member -NotePropertyName status -NotePropertyValue $state -Force
    $item | Add-Member -NotePropertyName statusText -NotePropertyValue $res.text -Force

    if (-not $res.ok) { $bad++ }
    $color = if ($res.ok) { 'Green' } else { 'Red' }
    $name = if ($item.name) { $item.name } else { $host_ }
    Write-Host ("  {0,-10}" -f $name) -NoNewline
    Write-Host $res.text -ForegroundColor $color
}

if ($WriteBack) {
    $data | Add-Member -NotePropertyName checkedAt -NotePropertyValue (Get-Date -Format 'yyyy-MM-dd HH:mm') -Force
    $json = $data | ConvertTo-Json -Depth 8
    [IO.File]::WriteAllText($JsonPath, $json, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ""
    Write-Host "已写回状态到 $([IO.Path]::GetFileName($JsonPath))" -ForegroundColor Yellow
}

Write-Host ("-" * 66)
if ($bad -eq 0) {
    Write-Host "全部正常 ✅" -ForegroundColor Green
    exit 0
} else {
    Write-Host "有 $bad 条需要处理 ❌" -ForegroundColor Red
    exit 1
}
