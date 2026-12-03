#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#移除luci-app-attendedsysupgrade
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "/attendedsysupgrade/d" {} +
#修改默认主题
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "s/luci-theme-bootstrap/luci-theme-$WRT_THEME/g" {} +
#修改immortalwrt.lan关联IP
find ./feeds/luci/modules/luci-mod-system/ -type f -name "flash.js" -exec sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" {} +
#添加编译日期标识
find ./feeds/luci/modules/luci-mod-status/ -type f -name "10_system.js" -exec sed -i "s/(\(luciversion || ''\))/(\1) + (' \/ $WRT_MARK-$WRT_DATE')/g" {} +

#修改默认WIFI账号密码
WIFI_UC="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
ROUTER_TOOL="./package/emortal/luci-app-router-tool/root/etc/config/router-tool"
for file in "$ROUTER_TOOL" "$WIFI_UC"; do
	[ -f "$file" ] && sed -i "s/ssid '.*'/ssid '$WRT_SSID'/g; s/key '.*'/key '$WRT_WORD'/g" "$file"
done

CFG_FILE="./package/base-files/files/bin/config_generate"
#修改默认IP地址
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $CFG_FILE
#修改默认主机名
sed -i "s/hostname='.*'/hostname='$WRT_NAME'/g" $CFG_FILE

#默认网络改为IPv4（关闭IPv6自动配置与地址下发）
bash "$GITHUB_WORKSPACE/Scripts/IPv4-Default.sh"

#配置文件修改
echo "CONFIG_PACKAGE_luci=y" >> ./.config
echo "CONFIG_LUCI_LANG_zh_Hans=y" >> ./.config
echo "CONFIG_PACKAGE_luci-theme-$WRT_THEME=y" >> ./.config
echo "CONFIG_PACKAGE_luci-app-$WRT_THEME=y" >> ./.config
echo "CONFIG_PACKAGE_luci-app-$WRT_THEME-config=y" >> ./.config

#引入私有扩展配置
if [ -f "$GITHUB_WORKSPACE/Config/PRIVATE.txt" ]; then
	echo "Applying private configurations from PRIVATE.txt..."
	cat $GITHUB_WORKSPACE/Config/PRIVATE.txt >> ./.config
fi

#手动调整的插件
if [ -n "$WRT_PACKAGE" ]; then
	echo -e "$WRT_PACKAGE" >> ./.config
fi

#高通平台调整
DTS_PATH="./target/linux/qualcommax/dts/"
if [[ "${WRT_TARGET^^}" == *"QUALCOMMAX"* ]]; then
	#无WIFI配置调整Q6大小
	if [[ "$WRT_WIFI" == "WIFI-NO" ]]; then
		find $DTS_PATH -type f ! -iname '*nowifi*' -exec sed -i 's/ipq\(6018\|8074\).dtsi/ipq\1-nowifi.dtsi/g' {} +
		echo "qualcommax set up nowifi successfully!"
	fi
fi

#把 mtd19 闲置分区做成 /mnt/data（Redmi AX5 大分区布局）
CI_FILES="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/Files"
if [ -d "$CI_FILES" ]; then
	install -d ./package/base-files/files/etc/init.d ./package/base-files/files/etc/uci-defaults ./package/base-files/files/usr/bin
	for f in etc/init.d/mtd19-data etc/uci-defaults/99-mtd19-data etc/init.d/homeproxy-ram etc/uci-defaults/97-ram-tune; do
		install -m 0755 "$CI_FILES/$f" "./package/base-files/files/$f"
	done
	sed -i 's/\r$//' ./package/base-files/files/etc/init.d/mtd19-data ./package/base-files/files/etc/uci-defaults/99-mtd19-data ./package/base-files/files/etc/init.d/homeproxy-ram ./package/base-files/files/etc/uci-defaults/97-ram-tune

	#内置 CoreMark 跑分工具（静态 aarch64 二进制，开机后直接 coremark）
	if [ -f "$CI_FILES/usr/bin/coremark" ]; then
		install -m 0755 "$CI_FILES/usr/bin/coremark" ./package/base-files/files/usr/bin/coremark
		[ -x ./package/base-files/files/usr/bin/coremark ] || { echo "ERROR: coremark not executable"; exit 1; }
		CK_SUM=$(sha256sum ./package/base-files/files/usr/bin/coremark | cut -d' ' -f1)
		if [ "$CK_SUM" != "28cff75c5295696fa57248346877cde1ea869268625033124a6a236540b786ba" ]; then
			echo "ERROR: coremark sha256 mismatch ($CK_SUM)"; exit 1
		fi
		echo "coremark installed ($CK_SUM)"
	fi

	echo "mtd19-data + ram-tune installed!"
fi
