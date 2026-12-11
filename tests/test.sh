#!/usr/bin/env bash
#
# Tests for the parts of vyprvpn.sh that need no root, no network and no
# VyprVPN account: parsing and rule generation.
#
#   tests/test.sh
#
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source=vyprvpn.sh
WAN_IFACES="eth0 wlan0" source ./vyprvpn.sh

pass=0; fail=0
ok() {   # $1 name, $2 got, $3 want
    if [[ "$2" == "$3" ]]; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1))
        printf 'FAIL: %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"
    fi
}

# --- uplink ---------------------------------------------------------------
ok "uplink: plain" \
   "$(parse_uplink <<<'default via 192.168.1.1 dev wlan0 proto dhcp src 192.168.1.10 metric 600')" \
   "192.168.1.1 wlan0"
ok "uplink: skips a route without a router" \
   "$(printf '%s\n' 'default dev wwan0 scope link' 'default via 10.0.0.1 dev eth0 metric 100' | parse_uplink)" \
   "10.0.0.1 eth0"
ok "uplink: none" "$(parse_uplink <<<'')" ""

# --- server list ----------------------------------------------------------
LIST=' - Region: Europe          | Name: Germany                  | Hostname: de1.vpn.goldenfrog.com                        | Type: public   | Status: HEALTHY
 - Region: Europe          | Name: Netherlands              | Hostname: eu1.vpn.goldenfrog.com                        | Type: public   | Status: HEALTHY
 - Region: North America   | Name: USA - New York           | Hostname: us5.vpn.goldenfrog.com                        | Type: public   | Status: HEALTHY
 - Region: North America   | Name: USA - Miami              | Hostname: us4.vpn.goldenfrog.com                        | Type: public   | Status: DOWN'
SERVERS=$(printf 'banner line\nAvailable VPN Locations:\n%s\n' "$LIST" | parse_servers)
ok "servers: count" "$(wc -l <<<"$SERVERS")" "4"
ok "servers: fields" "$(sed -n 3p <<<"$SERVERS")" $'us5\tUSA - New York\tNorth America\tHEALTHY'

m() { match_server "$1" <<<"$SERVERS" | cut -f1 | tr '\n' ' '; }
ok "match: id"            "$(m de1)" "de1 "
ok "match: id, any case"  "$(m DE1)" "de1 "
ok "match: full name"     "$(m germany)" "de1 "
ok "match: part of name"  "$(m 'new york')" "us5 "
ok "match: netherlands"   "$(m nether)" "eu1 "
ok "match: several"       "$(m usa)" "us5 us4 "
match_server usa <<<"$SERVERS" >/dev/null; ok "match: several -> 3" "$?" "3"
match_server nl1 <<<"$SERVERS" >/dev/null; ok "match: none -> 1" "$?" "1"
match_server de1 <<<"$SERVERS" >/dev/null; ok "match: one -> 0" "$?" "0"

VPN_STATUS=$'vyprvpn-wireguard-go 0.2.2 (prod)\nConnected State: true\nVyprVPN IP Address: 192.0.2.5\nConnected Server: ca1\nGeo Location: Toronto CAN'
ok "connected_server" "$(connected_server)" "ca1"

# --- endpoint -------------------------------------------------------------
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
WG_CONF="$tmp/wg0.conf"
printf '[Interface]\nPrivateKey = x\n\n[Peer]\nPublicKey = y\nEndpoint = 192.0.2.20:51820\nAllowedIPs = 0.0.0.0/1,128.0.0.0/1\n' >"$WG_CONF"
ok "endpoint" "$(vpn_endpoint)" "192.0.2.20 51820"
: >"$WG_CONF"
vpn_endpoint >/dev/null; ok "endpoint: missing -> 1" "$?" "1"

# --- route to the VPN server ----------------------------------------------
printf '[Peer]\nEndpoint = 192.0.2.20:51820\n' >"$WG_CONF"
TUN_IFACE=wg0
# shellcheck disable=SC2032  # only called directly, never through sudo
ip() { echo "$FAKE_ROUTE"; }   # stands in for "ip route get"
FAKE_ROUTE='192.0.2.20 via 192.168.1.1 dev wlan0 src 192.168.1.10 uid 1000'
endpoint_route_ok; ok "endpoint route: through the router -> ok" "$?" "0"
FAKE_ROUTE='192.0.2.20 dev wg0 src 10.4.4.13 uid 1000'
endpoint_route_ok; ok "endpoint route: into the tunnel -> broken" "$?" "1"
unset -f ip
: >"$WG_CONF"
endpoint_route_ok; ok "endpoint route: no endpoint -> nothing to check" "$?" "0"

# --- IPv4 kill switch rules -----------------------------------------------
VPN_DNS="1.1.1.1 9.9.9.9"; unset ALLOW_LAN_DNS
R=$(ks4_rules eth0 192.0.2.20 51820)
ok "ks4: first rule is the VPN server" "$(head -1 <<<"$R")" \
   "ipv4 filter OUTPUT 0 -o eth0 -d 192.0.2.20/32 -p udp --dport 51820 -m comment --comment vyprvpn-ks4 -j ACCEPT"
ok "ks4: last rule rejects the rest" "$(tail -1 <<<"$R")" \
   "ipv4 filter OUTPUT 3 -o eth0 -m comment --comment vyprvpn-ks4 -j REJECT"
ok "ks4: DNS blocked on udp and tcp" "$(grep -c -- '--dport 53 .*-j REJECT' <<<"$R")" "2"
ok "ks4: priorities in order" "$(awk '{print $4}' <<<"$R" | sort -c 2>&1)" ""
ok "ks4: every rule is tagged" "$(grep -vc -- "--comment $KS4_TAG " <<<"$R")" "0"
ok "ks4: ALLOW_LAN_DNS keeps DNS open" \
   "$(ALLOW_LAN_DNS=1 ks4_rules eth0 192.0.2.20 51820 | grep -c -- '--dport 53 ')" "0"
ok "ks4: VPN_DNS empty keeps DNS open" \
   "$(VPN_DNS='' ks4_rules eth0 192.0.2.20 51820 | grep -c -- '--dport 53 ')" "0"

ok "ks4 state: on"  "$(ks4_state "$R")" "on 192.0.2.20:51820"
ok "ks4 state: off" "$(ks4_state "$(ipv6_rule eth0)")" "off"

ok "ipv6 rule" "$(ipv6_rule eth0)" "ipv6 filter OUTPUT 0 -o eth0 -j REJECT"
ok "WAN_IFACES" "${IFACES[*]}" "eth0 wlan0"

echo "passed: $pass  failed: $fail"
((fail == 0))
