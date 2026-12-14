# windows\install\bootstrap_windows.ps1

# ============================================================
# CONFIG
# ============================================================
$MODE = 2  # 1: install  2: bootstrap

Write-Host ""
Write-Host "============================================================"
Write-Host " 설치 유형을 선택하세요"
Write-Host "============================================================"
Write-Host " 1) 기본  - 전체 앱/패키지 설치 + 설정 완전 적용"
Write-Host " 2) 경량  - 핵심 패키지만 설치 (winget 앱 제외)"
Write-Host " 3) 임시  - 시크릿/토큰 설정만 (패키지 설치 없음)"
Write-Host " 4) 복구  - SSH 키 · 자격증명 · 환경변수 초기화"
Write-Host "------------------------------------------------------------"
$targetInput = Read-Host " 선택 (1-4)"
$TARGET = [int]$targetInput
if ($TARGET -lt 1 -or $TARGET -gt 4)
{
    Write-Host "오류: 올바른 번호를 선택하세요."
    exit 1
}
Write-Host "OK TARGET=$TARGET 선택 완료"

$BOOTSTRAP_TOKEN_URL  = "https://dl.srz.st/t.enc"
$INFISICAL_PROJECT_ID = "bc893247-af3f-4118-a8ec-bcb429338acb"
$INFISICAL_ENV        = "dev"
$REPO                 = "$HOME\.dotfiles"
$FOLDERS              = "$HOME\.dotfolders"
$MACHINE_TYPE         = "main"

# ============================================================
# 앱 목록 CONFIG
# ============================================================
# 경량(2) + 기본(1) 공통 Scoop 패키지
$scoopPkgs = @(
    "gsudo"
    "vim"
    "curl"
    "rclone"
    # "copyq"
    "googlechrome"
    "honeyview"
    "Hack-NF"
    "Hack-NF-Mono"
    "autohotkey1.1"
    "python"
    "nodejs"
    "neovim"
    "neovide"
    "gh"
    "lazygit"
    "tree-sitter"
    "yazi"
    "ffmpeg"
    # "7zip"
    "jq"
    "poppler"
    "fd"
    "ripgrep"
    "fzf"
    "zoxide"
    "imagemagick"
    "tabby"
    "tectonic"
    "pipx"
    "eza"
    "JetBrainsMono-NF"
)

# 기본(1)에만 설치되는 winget 패키지 (--scope user)
$wingetApps = @(
    "Microsoft.VisualStudioCode"
    # "Anysphere.Cursor"
    "Brave.Brave"
    "Vivaldi.Vivaldi"
    "Bitwarden.Bitwarden"
    "GitHub.GitHubDesktop"
    "Microsoft.PowerToys"
    "Microsoft.PowerShell"
    "Obsidian.Obsidian"
    # "Logseq.Logseq"
    "appmakes.Typora"
    "Iterate.MountainDuck"
    "Figma.Figma"
    "wez.wezterm"
    "LukiLabs.Craft"
    # "LocalSend.LocalSend"
)

# 기본(1)에만 설치되는 winget 패키지 (--ignore-security-hash)
$wingetAppsNoScope = @(
    # "ZedIndustries.Zed"
    # "Bandisoft.Bandizip"
    "M2Team.NanaZip"
    "Kakao.KakaoTalk"
    # "Google.Chrome"
)

# 기본(1)에만 설치되는 pip 패키지
$pipPkgs = @(
    "urllib3<2.0.0"
    "pyperclip"
    "regex"
    "requests"
    "mistune"
    "boto3"
    "clipboard"
    "pillow"
    "win10toast"
    "pywin32"
    "plyer"
    "b2sdk"
    "pynput"
    "watchdog"
    "send2trash"
    "PyQt5"
    "pygments"
    "pandas"
    "tabulate"
    "oauth2client"
    "gspread"
    "google-api-python-client"
    "langdetect"
    "pyautogui"
    "dropbox"
    "pyinstaller"
    "cloudinary==1.26.0"
    "pyimgur"
    "paramiko"
)
# ============================================================

# ============================================================
# 로그 설정
# ============================================================
$LOG_FILE     = "$HOME\install_windows_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"
$FAILED_ITEMS = [System.Collections.Generic.List[string]]::new()

function Write-Log
{
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "[$timestamp][$Level] $Message"
    Write-Host $line
    Add-Content -Path $LOG_FILE -Value $line
}
function Write-LogOK
{ param([string]$msg) Write-Log "OK   $msg" "INFO"
}
function Write-LogWarn
{ param([string]$msg) Write-Log "WARN $msg" "WARN"; $FAILED_ITEMS.Add("WARN: $msg")
}
function Write-LogErr
{ param([string]$msg) Write-Log "ERR  $msg" "ERROR"; $FAILED_ITEMS.Add("ERR:  $msg")
}

Write-Log "========== Windows 설치 스크립트 시작 [$MACHINE_TYPE / TARGET=$TARGET] =========="
Write-Log "로그 파일: $LOG_FILE"

# ============================================================
# Infisical fetch 함수
# ============================================================
function Get-InfisicalSecret
{
    param([string]$Key, [string]$Path = "/")
    try
    {
        $val = infisical secrets get $Key `
            --projectId=$INFISICAL_PROJECT_ID `
            --env=$INFISICAL_ENV `
            --path=$Path `
            --plain --silent 2>$null
        return $val
    } catch
    {
        return $null
    }
}

# ============================================================
# ============================================================
# PART 0 - 복구
# ============================================================
# ============================================================
if ($TARGET -eq 4)
{
    Write-Log "========== 복구 시작 =========="

    $envKeys = @(
        "INFISICAL_TOKEN",
        "tailscale_authkey",
        "gistup_md_manual_srzst",
        "personal_access_tokens_classic_sndzin",
        "personal_access_tokens_classic_srzst"
    )
    foreach ($key in $envKeys)
    {
        [System.Environment]::SetEnvironmentVariable($key, $null, "User")
        Remove-Item "env:$key" -ErrorAction SilentlyContinue
        Write-LogOK "환경변수 삭제: $key"
    }

    $filesToRemove = @(
        "$HOME\.ssh\id_ed25519",
        "$HOME\.aws\config",
        "$HOME\.aws\credentials",
        "$HOME\.backblaze\backblazeapi",
        "$HOME\.git-credentials",
        "$HOME\.config\rclone\rclone.conf"
    )
    foreach ($f in $filesToRemove)
    {
        if (Test-Path $f)
        {
            Remove-Item $f -Force
            Write-LogOK "파일 삭제: $f"
        } else
        {
            Write-LogWarn "파일 없음 (스킵): $f"
        }
    }

    $sshConfigPath = "$HOME\.ssh\config"
    if (Test-Path $sshConfigPath)
    {
        $content = Get-Content $sshConfigPath -Raw
        $cleaned = $content -replace "(?s)\nHost github\.com\n.*?StrictHostKeyChecking no", ""
        Set-Content -Path $sshConfigPath -Value $cleaned.Trim()
        Write-LogOK "SSH config github.com 블록 제거"
    }

    $knownHostsPath = "$HOME\.ssh\known_hosts"
    if (Test-Path $knownHostsPath)
    {
        $lines = Get-Content $knownHostsPath | Where-Object { $_ -notmatch "github\.com" }
        Set-Content -Path $knownHostsPath -Value $lines
        Write-LogOK "known_hosts github.com 항목 제거"
    }

    git config --global --unset credential.helper 2>$null
    git config --global --unset core.excludesfile 2>$null
    Write-LogOK "Git credential.helper, core.excludesfile 제거"

    $gitignorePath = "$HOME\.gitignore_global"
    if (Test-Path $gitignorePath)
    {
        $lines = Get-Content $gitignorePath | Where-Object { $_ -notmatch '\*_secrets\*' }
        Set-Content -Path $gitignorePath -Value $lines
        Write-LogOK ".gitignore_global *_secrets* 항목 제거"
    }

    Write-Host ""
    Write-Log "========== 복구 완료 (TARGET=4) =========="
    Write-Log "로그 파일 위치: $LOG_FILE"
    exit 0
}

# ============================================================
# ============================================================
# PART 1 - 기본 / 경량 / 임시 공통
# ============================================================
# ============================================================
# ============================================================
# openssl 설치 (bootstrap 토큰 복호화 선행)
# ============================================================
if ($MODE -eq 2 -and -Not (Get-Command openssl -ErrorAction SilentlyContinue))
{
    if (-Not (Get-Command scoop -ErrorAction SilentlyContinue))
    {
        Write-Log "Scoop 선행 설치 중..."
        Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
        $env:SCOOP = "$HOME\scoop"
        [System.Environment]::SetEnvironmentVariable("SCOOP", "$HOME\scoop", "User")
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $scoopScript = Invoke-RestMethod -Uri "https://get.scoop.sh"
        Invoke-Expression "& {$scoopScript} -RunAsAdmin"
        $env:PATH = [System.Environment]::GetEnvironmentVariable("PATH", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("PATH", "User")
        Write-LogOK "Scoop 선행 설치 완료"
    }
    scoop install openssl
    $env:PATH = [System.Environment]::GetEnvironmentVariable("PATH", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("PATH", "User")
    Write-LogOK "openssl 설치 완료"
}

# ============================================================
# Infisical 토큰
# ============================================================
if ($MODE -eq 2)
{
    $password = Read-Host -AsSecureString "서버 암호"
    $plainPass = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($password))
    $tmpEnc = "$env:TEMP\t_$(Get-Random).enc"
    Invoke-WebRequest -Uri $BOOTSTRAP_TOKEN_URL -OutFile $tmpEnc -UseBasicParsing
    $inputToken = & openssl enc -d -aes-256-cbc -pbkdf2 -in $tmpEnc -pass pass:$plainPass 2>$null
    Remove-Item $tmpEnc -ErrorAction SilentlyContinue
    if (-Not $inputToken)
    {
        Write-LogErr "토큰 복호화 실패"
        exit 1
    }
    [System.Environment]::SetEnvironmentVariable("INFISICAL_TOKEN", $inputToken, "User")
    $env:INFISICAL_TOKEN = $inputToken
    Write-LogOK "토큰 복호화 완료"
} else
{
    $existingToken = [System.Environment]::GetEnvironmentVariable("INFISICAL_TOKEN", "User")
    if (-Not $existingToken)
    {
        $inputToken = Read-Host "Infisical 서비스 토큰을 입력하세요"
        [System.Environment]::SetEnvironmentVariable("INFISICAL_TOKEN", $inputToken, "User")
        $env:INFISICAL_TOKEN = $inputToken
        Write-LogOK "INFISICAL_TOKEN 등록 완료"
    } else
    {
        $env:INFISICAL_TOKEN = $existingToken
        Write-LogOK "INFISICAL_TOKEN 이미 존재 (스킵)"
    }
}

# ============================================================
# Git 설정
# ============================================================
try
{
    git config --global user.email "x@srzst.com"
    git config --global user.name  "x"
    Write-LogOK "Git 설정 완료"
} catch
{
    Write-LogErr "Git 설정 실패: $_  → git 설치 여부 확인"
}

# 글로벌 gitignore
$gitignorePath = "$HOME\.gitignore_global"
git config --global core.excludesfile $gitignorePath
$existingContent = if (Test-Path $gitignorePath)
{ Get-Content $gitignorePath
} else
{ @()
}
if ($existingContent -notcontains '*_secrets*')
{ Add-Content -Path $gitignorePath -Value '*_secrets*'
}
Write-LogOK "글로벌 gitignore 설정 완료"

# ============================================================
# Scoop 설치
# ============================================================
if (-Not (Get-Command scoop -ErrorAction SilentlyContinue))
{
    Write-Log "Scoop 설치 중..."
    try
    {
        Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
        $env:SCOOP = "$HOME\scoop"
        [System.Environment]::SetEnvironmentVariable("SCOOP", "$HOME\scoop", "User")
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $scoopScript = Invoke-RestMethod -Uri "https://get.scoop.sh"
        Invoke-Expression "& {$scoopScript} -RunAsAdmin"
        $env:PATH = [System.Environment]::GetEnvironmentVariable("PATH", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("PATH", "User")
        Write-LogOK "Scoop 설치 완료"
    } catch
    {
        Write-LogErr "Scoop 설치 실패: $_  → https://scoop.sh 수동 설치 후 재실행"
        exit 1
    }
} else
{
    Write-LogOK "Scoop 이미 설치됨 (스킵)"
}

# ============================================================
# openssl 설치
# ============================================================
if (-Not (Get-Command openssl -ErrorAction SilentlyContinue))
{
    try
    {
        scoop install openssl
        $env:PATH = [System.Environment]::GetEnvironmentVariable("PATH", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("PATH", "User")
        Write-LogOK "openssl 설치 완료"
    } catch
    {
        Write-LogWarn "openssl 설치 실패: $_"
    }
} else
{
    Write-LogOK "openssl 이미 설치됨 (스킵)"
}
# ============================================================
# Infisical CLI 설치
# ============================================================
if (-Not (Get-Command infisical -ErrorAction SilentlyContinue))
{
    Write-Log "Infisical CLI 설치 중..."
    try
    {
        scoop bucket add infisical https://github.com/infisical/scoop-infisical
        scoop install infisical
        $env:PATH = "$HOME\scoop\shims;" + [System.Environment]::GetEnvironmentVariable("PATH", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("PATH", "User")
        if (-Not (Get-Command infisical -ErrorAction SilentlyContinue))
        {
            throw "infisical 설치 후에도 명령어 없음"
        }
        Write-LogOK "Infisical CLI 설치 완료"
    } catch
    {
        Write-LogErr "Infisical CLI 설치 실패: $_"
        exit 1
    }
} else
{
    Write-LogOK "Infisical CLI 이미 설치됨 (스킵)"
}

# ============================================================
# Secrets 복원 - 환경변수
# ============================================================
$envSecrets = @(
    @{ Key = "tailscale_authkey";                  Path = "/"        },
    @{ Key = "gistup_md_manual_srzst";             Path = "/github"  },
    @{ Key = "personal_access_tokens_classic_sndzin"; Path = "/github"  },
    @{ Key = "personal_access_tokens_classic_srzst";  Path = "/github"  }
)
foreach ($s in $envSecrets)
{
    $val = Get-InfisicalSecret $s.Key $s.Path
    if ($val)
    {
        [System.Environment]::SetEnvironmentVariable($s.Key, $val, "User")
        Write-LogOK "환경변수 주입 완료: $($s.Key)"
    } else
    {
        Write-LogWarn "환경변수 주입 실패: $($s.Key)"
    }
}

# ============================================================
# Secrets 복원 - 파일
# ============================================================
$fileSecrets = @(
    # 마스터 SSH 키 쌍
    @{ Key = "main_ssh_private_key"; Path = "/";       Dest = "$HOME\.ssh\main_ssh_key";    Critical = $true  },
    @{ Key = "main_ssh_public_key";  Path = "/";       Dest = "$HOME\.ssh\main_ssh_key.pub"; Critical = $true  },
    # 기존 GitHub 키 및 설정들
    @{ Key = "github_private_ssh_os_srzst"; Path = "/github"; Dest = "$HOME\.ssh\id_ed25519"; Critical = $true  },
    @{ Key = "config";               Path = "/aws";    Dest = "$HOME\.aws\config";          Critical = $false },
    @{ Key = "credentials";          Path = "/aws";    Dest = "$HOME\.aws\credentials";     Critical = $false },
    @{ Key = "backblazeapi";         Path = "/backblaze"; Dest = "$HOME\.backblaze\backblazeapi"; Critical = $false },
    @{ Key = "git_credentials";      Path = "/github"; Dest = "$HOME\.git-credentials";     Critical = $false },
    @{ Key = "rclone_conf"; Path = "/rclone"; Dest = "$HOME\scoop\apps\rclone\current\rclone.conf"; Critical = $false }
)

foreach ($s in $fileSecrets)
{
    New-Item -ItemType Directory -Force -Path (Split-Path $s.Dest) | Out-Null
    $val = Get-InfisicalSecret $s.Key $s.Path
    if ($val)
    {
        # [수정] Infisical의 \n 문자열을 실제 줄바꿈으로 치환하고 ASCII로 저장 (BOM 방지)
        $cleanVal = $val -split '\\n' -join "`n"
        [System.IO.File]::WriteAllText($s.Dest, $cleanVal.Trim() + "`n", [System.Text.Encoding]::ASCII)
        Write-LogOK "파일 복원 완료: $($s.Key) → $($s.Dest)"
    } else
    {
        if ($s.Critical)
        {
            Write-LogErr "파일 복원 실패 (Critical): $($s.Key)"
            exit 1
        } else
        {
            Write-LogWarn "파일 복원 실패 (스킵): $($s.Key)"
        }
    }
}

# SSH 개인키 권한 설정 (id_ed25519 및 main_ssh_key 통합 처리)
$targetKeys = @("$HOME\.ssh\id_ed25519", "$HOME\.ssh\main_ssh_key")
foreach ($keyPath in $targetKeys)
{
    if (Test-Path $keyPath)
    {
        try
        {
            icacls $keyPath /inheritance:r /grant:r "${env:USERNAME}:F" | Out-Null
            Write-LogOK "SSH 권한 설정 완료: $(Split-Path $keyPath -Leaf)"
        } catch
        {
            Write-LogWarn "SSH 권한 설정 실패: $(Split-Path $keyPath -Leaf)"
        }
    }
}

# .git-credentials credential helper
if (Test-Path "$HOME\.git-credentials")
{
    git config --system credential.helper store
    git config --global credential.helper store
    Write-LogOK "credential.helper store 설정 완료"
}

# SSH config 통합 설정 (Host * 및 github.com 분리)
$sshConfigPath = "$HOME\.ssh\config"
if (-Not (Test-Path $sshConfigPath))
{ New-Item -ItemType File -Force -Path $sshConfigPath | Out-Null
}

# main_ssh_key 설정이 없는 경우에만 추가
if (-Not (Select-String -Path $sshConfigPath -Pattern "main_ssh_key" -Quiet -ErrorAction SilentlyContinue))
{
    $configContent = @"

# Infrastructure Management Key
Host *
  IdentityFile ~/.ssh/main_ssh_key
  IdentityFile ~/.ssh/id_ed25519
  StrictHostKeyChecking no

Host github.com
  HostName github.com
  User git
  IdentityFile ~/.ssh/id_ed25519
"@
    Add-Content -Path $sshConfigPath -Value $configContent
    Write-LogOK "SSH config 통합 설정 완료"
}

# GitHub known_hosts
try
{
    $githubKey = ssh-keyscan -T 5 -t ed25519 github.com 2>$null
    if ($githubKey)
    {
        if (-Not (Test-Path "$HOME\.ssh\known_hosts"))
        { New-Item -ItemType File "$HOME\.ssh\known_hosts" | Out-Null
        }
        if ((Get-Content "$HOME\.ssh\known_hosts" -Raw) -notlike "*github.com*")
        {
            Add-Content -Path "$HOME\.ssh\known_hosts" -Value $githubKey
            Write-LogOK "GitHub known_hosts 등록 완료"
        }
    }
} catch
{
    Write-LogWarn "GitHub known_hosts 등록 중 오류: $_"
}

# GitHub SSH 연결 테스트
$sshTest = ssh -o BatchMode=yes -o ConnectTimeout=5 -T git@github.com 2>&1
if ($sshTest -match "successfully authenticated")
{
    Write-LogOK "GitHub SSH 인증 성공"
} else
{
    Write-LogWarn "GitHub SSH 인증 실패 → Infisical 키 또는 GitHub 등록 확인 필요"
}
# gh CLI GitHub 인증
$ghToken = Get-InfisicalSecret "personal_access_tokens_classic_srzst" "/"
if ($ghToken)
{
    $ghToken | gh auth login --with-token
    Write-LogOK "gh CLI 인증 완료"
} else
{
    Write-LogWarn "gh CLI 인증 실패 → Infisical 토큰 확인 필요"
}
if ($TARGET -eq 3)
{
    Write-Host ""
    Write-Log "========== 임시 설치 완료 =========="
    Write-Log "로그 파일 위치: $LOG_FILE"
    exit 0
}

# ============================================================
# ============================================================
# PART 2 - 기본 / 경량 공통
# ============================================================
# ============================================================
# ============================================================
# .dotfiles clone
# ============================================================
if (-Not (Test-Path $REPO))
{
    try
    {
        git clone "https://github.com/srzst/.dotfiles.git" $REPO 2>$null
        Write-LogOK ".dotfiles clone 완료"
    } catch
    {
        Write-LogErr ".dotfiles clone 실패: $_"
        exit 1
    }
} else
{
    Write-LogOK ".dotfiles 이미 존재 (스킵)"
    git -C $REPO pull 2>$null
}

# ============================================================
# .dotfolders clone
# ============================================================
if (-Not (Test-Path $FOLDERS))
{
    try
    {
        git clone "https://github.com/srzst/.dotfolders.git" $FOLDERS 2>&1 | Tee-Object -Append -FilePath $LOG_FILE
        Write-LogOK ".dotfolders clone 완료"
    } catch
    {
        Write-LogErr ".dotfolders clone 실패: $_"
    }
} else
{
    Write-LogOK ".dotfolders 이미 존재 (스킵)"
    git -C $FOLDERS pull 2>&1 | Tee-Object -Append -FilePath $LOG_FILE
}
# ============================================================
# 심볼릭 링크
# ============================================================
function New-Symlink
{
    param([string]$LinkPath, [string]$TargetPath)
    try
    {
        Remove-Item $LinkPath -Force -Recurse -ErrorAction SilentlyContinue
        New-Item -ItemType SymbolicLink -Force -Path $LinkPath -Target $TargetPath -ErrorAction Stop | Out-Null
        Write-LogOK "심볼릭 링크: $LinkPath → $TargetPath"
    } catch
    {
        # 심볼릭 링크 실패 시 .ps1 파일은 dot-source 폴백으로 동작 보장
        if ($LinkPath -like "*.ps1" -and $TargetPath -like "*.ps1")
        {
            $forwardPath = $TargetPath -replace '\\', '/'
            New-Item -ItemType Directory -Force -Path (Split-Path $LinkPath) | Out-Null
            Set-Content -Path $LinkPath -Value ". $forwardPath" -Encoding UTF8
            Write-LogOK "심볼릭 링크 실패 → dot-source 폴백: $LinkPath"
        } else
        {
            Write-LogErr "심볼릭 링크 실패: $LinkPath → $TargetPath : $_"
        }
    }
}

New-Symlink $PROFILE "$REPO\windows\Alias\PowerShell\profile.ps1"
New-Symlink "$HOME\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1" "$REPO\windows\Alias\PowerShell\profile.ps1"
New-Symlink "$HOME\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"        "$REPO\windows\Alias\PowerShell\profile.ps1"

$nvimTarget = "$HOME\AppData\Local\nvim"
if (Test-Path $nvimTarget)
{ Remove-Item $nvimTarget -Recurse -Force
}
New-Symlink $nvimTarget "$REPO\common\neovim"

$yaziTarget = "$env:APPDATA\yazi\config"
if (Test-Path $yaziTarget)
{ Remove-Item $yaziTarget -Recurse -Force
}
New-Item -ItemType Directory -Force -Path "$env:APPDATA\yazi" | Out-Null
New-Symlink $yaziTarget "$REPO\common\yazi"

# New-Symlink "$HOME\AppData\Roaming\Zed\settings.json"        "$REPO\common\zed\settings.json"
# New-Symlink "$HOME\AppData\Roaming\Zed\keymap.json"          "$REPO\common\zed\keymap.json"
New-Symlink "$HOME\AppData\Roaming\Zed"   "$REPO\common\zed"
New-Symlink "$env:APPDATA\Code\User\keybindings.json"        "$REPO\common\vscode\keybindings.json"
New-Symlink "$env:APPDATA\Code\User\settings.json"           "$REPO\common\vscode\settings.json"
New-Symlink "$env:APPDATA\Cursor\User\keybindings.json"      "$REPO\common\cursor\keybindings.json"
New-Symlink "$env:APPDATA\Cursor\User\settings.json"         "$REPO\common\cursor\settings.json"
New-Symlink "$env:APPDATA\tabby\config.yaml"                 "$FOLDERS\common\tabby\config.yaml"

New-Item -ItemType Directory -Force -Path "$HOME\.config\wezterm" | Out-Null
New-Symlink "$HOME\.config\wezterm\wezterm.lua"              "$FOLDERS\common\wezterm\wezterm.lua"

New-Symlink "$HOME\.gitattributes_global" "$REPO\.gitattributes"
git config --global core.attributesFile "$HOME\.gitattributes_global"
Write-LogOK "Git 글로벌 attributes 연결 완료"

# ============================================================
# Scoop 패키지 설치
# ============================================================
try
{
    scoop bucket add extras
    scoop bucket add nerd-fonts
    scoop bucket add versions
    scoop update
    foreach ($pkg in $scoopPkgs)
    {
        scoop install $pkg
    }
    $ahkExe = "$HOME\scoop\apps\autohotkey1.1\current\AutoHotkeyU64.exe"
    cmd /c "assoc .ahk=AutoHotkeyScript" 2>&1 | Out-Null
    cmd /c "ftype AutoHotkeyScript=`"$ahkExe`" `"%1`" %*" 2>&1 | Out-Null
    Write-LogOK ".ahk 파일 연결 등록 완료"
    winget install --id=BrechtSanders.WinLibs.POSIX.UCRT -e --accept-package-agreements --accept-source-agreements 2>&1 | Out-Null
    Write-LogOK "Scoop 패키지 설치 완료"
} catch
{
    Write-LogErr "Scoop 패키지 설치 중 오류: $_"
}

# ============================================================
# pipx / gita
# ============================================================
try
{
    pipx install gita | Tee-Object -Append -FilePath $LOG_FILE
    pipx ensurepath
    $env:PATH = "$HOME\.local\bin;" + $env:PATH
    gita add $REPO 2>$null
    Write-LogOK "pipx/gita 설치 및 .dotfiles 등록 완료"
} catch
{
    Write-LogErr "pipx/gita 설치 실패: $_"
}

# ============================================================
# GitHub Desktop 호환 - remote HTTPS 변경
# ============================================================
try
{
    git -C $REPO remote set-url origin "https://github.com/srzst/.dotfiles.git" 2>&1 | Tee-Object -Append -FilePath $LOG_FILE
    Write-LogOK ".dotfiles remote HTTPS 변경 완료"
} catch
{
    Write-LogErr ".dotfiles remote 변경 실패: $_"
}

if ($TARGET -eq 2)
{
    Write-Host ""
    Write-Log "========== 경량 설치 완료 =========="
    Write-Log "로그 파일 위치: $LOG_FILE"
    exit 0
}

# ============================================================
# ============================================================
# PART 3 - 기본
# ============================================================
# ============================================================

# ============================================================
# Chocolatey 설치
# ============================================================
if (-Not (Get-Command choco -ErrorAction SilentlyContinue))
{
    Write-Log "Chocolatey 설치 중..."
    try
    {
        Set-ExecutionPolicy Bypass -Scope Process -Force
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
        $chocoScript = "$env:TEMP\install_choco.ps1"
        (New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1') | Set-Content $chocoScript
        & $chocoScript
        Remove-Item $chocoScript -ErrorAction SilentlyContinue
        Write-LogOK "Chocolatey 설치 완료"
    } catch
    {
        Write-LogErr "Chocolatey 설치 실패: $_"
    }
} else
{
    Write-LogOK "Chocolatey 이미 설치됨 (스킵)"
}

# ============================================================
# Python UTF-8 모드
# ============================================================
if ([System.Environment]::GetEnvironmentVariable("PYTHONUTF8", "User") -ne "1")
{
    [System.Environment]::SetEnvironmentVariable("PYTHONUTF8", "1", "User")
    $env:PYTHONUTF8 = "1"
    Write-LogOK "PYTHONUTF8 등록 완료"
} else
{
    Write-LogOK "PYTHONUTF8 이미 설정됨 (스킵)"
}
# ============================================================
# Winget 패키지 설치
# ============================================================
$wingetPath = "$env:LOCALAPPDATA\microsoft\WindowsApps"
if ($env:PATH -notlike "*windowsapps*")
{
    $env:PATH += ";$wingetPath"
}
try
{
    gsudo winget settings --enable InstallerHashOverride 2>&1 | Out-Null
    Write-LogOK "InstallerHashOverride 활성화 완료"
} catch
{
    Write-LogWarn "InstallerHashOverride 활성화 실패 (무시하고 계속): $_"
}
try
{
    winget source update --accept-source-agreements 2>&1 | Out-Null
    winget upgrade --all --accept-package-agreements --accept-source-agreements 2>&1 | Tee-Object -Append -FilePath $LOG_FILE
    Write-LogOK "winget 업그레이드 완료"
} catch
{
    Write-LogWarn "winget 업그레이드 중 오류 (무시하고 계속): $_"
}

foreach ($app in $wingetApps)
{
    try
    {
        $result = winget install --id $app --exact `
            --accept-package-agreements --accept-source-agreements --scope user 2>&1
        Add-Content -Path $LOG_FILE -Value ($result | Out-String)
        if ($LASTEXITCODE -eq 0)
        { Write-LogOK "winget 설치 완료: $app"
        } elseif ($LASTEXITCODE -eq -1978335189)
        { Write-LogOK "winget 이미 설치됨 (스킵): $app"
        } else
        { Write-LogWarn "winget 설치 실패 (exit $LASTEXITCODE): $app"
        }
    } catch
    {
        Write-LogErr "winget 예외 발생: $app : $_"
    }
}
foreach ($app in $wingetAppsNoScope)
{
    try
    {
        $result = winget install -e --id $app `
            --accept-package-agreements --accept-source-agreements --ignore-security-hash 2>&1
        Add-Content -Path $LOG_FILE -Value ($result | Out-String)
        if ($LASTEXITCODE -eq 0)
        { Write-LogOK "winget 설치 완료: $app"
        } elseif ($LASTEXITCODE -eq -1978335189)
        { Write-LogOK "winget 이미 설치됨 (스킵): $app"
        } else
        { Write-LogWarn "winget 설치 실패 (exit $LASTEXITCODE): $app"
        }
    } catch
    {
        Write-LogErr "winget 예외 발생: $app : $_"
    }
}

# Raycast
# $RAYCASTeXE = "$folders\WINDOWS\rAYCAST\rAYCAST iNSTALLER.EXE"
# IF (gET-aPPXpACKAGE -nAME "*rAYCAST*" -eRRORaCTION sILENTLYcONTINUE)
# {
#     wRITE-lOGok "rAYCAST 이미 설치됨 (스킵)"
# } ELSEIF (tEST-pATH $RAYCASTeXE)
# {
#     sTART-pROCESS $RAYCASTeXE -wAIT
#     wRITE-lOGok "rAYCAST 설치 완료"
# } ELSE
# {
#     wRITE-lOGwARN "rAYCAST 설치 파일 없음 → $RAYCASTeXE 확인 또는 HTTPS://RAYCAST.COM/WINDOWS 수동 설치"
# }

# ============================================================
# pip / npm 패키지
# ============================================================
try
{
    python -m pip install $pipPkgs | Tee-Object -Append -FilePath $LOG_FILE
    Write-LogOK "pip 패키지 설치 완료"
} catch
{
    Write-LogErr "pip 패키지 설치 실패: $_"
}

$userPath  = [System.Environment]::GetEnvironmentVariable("PATH", "User")
$cleanPath = ($userPath -split ';' | Where-Object { $_.ToLower() -notlike "*\roaming\python\*" }) -join ';'
[System.Environment]::SetEnvironmentVariable("PATH", $cleanPath, "User")
$env:PATH  = [System.Environment]::GetEnvironmentVariable("PATH", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("PATH", "User")

try
{
    npm install -g electron | Tee-Object -Append -FilePath $LOG_FILE
    Write-LogOK "npm 패키지 설치 완료"
} catch
{
    Write-LogErr "npm 패키지 설치 실패: $_"
}

# ============================================================
# UpNote 설치
# ============================================================
$upNoteTarget = "C:\Program Files\UpNote\UpNote.exe"
if (Test-Path $upNoteTarget)
{
    Write-LogOK "UpNote 이미 설치됨 (스킵)"
} else
{
    try
    {
        $upNoteInstaller = "$env:TEMP\UpNoteSetup.exe"
        Invoke-WebRequest -Uri "https://download.getupnote.com/app/UpNote%20Setup.exe" -OutFile $upNoteInstaller -UseBasicParsing
        Start-Process -FilePath $upNoteInstaller -ArgumentList "/S" -Wait
        Write-LogOK "UpNote 설치 완료"
    } catch
    {
        Write-LogErr "UpNote 설치 실패: $_  → https://getupnote.com 수동 설치"
    } finally
    {
        Remove-Item $upNoteInstaller -ErrorAction SilentlyContinue
    }
}

# ============================================================
# Snipdo 설치
# ============================================================
$snipDoPackage = "JohannesTscholl.Pantherbar"
if (Get-AppxPackage -Name $snipDoPackage -ErrorAction SilentlyContinue)
{
    Write-LogOK "Snipdo 이미 설치됨 (스킵)"
} else
{
    try
    {
        $appInstallerUrl = "https://snipdo-app.com/wp-content/uploads/bins/SnipDo.appinstaller"
        $xmlContent = Invoke-RestMethod -Uri $appInstallerUrl -UseBasicParsing
        $msixUrl = ([xml]$xmlContent).AppInstaller.MainBundle.Uri
        if (-Not $msixUrl)
        { throw ".appinstaller에서 msixbundle URL 파싱 실패"
        }
        $snipDoBundle = "$env:TEMP\SnipDo.msixbundle"
        Invoke-WebRequest -Uri $msixUrl -OutFile $snipDoBundle -UseBasicParsing
        Add-AppxPackage -Path $snipDoBundle
        Write-LogOK "Snipdo 설치 완료"
    } catch
    {
        Write-LogErr "Snipdo 설치 실패: $_  → https://snipdo-app.com 수동 설치"
    } finally
    {
        Remove-Item "$env:TEMP\SnipDo.msixbundle" -ErrorAction SilentlyContinue
    }
}

# ============================================================
# WinSnap 설치 및 레지스트리 복원
# ============================================================
$winSnapInstaller = "$FOLDERS\windows\winsnap\v6.2.2_main\6.2.2-setup.exe"
$winSnapReg       = "$FOLDERS\windows\winsnap\v6.2.2_main\registry_backup.reg"
$winSnapTarget    = "C:\Program Files\WinSnap\WinSnap.exe"

if (Test-Path $winSnapTarget)
{
    Write-LogOK "WinSnap 이미 설치됨 (스킵)"
} elseif (Test-Path $winSnapInstaller)
{
    Start-Process -FilePath $winSnapInstaller -ArgumentList "/S" -Wait
    Start-Sleep -Seconds 2
    Write-LogOK "WinSnap 설치 완료"
} else
{
    Write-LogWarn "WinSnap 설치 파일 없음 (스킵): $winSnapInstaller"
}

if (Test-Path $winSnapReg)
{
    $regContent = Get-Content $winSnapReg -Raw
    $regContent = $regContent -replace "C:\\\\Users\\\\x\\\\", "C:\\\\Users\\\\${env:USERNAME}\\\\"
    $tempReg = "$env:TEMP\winsnap_temp.reg"
    Set-Content -Path $tempReg -Value $regContent -Encoding Unicode
    reg import $tempReg
    Remove-Item $tempReg -ErrorAction SilentlyContinue
    Write-LogOK "WinSnap 레지스트리 복원 완료"
} else
{
    Write-LogWarn "WinSnap 레지스트리 파일 없음 (스킵): $winSnapReg"
}

# ============================================================
# FastStone Capture 설치
# ============================================================
$fscInstaller = "$FOLDERS\windows\FastStone\FSCaptureSetup112.exe"
$fscTarget    = "C:\Program Files (x86)\FastStone Capture\FSCapture.exe"
if (Test-Path $fscTarget)
{
    Write-LogOK "FastStone Capture 이미 설치됨 (스킵)"
} elseif (Test-Path $fscInstaller)
{
    Start-Process -FilePath $fscInstaller -ArgumentList "/S" -Wait
    Write-LogOK "FastStone Capture 설치 완료"
} else
{
    Write-LogWarn "FastStone Capture 설치 파일 없음 (스킵): $fscInstaller"
}

# # ============================================================
# # 시작 프로그램 및 스케줄 작업 등록
# # ============================================================
# $startupScript = "$FOLDERS\windows\ps1\startup_register.ps1"
# if (Test-Path $startupScript)
# {
#     try
#     {
#         & $startupScript -MACHINE_TYPE $MACHINE_TYPE 2>&1 | Tee-Object -Append -FilePath $LOG_FILE
#         Write-LogOK "시작 프로그램 및 스케줄 작업 등록 완료"
#     } catch
#     {
#         Write-LogErr "startup_register.ps1 실행 실패: $_"
#     }
# } else
# {
#     Write-LogWarn "startup_register.ps1 없음 (스킵): $startupScript"
# }
# ============================================================
# 시작 프로그램 및 스케줄 작업 등록
# ============================================================
$startupScript = "$FOLDERS\windows\ps1\startup_register.ps1"
if (Test-Path $startupScript)
{
    try
    {
        & $startupScript -MACHINE_TYPE $MACHINE_TYPE 2>&1 | Tee-Object -Append -FilePath $LOG_FILE
        Write-LogOK "시작 프로그램 및 스케줄 작업 등록 완료"

        Get-ScheduledTask -TaskPath "\" | ForEach-Object { $task = $_; $task.Settings.DisallowStartIfOnBatteries = $false; $task.Settings.StopIfGoingOnBatteries = $false; Set-ScheduledTask -InputObject $task }
        Write-LogOK "스케줄 작업 전원 제한 옵션 일괄 해제 완료"
    } catch
    {
        Write-LogErr "startup_register.ps1 실행 실패: $_"
    }
} else
{
    Write-LogWarn "startup_register.ps1 없음 (스킵): $startupScript"
}

# ============================================================
# 레지스트리 설정
# ============================================================
Set-ItemProperty -Path "HKCU:\Software\Microsoft\InputMethod\Settings\KOR" -Name "EnableCompatibilityMode" -Value 1 -Type DWord
Write-LogOK "Microsoft IME 이전 버전 호환 모드 설정 완료"

# ============================================================
# 마우스 커서 설치
# ============================================================
$cursorZip    = "$FOLDERS\windows\etc\windows_11_cursors_concept_v2_by_jepricreations_densjkc.zip"
$cursorExtDir = "$env:TEMP\cursors_install"
$cursorInf    = "$cursorExtDir\light\cursor\Install.inf"
if (Test-Path $cursorZip)
{
    try
    {
        Expand-Archive -Path $cursorZip -DestinationPath $cursorExtDir -Force
        rundll32 setupapi.dll,InstallHinfSection DefaultInstall 128 $cursorInf
        $CursorReload = Add-Type -MemberDefinition @"
            [DllImport("user32.dll")]
            public static extern bool SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
"@ -Name "CursorReload" -Namespace "Win32" -PassThru
        $CursorReload::SystemParametersInfo(0x0057, 0, $null, 3)
        Write-LogOK "마우스 커서 설치 완료"
    } catch
    {
        Write-LogErr "마우스 커서 설치 실패: $_"
    } finally
    {
        Remove-Item $cursorExtDir -Recurse -ErrorAction SilentlyContinue
    }
} else
{
    Write-LogWarn "커서 파일 없음 (스킵): $cursorZip"
}

# ============================================================
# 앱 설정 복원
# ============================================================

# FastStone Capture
$fscSrc = "$FOLDERS\windows\FastStone\FSC"
$fscDst = "$env:APPDATA\FastStone\FSC"
if (Test-Path $fscSrc)
{
    Remove-Item $fscDst -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path (Split-Path $fscDst) | Out-Null
    New-Item -ItemType SymbolicLink -Path $fscDst -Target $fscSrc | Out-Null
    Write-LogOK "FastStone 설정 연결 완료"
} else
{
    Write-LogWarn "FastStone 설정 파일 없음 (스킵): $fscSrc"
}

# Raycast
$raycastSrc = "$FOLDERS\windows\Raycast"
$raycastDst = "$env:LOCALAPPDATA\Raycast"
@("settings.db", "settings_v2.db") | ForEach-Object {
    $src = "$raycastSrc\$_"
    if (-Not (Test-Path $src))
    { Write-LogWarn "Raycast 설정 파일 없음 (스킵): $src"; return
    }
    if (-Not (Test-Path $raycastDst))
    { Write-LogWarn "Raycast 미설치 — 설정 복원 건너뜀 (설치 후 재실행 필요)"; return
    }
    Copy-Item $src $raycastDst -Force
    Write-LogOK "Raycast 설정 복원 완료: $_"
}

# Mountain Duck
$mdSrc = "$FOLDERS\windows\MountainDuck"
$mdDst = "$env:APPDATA\Cyberduck"
if (Test-Path $mdSrc)
{
    New-Item -ItemType Directory -Force -Path $mdDst | Out-Null
    Copy-Item "$mdSrc\*.mountainducklicense" $mdDst -Force
    Copy-Item "$mdSrc\Mountain Duck.user.config" $mdDst -Force
    if (Test-Path "$mdSrc\Bookmarks")
    {
        Remove-Item "$mdDst\Bookmarks" -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force -Path "$mdDst\Bookmarks" | Out-Null
        Copy-Item "$mdSrc\Bookmarks\*" "$mdDst\Bookmarks\" -Recurse -Force
    }
    Write-LogOK "Mountain Duck 설정 복원 완료"
} else
{
    Write-LogWarn "Mountain Duck 설정 파일 없음 (스킵): $mdSrc"
}

# Windows Terminal
$wtSrc = "$FOLDERS\windows\terminal\settings.json"
$wtDst = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
if (Test-Path $wtSrc)
{
    Remove-Item $wtDst -Force -ErrorAction SilentlyContinue
    New-Item -ItemType SymbolicLink -Path $wtDst -Target $wtSrc | Out-Null
    Write-LogOK "Windows Terminal 설정 연결 완료"
} else
{
    Write-LogWarn "Windows Terminal 설정 파일 없음 (스킵): $wtSrc"
}

# Tabby
$tabbySrc = "$FOLDERS\windows\Tabby\config.yaml"
$tabbyDst = "$env:APPDATA\tabby\config.yaml"
if (Test-Path $tabbySrc)
{
    Remove-Item $tabbyDst -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path (Split-Path $tabbyDst) | Out-Null
    New-Item -ItemType SymbolicLink -Path $tabbyDst -Target $tabbySrc | Out-Null
    Write-LogOK "Tabby 설정 연결 완료"
} else
{
    Write-LogWarn "Tabby 설정 파일 없음 (스킵): $tabbySrc"
}

# Snipdo
$snipSrc = "$FOLDERS\windows\snipdo"
$snipDst = "$env:LOCALAPPDATA\Packages\JohannesTscholl.Pantherbar_3hp4skfxf5x2g\LocalState"
if (-Not (Test-Path $snipSrc))
{
    Write-LogWarn "Snipdo 설정 파일 없음 (스킵): $snipSrc"
} elseif (-Not (Test-Path $snipDst))
{
    Write-LogWarn "Snipdo 미설치 — 설정 복원 건너뜀 (설치 후 재실행 필요)"
} else
{
    Copy-Item "$snipSrc\*" $snipDst -Force -Recurse -Exclude "*.appinstaller"
    Write-LogOK "Snipdo 설정 복원 완료"
}

# VSCodium
$vscodiumCommon = "$FOLDERS\common\vscodium"
$vscodiumWin = "$FOLDERS\windows\vscodium\project-manager"
$vscodiumUser = "$env:APPDATA\VSCodium\User"

if (Test-Path $vscodiumCommon)
{
    # Windows 전용 디렉토리 생성
    New-Item -ItemType Directory -Force -Path $vscodiumWin | Out-Null
    
    # VSCodium User 디렉토리 Junction 생성
    if (Test-Path $vscodiumUser)
    {
        $Item = Get-Item $vscodiumUser -Force
        if ($Item.LinkType -eq "Junction" -or $Item.LinkType -eq "SymbolicLink")
        {
            Remove-Item $vscodiumUser -Force
        } else
        {
            Move-Item $vscodiumUser "$vscodiumUser.bak.$(Get-Date -Format yyyyMMddHHmmss)"
        }
    }
    New-Item -ItemType Junction -Path $vscodiumUser -Target $vscodiumCommon | Out-Null
    
    # globalStorage 디렉토리 생성
    New-Item -ItemType Directory -Force -Path "$vscodiumCommon\globalStorage" | Out-Null
    
    # Project Manager 심볼릭 링크
    $PMLink = "$vscodiumCommon\globalStorage\alefragnani.project-manager"
    if (Test-Path $PMLink)
    {
        Remove-Item $PMLink -Force -Recurse
    }
    try
    {
        New-Item -ItemType SymbolicLink -Path $PMLink -Target $vscodiumWin -ErrorAction Stop | Out-Null
        Write-LogOK "VSCodium 설정 연결 완료"
    } catch
    {
        Write-LogErr "VSCodium Project Manager 심볼릭 링크 생성 실패 (관리자 권한 필요): $_"
    }
} else
{
    Write-LogWarn "VSCodium 설정 파일 없음 (스킵): $vscodiumCommon"
}
# ============================================================
# 안내 메시지
# ============================================================
Write-Host ""
Write-Log "INFO GitBash .bashrc 는 GitBash 터미널에서 아래 명령 실행:"
Write-Host "    REPO=""/c/Users/$env:USERNAME/.dotfiles"""
Write-Host "    rm ~/.bashrc"
Write-Host "    ln -sf ""`$REPO/windows/Alias/GitBash/.bashrc"" ~/.bashrc"
Write-Host ""
Write-Log "INFO 수동 설치 필요 항목:"
Write-Host "    Jump Desktop      - https://jumpdesktop.com/download.html"
Write-Host "    PhotoScape X Pro  - MS Store"
Write-Host "    Canary mail app   - MS Store"
Write-Host "    Blip              - https://blip.net/download/windows"
Write-Host "    NAVER Whale       - https://whale.naver.com/ko/download"
Write-Host "    Unicorn Pro       - https://getunicorn.app/ko/product/unicorn-pro/windows"
Write-Host "    YubiKey Authenticator - https://www.yubico.com/products/yubico-authenticator/#h-download-yubico-authenticator `winget install -e --id Yubico.Authenticator` 설치 명령(검증필요)
Write-Host "    Capacities        - https://capacities.io/download"
Write-Host ""
# Write-Log "INFO Raycast 튜토리얼 완료 후 아래 명령 실행:"
# Write-Host "    Stop-Process -Name 'Raycast' -Force -ErrorAction SilentlyContinue"
# Write-Host "    Copy-Item `"$FOLDERS\windows\Raycast\settings.db`" `"$env:LOCALAPPDATA\Raycast\`" -Force"
# Write-Host "    Copy-Item `"$FOLDERS\windows\Raycast\settings_v2.db`" `"$env:LOCALAPPDATA\Raycast\`" -Force"
# ============================================================
# 최종 요약
# ============================================================
Write-Host ""
Write-Log "========== 설치 중 WARN/ERR 발생 항목 요약 =========="
if ($FAILED_ITEMS.Count -eq 0)
{
    Write-LogOK "모든 항목 정상 완료 (WARN/ERR 없음)"
} else
{
    foreach ($item in $FAILED_ITEMS)
    {
        Write-Host "  $item"
        Add-Content -Path $LOG_FILE -Value "  $item"
    }
    Write-Host ""
    Write-Log "위 항목들을 확인 후 수동 처리 또는 스크립트 재실행하세요."
}

Write-Host ""
Write-Log "========== 기본 설치 완료 [$MACHINE_TYPE / TARGET=$TARGET] =========="
Write-Log "로그 파일 위치: $LOG_FILE"
Write-Host "INFO 재시작 후 모든 설정이 적용됩니다."
