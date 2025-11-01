#!/bin/bash
# ==========================================
# Squid + 无线网卡动态路由脚本（最终版）
# 目标：
# 1. 自动获取并更新 Squid 出站 IP
# 2. 自动维护策略路由（基于 fwmark + 源 IP 双保险）
# 3. sudo useradd -r -s /sbin/nologin squid
# ==========================================
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# -------------------
# 配置变量
# -------------------
SQUID_CONF="/etc/squid/squid.conf"
WIFI_IF="wlx30b49e27492f"
ROUTE_TABLE_NAME="wifi"
ROUTE_TABLE_ID=200
MARK_ID=100

# 获取 Squid UID
SQUID_UID=$(id -u squid)
if [ -z "$SQUID_UID" ]; then
    echo "无法获取 squid UID，请确认 Squid 已安装并存在 squid 用户"
    exit 1
fi

# -------------------
# 1. 获取无线网卡 IP 和网关
# -------------------
WIFI_IP=$(ip -4 addr show dev "$WIFI_IF" | grep -oP '(?<=inet\s)\d+(\.\d+){3}')
WIFI_GATEWAY=$(ip route | grep "default via .* dev $WIFI_IF" | awk '{print $3}')

if [ -z "$WIFI_IP" ] || [ -z "$WIFI_GATEWAY" ]; then
    echo "无线网卡 $WIFI_IF 没有获取到 IP 或网关，请检查连接"
    exit 1
fi

echo "无线网卡 IP: $WIFI_IP"
echo "无线网关: $WIFI_GATEWAY"

# -------------------
# 2. 更新 Squid 配置 tcp_outgoing_address
# -------------------
if grep -q "^tcp_outgoing_address" "$SQUID_CONF"; then
    sudo sed -i "s/^tcp_outgoing_address.*/tcp_outgoing_address $WIFI_IP/" "$SQUID_CONF"
else
    echo "tcp_outgoing_address $WIFI_IP" | sudo tee -a "$SQUID_CONF"
fi
echo "Squid 配置更新完成"

# -------------------
# 3. 重启 Squid 服务
# -------------------
sudo systemctl restart squid
if [ $? -ne 0 ]; then
    echo "Squid 启动失败，请检查配置"
    exit 1
fi
echo "Squid 启动成功"

# -------------------
# 4. 配置 iptables + 策略路由
# -------------------
echo "正在配置策略路由..."

# 4.1 确保路由表存在
grep -q "$ROUTE_TABLE_ID $ROUTE_TABLE_NAME" /etc/iproute2/rt_tables || \
    echo "$ROUTE_TABLE_ID $ROUTE_TABLE_NAME" | sudo tee -a /etc/iproute2/rt_tables

# 4.2 清理旧 iptables 规则
sudo iptables -t mangle -D OUTPUT -m owner --uid-owner $SQUID_UID -j MARK --set-mark $MARK_ID 2>/dev/null

# 4.3 清理旧策略路由
sudo ip rule del fwmark $MARK_ID table $ROUTE_TABLE_ID 2>/dev/null
sudo ip rule del from $WIFI_IP table $ROUTE_TABLE_ID 2>/dev/null
sudo ip route flush table $ROUTE_TABLE_ID 2>/dev/null

# 4.4 给 Squid UID 的流量打标记
sudo iptables -t mangle -C OUTPUT -m owner --uid-owner $SQUID_UID -j MARK --set-mark $MARK_ID 2>/dev/null || \
    sudo iptables -t mangle -A OUTPUT -m owner --uid-owner $SQUID_UID -j MARK --set-mark $MARK_ID

# 4.5 添加策略路由（双保险）
# 方案 A: fwmark 规则
sudo ip rule add fwmark $MARK_ID table $ROUTE_TABLE_ID
# 方案 B: 源 IP 规则（确保 curl --interface 也能走对网关）
sudo ip rule add from $WIFI_IP table $ROUTE_TABLE_ID

# 4.6 更新热点路由表
# echo sudo ip route add default via "$WIFI_GATEWAY" dev "$WIFI_IF" table "$ROUTE_TABLE_ID"
# echo sudo ip route add "$WIFI_IP/32" dev "$WIFI_IF" table "$ROUTE_TABLE_ID"
sudo ip route add default via "$WIFI_GATEWAY" dev "$WIFI_IF" table "$ROUTE_TABLE_ID"
sudo ip route add "$WIFI_IP/32" dev "$WIFI_IF" table "$ROUTE_TABLE_ID"

echo "策略路由配置完成"
echo "✅ Squid 出站绑定无线 IP，并策略路由维护完成"
