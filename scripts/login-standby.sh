#!/bin/bash
# Manage a one-shot login job for the current macOS GUI user.
set -euo pipefail
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
die() { echo "$*" >&2; exit 1; }
case "${1:-}" in
    enable|disable|status) ;;
    *) echo '用法：login-standby.sh enable|disable|status' >&2; exit 64 ;;
esac
[[ "$UID" != 0 && "$HOME" == /* ]] || die '请在当前 Mac 用户会话运行，无需 sudo。'

label=local.holdtotask.standby
domain="gui/$UID"
pref=(local.holdtotask.controller DirectStandbyEnabled)
root="$HOME/小米遥控器"
launcher="$root/启动遥控器.command"
source_file="$(cd "$(dirname "$0")" && pwd)/start.command"
agents="$HOME/Library/LaunchAgents"
plist="$agents/$label.plist"
original=573ba35bae8af117c85e2ca61eb9e10e48cd7b35ffb558e6f9998b816cf15a02

# Generate the exact expected file even for disable, so a name collision
# cannot remove another job. plutil also escapes special characters in HOME.
tmp="$(mktemp -d "${TMPDIR:-/tmp}/holdtotask.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
job="$tmp/$label.plist"
plutil -create xml1 "$job"
plutil -insert Label -string "$label" "$job"
plutil -insert LimitLoadToSessionType -string Aqua "$job"
plutil -insert RunAtLoad -bool YES "$job"
plutil -insert ProgramArguments -array "$job"
plutil -insert ProgramArguments.0 -string /bin/bash "$job"
plutil -insert ProgramArguments.1 -string "$launcher" "$job"
plutil -insert ProgramArguments.2 -string --login "$job"
plutil -lint -s "$job"

[[ ! -L "$root" && ! -L "$agents" && ! -L "$plist" ]] || die '目标为符号链接，已停止。'
installed=no
if [[ -e "$plist" ]]; then
    [[ -f "$plist" && -O "$plist" ]] && cmp -s "$job" "$plist" || die "存在不匹配的启动项，已保留 $plist"
    installed=yes
fi
loaded=no
if info="$(launchctl print "$domain/$label" 2>/dev/null)"; then
    [[ "$installed" == yes && "$info" == *"path = $plist"* ]] || die '同名服务与已安装启动项不匹配，已停止。'
    loaded=yes
fi
direct="$(defaults read "${pref[@]}" 2>/dev/null || echo 0)"
case "$1" in
    status)
        echo "启动项已安装=$installed 当前登录已加载=$loaded 免确认偏好=$direct"
        exit 0 ;;
    disable)
        defaults write "${pref[@]}" -bool false
        if [[ "$loaded" == yes ]]; then launchctl bootout "$domain" "$plist"; fi
        if [[ "$installed" == yes ]]; then rm "$plist"; fi
        echo '已取消登录启动和免确认待命。已运行的应用保持原状。'
        exit 0 ;;
esac

/bin/bash "$source_file" --check
mkdir -p "$root" "$agents"
[[ -O "$root" && -O "$agents" ]] || die '目标目录不属于当前用户。'
chmod 700 "$root"
[[ ! -L "$launcher" ]] || die '启动脚本为符号链接，已停止。'
if [[ -e "$launcher" ]]; then
    [[ -f "$launcher" && -O "$launcher" ]] || die '请检查启动脚本的类型和所有者。'
    if ! cmp -s "$source_file" "$launcher"; then
        [[ "$(shasum -a 256 "$launcher")" == "$original "* ]] || die "保留已有的不同文件 $launcher"
        backup="$launcher.bak"
        [[ ! -L "$backup" && ( ! -e "$backup" || -f "$backup" ) ]] || die '备份路径不可用，已停止。'
        if [[ ! -e "$backup" ]]; then cp -n "$launcher" "$backup"; fi
        cmp -s "$backup" "$launcher" || die '已有不同的启动脚本备份，已停止。'
        install -m 700 "$source_file" "$tmp/start"
        mv -f "$tmp/start" "$launcher"
    fi
else
    cp -n "$source_file" "$launcher"
fi
cmp -s "$source_file" "$launcher" || die '启动脚本校验失败。'
chmod 700 "$launcher"
if [[ "$installed" == no ]]; then
    cp -n "$job" "$plist"
    cmp -s "$job" "$plist" || die '启动项校验失败。'
fi
defaults write "${pref[@]}" -bool true
if [[ "$loaded" == no ]] && ! launchctl bootstrap "$domain" "$plist"; then
    if [[ "$direct" != 1 ]]; then defaults write "${pref[@]}" -bool false; fi
    if [[ "$installed" == no ]]; then rm "$plist"; fi
    die '加载失败，请在当前用户的图形登录会话中检查后台项目设置。'
fi
echo '已加载登录启动项。应用待命状态请看菜单栏圆形波形图标。'
