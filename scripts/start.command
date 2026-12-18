#!/bin/bash
# Launch only the bridge and controller. The controller owns audio readiness.
set -euo pipefail
case "${1:-}" in
    --login|--check|'') ;;
    *) exit 64 ;;
esac
find_installed_app() {
    local root
    for root in "$HOME/Applications" "/Applications"; do
        if [[ -d "$root/$1.app" ]]; then
            printf '%s\n' "$root/$1.app"
            return 0
        fi
    done
    printf '请先将 %s.app 安装到应用程序目录。\n' "$1" >&2
    return 1
}
bridge="$(find_installed_app '小米遥控器桥接')"
controller="$(find_installed_app HoldToTask)"
/usr/bin/codesign --verify --strict -R='identifier "com.kingwell.XiaomiRemoteBridgeMac" and anchor apple generic and certificate leaf[subject.OU] = "T486HD59BP"' "$bridge"
/usr/bin/codesign --verify --strict -R='identifier "local.holdtotask.controller"' "$controller"
[[ "${1:-}" != --check ]] || exit 0

running() {
    /usr/bin/pgrep -u "$UID" -x "$1" >/dev/null
}
if ! running XiaomiRemoteBridgeMac; then
    /usr/bin/open -g "$bridge" || { echo '打开小米遥控器桥接失败。' >&2; exit 1; }
    # Launch Services may accept the request before the bridge starts.
    for ((i=0; i<20; i++)); do
        running XiaomiRemoteBridgeMac && break
        /bin/sleep 1
    done
    running XiaomiRemoteBridgeMac || { echo '等待小米遥控器桥接启动超时。' >&2; exit 1; }
    /bin/sleep 2
fi
if running HoldToTask; then
    echo 'HoldToTask 已运行，当前状态请看菜单栏的圆形波形图标。'
elif [[ "${1:-}" == --login ]]; then
    /usr/bin/open -g -a "$controller" --args --read-questions
else
    /usr/bin/open -a "$controller" --args --voice-test --read-questions
    echo '已请求启动 HoldToTask。请查看菜单栏状态或联调确认窗口。'
fi
