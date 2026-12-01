#!/bin/bash
exec < /dev/tty

# ============================================================
# CONFIG
# ============================================================
MODE=2    # 1: install  2: bootstrap

echo ""
echo "============================================================"
echo " 설치 유형을 선택하세요"
echo "============================================================"
echo " 1) 기본  — 전체 앱/패키지 설치 + 설정 완전 적용"
echo " 2) 경량  — 핵심 패키지만 설치 (GUI 앱 제외)"
echo " 3) 임시  — 시크릿/토큰 설정만 (패키지 설치 없음)"
echo " 4) 복구  — SSH 키 · 자격증명 · 환경변수 초기화"
echo "------------------------------------------------------------"
read -rp " 선택 (1-4): " TARGET
case $TARGET in
    1|2|3|4) ;;
    *) echo "오류: 올바른 번호를 선택하세요."; exit 1 ;;
esac
echo "OK TARGET=$TARGET 선택 완료"

BOOTSTRAP_TOKEN_URL="https://dl.srz.st/t.enc"
INFISICAL_PROJECT_ID="bc893247-af3f-4118-a8ec-bcb429338acb"
INFISICAL_ENV="dev"
REPO="$HOME/.dotfiles"
FOLDERS="$HOME/.dotfolders"
MACHINE_TYPE="main"

# ============================================================
# 앱 목록 CONFIG
# ============================================================
# 경량(2) + 기본(1) 공통 Formulae
apps_common=(
    git
    python
    node
    wget
    pipx
    neovim
    lazygit
    yazi
    fd
    ripgrep
    fzf
    zoxide
)

# 기본(1)에만 추가되는 Formulae
apps_extra=(
    python-tk
    ffmpeg-full
    yt-dlp
    pngpaste
    terminal-notifier
    rclone
    eza
    font-d2coding-nerd-font
    font-d2coding
    sevenzip
    jq
    poppler
    imagemagick
    gh
    zsh-syntax-highlighting
)

# 경량(2) + 기본(1) 공통 Casks
casks_common=(
    visual-studio-code
    zed
    font-hack-nerd-font
    font-symbols-only-nerd-font
    yubico-authenticator
)

# 기본(1)에만 추가되는 Casks
casks_extra=(
    # 브라우저
    google-chrome
    brave-browser
    vivaldi
    # microsoft-edge   # 미사용
    # min              # 미사용

    # 에디터 / 개발
    # cursor
    # vscodium
    claude-code
    github
    # 터미널
    warp
    # wezterm          # 미사용 (warp 사용 중)
    ghostty

    # 자동화 / 런처
    hammerspoon
    karabiner-elements
    bettertouchtool
    keyboard-maestro
    raycast
    popclip
    # alt-tab

    # 노트 / 문서
    obsidian
    typora
    capacities
    readdle-spark
    craft
    upnote

    # 파일 / 클라우드
    # keka
    mountain-duck
    onedrive
    daisydisk

    # 유틸리티
    shottr
    cleanshot
    dockdoor
    bitwarden
    tailscale
    telegram-desktop
    # localsend
    iina
    figma
    # spotify
    kakaotalk
    blip
    adguard
    jump-desktop
    neovide
    virtualbuddy
    # hiddenbar        # 미사용

    # 폰트
    font-d2coding-nerd-font
    font-d2coding
)

# 기본(1)에만 설치되는 pip 패키지
pip_pkgs=(
    boto3
    pillow
    pync
    pyobjc
    requests
    pyperclip
    plyer
    PyQt5
    b2sdk
    cloudinary
    pynput
    pygments
    dropbox
    pandas
    gspread
    google-api-python-client
    google-auth-oauthlib
    numpy
    cairosvg
    pyimgur
    invoke
    paramiko
    Markdown
    tkinterdnd2-universal
    # mistune        # 미설치
    # watchdog       # 미설치
    # tabulate       # 미설치
    # oauth2client   # deprecated → google-auth 계열로 대체됨
)
# ============================================================

# ============================================================
# Homebrew 선행 설치 (bootstrap 시 필수)
# ============================================================
if ! command -v brew &>/dev/null; then
  echo "Homebrew 설치 중..."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  if [[ $(uname -m) == 'arm64' ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  fi
  echo "OK Homebrew 설치 완료"
else
  echo "OK Homebrew 이미 설치됨 (스킵)"
  if [[ $(uname -m) == 'arm64' ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  fi
fi

# ============================================================
# Infisical CLI 설치
# ============================================================
if ! command -v infisical &>/dev/null; then
  echo "Infisical CLI 설치 중..."
  brew install infisical/get-cli/infisical
  echo "OK Infisical CLI 설치 완료"
else
  echo "OK Infisical CLI 이미 설치됨 (스킵)"
fi

# ============================================================
# 토큰 취득
# ============================================================
if [ "$MODE" -eq 2 ]; then
  echo "t.enc 복호화로 Infisical 토큰 취득 중..."
  curl -sL "$BOOTSTRAP_TOKEN_URL" -o /tmp/t.enc
  read -s -p "복호화 암호: " DECODE_PASS; echo
  INFISICAL_TOKEN=$(openssl enc -aes-256-cbc -pbkdf2 -d -in /tmp/t.enc -pass pass:"$DECODE_PASS" 2>/dev/null | tr -d '\n\r')
  rm -f /tmp/t.enc
  if [ -z "$INFISICAL_TOKEN" ]; then
    echo "ERR 토큰 복호화 실패"
    exit 1
  fi
  echo "export INFISICAL_TOKEN=\"$INFISICAL_TOKEN\"" > ~/.zshrc_secrets
  chmod 600 ~/.zshrc_secrets
  echo "OK 토큰 취득 완료"
else
  if [ ! -f ~/.zshrc_secrets ]; then
    read -rp "Infisical 서비스 토큰: " INFISICAL_INPUT_TOKEN
    echo "export INFISICAL_TOKEN=\"$INFISICAL_INPUT_TOKEN\"" > ~/.zshrc_secrets
    chmod 600 ~/.zshrc_secrets
    echo "OK ~/.zshrc_secrets 생성 완료"
  fi
  source ~/.zshrc_secrets
  echo "OK Infisical 토큰 로드 완료"
fi
export INFISICAL_TOKEN

# ============================================================
# fetch_secret 함수
# ============================================================
fetch_secret() {
  local key="$1"
  local path="${2:-/}"
  INFISICAL_TOKEN="$INFISICAL_TOKEN" infisical secrets get "$key" \
    --projectId="$INFISICAL_PROJECT_ID" \
    --env="$INFISICAL_ENV" \
    --path="$path" \
    --plain --silent 2>/dev/null | tr -d '\n'
}

# ============================================================
# Git 설정
# ============================================================
git config --global user.email "x@srzst.com"
git config --global user.name "x"
echo "OK Git 설정 완료"
# ============================================================
# 파일 시크릿 복원 (TARGET != 3, 4)
# ============================================================
if [ "$TARGET" -ne 3 ] && [ "$TARGET" -ne 4 ]; then
    echo ""
    echo "파일 시크릿 복원 중..."

    # key:infisical_path:dest:perm 형식의 배열
    file_secrets=(
        "github_private_ssh_os_srzst:/github:$HOME/.ssh/id_ed25519:600"
        "config:/aws:$HOME/.aws/config:644"
        "credentials:/aws:$HOME/.aws/credentials:600"
        "backblazeapi:/backblaze:$HOME/.backblaze/backblazeapi:600"
        "git_credentials:/github:$HOME/.git-credentials:600"
        "main_ssh_private_key:/:$HOME/.ssh/main_ssh_key:600"
        "main_ssh_public_key:/:$HOME/.ssh/main_ssh_key.pub:644"
    )

    for entry in "${file_secrets[@]}"; do
        IFS=':' read -r key secret_path dest perm <<< "$entry"
        val=$(fetch_secret "$key" "$secret_path")
        if [ -n "$val" ]; then
            mkdir -p "$(dirname "$dest")"
            echo "$val" > "$dest"
            chmod "$perm" "$dest"
            echo "OK 파일 저장: $dest"
        else
            echo "WARN 파일 저장 실패 (값 없음): $key"
        fi
    done
    echo "OK 파일 시크릿 복원 완료"
fi
# ============================================================
# Keychain 시크릿 주입 (TARGET != 3, 4)
# ============================================================
if [ "$TARGET" -ne 3 ] && [ "$TARGET" -ne 4 ]; then
  echo ""
  echo "Keychain 시크릿 주입 중..."
  declare -A keychain_secrets=(
    ["tailscale_authkey"]="/"
    ["gistup_md_manual_srzst"]="/github"
    ["token_gist_sndzin"]="/github"
    ["token_gist_srzst"]="/github"
  )
  for key in "${!keychain_secrets[@]}"; do
    path="${keychain_secrets[$key]}"
    val=$(fetch_secret "$key" "$path")
    if [ -n "$val" ]; then
      security add-generic-password -a "$USER" -s "$key" -w "$val" -U 2>/dev/null
      echo "OK Keychain 저장: $key"
    else
      echo "WARN Keychain 저장 실패 (값 없음): $key"
    fi
  done
  echo "OK Keychain 주입 완료"
fi

# TARGET=4: 복구 후 종료
if [ "$TARGET" -eq 4 ]; then
  echo ""
  echo "========== 복구 시작 =========="

  # 시크릿 파일 삭제
  files_to_remove=(
      "$HOME/.zshrc_secrets"
      "$HOME/.ssh/id_ed25519"
      "$HOME/.ssh/main_ssh_key"
      "$HOME/.ssh/main_ssh_key.pub"
      "$HOME/.aws/config"
      "$HOME/.aws/credentials"
      "$HOME/.backblaze/backblazeapi"
      "$HOME/.git-credentials"
      "$HOME/.config/rclone/rclone.conf"
  )
  for f in "${files_to_remove[@]}"; do
      if [ -f "$f" ]; then
          rm -f "$f"
          echo "OK 파일 삭제: $f"
      else
          echo "SKIP 파일 없음: $f"
      fi
  done

  # Keychain 시크릿 삭제
  keychain_keys=(
      "tailscale_authkey"
      "gistup_md_manual_srzst"
      "token_gist_sndzin"
      "token_gist_srzst"
  )
  for key in "${keychain_keys[@]}"; do
      security delete-generic-password -a "$USER" -s "$key" 2>/dev/null \
          && echo "OK Keychain 삭제: $key" \
          || echo "SKIP Keychain 없음: $key"
  done

  # SSH config에서 main_ssh_key / github.com 블록 제거
  if [ -f "$HOME/.ssh/config" ]; then
      sed -i '' '/# Master Infrastructure Management Key/,/StrictHostKeyChecking no/d' "$HOME/.ssh/config" 2>/dev/null
      sed -i '' '/Host github\.com/,/IdentityFile.*id_ed25519/d' "$HOME/.ssh/config" 2>/dev/null
      echo "OK SSH config 정리 완료"
  fi

  # known_hosts에서 github.com 제거
  if [ -f "$HOME/.ssh/known_hosts" ]; then
      sed -i '' '/github\.com/d' "$HOME/.ssh/known_hosts"
      echo "OK known_hosts github.com 제거 완료"
  fi

  # Git 글로벌 설정 제거
  git config --global --unset credential.helper 2>/dev/null
  git config --global --unset core.excludesfile 2>/dev/null
  echo "OK Git credential.helper, core.excludesfile 제거"

  # .gitignore_global에서 *_secrets* 항목 제거
  if [ -f "$HOME/.gitignore_global" ]; then
      grep -v '\*_secrets\*' "$HOME/.gitignore_global" > /tmp/gitignore_tmp && mv /tmp/gitignore_tmp "$HOME/.gitignore_global"
      echo "OK .gitignore_global *_secrets* 항목 제거"
  fi

  echo ""
  echo "OK 복구 완료 (TARGET=4)"
  exit 0
fi
# TARGET=3: 임시 - 토큰/시크릿 설정 후 종료
if [ "$TARGET" -eq 3 ]; then
  echo ""
  echo "OK 임시 설치 완료 (TARGET=3)"
  exit 0
fi

# ============================================================
# SSH config 설정
# ============================================================
mkdir -p ~/.ssh
chmod 700 ~/.ssh

# GitHub 설정
if ! grep -q "Host github.com" ~/.ssh/config 2>/dev/null; then
  cat >> ~/.ssh/config << 'EOF'
Host github.com
  IdentityFile ~/.ssh/id_ed25519
  User git
EOF
  echo "OK SSH config GitHub 설정 완료"
else
  # macOS sed 호환성 유지
  sed -i '' '/Host github.com/,/IdentityFile/s|IdentityFile.*|IdentityFile ~/.ssh/id_ed25519|' ~/.ssh/config
  echo "OK SSH config GitHub 업데이트 완료"
fi

# 전역(Main) 키 설정
if ! grep -q "main_ssh_key" ~/.ssh/config 2>/dev/null; then
  echo -e "\nHost *\n  IdentityFile ~/.ssh/main_ssh_key\n  StrictHostKeyChecking no" >> ~/.ssh/config
  echo "OK SSH main_ssh_key config 추가 완료"
fi
chmod 600 ~/.ssh/config
# ============================================================
# GitHub SSH 연결 테스트
# ============================================================
echo ""
echo "GitHub SSH 연결 테스트 중..."
ssh-keyscan -T 5 github.com >> ~/.ssh/known_hosts 2>/dev/null
ssh -T git@github.com 2>&1 | grep -q "successfully authenticated" \
  && echo "OK GitHub SSH 인증 성공" \
  || echo "WARN GitHub SSH 인증 실패 - Infisical 키 또는 GitHub 등록 확인 필요"

# ============================================================
# 글로벌 gitignore 설정
# ============================================================
git config --global core.excludesfile ~/.gitignore_global
grep -qxF '*_secrets*' ~/.gitignore_global 2>/dev/null || echo '*_secrets*' >> ~/.gitignore_global
grep -qxF '.pwsh_secrets*' ~/.gitignore_global 2>/dev/null || echo '.pwsh_secrets*' >> ~/.gitignore_global
echo "OK 글로벌 gitignore 설정 완료"

# ============================================================
# .dotfiles clone
# ============================================================
echo ""
echo ".dotfiles clone 중..."
if [ ! -d "$REPO" ]; then
  git clone "git@github.com:srzst/.dotfiles" "$REPO" 2>/dev/null || \
  git clone "https://github.com/srzst/.dotfiles" "$REPO"
  echo "OK .dotfiles clone 완료"
else
  git -C "$REPO" pull
  echo "OK .dotfiles 이미 존재 (pull 완료)"
fi

# ============================================================
# 글로벌 gitattributes 설정
# ============================================================
ln -sf "$REPO/.gitattributes" ~/.gitattributes_global
git config --global core.attributesFile ~/.gitattributes_global
echo "OK Git 글로벌 attributes 연결 완료"

# ============================================================
# .dotfolders clone
# ============================================================
echo ""
echo ".dotfolders clone 중..."
if [ ! -d "$FOLDERS" ]; then
  git clone "git@github.com:srzst/.dotfolders" "$FOLDERS" 2>/dev/null
  echo "OK .dotfolders clone 완료"
else
  echo "OK .dotfolders 이미 존재 (스킵)"
fi

# ============================================================
# Private 저장소 clone (기본만)
# ============================================================
if [ "$TARGET" -eq 1 ]; then
  echo ""
  echo "Private 저장소 clone 중..."
  repos=(
    "git@github.com:srzst/.myConfig"
    "git@github.com:srzst/xwin"
    "git@github.com:srzst/script"
    "git@github.com:srzst/scriptos"
  )
  for repo in "${repos[@]}"; do
    repo_name=$(basename "$repo")
    if [ ! -d "$HOME/$repo_name" ]; then
      git clone "$repo" "$HOME/$repo_name" 2>/dev/null
      echo "OK $repo_name clone 완료"
    else
      echo "OK $repo_name 이미 존재 (스킵)"
    fi
  done
fi

# ============================================================
# 심볼릭 링크 - .dotfiles (공통)
# ============================================================
echo ""
echo "심볼릭 링크 설정 중..."
rm -f ~/.zshrc
ln -sf "$REPO/mac/Alias/.zshrc" ~/.zshrc
echo "OK .zshrc 연결 완료"
rm -f ~/.vimrc
ln -sf "$REPO/common/Vim/.vimrc" ~/.vimrc
echo "OK .vimrc 연결 완료"
rm -rf ~/.config/nvim
mkdir -p ~/.config
ln -sf "$REPO/common/neovim" ~/.config/nvim
echo "OK Neovim 연결 완료"
rm -rf ~/.config/yazi
ln -sf "$REPO/common/yazi" ~/.config/yazi
echo "OK Yazi 설정 연결 완료"
mkdir -p ~/.config/zed
ln -sf "$REPO/common/zed/settings.json" ~/.config/zed/settings.json
echo "OK Zed 설정 연결 완료"
mkdir -p "$HOME/Library/Application Support/Code/User"
rm -f "$HOME/Library/Application Support/Code/User/keybindings.json"
ln -sf "$REPO/common/vscode/keybindings.json" "$HOME/Library/Application Support/Code/User/keybindings.json"
echo "OK VSCode keybindings 연결 완료"
rm -f "$HOME/Library/Application Support/Code/User/settings.json"
ln -sf "$REPO/common/vscode/settings.json" "$HOME/Library/Application Support/Code/User/settings.json"
echo "OK VSCode settings 연결 완료"
mkdir -p "$HOME/Library/Application Support/Cursor/User"
rm -f "$HOME/Library/Application Support/Cursor/User/keybindings.json"
ln -sf "$REPO/common/cursor/keybindings.json" "$HOME/Library/Application Support/Cursor/User/keybindings.json"
echo "OK Cursor keybindings 연결 완료"
rm -f "$HOME/Library/Application Support/Cursor/User/settings.json"
ln -sf "$REPO/common/cursor/settings.json" "$HOME/Library/Application Support/Cursor/User/settings.json"
echo "OK Cursor settings 연결 완료"
# VSCodium 설정 연결
vscodium_user="$HOME/Library/Application Support/VSCodium/User"
if [ -L "$vscodium_user" ]; then
  rm "$vscodium_user"
elif [ -e "$vscodium_user" ]; then
  mv "$vscodium_user" "$vscodium_user.bak.$(date +%Y%m%d%H%M%S)"
fi
ln -s "$FOLDERS/common/vscodium" "$vscodium_user"
mkdir -p "$FOLDERS/common/vscodium/globalStorage"
mkdir -p "$FOLDERS/mac/vscodium/project-manager"
pmlink="$FOLDERS/common/vscodium/globalStorage/alefragnani.project-manager"
[ -L "$pmlink" ] && rm "$pmlink"
[ -d "$pmlink" ] && rm -rf "$pmlink"
ln -s "$FOLDERS/mac/vscodium/project-manager" "$pmlink"
echo "OK VSCodium 설정 연결 완료"
# ============================================================
# 심볼릭 링크 - .dotfolders/mac (기본/경량)
# ============================================================
if [ "$TARGET" -le 2 ]; then
  rm -rf ~/.hammerspoon
  ln -sf "$FOLDERS/mac/.hammerspoon" ~/.hammerspoon
  echo "OK Hammerspoon 연결 완료"
  mkdir -p ~/.config/karabiner
  rm -f ~/.config/karabiner/karabiner.json
  ln -sf "$FOLDERS/mac/karabiner/karabiner.json" ~/.config/karabiner/karabiner.json
  echo "OK Karabiner 연결 완료"
  mkdir -p ~/.config/raycast
  rm -f ~/.config/raycast/config.json
  ln -sf "$FOLDERS/mac/raycast/config.json" ~/.config/raycast/config.json
  rm -rf ~/.config/raycast/extensions
  ln -sf "$FOLDERS/mac/raycast/extensions" ~/.config/raycast/extensions
  echo "OK Raycast 연결 완료"
  mkdir -p "$HOME/Library/Application Support/tabby"
  rm -f "$HOME/Library/Application Support/tabby/config.yaml"
  ln -sf "$FOLDERS/common/tabby/config.yaml" "$HOME/Library/Application Support/tabby/config.yaml"
  echo "OK Tabby 연결 완료"
  rm -f ~/.wezterm.lua
  ln -sf "$FOLDERS/common/wezterm/wezterm.lua" ~/.wezterm.lua
  echo "OK WezTerm 연결 완료"
  # Ghostty 설정 연결 (macOS 전용 경로)
  mkdir -p "$HOME/Library/Application Support/com.mitchellh.ghostty"
  rm -f "$HOME/Library/Application Support/com.mitchellh.ghostty/config.ghostty"
  ln -sf "$REPO/common/ghostty/config.ghostty" "$HOME/Library/Application Support/com.mitchellh.ghostty/config.ghostty"
  echo "OK Ghostty 설정 연결 완료"
fi

# ============================================================
# secrets 로드 구문 추가
# ============================================================
if ! grep -q 'zshrc_secrets' "$REPO/mac/Alias/.zshrc" 2>/dev/null; then
  echo '[[ -f ~/.zshrc_secrets ]] && source ~/.zshrc_secrets' >> "$REPO/mac/Alias/.zshrc"
  echo "OK .zshrc에 secrets 로드 구문 추가 완료"
fi

if [[ $(uname -m) == 'arm64' ]]; then
  if ! grep -q 'brew shellenv' "$REPO/mac/Alias/.zshrc" 2>/dev/null; then
    echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> "$REPO/mac/Alias/.zshrc"
  fi
fi

# ============================================================
# Homebrew 패키지 설치
# ============================================================
echo ""
echo "Homebrew 앱 설치 중 (TARGET=$TARGET)..."
export HOMEBREW_NO_AUTO_UPDATE=1

if [ "$TARGET" -eq 1 ]; then
    apps=("${apps_common[@]}" "${apps_extra[@]}")
    casks=("${casks_common[@]}" "${casks_extra[@]}")
elif [ "$TARGET" -eq 2 ]; then
    apps=("${apps_common[@]}")
    casks=("${casks_common[@]}")
elif [ "$TARGET" -eq 3 ]; then
    apps=(git python wget neovim)
    casks=()
fi

# Formulae 설치 루프
for app in "${apps[@]}"; do
    if brew list --formula "$app" &>/dev/null; then
        echo "OK $app 이미 설치됨 (스킵)"
    else
        brew install "$app" || echo "WARN $app 설치 실패"
    fi
done

# Casks 설치 루프
for cask in "${casks[@]}"; do
    if brew list --cask "$cask" &>/dev/null; then
        echo "OK $cask 이미 설치됨 (스킵)"
    else
        brew install --cask "$cask" || echo "WARN $cask 설치 실패"
    fi
done

echo "OK Homebrew 앱 설치 완료"
# ============================================================
# pipx / gita 설치 (기본/경량)
# ============================================================
if [ "$TARGET" -le 2 ]; then
  pipx ensurepath
  export PATH="$HOME/.local/bin:$PATH"
  pipx install gita
  echo "OK pipx/gita 설치 완료"
fi

# ============================================================
# pip 패키지 설치 (기본만)
# ============================================================
if [ "$TARGET" -eq 1 ]; then
  echo ""
  echo "pip 패키지 설치 중..."
  pip3 install "${pip_pkgs[@]}"
  echo "OK pip 패키지 설치 완료"

  npm install -g electron
  echo "OK npm 패키지 설치 완료"
fi

# ============================================================
# gita 등록 (기본/경량)
# ============================================================
if [ "$TARGET" -le 2 ]; then
  gita add "$REPO" 2>/dev/null
  echo "OK gita .dotfiles 등록 완료"
fi

# ============================================================
# LaunchAgents / KeyBindings 설정 (기본만)
# ============================================================
if [ "$TARGET" -eq 1 ]; then
  echo ""
  echo "LaunchAgents 설정 중..."
  LAUNCH_AGENTS_SRC="$FOLDERS/mac/LaunchAgents"
  LAUNCH_AGENTS_DST="$HOME/Library/LaunchAgents"
  mkdir -p "$LAUNCH_AGENTS_DST"
  if [ -d "$LAUNCH_AGENTS_SRC" ]; then
    for plist in "$LAUNCH_AGENTS_SRC"/*.plist; do
      cp "$plist" "$LAUNCH_AGENTS_DST/"
      launchctl load "$LAUNCH_AGENTS_DST/$(basename $plist)" 2>/dev/null
      echo "OK $(basename $plist) 로드 완료"
    done
  fi

  KEYBINDINGS_SRC="$FOLDERS/mac/KeyBindings/DefaultKeyBinding.dict"
  KEYBINDINGS_DST="$HOME/Library/KeyBindings"
  if [ -f "$KEYBINDINGS_SRC" ]; then
    mkdir -p "$KEYBINDINGS_DST"
    cp "$KEYBINDINGS_SRC" "$KEYBINDINGS_DST/"
    echo "OK KeyBindings 설정 완료"
  fi
fi

# ============================================================
# macOS 시스템 설정 (기본/경량)
# ============================================================
if [ "$TARGET" -le 2 ]; then
  echo ""
  echo "macOS 시스템 설정 중..."
  defaults write com.apple.finder AppleShowAllFiles -bool true
  killall Finder
  echo "OK Finder 숨김 파일 표시 완료"
  sudo nvram SystemAudioVolume=%80 2>/dev/null
  echo "OK 부팅음 끄기 완료"
  defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
  defaults write NSGlobalDomain com.apple.mouse.tapBehavior -int 1
  echo "OK 트랙패드 탭 클릭 완료"
  defaults write com.apple.dock autohide -bool true
  killall Dock
  echo "OK Dock 자동 숨기기 완료"
  defaults write NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false
  echo "OK 스마트 인용 부호 끄기 완료"
  defaults write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false
  echo "OK 스페이스바 마침표 끄기 완료"
  defaults write NSGlobalDomain com.apple.keyboard.fnState -bool true
  echo "OK 기능키 활성화 완료"
  defaults write com.apple.menuextra.battery ShowPercent -string "YES"
  echo "OK 배터리 퍼센트 표시 완료"
fi

# ============================================================
# GitHub Desktop 호환 - remote HTTPS 변경 (기본만)
# ============================================================
if [ "$TARGET" -eq 1 ]; then
  declare -A https_repos=(
    ["$REPO"]="https://github.com/srzst/.dotfiles.git"
    ["$HOME/.myConfig"]="https://github.com/srzst/.myConfig.git"
    ["$HOME/xwin"]="https://github.com/srzst/xwin.git"
    ["$HOME/script"]="https://github.com/srzst/script.git"
    ["$HOME/scriptos"]="https://github.com/srzst/scriptos.git"
  )
  for repo_path in "${!https_repos[@]}"; do
    if [ -d "$repo_path" ]; then
      git -C "$repo_path" remote set-url origin "${https_repos[$repo_path]}"
      echo "OK remote HTTPS 변경: ${https_repos[$repo_path]}"
    fi
  done
  echo "OK 전체 remote URL HTTPS로 변경 완료 (GitHub Desktop 호환)"
fi

# ============================================================
# LazyVim 초기화
# ============================================================
nvim --headless "+Lazy! sync" +qa 2>/dev/null
echo "OK LazyVim 초기화 완료"

echo ""
echo "OK Mac 설치 완료 (TARGET=$TARGET, MODE=$MODE)"
echo "INFO 재시작 후 모든 설정이 적용됩니다."
echo ""
echo "INFO 수동 설치 필요 항목:"
echo "    UpNote        - https://getupnote.com"
echo "    SnapView      - App Store"
echo "    Right Click   - App Store"
echo "    AdGuard Safari- App Store"
echo "    WireGuard     - App Store"
echo "    Logitech Opts - https://www.logitech.com/ko-kr/software/logi-options-plus.html"
echo "    Raindrop.io   - https://raindrop.io/download"
echo "    PhotoScape X  - App Store"
echo "    KakaoTalk     - App Store (또는 brew: kakaotalk)"
echo "    Whale         - https://whale.naver.com/ko/download"
echo "    Jump Desktop  - App Store (또는 brew: jump-desktop)"
echo "    unicorn pro   - https://getunicorn.app/ko/product/unicorn-pro/macos"