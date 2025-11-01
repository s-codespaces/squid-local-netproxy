#!/bin/bash
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# NetworkManager dispatcher script
# 自动管理 Squid，当连接或断开特定 Wi-Fi 时启动/停止
# 放置路径：/etc/NetworkManager/dispatcher.d/99-squid
# /etc/NetworkManager/dispatcher.d/
# sudo cp squid-auto.sh /etc/NetworkManager/dispatcher.d/99-squid
# 需要赋予可执行权限：sudo chmod +x /etc/NetworkManager/dispatcher.d/99-squid

IFACE="$1"
STATUS="$2"

# 只处理 Wi-Fi 接口
if [[ "$IFACE" != wlx* ]]; then
    exit 0
fi

# 获取当前 Wi-Fi SSID（如果有）
CURRENT_SSID=$(nmcli -t -f active,ssid dev wifi | grep '^yes:' | cut -d: -f2)

case "$STATUS" in
    up)
        if [ "$CURRENT_SSID" = "gwd" ]; then
            echo "连接到 gwd Wi-Fi，启动 Squid..."
            # bash /usr/local/bin/start-squid.sh
            echo "$(date) Running start-squid.sh" > /tmp/squid-dispatcher.log 2>&1
            bash /usr/local/bin/start-squid.sh >> /tmp/squid-dispatcher.log 2>&1
        else
            echo "连接到非 gwd Wi-Fi，停止 Squid..."
            bash /usr/local/bin/stop-squid.sh
        fi
        ;;
    down)
        # 接口断开或 Wi-Fi 离开
        echo "Wi-Fi 离开，停止 Squid..."
        bash /usr/local/bin/stop-squid.sh
        ;;
esac
