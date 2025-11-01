# 新建路由表
echo "200 wifi" | sudo tee -a /etc/iproute2/rt_tables

# 规则：凡是从无线 IP 发出的包，走 wifi 表
sudo ip rule add from 192.168.142.33 table wifi

# 在 wifi 表里添加路由
sudo ip route add default via 192.168.142.30 dev wlx30b49e27492f table wifi
