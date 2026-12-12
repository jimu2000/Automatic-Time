@echo off
cd /d "%~dp0"
:: --- 1. 强制 UTF-8 避免中文乱码 ---
chcp 65001 >nul

:: --- 2. 自动请求管理员权限（net session 检测，兼容 Win7-Win11；cacls 已弃用）---
net session >nul 2>&1
if '%errorlevel%' NEQ '0' (
    powershell -NoProfile -Command "Start-Process 'cmd.exe' -ArgumentList '/c \"\"%~f0\"\" %*' -Verb RunAs"
    exit /B
)

title 全自动同步 (双语修复版 v2 - Win版本兼容修复)
cls
echo --------------------------------------------------
echo [1/3] 正在初始化环境...
echo [2/3] 正在探测公网 IP 和全球定位 (请耐心等待)...
echo --------------------------------------------------

:: --- 3. 智能提取机制 ---
for /f %%G in ('powershell -NoProfile -Command "[guid]::NewGuid().ToString('N')"') do set "GUID=%%G"
set "PSFile=%temp%\Full_Sync_%GUID%.ps1"
powershell -NoProfile -Command "$c = Get-Content '%~f0' -Encoding UTF8; $i = [array]::IndexOf($c, '::POWERSHELL_START_MARKER'); if ($i -lt 0) { exit 1 }; $c[($i+1)..($c.Count-1)] | Set-Content '%PSFile%' -Encoding UTF8"
if errorlevel 1 ( echo [错误] 脚本提取失败 & pause & exit /b 1 )

:: --- 4. 运行提取出的脚本 ---
powershell -NoProfile -ExecutionPolicy Bypass -File "%PSFile%" %*
set "RC=%errorlevel%"
if exist "%PSFile%" del "%PSFile%"

:: 任务结束
pause
exit /b %RC%

:: =============================================================================
::POWERSHELL_START_MARKER
# =============================================================================
# ↓↓↓ PowerShell 代码开始：已修复双语显示问题 ↓↓↓

param([switch]$DryRun)
$ErrorActionPreference = 'Stop'
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
    $web = New-Object System.Net.WebClient
    $web.Encoding = [System.Text.Encoding]::UTF8

    # --- 1. 请求核心数据（多源备用：ip-api → ipapi.co → ipinfo.io）---
    # 原脚本只依赖 ip-api.com 一个 API（且是 HTTP 明文），挂了或被墙整个脚本就失败。
    # 现改用 HTTPS 并加两个备用源，各源字段名不同，这里统一映射成 api_en/api_zh 结构。
    $geo = $null
    $geoZh = $null
    # ip-api.com 免费端点不支持 HTTPS（官方文档），故不用；三源均为 HTTPS 免费端点
    $sources = @(
        @{ Name='ipwho.is';  En='https://ipwho.is/';        Zh='https://ipwho.is/?lang=zh-CN' },
        @{ Name='ipapi.co';  En='https://ipapi.co/json/';   Zh=$null },
        @{ Name='ipinfo.io'; En='https://ipinfo.io/json';   Zh=$null }
    )
    foreach ($src in $sources) {
        try {
            $raw = Invoke-RestMethod -Uri $src.En -TimeoutSec 10 -ErrorAction Stop
            if ($src.Name -eq 'ipwho.is') {
                if (-not $raw.success) { throw "ipwho.is 返回失败" }
                $geo = [PSCustomObject]@{
                    query = $raw.ip; city = $raw.city; country = $raw.country
                    countryCode = $raw.country_code; timezone = $raw.timezone.id; regionName = $raw.region
                }
                try {
                    $z = Invoke-RestMethod -Uri $src.Zh -TimeoutSec 10 -ErrorAction Stop
                    $geoZh = [PSCustomObject]@{ country = $z.country; regionName = $z.region; city = $z.city }
                } catch { $geoZh = [PSCustomObject]@{ country = $raw.country; regionName = $raw.region; city = $raw.city } }
            } elseif ($src.Name -eq 'ipapi.co') {
                if ($raw.error) { throw "ipapi.co 返回错误" }
                $geo = [PSCustomObject]@{
                    query = $raw.ip; city = $raw.city; country = $raw.country_name
                    countryCode = $raw.country_code; timezone = $raw.timezone; regionName = $raw.region
                }
                $geoZh = [PSCustomObject]@{ country = $raw.country_name; regionName = $raw.region; city = $raw.city }
            } else {
                $enName = $raw.country
                try { $enName = (New-Object System.Globalization.RegionInfo($raw.country)).EnglishName } catch {}
                $geo = [PSCustomObject]@{
                    query = $raw.ip; city = $raw.city; country = $enName
                    countryCode = $raw.country; timezone = $raw.timezone; regionName = $raw.region
                }
                $geoZh = [PSCustomObject]@{ country = $enName; regionName = $raw.region; city = $raw.city }
            }
            if (-not $geo.timezone -or -not $geo.countryCode) { throw "定位结果缺少时区/国家代码" }
            Write-Host ("[定位来源] " + $src.Name) -ForegroundColor Gray
            break
        } catch {
            $geo = $null
            Write-Host ("[定位] " + $src.Name + " 不可用，尝试下一个...") -ForegroundColor DarkYellow
        }
    }
    if (-not $geo -or -not $geo.timezone) {
        Write-Host "[定位错误] 所有 IP 定位服务均不可达，无法继续同步" -ForegroundColor Red
        Read-Host "请按回车键退出..."
        exit 1
    }
    $api_en = $geo
    $api_zh = $geoZh

    # --- 2. 显示网络信息 ---
    $ipv4 = $api_en.query; if (-not $ipv4) { $ipv4 = "未检测到" }
    $ipv6 = "未检测到"; try { $ipv6 = (Invoke-RestMethod -Uri 'https://api6.ipify.org' -TimeoutSec 3).Trim() } catch {}

    Write-Host ("`n[公网 IPv4] " + $ipv4) -ForegroundColor Gray
    Write-Host ("[公网 IPv6] " + $ipv6) -ForegroundColor Gray
    Write-Host "--------------------------------------------------" -ForegroundColor Gray

    $iana = $api_en.timezone
    $countryCode = $api_en.countryCode

    if ($iana) {
        # 显示地理位置
        $geoStr = $api_en.city + ', ' + $api_en.country + ' [' + $api_zh.country + ' ' + $api_zh.regionName + ' ' + $api_zh.city + ']'
        Write-Host ("[地理位置] " + $geoStr) -ForegroundColor Yellow
        
        # 显示 IANA 时区
        Write-Host ("[IANA时区] " + $iana + ' [' + $api_zh.country + ' ' + $api_zh.city + ']') -ForegroundColor Green

        # 修改前记录原值，供回滚（文件在 %TEMP%\Automatic-Time-backup.txt）
        $oldZone = (Get-TimeZone).Id
        $backupFile = Join-Path $env:TEMP 'Automatic-Time-backup.txt'
        if (-not $DryRun) {
            @("Timezone=$oldZone", "Date=$(Get-Date -Format o)") | Set-Content $backupFile -Encoding UTF8
            Write-Host ("[备份] 原时区 $oldZone 已记录到 $backupFile") -ForegroundColor Gray
        }
        if ($DryRun) {
            Write-Host "[DryRun] 仅预览：不修改时区、区域与系统时间。去掉 -DryRun 正式运行。" -ForegroundColor Yellow
            exit 0
        }

        # --- 3. 区域同步 (带中文显示) ---
        # 兼容说明：Set-WinHomeLocation 在部分 Windows 版本（Server / LTSC / 旧版）
        # 上不存在，失败时改用注册表方式设置（HKCU\Control Panel\International\Geo）。
        if ($countryCode) {
            try {
                $regInfo = New-Object System.Globalization.RegionInfo($countryCode)
                $geoId = $regInfo.GeoId
                $regionDone = $false
                if (Get-Command Set-WinHomeLocation -ErrorAction SilentlyContinue) {
                    try { Set-WinHomeLocation -GeoId $geoId -ErrorAction Stop; $regionDone = $true } catch { $regionDone = $false }
                }
                if (-not $regionDone) {
                    # 回退：直接写注册表（所有 Windows 版本通用）
                    Set-ItemProperty -Path 'HKCU:\Control Panel\International\Geo' -Name 'Nation' -Value $geoId -ErrorAction Stop
                    $regionDone = $true
                }
                if ($regionDone) {
                    Write-Host ("[区域同步] 已切换至: " + $regInfo.EnglishName + " [" + $api_zh.country + "] (GeoID: $geoId)") -ForegroundColor Cyan
                } else {
                    Write-Host ("[区域同步] 失败: 无法设置区域 " + $countryCode) -ForegroundColor Red
                }
            } catch {
                Write-Host ("[区域同步] 失败: 无法识别国家代码 " + $countryCode) -ForegroundColor Red
            }
        }

        # --- 4. 时区同步 (带中文显示) ---
        # 兼容说明：原映射表只有 15 个城市，其他城市靠模糊匹配 Get-TimeZone -List，
        # 而该列表在不同 Windows 版本/Build 间有增减改名，是换版本出错的主因。
        # 现扩展为约 70 个城市（基于 CLDR 标准映射），覆盖主流地区，模糊匹配仅作兜底。
        $map = @{
            # 美洲
            'New_York'='Eastern Standard Time|东部标准时间'; 'Chicago'='Central Standard Time|中部标准时间'
            'Denver'='Mountain Standard Time|山地标准时间'; 'Los_Angeles'='Pacific Standard Time|太平洋标准时间'
            'Anchorage'='Alaskan Standard Time|阿拉斯加标准时间'; 'Honolulu'='Hawaiian Standard Time|夏威夷标准时间'
            'Phoenix'='US Mountain Standard Time|美国山地标准时间'; 'Detroit'='Eastern Standard Time|东部标准时间'
            'Toronto'='Eastern Standard Time|东部标准时间'; 'Vancouver'='Pacific Standard Time|太平洋标准时间'
            'Montreal'='Eastern Standard Time|东部标准时间'; 'Winnipeg'='Central Standard Time|中部标准时间'
            'Edmonton'='Mountain Standard Time|山地标准时间'; 'Halifax'='Atlantic Standard Time|大西洋标准时间'
            'Mexico_City'='Central Standard Time (Mexico)|墨西哥中部标准时间'; 'Sao_Paulo'='E. South America Standard Time|东巴西标准时间'
            'Buenos_Aires'='Argentina Standard Time|阿根廷标准时间'; 'Santiago'='Pacific SA Standard Time|太平洋南美标准时间'
            'Lima'='SA Pacific Standard Time|南美太平洋标准时间'; 'Bogota'='SA Pacific Standard Time|南美太平洋标准时间'
            'Caracas'='Venezuela Standard Time|委内瑞拉标准时间'; 'La_Paz'='SA Western Standard Time|南美西部标准时间'
            'Quito'='SA Pacific Standard Time|南美太平洋标准时间'; 'Montevideo'='Montevideo Standard Time|蒙得维的亚标准时间'
            'Asuncion'='Paraguay Standard Time|巴拉圭标准时间'; 'San_Juan'='SA Western Standard Time|南美西部标准时间'
            # 欧洲
            'London'='GMT Standard Time|格林威治标准时间'; 'Dublin'='GMT Standard Time|格林威治标准时间'
            'Lisbon'='GMT Standard Time|格林威治标准时间'; 'Paris'='Romance Standard Time|罗曼斯标准时间'
            'Berlin'='W. Europe Standard Time|西欧标准时间'; 'Madrid'='Romance Standard Time|罗曼斯标准时间'
            'Rome'='W. Europe Standard Time|西欧标准时间'; 'Amsterdam'='W. Europe Standard Time|西欧标准时间'
            'Brussels'='W. Europe Standard Time|西欧标准时间'; 'Vienna'='W. Europe Standard Time|西欧标准时间'
            'Zurich'='W. Europe Standard Time|西欧标准时间'; 'Stockholm'='W. Europe Standard Time|西欧标准时间'
            'Oslo'='W. Europe Standard Time|西欧标准时间'; 'Copenhagen'='W. Europe Standard Time|西欧标准时间'
            'Helsinki'='FLE Standard Time|东欧标准时间'; 'Athens'='GTB Standard Time|东欧标准时间'
            'Warsaw'='Central European Standard Time|中欧标准时间'; 'Prague'='Central European Standard Time|中欧标准时间'
            'Budapest'='Central European Standard Time|中欧标准时间'; 'Istanbul'='Turkey Standard Time|土耳其标准时间'
            'Moscow'='Russian Standard Time|俄罗斯标准时间'; 'Kyiv'='FLE Standard Time|东欧标准时间'
            'Minsk'='Belarus Standard Time|白俄罗斯标准时间'; 'Bucharest'='GTB Standard Time|东欧标准时间'
            'Sofia'='FLE Standard Time|东欧标准时间'; 'Belgrade'='Central European Standard Time|中欧标准时间'
            'Zagreb'='Central European Standard Time|中欧标准时间'
            # 亚洲
            'Shanghai'='China Standard Time|中国标准时间'; 'Hong_Kong'='China Standard Time|中国标准时间'
            'Taipei'='Taipei Standard Time|台北标准时间'; 'Tokyo'='Tokyo Standard Time|东京标准时间'
            'Seoul'='Korea Standard Time|韩国标准时间'; 'Singapore'='Singapore Standard Time|新加坡标准时间'
            'Bangkok'='SE Asia Standard Time|东南亚标准时间'; 'Jakarta'='SE Asia Standard Time|东南亚标准时间'
            'Manila'='Singapore Standard Time|新加坡标准时间'; 'Kuala_Lumpur'='Singapore Standard Time|新加坡标准时间'
            'Kolkata'='India Standard Time|印度标准时间'; 'Karachi'='Pakistan Standard Time|巴基斯坦标准时间'
            'Dubai'='Arabian Standard Time|阿拉伯标准时间'; 'Riyadh'='Arabian Standard Time|阿拉伯标准时间'
            'Doha'='Arabian Standard Time|阿拉伯标准时间'; 'Jerusalem'='Israel Standard Time|以色列标准时间'
            'Tehran'='Iran Standard Time|伊朗标准时间'; 'Baghdad'='Arabic Standard Time|阿拉伯标准时间'
            'Almaty'='Central Asia Standard Time|中亚标准时间'; 'Dhaka'='Bangladesh Standard Time|孟加拉标准时间'
            'Kathmandu'='Nepal Standard Time|尼泊尔标准时间'; 'Colombo'='Sri Lanka Standard Time|斯里兰卡标准时间'
            'Hanoi'='SE Asia Standard Time|东南亚标准时间'; 'Yangon'='Myanmar Standard Time|缅甸标准时间'
            'Ulaanbaatar'='Ulaanbaatar Standard Time|乌兰巴托标准时间'
            # 大洋洲
            'Sydney'='AUS Eastern Standard Time|澳洲东部时间'; 'Melbourne'='AUS Eastern Standard Time|澳洲东部时间'
            'Brisbane'='E. Australia Standard Time|澳洲东部标准时间'; 'Perth'='W. Australia Standard Time|澳洲西部标准时间'
            'Adelaide'='Cen. Australia Standard Time|澳洲中部标准时间'; 'Darwin'='AUS Central Standard Time|澳洲中部标准时间'
            'Hobart'='Tasmania Standard Time|塔斯马尼亚标准时间'; 'Auckland'='New Zealand Standard Time|新西兰标准时间'
            'Fiji'='Fiji Standard Time|斐济标准时间'; 'Port_Moresby'='West Pacific Standard Time|西太平洋标准时间'
            # 非洲
            'Cairo'='Egypt Standard Time|埃及标准时间'; 'Johannesburg'='South Africa Standard Time|南非标准时间'
            'Lagos'='W. Central Africa Standard Time|西中非标准时间'; 'Nairobi'='E. Africa Standard Time|东非标准时间'
            'Casablanca'='Morocco Standard Time|摩洛哥标准时间'; 'Tunis'='W. Europe Standard Time|西欧标准时间'
            'Algiers'='W. Central Africa Standard Time|西中非标准时间'; 'Accra'='Greenwich Standard Time|格林威治标准时间'
        }
        
        $tzList = Get-TimeZone -List
        $cityKey = $iana.Split('/')[-1]
        $winZone = ''
        $cnName = ''
        
        # 查表逻辑
        if ($map.ContainsKey($cityKey)) {
            $parts = $map[$cityKey].Split('|')
            $winZone = $parts[0]
            $cnName = $parts[1]
        } else {
            # 模糊匹配
            $cleanCity = $cityKey.Replace('_', ' ')
            $search = $tzList | Where-Object { $_.Id -like "*$cleanCity*" -or $_.DisplayName -like "*$cleanCity*" } | Select-Object -First 1
            if ($search) { 
                $winZone = $search.Id
                $cnName = "自动匹配" 
            }
        }

        if ($winZone) {
            # 先验证该时区 ID 在当前 Windows 版本上确实存在（不同版本时区列表有差异）
            $zoneExists = $tzList | Where-Object { $_.Id -eq $winZone } | Select-Object -First 1
            if (-not $zoneExists) {
                Write-Host ("[时区错误] 时区 ID 不存在于当前 Windows 版本: " + $winZone) -ForegroundColor Red
            } else {
                cmd /c tzutil /s "$winZone" 2>$null
                if ($LASTEXITCODE -eq 0) {
                    [TimeZoneInfo]::ClearCachedData()
                    Write-Host ("[时区同步] 已切换至: " + $winZone + " [" + $cnName + "]") -ForegroundColor Cyan
                } else {
                    Write-Host ("[时区错误] tzutil 设置失败: " + $winZone + " (退出码 $LASTEXITCODE)") -ForegroundColor Red
                }
            }
        } else {
            Write-Host "[时区错误] 无法自动匹配时区" -ForegroundColor Red
        }
    }

    # --- 5. 时间校准（多源备用：Google → 微软 → Cloudflare）---
    $timeCalibrated = $false
    foreach ($timeUrl in @('https://www.google.com', 'https://www.microsoft.com', 'https://www.cloudflare.com')) {
        try {
            $req = [System.Net.WebRequest]::Create($timeUrl)
            $req.Timeout = 5000
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $res = $req.GetResponse()
            $sw.Stop()
            $dateHeader = $res.Headers['Date']
            $res.Close()
            if (-not $dateHeader) { throw "无 Date 头" }
            $dt = [DateTime]::Parse($dateHeader, [System.Globalization.CultureInfo]::InvariantCulture).ToLocalTime().AddMilliseconds($sw.ElapsedMilliseconds / 2)
            $diffSec = [Math]::Abs(($dt - (Get-Date)).TotalSeconds)
            if ($diffSec -gt 2) { Set-Date $dt }
            Write-Host ("[时间校准] 当前时间: " + $dt.ToString('yyyy-MM-dd HH:mm:ss') + " (来源: $timeUrl)") -ForegroundColor Green
            $timeCalibrated = $true
            break
        } catch {
            # 换下一个源继续尝试
        }
    }
    if (-not $timeCalibrated) {
        Write-Host "[警告] 时间校准失败：所有时间源均不可达" -ForegroundColor Red
    }

    Write-Host "--------------------------------------------------" -ForegroundColor Gray
    Write-Host "任务全部完成！窗口将在 10 秒后自动关闭..." -ForegroundColor White
    Start-Sleep -Seconds 10
    exit 0

} catch {
    Write-Host ("`n[程序异常] " + $_.Exception.Message) -ForegroundColor Red
    Read-Host "请按回车键退出..."
    exit 1
}