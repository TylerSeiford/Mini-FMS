#!/bin/bash
# configure-robot-radio.sh
# Run from your laptop - will SSH into a stock/factory-default OpenWrt radio and configure it
# Supports the OpenMesh OM5P-AC v2 and OM5P-AN; the model is detected over SSH.
#
# Prerequisite: the radio must already have a root password set (via LuCI at
# its default address on first boot) since stock OpenWrt blocks passwordless
# remote SSH. The ssh command below will prompt for it interactively.

set -e

echo "=== OM5P Robot Radio Configurator ==="
echo ""
echo "IMPORTANT: On a stock/factory-default OpenWrt radio, connect your laptop"
echo "to the LAN port (farthest from the barrel jack) - not the port used for"
echo "flashing."
echo ""

# Try to auto-detect the radio's stock IP as the laptop's current default
# gateway (the radio hands this out via DHCP as itself, e.g. 192.168.1.1).
detect_gateway() {
    local gw=""
    if command -v ip >/dev/null 2>&1; then
        gw=$(ip route show default 2>/dev/null | awk '/default/ {print $3; exit}')
    fi
    if [ -z "$gw" ] && command -v ipconfig >/dev/null 2>&1; then
        gw=$(ipconfig 2>/dev/null | grep -A1 "Default Gateway" | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' | head -1)
    fi
    if [ -z "$gw" ] && command -v netstat >/dev/null 2>&1; then
        gw=$(netstat -rn 2>/dev/null | awk '/^(default|0\.0\.0\.0)/ {print $2; exit}')
    fi
    echo "$gw"
}
DETECTED_IP=$(detect_gateway)
DETECTED_IP=${DETECTED_IP:-192.168.1.1}

# Map an IANA zone name to OpenWrt's zonename + POSIX TZ string. Table is
# scoped to the North American zones an FRC team is likely to be in.
declare -A TZ_TABLE=(
    [America/New_York]="EST5EDT,M3.2.0,M11.1.0"
    [America/Chicago]="CST6CDT,M3.2.0,M11.1.0"
    [America/Denver]="MST7MDT,M3.2.0,M11.1.0"
    [America/Phoenix]="MST7"
    [America/Los_Angeles]="PST8PDT,M3.2.0,M11.1.0"
    [America/Anchorage]="AKST9AKDT,M3.2.0,M11.1.0"
    [Pacific/Honolulu]="HST10"
    [America/Halifax]="AST4ADT,M3.2.0,M11.1.0"
    [America/Toronto]="EST5EDT,M3.2.0,M11.1.0"
    [America/Vancouver]="PST8PDT,M3.2.0,M11.1.0"
    [America/Edmonton]="MST7MDT,M3.2.0,M11.1.0"
    [America/Winnipeg]="CST6CDT,M3.2.0,M11.1.0"
    [UTC]="UTC0"
)

# Map a Windows timezone ID (from tzutil) to an IANA zone name in the table above.
windows_tz_to_iana() {
    case "$1" in
        "Eastern Standard Time") echo "America/New_York" ;;
        "Central Standard Time") echo "America/Chicago" ;;
        "Mountain Standard Time") echo "America/Denver" ;;
        "US Mountain Standard Time") echo "America/Phoenix" ;;
        "Pacific Standard Time") echo "America/Los_Angeles" ;;
        "Alaskan Standard Time") echo "America/Anchorage" ;;
        "Hawaiian Standard Time") echo "Pacific/Honolulu" ;;
        "Atlantic Standard Time") echo "America/Halifax" ;;
        "UTC") echo "UTC" ;;
        *) echo "" ;;
    esac
}

detect_timezone() {
    local tz=""
    if command -v tzutil >/dev/null 2>&1; then
        tz=$(windows_tz_to_iana "$(tzutil /g 2>/dev/null)")
    fi
    if [ -z "$tz" ] && [ -L /etc/localtime ]; then
        tz=$(readlink /etc/localtime 2>/dev/null | sed -n 's#.*/zoneinfo/##p')
    fi
    echo "$tz"
}
DETECTED_TZ=$(detect_timezone)
DETECTED_TZ=${DETECTED_TZ:-America/Chicago}

# Get timezone
while true; do
    read -p "Timezone (IANA name) [${DETECTED_TZ}]: " TZNAME
    TZNAME=${TZNAME:-$DETECTED_TZ}
    if [ -n "${TZ_TABLE[$TZNAME]+set}" ]; then
        break
    fi
    echo "Unknown zone. Valid options: ${!TZ_TABLE[@]}"
done
POSIX_TZ="${TZ_TABLE[$TZNAME]}"

# Get current radio IP
while true; do
    read -p "Current radio IP address [${DETECTED_IP}]: " CURRENT_IP
    CURRENT_IP=${CURRENT_IP:-$DETECTED_IP}
    if [[ $CURRENT_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        break
    fi
    echo "Invalid IP address, try again."
done

# Get team number
while true; do
    read -p "Team number (1-25699): " TEAM
    if [[ $TEAM =~ ^[0-9]{1,5}$ ]] && [ "$TEAM" -ge 1 ] && [ "$TEAM" -le 25699 ]; then
        break
    fi
    echo "Invalid team number, must be 1-25699."
done

# Calculate IP octets from team number matching Freesy subnet_filter.py logic
if [ ${#TEAM} -le 3 ]; then
    SECOND=0
    THIRD=$((10#$TEAM))
elif [ ${#TEAM} -eq 4 ]; then
    SECOND=$((10#${TEAM:0:2}))
    THIRD=$((10#${TEAM:2:2}))
elif [ ${#TEAM} -eq 5 ]; then
    SECOND=$((10#${TEAM:0:3}))
    THIRD=$((10#${TEAM:3:2}))
fi

NEW_IP="10.${SECOND}.${THIRD}.1"
GATEWAY="10.${SECOND}.${THIRD}.4"

echo "  Radio will be configured at: $NEW_IP"
echo "  Gateway will be: $GATEWAY"
echo ""

# Get AP SSID first - default to TEAM-suffix style
DEFAULT_AP_SSID="${TEAM}-Robot"
while true; do
    read -p "Local AP SSID [${DEFAULT_AP_SSID}]: " AP_SSID
    AP_SSID=${AP_SSID:-$DEFAULT_AP_SSID}
    if [ ${#AP_SSID} -ge 1 ] && [ ${#AP_SSID} -le 32 ]; then
        break
    fi
    echo "SSID must be 1-32 characters."
done

# Get AP key - defaults to AP SSID
while true; do
    read -p "Local AP WPA key [${AP_SSID}]: " AP_KEY
    AP_KEY=${AP_KEY:-$AP_SSID}
    if [ ${#AP_KEY} -ge 8 ] && [ ${#AP_KEY} -le 63 ]; then
        break
    fi
    echo "Key must be 8-63 characters."
done

# Get uplink SSID
while true; do
    read -p "Field uplink SSID [2846-Field]: " UPLINK_SSID
    UPLINK_SSID=${UPLINK_SSID:-2846-Field}
    if [ ${#UPLINK_SSID} -ge 1 ] && [ ${#UPLINK_SSID} -le 32 ]; then
        break
    fi
    echo "SSID must be 1-32 characters."
done

# Get uplink PPSK - defaults to AP SSID
while true; do
    read -p "Field uplink PPSK [${AP_SSID}]: " UPLINK_KEY
    UPLINK_KEY=${UPLINK_KEY:-$AP_SSID}
    if [ ${#UPLINK_KEY} -ge 8 ] && [ ${#UPLINK_KEY} -le 63 ]; then
        break
    fi
    echo "Key must be 8-63 characters."
done

# Get hostname. Left blank, it becomes <model>_[AP SSID] - the model isn't known
# until we're connected to the radio.
DEFAULT_HOSTNAME_LABEL="<model>_${AP_SSID}"
while true; do
    read -p "Hostname [${DEFAULT_HOSTNAME_LABEL}]: " RADIO_HOSTNAME
    if [[ $RADIO_HOSTNAME =~ ^[a-zA-Z0-9_-]*$ ]]; then
        break
    fi
    echo "Invalid hostname, use only letters, numbers, hyphens and underscores."
done

# Confirm
echo ""
echo "=== Configuration Summary ==="
echo "  Current IP:    $CURRENT_IP"
echo "  New IP:        $NEW_IP"
echo "  Gateway:       $GATEWAY"
echo "  DHCP pool:     10.${SECOND}.${THIRD}.200 - 10.${SECOND}.${THIRD}.219"
echo "  roboRIO:       roboRIO-${TEAM}-FRC -> 10.${SECOND}.${THIRD}.2"
echo "  Hostname:      ${RADIO_HOSTNAME:-$DEFAULT_HOSTNAME_LABEL}"
echo "  Timezone:      $TZNAME"
echo "  AP SSID:       $AP_SSID"
echo "  AP Key:        $AP_KEY"
echo "  Uplink SSID:   $UPLINK_SSID"
echo "  Uplink Key:    $UPLINK_KEY"
echo ""

read -p "Apply this configuration? (yes/no): " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
    echo "Aborted."
    exit 0
fi

echo ""
echo "Connecting to radio at $CURRENT_IP..."

# SSH in and apply config. Radios get re-imaged/re-provisioned often and reuse
# the same IPs, so their host key changes constantly - don't check or persist it.
ssh -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no root@$CURRENT_IP << EOF
echo "Connected."

# Pick per-model settings before changing anything. The two models enumerate
# their radios in opposite order.
BOARD=\$(cat /tmp/sysinfo/board_name)
case "\$BOARD" in
    openmesh,om5p-ac-v2)
        MODEL='OM5P-AC'
        UPLINK_RADIO='radio0'
        AP_RADIO='radio1'
        UPLINK_HTMODE='VHT80'
        ;;
    openmesh,om5p-an)
        MODEL='OM5P-AN'
        UPLINK_RADIO='radio1'
        AP_RADIO='radio0'
        UPLINK_HTMODE='HT40'
        ;;
    *)
        echo "Unsupported radio: \$BOARD. Nothing was changed."
        exit 1
        ;;
esac
echo "Detected \$MODEL. Applying configuration..."

# Hostname - SSIDs may contain characters a hostname can't, so replace those
RADIO_HOSTNAME='$RADIO_HOSTNAME'
if [ -z "\$RADIO_HOSTNAME" ]; then
    RADIO_HOSTNAME="\${MODEL}_\$(printf '%s' '$AP_SSID' | tr -c 'a-zA-Z0-9_-' '-')"
fi
uci set system.@system[0].hostname="\$RADIO_HOSTNAME"

# Timezone
uci set system.@system[0].zonename='$TZNAME'
uci set system.@system[0].timezone='$POSIX_TZ'

# LAN IP - must include the /24 prefix and be set as a list entry (not a
# bare "uci set" scalar) to match how netifd's static proto handler expects
# it on 25.12; a bare IP with no prefix silently fails to apply.
uci -q delete network.lan.ipaddr 2>/dev/null || true
uci add_list network.lan.ipaddr='$NEW_IP/24'

# Bridge both physical ports into br-lan. Stock config only puts the LAN port
# in the bridge (eth1 on the AC, eth0 on the AN) and leaves the WAN port as a
# separate, now-unused interface since the wan firewall zone is dropped below -
# bridge both so either port works identically for LAN/management cabling.
i=0
while DNAME=\$(uci -q get network.@device[\$i].name); do
    if [ "\$DNAME" = "br-lan" ]; then
        uci -q delete network.@device[\$i].ports 2>/dev/null || true
        uci add_list network.@device[\$i].ports='eth0'
        uci add_list network.@device[\$i].ports='eth1'
        break
    fi
    i=\$((i+1))
done

# DHCP options - gateway and DNS
uci del dhcp.lan.dhcp_option 2>/dev/null || true
uci add_list dhcp.lan.dhcp_option='3,$GATEWAY'
uci add_list dhcp.lan.dhcp_option='6,$GATEWAY'

# DHCP pool - FIRST convention is 10.TE.AM.200-219
uci set dhcp.lan.start='200'
uci set dhcp.lan.limit='20'

# Pin the roboRIO to 10.TE.AM.2 by matching the hostname it sends in its DHCP
# request (roboRIO-TEAM-FRC). No MAC is set, so dnsmasq matches on name only.
# Replace any previous entry so re-running the script doesn't pile up hosts.
uci -q delete dhcp.roborio 2>/dev/null || true
uci set dhcp.roborio='host'
uci set dhcp.roborio.name='roboRIO-$TEAM-FRC'
uci set dhcp.roborio.ip='10.${SECOND}.${THIRD}.2'

# Radios: 5GHz is the field uplink, 2.4GHz is the local AP
# The uplink channel is 'auto' (not fixed) since it must scan for and follow
# whatever channel the field AP it uplinks to is actually using.
uci set wireless.\$UPLINK_RADIO.channel='auto'
uci set wireless.\$UPLINK_RADIO.htmode="\$UPLINK_HTMODE"
uci set wireless.\$UPLINK_RADIO.disabled='0'
uci set wireless.\$AP_RADIO.channel='auto'
uci set wireless.\$AP_RADIO.htmode='HT20'
uci set wireless.\$AP_RADIO.disabled='0'

# Stock default AP on the 5GHz radio isn't needed - that radio is the uplink
uci -q delete wireless.default_\$UPLINK_RADIO

# 2.4GHz local AP (repurpose stock default AP interface)
# disabled='0' on the *interface* itself, not just the radio device - stock
# config ships this interface disabled independent of the radio's own state.
uci set wireless.default_\$AP_RADIO.disabled='0'
uci set wireless.default_\$AP_RADIO.mode='ap'
uci set wireless.default_\$AP_RADIO.network='lan'
uci set wireless.default_\$AP_RADIO.ssid='$AP_SSID'
uci set wireless.default_\$AP_RADIO.encryption='sae-mixed'
uci set wireless.default_\$AP_RADIO.key='$AP_KEY'
uci set wireless.default_\$AP_RADIO.wds='1'
# OCV disabled - some SAE clients (e.g. newer Android/iOS) get rejected by
# Operating Channel Validation enforcement under current wpad/hostapd.
uci set wireless.default_\$AP_RADIO.ocv='0'

# 5GHz field uplink (STA) - create new interface
uci set wireless.wifinet0='wifi-iface'
uci set wireless.wifinet0.device="\$UPLINK_RADIO"
uci set wireless.wifinet0.mode='sta'
uci set wireless.wifinet0.network='lan'
uci set wireless.wifinet0.ssid='$UPLINK_SSID'
uci set wireless.wifinet0.encryption='psk2'
uci set wireless.wifinet0.key='$UPLINK_KEY'
uci set wireless.wifinet0.wds='1'
# Fixed port name so the DHCP isolation filter below can match the uplink.
uci set wireless.wifinet0.ifname='uplink'

# Firewall: this radio is a bridge, not a router - drop the stock wan zone/
# forwarding and make the lan zone fully permissive
while uci -q delete firewall.@forwarding[0]; do :; done
i=0
while ZNAME=\$(uci -q get firewall.@zone[\$i].name); do
    if [ "\$ZNAME" != "lan" ]; then
        uci delete firewall.@zone[\$i]
    else
        i=\$((i+1))
    fi
done
uci set firewall.@zone[0].input='ACCEPT'
uci set firewall.@zone[0].output='ACCEPT'
uci set firewall.@zone[0].forward='ACCEPT'

# DHCP isolation: br-lan bridges the robot side (eth0/eth1/2.4GHz AP) with the
# field uplink, so DHCP broadcasts reach both this radio's dnsmasq and the field
# gateway's, and the faster field server wins. Drop DHCP (UDP 67/68) in both
# directions on the uplink port so robot-side clients only get this radio's pool
# and field wifi clients only get the field gateway's. fw4 loads /etc/nftables.d.
mkdir -p /etc/nftables.d
cat > /etc/nftables.d/10-dhcp-isolate.nft << 'NFT'
table bridge dhcp_isolate {
    chain uplink_in {
        type filter hook prerouting priority -200; policy accept;
        iifname "uplink" udp dport { 67, 68 } drop
    }
    chain uplink_out {
        type filter hook postrouting priority 0; policy accept;
        oifname "uplink" udp dport { 67, 68 } drop
    }
}
NFT

# Commit everything
uci commit

echo "Configuration applied. Rebooting to apply cleanly..."
# A live "service network restart" over the same SSH session/interface being
# reconfigured is unreliable - netifd can end up with a stale address on
# br-lan (uci committed but never actually applied to the kernel interface).
# A full reboot re-applies /etc/config/* from scratch and is the reliable path.
reboot &

echo "Done! Radio is rebooting and will come up at $NEW_IP"
EOF

echo ""
echo "=== Complete ==="
echo "Radio is rebooting to apply the new configuration (allow ~60-90s)."
echo "Reconnect to it at $NEW_IP once it's back up."
echo "Note: if connected via the radio's LAN port, you will lose connectivity momentarily."
