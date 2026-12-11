#!/usr/bin/env bash
#
# vyprvpn.sh - VyprVPN (WireGuard) wrapper with IPv4 + IPv6 kill switches
#               and DNS leak protection
#
# ============================================================================
#  HOW THIS IS PUT TOGETHER
# ============================================================================
#
#  vyprvpn-wireguard-go     VyprVPN's official CLI client (one static Go file).
#                           Logs into your VyprVPN account, writes a WireGuard
#                           config to /etc/wireguard/wg0.conf, and brings it
#                           up with wg-quick.
#  ~/.config/vyprvpn/config.yaml
#                           Settings for the client: your account login and
#                           the WireGuard options.
#  /etc/wireguard/wg0.conf  Generated again by the client on every connect.
#                           Never edit it by hand.
#  this script              Adds what the client doesn't do:
#                             - IPv6 kill switch (the tunnel is IPv4-only, so
#                               without it IPv6 traffic skips the VPN)
#                             - IPv4 kill switch while connected (if the
#                               tunnel drops, nothing leaks out directly)
#                             - points the PostUp route at the router of
#                               whatever network you're on right now
#                             - DNS leak fix (config uses ignoredns: true)
#                             - leak checks
#
# ============================================================================
#  INSTALL (RHEL / Rocky / Alma 9, Fedora; Debian / Ubuntu with firewalld)
# ============================================================================
#
#  Needs: firewalld (running), NetworkManager (nmcli), curl, file, flock,
#  sudo. "install" checks for them. Full guide: docs/INSTALL.md.
#
#  1. GET THE CLIENT FROM THE VYPRVPN WEBSITE
#     Usage:  https://support.vyprvpn.com/hc/en-us/articles/43814149850765
#     Setup + downloads (links are at the bottom of the setup page):
#       https://support.vyprvpn.com/hc/en-us/articles/43750934530317
#     v0.2.2, x86_64 (PCs and laptops):
#       https://support.vyprvpn.com/hc/article_attachments/44520639682445
#       sha256 b882eaf0a5c8042e962dc8cbd4c0f35ae03500d329b4b10eef13c340df8951ca
#     v0.2.2, arm64 (Raspberry Pi etc.):
#       https://support.vyprvpn.com/hc/article_attachments/44514697251213
#       sha256 2b861806a5ff8eab370951a2eb134e702f89bb5b04386f686344319718e8c706
#     "install" checks the checksum for your CPU and asks before installing
#     a file that doesn't match (expected when a newer version comes out).
#     Your VyprVPN account (email + password) goes into config.yaml.
#
#  2. RUN THE INSTALLER (does steps 3-6 for you):
#        vyprvpn.sh install ~/Downloads/vyprvpn-wireguard-go-x86_64
#
#  --- what "install" does, if you ever need to do it by hand ---
#
#  3. WireGuard tools (wg, wg-quick):
#        sudo dnf install -y wireguard-tools     # or: sudo apt install wireguard-tools
#
#  4. The client binary:
#        sudo install -m 755 ~/Downloads/vyprvpn-wireguard-go-x86_64 \
#             /usr/local/bin/vyprvpn-wireguard-go
#
#  5. A WireGuard config file your user can write (the client runs as you):
#        sudo mkdir -p /etc/wireguard
#        sudo chmod 711 /etc/wireguard
#        sudo touch /etc/wireguard/wg0.conf
#        sudo chown "$USER" /etc/wireguard/wg0.conf
#        chmod 600 /etc/wireguard/wg0.conf
#
#  6. ~/.config/vyprvpn/config.yaml  (chmod 600, it holds your password):
#        account:
#          username: 'you@example.com'
#          password: 'your-vyprvpn-password'
#
#        wireguard-config:
#          filename: /etc/wireguard/wg0.conf
#          wg-quick: true
#          ignoredns: true
#          postup: ip route replace %s/32 via <ROUTER-IP> dev <IFACE>
#          postdown: ip route del %s/32
#
#     %s is replaced with the VPN server's IP. The PostUp route keeps the
#     encrypted traffic going out through your real router. Without it, the
#     tunnel would route its own traffic into itself. This script fills in
#     <ROUTER-IP>/<IFACE> on every "up", so a hardcoded value doesn't matter.
#
#  7. Test:
#        vyprvpn.sh list          # shows servers -> the login works
#        vyprvpn.sh up            # connect (default server below)
#        vyprvpn.sh check         # leak test
#
# ============================================================================
#  USAGE
# ============================================================================
#
#    vyprvpn.sh up [server]   kill switches + DNS fix, connect. The server is
#                             an id or (part of) a name: up de1, up germany,
#                             up "new york". Already connected to another
#                             server: switches to the new one.
#    vyprvpn.sh down          disconnect, restore DNS, IPv4 kill switch off
#                             (IPv6 stays blocked)
#    vyprvpn.sh status        tunnel, routes, DNS, kill switches (firewall
#                             rules only with an open sudo session)
#    vyprvpn.sh check         leak test: IPv4 / IPv6 / DNS / kill switches,
#                             exit 1 on a leak
#    vyprvpn.sh list [text]   list servers (id, name, region, health); with
#                             text, only matching lines: list europe, list us
#                             Cities and hostnames: docs/SERVERS.md
#    vyprvpn.sh protect       IPv6 kill switch on, permanently (survives reboot)
#    vyprvpn.sh unprotect     IPv6 kill switch off, live and saved
#    vyprvpn.sh install FILE  first-time setup (see INSTALL)
#    vyprvpn.sh killtest      test the IPv4 kill switch: connect, drop the
#                             tunnel on purpose, try the Internet, then
#                             down and up again (writes ~/vyprvpn-test.log;
#                             no Internet for a few seconds; exit 1 on a leak)
#    vyprvpn.sh version       script, client and WireGuard tool versions
#    vyprvpn.sh help          show this text
#
#  Environment overrides:
#    VPN_SERVER="de1"            default server               (ca1)
#    WAN_IFACES="eth0 wlan0"     interfaces both kill switches cover
#                                (default: all physical NICs)
#    VPN_DNS="1.1.1.1 9.9.9.9"   DNS used while up; "" = don't touch DNS
#    ALLOW_LAN_DNS=1             keep DNS to the LAN allowed while up (for a
#                                resolver you run on the LAN, e.g. Pi-hole)
#
#  Exit codes: 0 fine; 1 an error, a failed check or a leak.
#
#  NOTES
#   - The IPv6 kill switch is PERMANENT: "protect" writes the rules to the
#     live firewall and to firewalld's saved config (/etc/firewalld/direct.xml),
#     so they come back after reboot and "firewall-cmd --reload". IPv6 stays
#     blocked on all physical NICs (LAN IPv6 too) until you run "unprotect",
#     which removes both the live and the saved rules. firewalld is the only
#     thing that loads rules here: don't use iptables-save / iptables-restore.
#   - Passwords: up, down, protect and unprotect ask for your sudo password
#     once at the start; firewalld and the client's "sudo wg-quick" then
#     reuse that sudo session. status and check never ask. With an open
#     sudo session (about 5 minutes after a password, or after "sudo -v")
#     they read the firewall rules and check both kill switches. Without
#     one they can't: IPv6 is still covered by the live leak test, but the
#     IPv4 kill switch shows as NOT VERIFIED. Run "sudo -v" first when it
#     matters.
#   - The IPv4 kill switch is LIVE ONLY: "up" turns it on once the tunnel is
#     up, "down" turns it off, and a reboot clears it (so you can't be locked
#     out with no tunnel). While it's on, each physical NIC may send only to
#     the VPN server (its address and port from wg0.conf), to private LAN
#     ranges (router, DHCP, printers) and to multicast. DNS (port 53) to the
#     LAN is blocked as well, so if NetworkManager puts the router back as
#     resolver (Wi-Fi reconnect, DHCP change) lookups fail instead of going
#     to your ISP; "up" again fixes the resolver. ALLOW_LAN_DNS=1 or
#     VPN_DNS="" leaves LAN DNS open.
#     The switch matters when wg0 goes away or goes down (client exits,
#     interface deleted or downed): its routes vanish and traffic would fall
#     back to the uplink. The switch stays on then: no Internet until "up"
#     or "down". If only the server stops answering, wg0 and its routes
#     stay, so traffic goes into the dead tunnel and nothing leaks even
#     without the switch.
#     "up" lifts it for the few seconds of connecting, reconnecting or
#     switching servers, because the client must reach VyprVPN's login
#     servers. Not covered: Docker containers (their traffic goes through
#     FORWARD, not OUTPUT); a NIC that appears after "up" (USB tethering, a
#     dock): "check" reports it, run "up" again.
#     "killtest" proves it by dropping the tunnel on purpose; run it once
#     on each machine.
#
# ============================================================================

set -u

VERSION="1.1.1"
VPN="vyprvpn-wireguard-go"
VPN_BIN="/usr/local/bin/$VPN"
KNOWN_VERSION="0.2.2"
# Official checksums from the setup page, per CPU.
case "$(uname -m)" in
    aarch64|arm64)
        ARCH="arm64";  ELF_RE='ELF 64-bit.*aarch64'
        KNOWN_SHA256="2b861806a5ff8eab370951a2eb134e702f89bb5b04386f686344319718e8c706" ;;
    *)
        ARCH="x86_64"; ELF_RE='ELF 64-bit.*x86-64'
        KNOWN_SHA256="b882eaf0a5c8042e962dc8cbd4c0f35ae03500d329b4b10eef13c340df8951ca" ;;
esac
SERVER="${VPN_SERVER:-ca1}"
CONFIG="$HOME/.config/vyprvpn/config.yaml"
WG_CONF="/etc/wireguard/wg0.conf"
TUN_IFACE="$(basename "$WG_CONF" .conf)"
VPN_DNS="${VPN_DNS-1.1.1.1 9.9.9.9}"
# Per-user state (not /tmp: a fixed name there could be planted by others).
STATE_DIR="${XDG_RUNTIME_DIR:-$HOME/.cache}"
DNS_STATE="$STATE_DIR/vyprvpn-dns-dev"
LOCK="$STATE_DIR/vyprvpn.lock"

# ---------------------------------------------------------------- helpers ---

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARNING: $*" >&2; }

need_client() {
    command -v "$VPN" >/dev/null ||
        die "$VPN not installed. See: $0 help (INSTALL section)."
    [[ -f "$CONFIG" ]] ||
        die "$CONFIG missing. See: $0 help (INSTALL section)."
    # The config holds the account password: keep it private.
    if [[ -n "$(find "$CONFIG" -perm /077 2>/dev/null)" ]]; then
        chmod 600 "$CONFIG" && echo "[!] Fixed permissions on $CONFIG (now 600)."
    fi
}

# Interfaces to block IPv6 on: every physical NIC unless WAN_IFACES is set,
# so switching between cable and Wi-Fi doesn't open a hole.
IFACES=()
if [[ -n "${WAN_IFACES:-}" ]]; then
    read -r -a IFACES <<<"$WAN_IFACES"
else
    for dev in /sys/class/net/*; do
        [[ -e "$dev/device" ]] && IFACES+=("${dev##*/}")
    done
fi

# One up/down at a time: two at once would fight over the firewall rules.
lock() {
    mkdir -p "$STATE_DIR"
    exec 9>"$LOCK"
    flock -n 9 || die "Another vyprvpn.sh is running (up, down or killtest)."
}

# Current real uplink (main routing table; the VPN uses 0/1 + 128/1 routes,
# so the default route still points at the physical router while connected).
# Reads "ip -4 route show default"; prints "<router> <iface>" of the first
# default route that has both (a route without a router, e.g. a point-to-
# point modem, can't carry the PostUp route).
parse_uplink() {
    awk '{ g = ""; d = ""
           for (i = 1; i < NF; i++) { if ($i == "via") g = $(i+1); if ($i == "dev") d = $(i+1) }
           if (g != "" && d != "") { print g, d; exit } }'
}
default_gw()  { ip -4 route show default | parse_uplink | cut -d' ' -f1; }
default_dev() { ip -4 route show default | parse_uplink | cut -d' ' -f2; }

# Local check only: is the WireGuard interface there and up? (A downed
# interface loses its routes, so traffic would fall back to the uplink.)
tunnel_up() { [[ -n "$(ip link show dev "$TUN_IFACE" up 2>/dev/null)" ]]; }

# Asks the client, which also looks up your IP over the Internet. When the
# interface is gone we don't ask: with the IPv4 kill switch on that lookup
# would be blocked, and there is no tunnel anyway.
VPN_STATUS=""   # the client's last status output
vpn_connected() {
    VPN_STATUS=""
    tunnel_up || return 1
    VPN_STATUS=$("$VPN" status 2>/dev/null)
    grep -q "Connected State: true" <<<"$VPN_STATUS"
}
# Server id (e.g. ca1) from the last vpn_connected call.
connected_server() { sed -n 's/^Connected Server:[[:space:]]*//p' <<<"$VPN_STATUS" | head -1; }

# ---------------------------------------------------------------- servers ---

# Turns the client's "list" output into: id <TAB> name <TAB> region <TAB> status
parse_servers() {
    awk -F'|' '/Hostname:/ {
        for (i = 1; i <= NF; i++) { sub(/^[ \t-]*/, "", $i); sub(/[ \t]+$/, "", $i) }
        region = $1; sub(/^Region:[ \t]*/, "", region)
        name   = $2; sub(/^Name:[ \t]*/, "", name)
        id     = $3; sub(/^Hostname:[ \t]*/, "", id); sub(/\..*/, "", id)
        status = $5; sub(/^Status:[ \t]*/, "", status)
        print id "\t" name "\t" region "\t" status
    }'
}

# Finds one server in parse_servers output (stdin). $1 is an id ("de1"), a
# full name ("Germany") or part of a name ("new york"), any case.
# Prints the matching line. Returns 1 = no match, 3 = several (printed).
match_server() {
    awk -F'\t' -v w="${1,,}" '
        tolower($1) == w || tolower($2) == w { exact = $0 }
        index(tolower($2), w)                { part[++n] = $0 }
        END {
            if (exact != "") { print exact; exit 0 }
            if (n == 1)      { print part[1]; exit 0 }
            for (i = 1; i <= n; i++) print part[i]
            exit (n ? 3 : 1)
        }'
}

# Prints the server id to connect to, or exits with a message. When the
# list can't be loaded the name is passed on for the client to judge.
pick_server() {
    local servers line rc id name status
    servers=$("$VPN" list 2>/dev/null | parse_servers)
    if [[ -z "$servers" ]]; then
        warn "Could not load the server list; trying '$1' as given."
        echo "$1"; return 0
    fi
    line=$(match_server "$1" <<<"$servers"); rc=$?
    case $rc in
        0) IFS=$'\t' read -r id name _ status <<<"$line"
           [[ "$status" == HEALTHY ]] || warn "$id ($name) is reported as $status."
           echo "$id" ;;
        3) { echo "ERROR: '$1' matches several servers, pick one id:"
             awk -F'\t' '{printf "  %-5s %s\n", $1, $2}' <<<"$line"; } >&2
           return 1 ;;
        *) echo "ERROR: no server '$1'. See: ${0##*/} list" >&2
           return 1 ;;
    esac
}

# ------------------------------------------------------ IPv6 kill switch ---

ipv6_rule() { echo "ipv6 filter OUTPUT 0 -o $1 -j REJECT"; }

# firewalld is guarded by polkit ("admin password, kept for a while"),
# which keeps its own memory separate from sudo's. If a sudo session is
# already open (sudo_once), go through it, so the one password covers
# firewalld as well; otherwise let polkit ask.
have_sudo() { sudo -n true 2>/dev/null; }

fw() {
    if have_sudo; then
        sudo -n firewall-cmd "$@"
    else
        firewall-cmd "$@"
    fi
}

# Ask for the sudo password once, up front. Later sudo calls in this run,
# including the client's own "sudo wg-quick", reuse it.
sudo_once() {
    sudo -v || die "sudo failed (run it in a real terminal)."
}

direct_rules() { fw --direct --get-all-rules; }               # live
saved_rules()  { fw --permanent --direct --get-all-rules; }   # after reboot

protect_ipv6() {
    ((${#IFACES[@]})) || die "No physical interfaces found; set WAN_IFACES."
    local live saved iface rule
    live=$(direct_rules); saved=$(saved_rules)
    for iface in "${IFACES[@]}"; do
        rule=$(ipv6_rule "$iface")
        if grep -Fxq -- "$rule" <<<"$live"; then
            echo "[=] IPv6 kill switch already live on $iface."
        else
            echo "[+] Blocking IPv6 on $iface (live)..."
            # shellcheck disable=SC2086
            fw --direct --add-rule $rule >/dev/null ||
                die "Failed to add live rule on $iface."
        fi
        if grep -Fxq -- "$rule" <<<"$saved"; then
            echo "[=] IPv6 kill switch already saved for $iface."
        else
            echo "[+] Saving IPv6 block for $iface (survives reboot)..."
            # shellcheck disable=SC2086
            fw --permanent --direct --add-rule $rule >/dev/null ||
                die "Failed to save rule for $iface."
        fi
    done
}

unprotect_ipv6() {
    local line found=0 re='^ipv6 filter OUTPUT 0 -o [^[:space:]]+ -j REJECT$'
    # Remove every REJECT rule of ours (live and saved), even for interfaces
    # that are gone.
    while read -r line; do
        [[ "$line" =~ $re ]] || continue
        found=1
        echo "[-] Removing live:  $line"
        # shellcheck disable=SC2086
        fw --direct --remove-rule $line >/dev/null ||
            die "Failed to remove live rule: $line"
    done < <(direct_rules)
    while read -r line; do
        [[ "$line" =~ $re ]] || continue
        found=1
        echo "[-] Removing saved: $line"
        # shellcheck disable=SC2086
        fw --permanent --direct --remove-rule $line >/dev/null ||
            die "Failed to remove saved rule: $line"
    done < <(saved_rules)
    ((found)) || echo "[=] IPv6 kill switch is not active."
}

KS_UNVERIFIED=0   # set when check/status could not read the rules

# Prints per-interface state; returns 1 if any interface is uncovered.
# Read-only callers (status, check) pass "quiet": without an open sudo
# session they skip reading the rules instead of making polkit ask for a
# password. IPv6 is then covered by the live leak test; the IPv4 kill
# switch is reported as NOT VERIFIED.
show_killswitch() {
    local live saved iface rule l s rc=0
    if [[ "${1:-}" == quiet ]] && ! have_sudo; then
        echo "Rules not read (no open sudo session)."
        echo "IPv6: covered by the live leak test."
        echo "IPv4 kill switch: NOT VERIFIED (run 'sudo -v' first to check it)."
        KS_UNVERIFIED=1
        return 0
    fi
    live=$(direct_rules); saved=$(saved_rules)
    echo "IPv6 kill switch:"
    printf '%-10s %-12s %s\n' IFACE LIVE "SAVED (after reboot)"
    for iface in "${IFACES[@]}"; do
        rule=$(ipv6_rule "$iface")
        l="NOT ACTIVE"; s="NOT SAVED"
        grep -Fxq -- "$rule" <<<"$live"  && l="ACTIVE"
        grep -Fxq -- "$rule" <<<"$saved" && s="SAVED"
        printf '%-10s %-12s %s\n' "$iface" "$l" "$s"
        [[ "$l" == ACTIVE && "$s" == SAVED ]] || rc=1
    done
    local st ep; st=$(ks4_state "$live")
    echo "IPv4 kill switch (live only): ${st^^}"
    if [[ "$st" == off ]]; then
        # Connected but not on means the tunnel can drop and leak.
        if vpn_connected; then rc=1; fi
        return $rc
    fi
    # On for a different server than the tunnel uses: stale, the next
    # handshake to the real server would be blocked.
    if tunnel_up && ep=$(vpn_endpoint) && [[ "$st" != "on ${ep/ /:}" ]]; then
        echo "  MISMATCH: the tunnel uses ${ep/ /:} (run 'up' again)."; rc=1
    fi
    for iface in "${IFACES[@]}"; do
        grep -Fq -- "-o $iface -m comment --comment $KS4_TAG -j REJECT" <<<"$live" || {
            echo "  NOT COVERED: $iface (appeared after 'up'? run 'up' again)."; rc=1; }
    done
    return $rc
}

# ------------------------------------------------------ IPv4 kill switch ---

KS4_TAG="vyprvpn-ks4"   # comment on every IPv4 rule, so we only touch ours
KS4_ALLOW=(10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 169.254.0.0/16
           224.0.0.0/4 255.255.255.255/32)

# "ip port" of the VPN server, from the config the client just wrote.
vpn_endpoint() {
    local ep
    ep=$(sed -nE 's/^[[:space:]]*Endpoint[[:space:]]*=[[:space:]]*([0-9.]+):([0-9]+).*/\1 \2/p' \
         "$WG_CONF" 2>/dev/null | head -1)
    [[ -n "$ep" ]] || return 1
    echo "$ep"
}

# Rules for one NIC. firewalld keeps no fixed order inside one priority, so
# every step that must come before another has its own priority:
#   0  the VPN server (the tunnel itself; first, whatever its port is)
#   1  no DNS outside the tunnel, not even to the router (see NOTES)
#   2  the LAN and multicast
#   3  everything else: rejected
ks4_rules() {   # $1 iface, $2 server ip, $3 server port
    local net proto
    echo "ipv4 filter OUTPUT 0 -o $1 -d $2/32 -p udp --dport $3 -m comment --comment $KS4_TAG -j ACCEPT"
    if [[ -n "$VPN_DNS" && -z "${ALLOW_LAN_DNS:-}" ]]; then
        for proto in udp tcp; do
            echo "ipv4 filter OUTPUT 1 -o $1 -p $proto --dport 53 -m comment --comment $KS4_TAG -j REJECT"
        done
    fi
    for net in "${KS4_ALLOW[@]}"; do
        echo "ipv4 filter OUTPUT 2 -o $1 -d $net -m comment --comment $KS4_TAG -j ACCEPT"
    done
    echo "ipv4 filter OUTPUT 3 -o $1 -m comment --comment $KS4_TAG -j REJECT"
}

ks4_off() {
    local line n=0
    while read -r line; do
        [[ "$line" == "ipv4 filter OUTPUT "*"--comment $KS4_TAG "* ]] || continue
        # shellcheck disable=SC2086
        fw --direct --remove-rule $line >/dev/null ||
            die "Failed to remove IPv4 kill switch rule: $line"
        n=$((n + 1))
    done < <(direct_rules)
    ((n)) && echo "[-] IPv4 kill switch off ($n rules removed)."
    return 0
}

ks4_on() {
    ((${#IFACES[@]})) || die "No physical interfaces found; set WAN_IFACES."
    local ep ip port iface rule
    ep=$(vpn_endpoint) || die "No Endpoint in $WG_CONF; IPv4 kill switch NOT on."
    read -r ip port <<<"$ep"
    ks4_off >/dev/null   # start clean: the server may have changed
    for iface in "${IFACES[@]}"; do
        while read -r rule; do
            # shellcheck disable=SC2086
            fw --direct --add-rule $rule >/dev/null || {
                ks4_off
                die "Failed to add IPv4 kill switch rule: $rule"
            }
        done < <(ks4_rules "$iface" "$ip" "$port")
    done
    echo "[+] IPv4 kill switch on (${IFACES[*]}): only $ip:$port and the LAN outside the tunnel."
}

# Prints "on <ip:port>" or "off". $1 = the live rules, if already read;
# otherwise they are read here (needs a sudo session or polkit).
ks4_state() {
    local live="${1-}"
    (($#)) || live=$(direct_rules)
    if grep -q -- "--comment $KS4_TAG -j REJECT" <<<"$live"; then
        echo "on $(grep -o -- "-d [0-9.]*/32 -p udp --dport [0-9]*" <<<"$live" |
                   head -1 | awk '{sub("/32","",$2); print $2":"$NF}')"
    else
        echo off
    fi
}

# ------------------------------------------------------ PostUp route fix ---

# Write the current router into config.yaml so wg-quick's PostUp succeeds
# on whatever network we are on (home, office, hotspot...).
fix_postup_route() {
    local gw dev
    gw=$(default_gw); dev=$(default_dev)
    [[ -n "$gw" && -n "$dev" ]] || die "No default route - are you online?"

    # "replace", not "add": a route left over from a dropped tunnel must not
    # make the next connect fail.
    local want_up="  postup: ip route replace %s/32 via $gw dev $dev"
    local want_down="  postdown: ip route del %s/32"
    if grep -Fxq -- "$want_up" "$CONFIG" && grep -Fxq -- "$want_down" "$CONFIG"; then
        echo "[=] PostUp route already uses $gw ($dev)."
        return
    fi
    grep -Eq '^[[:space:]]*postup:' "$CONFIG" ||
        die "No 'postup:' line in $CONFIG (see INSTALL step 6)."
    grep -Eq '^[[:space:]]*postdown:' "$CONFIG" ||
        die "No 'postdown:' line in $CONFIG (see INSTALL step 6)."
    cp -p "$CONFIG" "$CONFIG.bak"
    sed -i -E \
        -e "s|^[[:space:]]*postup:.*|$want_up|" \
        -e "s|^[[:space:]]*postdown:.*|$want_down|" \
        "$CONFIG"
    echo "[+] PostUp route set to router $gw ($dev)."
}

# The encrypted packets must reach the VPN server through the real router,
# not through the tunnel they belong to. PostUp adds a host route for that,
# but NetworkManager removes routes it didn't add whenever it re-applies the
# connection: on our own DNS change ("nmcli device modify") and on a Wi-Fi
# reconnect. Without the route the tunnel swallows its own packets: no leak,
# but no Internet either.
endpoint_route_ok() {
    local ep ip
    ep=$(vpn_endpoint) || return 0
    read -r ip _ <<<"$ep"
    [[ "$(ip route get "$ip" 2>/dev/null | head -1)" != *"dev $TUN_IFACE"* ]]
}

# Put that route back if it is gone. Needs the open sudo session.
ensure_endpoint_route() {
    endpoint_route_ok && return 0
    local ep ip gw dev
    ep=$(vpn_endpoint) || return 0
    read -r ip _ <<<"$ep"
    gw=$(default_gw); dev=$(default_dev)
    [[ -n "$gw" && -n "$dev" ]] || { warn "No default route; can't restore the route to the VPN server."; return 1; }
    echo "[+] Restoring the route to the VPN server ($ip via $gw, $dev)."
    sudo -n ip route replace "$ip/32" via "$gw" dev "$dev" ||
        { warn "Could not restore the route to the VPN server."; return 1; }
}

# -------------------------------------------------------- DNS leak fix ---
# The client runs with ignoredns: true (wg-quick's DNS= needs a resolver
# setup this box doesn't have). Left alone, DNS goes to the LAN router and
# from there to your ISP, outside the tunnel. Instead we point the uplink at
# public resolvers, which are then reached through the tunnel. This uses
# "nmcli device modify", which only changes the running connection: the
# saved profile is untouched, and "device reapply" restores it.

# NetworkManager normally lets the logged-in user do this without sudo.
nm() { nmcli "$@" 2>/dev/null || sudo nmcli "$@"; }

dns_set() {
    [[ -n "$VPN_DNS" ]] || return 0
    local dev; dev=$(default_dev)
    [[ -n "$dev" ]] || return 0
    echo "[+] DNS on $dev -> $VPN_DNS (through the tunnel)"
    if nm device modify "$dev" ipv4.dns "$VPN_DNS" ipv4.ignore-auto-dns yes >/dev/null; then
        mkdir -p "$STATE_DIR"
        echo "$dev" >"$DNS_STATE"
        # Also drop resolvers announced over IPv6 (they are unreachable with
        # the IPv6 kill switch on and only slow lookups down). Best effort.
        nmcli device modify "$dev" ipv6.ignore-auto-dns yes >/dev/null 2>&1 || true
    else
        warn "Could not change DNS on $dev; DNS may leak."
    fi
}

dns_restore() {
    [[ -f "$DNS_STATE" ]] || return 0
    local dev; dev=$(<"$DNS_STATE")
    echo "[-] Restoring normal DNS on $dev"
    nm device reapply "$dev" >/dev/null || warn "Reapply on $dev failed."
    rm -f "$DNS_STATE"
}

# Returns 1 if any nameserver is reached outside the tunnel (or none is set).
show_dns() {
    local ns route rc=0 n=0
    while read -r _ ns _; do
        n=$((n + 1))
        route=$(ip route get "$ns" 2>/dev/null | head -1)
        printf '%-16s %s\n' "$ns" "${route:-no route}"
        [[ "$route" == *"dev $TUN_IFACE"* ]] || rc=1
        # A local stub (systemd-resolved, dnsmasq) hides the real resolvers.
        [[ "$ns" == 127.* || "$ns" == ::1 ]] &&
            echo "  local resolver: its upstream servers are not checked here."
    done < <(grep -E '^nameserver' /etc/resolv.conf)
    ((n)) || { echo "no nameserver in /etc/resolv.conf"; rc=1; }
    return $rc
}

# Two tries: a literal address (works even when DNS is broken, so a DNS
# failure can't pass for "blocked"), then a name.
ipv6_leak_test() {
    local ip
    if ip=$(curl -6 --fail --silent --max-time 5 \
                'https://[2606:4700:4700::1111]/cdn-cgi/trace' 2>/dev/null); then
        ip=$(sed -n 's/^ip=//p' <<<"$ip")
        echo "LEAK: IPv6 is reachable (${ip:-address unknown})"
        return 1
    fi
    if ip=$(curl -6 --fail --silent --max-time 5 https://api6.ipify.org 2>/dev/null); then
        echo "LEAK: IPv6 is reachable ($ip)"
        return 1
    fi
    echo "OK: IPv6 Internet is blocked."
}

# --------------------------------------------------------------- commands ---

# Connect to server id $1 and turn the IPv4 kill switch on.
connect_to() {
    fix_postup_route
    dns_set
    echo "[+] Connecting to $1..."
    if ! "$VPN" connect -server "$1" || ! vpn_connected; then
        dns_restore
        die "VyprVPN connection failed. No tunnel, IPv4 kill switch off: you are
       on your normal connection. ('sudo: a password is required' = run it
       in a real terminal; server names: '$0 list'.)"
    fi
    ks4_on
}

cmd_up() {
    local want="${1:-}" server current
    need_client
    echo "=== VyprVPN UP ==="

    sudo_once
    # Leak protection goes on *before* the tunnel.
    protect_ipv6

    # A tunnel that lost its route to the server (Wi-Fi reconnect) looks
    # dead; put the route back before asking whether we are connected.
    if tunnel_up; then ensure_endpoint_route; fi

    if vpn_connected; then
        current=$(connected_server)
        server="$current"
        if [[ -n "$want" ]]; then server=$(pick_server "$want") || exit 1; fi
        if [[ "$server" == "$current" || -z "$current" ]]; then
            echo "[=] VPN already connected${current:+ to $current}."
            # NetworkManager may have put the router's DNS back. Changing DNS
            # makes it re-apply the connection, which drops the route to the
            # VPN server: only touch DNS when needed, then restore the route.
            if show_dns >/dev/null; then
                echo "[=] DNS already goes through the tunnel."
            else
                dns_set
            fi
            ensure_endpoint_route
            ks4_on
        else
            echo "[-] Switching $current -> $server: disconnecting..."
            "$VPN" disconnect || true
            tunnel_up && die "Still connected to $current after disconnect."
            # The client must reach VyprVPN's servers to log in again.
            ks4_off
            connect_to "$server"
        fi
    else
        # The client must reach VyprVPN's servers to log in, so an old
        # switch (e.g. from a dropped tunnel) is lifted while connecting.
        ks4_off
        # After a dropped tunnel the client may still think it is connected
        # and refuse to connect again: clear that session first.
        if "$VPN" status 2>/dev/null | grep -q "Connected State: true"; then
            echo "[-] Clearing a stale session (tunnel is gone)..."
            "$VPN" disconnect >/dev/null 2>&1 || true
        fi
        server=$(pick_server "${want:-$SERVER}") || exit 1
        connect_to "$server"
    fi

    echo
    echo "[+] VPN status:"
    "$VPN" status
    echo
    echo "[+] IPv4 route:"
    ip route get 1.1.1.1
    echo
    echo "[+] Public IPv4:"
    curl -4 --fail --silent --show-error --max-time 10 https://icanhazip.com ||
        die "No Internet through the tunnel. The IPv4 kill switch is on, so
       nothing goes out directly either: run '$0 down' to get it back."
    echo
    echo "[+] IPv6 leak test:"
    ipv6_leak_test || return 1
    echo
    echo "[+] DNS:"
    show_dns || warn "DNS goes outside the tunnel."
    echo
    echo "=== VPN is UP and protected ==="
}

cmd_down() {
    need_client
    echo "=== VyprVPN DOWN ==="
    sudo_once

    # Tunnel already gone (dropped): lift the IPv4 kill switch first, so the
    # client can reach VyprVPN to close the session.
    tunnel_up || ks4_off

    if vpn_connected; then
        echo "[-] Disconnecting VyprVPN..."
        # VyprVPN docs: a "connection failure" message here is expected
        # (wg0 can't tell a deliberate drop). Judge by the real state.
        "$VPN" disconnect || true
        vpn_connected && warn "Still connected after disconnect!"
    else
        echo "[=] Tunnel is down."
        # The client may still hold a session from a dropped tunnel.
        "$VPN" disconnect >/dev/null 2>&1 || true
    fi
    dns_restore
    ks4_off

    echo
    echo "[+] Kill switches (IPv6 left on; '$0 unprotect' to remove it):"
    show_killswitch || true
    echo
    echo "[+] VPN status:"
    "$VPN" status || true
    echo
    echo "=== VPN is DOWN ==="
}

cmd_status() {
    need_client
    echo "=== VyprVPN STATUS ==="
    "$VPN" status
    echo
    echo "--- Uplink ---"
    echo "router $(default_gw) via $(default_dev)"
    echo
    echo "--- IPv4 route ---"
    ip route get 1.1.1.1
    if tunnel_up && ! endpoint_route_ok; then
        echo "The route to the VPN server is gone (the tunnel can't reach it). Run '$0 up'."
    fi
    echo
    echo "--- IPv6 route ---"
    ip -6 route get 2606:4700:4700::1111 2>&1 || true
    echo
    echo "--- DNS ---"
    show_dns || true
    echo
    echo "--- Kill switches ---"
    show_killswitch quiet || true
    echo
    echo "--- IPv6 leak test ---"
    ipv6_leak_test || true
    if have_sudo; then
        echo
        echo "--- Direct firewalld rules (live) ---"
        direct_rules
        echo "--- Direct firewalld rules (saved) ---"
        saved_rules
    fi
}

cmd_check() {
    need_client
    local rc=0
    echo "=== VPN LEAK CHECK ==="

    echo
    echo "--- VPN ---"
    if vpn_connected; then
        echo "$VPN_STATUS"
    else
        "$VPN" status || true
        echo "FAIL: VPN is not connected."; rc=1
    fi

    echo
    echo "--- Public IPv4 ---"
    curl -4 --fail --silent --max-time 10 https://icanhazip.com ||
        { echo "FAIL: no IPv4 connectivity."; rc=1; }
    echo
    echo "--- IPv4 route ---"
    ip route get 1.1.1.1
    if ! ip route get 1.1.1.1 | grep -q "dev $TUN_IFACE"; then
        echo "FAIL: IPv4 does not go through $TUN_IFACE."; rc=1
    fi
    if tunnel_up && ! endpoint_route_ok; then
        echo "FAIL: the route to the VPN server is gone (the tunnel can't reach it). Run '$0 up'."; rc=1
    fi

    echo
    echo "--- IPv6 ---"
    ipv6_leak_test || rc=1

    echo
    echo "--- DNS servers and their routes ---"
    show_dns || { echo "FAIL: DNS is reached outside $TUN_IFACE."; rc=1; }

    echo
    echo "--- Kill switches ---"
    show_killswitch quiet || rc=1

    echo
    if ((rc)); then
        echo "=== CHECK FAILED ==="
    elif ((KS_UNVERIFIED)); then
        echo "=== CHECK PASSED (IPv4 kill switch NOT VERIFIED: run 'sudo -v', then check) ==="
    else
        echo "=== CHECK PASSED ==="
    fi
    return $rc
}

cmd_list() {
    need_client
    local filter="${1:-}" out servers
    out=$("$VPN" list 2>&1)
    servers=$(parse_servers <<<"$out")
    if [[ -z "$servers" ]]; then
        head -5 <<<"$out" >&2
        die "No server list (offline? wrong login in $CONFIG? After a dropped
       tunnel the IPv4 kill switch blocks this: run '$0 up' or '$0 down')."
    fi
    if [[ -n "$filter" ]]; then
        servers=$(grep -i -F -- "$filter" <<<"$servers") ||
            die "No server matches '$filter'."
    fi
    printf '%-5s %-26s %-15s %s\n' ID NAME REGION STATUS
    awk -F'\t' '{printf "%-5s %-26s %-15s %s\n", $1, $2, $3, $4}' <<<"$servers"
    echo
    echo "$(wc -l <<<"$servers") server(s). Connect: ${0##*/} up <ID>   (cities: docs/SERVERS.md)"
}

cmd_version() {
    echo "vyprvpn.sh $VERSION"
    if command -v "$VPN" >/dev/null; then
        "$VPN" help 2>&1 | head -1
    else
        echo "$VPN: not installed"
    fi
    if command -v wg >/dev/null; then wg --version; else echo "wireguard-tools: not installed"; fi
}

cmd_install() {
    local src="${1:-$HOME/Downloads/vyprvpn-wireguard-go-$ARCH}" a
    echo "=== VyprVPN INSTALL ==="

    local c missing=()
    for c in firewall-cmd nmcli curl file flock sudo; do
        command -v "$c" >/dev/null || missing+=("$c")
    done
    ((${#missing[@]} == 0)) || die "Missing: ${missing[*]} (packages: firewalld NetworkManager curl file util-linux sudo)."
    systemctl is-active --quiet firewalld ||
        die "firewalld is not running (sudo systemctl enable --now firewalld)."

    echo "[1/4] wireguard-tools"
    if command -v wg-quick >/dev/null; then
        echo "      already installed."
    else
        if command -v dnf >/dev/null; then
            sudo dnf install -y wireguard-tools || die "dnf install failed."
        elif command -v apt-get >/dev/null; then
            sudo apt-get install -y wireguard-tools || die "apt-get install failed."
        else
            die "Install wireguard-tools (wg, wg-quick) with your package manager, then run install again."
        fi
    fi

    echo "[2/4] client binary -> $VPN_BIN"
    if [[ -f "$src" ]]; then
        file "$src" | grep -q "$ELF_RE" ||
            die "$src is not a Linux binary for this CPU ($ARCH)."
        if [[ "$(sha256sum "$src" | cut -d' ' -f1)" == "$KNOWN_SHA256" ]]; then
            echo "      checksum OK (official v$KNOWN_VERSION, $ARCH)."
        else
            warn "Checksum differs from v$KNOWN_VERSION - compare with the one on the
         setup page before trusting it (newer version?)."
            read -r -p "      Install anyway? [y/N] " a
            [[ "$a" == [yY]* ]] || die "Aborted."
        fi
        sudo install -m 755 "$src" "$VPN_BIN" || die "Copy failed."
        "$VPN_BIN" 2>&1 | head -1
    elif command -v "$VPN" >/dev/null; then
        echo "      $src not found; keeping installed $(command -v "$VPN")."
    else
        die "Download the client first (see '$0 help', INSTALL step 1), then:
       $0 install /path/to/vyprvpn-wireguard-go-$ARCH"
    fi

    echo "[3/4] $WG_CONF (writable by $USER)"
    sudo mkdir -p "$(dirname "$WG_CONF")"
    sudo chmod 711 "$(dirname "$WG_CONF")"
    sudo touch "$WG_CONF"
    sudo chown "$USER" "$WG_CONF"
    sudo chmod 600 "$WG_CONF"

    echo "[4/4] $CONFIG"
    if [[ -f "$CONFIG" ]]; then
        echo "      exists, left as is."
    else
        local user pass
        read -r -p "      VyprVPN account email: " user
        read -r -s -p "      VyprVPN password: " pass; echo
        # YAML single quotes: a literal ' is written as ''
        user=${user//\'/\'\'}; pass=${pass//\'/\'\'}
        mkdir -p "$(dirname "$CONFIG")"
        chmod 700 "$(dirname "$CONFIG")"
        (umask 077; cat >"$CONFIG" <<YAML
account:
  username: '$user'
  password: '$pass'

wireguard-config:
  filename: $WG_CONF
  wg-quick: true
  ignoredns: true
  postup: ip route replace %s/32 via $(default_gw) dev $(default_dev)
  postdown: ip route del %s/32
YAML
        )
        echo "      written (mode 600)."
    fi

    echo
    echo "Testing login with '$VPN list'..."
    local out
    out=$("$VPN" list 2>&1)
    grep -q "Region:" <<<"$out" || {
        echo "$out" | head -5
        die "Login failed - check the email and password in $CONFIG."
    }
    head -5 <<<"$out"
    echo "..."
    echo
    echo "=== Installed. Next: $0 up ==="
}

cmd_killtest() {
    local log="$HOME/vyprvpn-test.log" rc=0
    exec > >(tee "$log") 2>&1
    step() { echo; echo "##### $(date +%T) $*"; }
    sudo_once
    step "1. up (turns the IPv4 kill switch on)"
    cmd_up || die "up failed; test stopped."
    step "2. check (sudo session open, so the rules are read)"
    cmd_check || rc=1
    step "3. drop the tunnel on purpose, then try the Internet"
    sudo ip link set "$TUN_IFACE" down
    # By address (no DNS needed) and by name (needs a DNS lookup first).
    if curl -4 -sS -m 5 -o /dev/null https://1.1.1.1/cdn-cgi/trace; then
        echo "LEAK: a request by address went out without the tunnel"; rc=1
    else
        echo "BLOCKED: by address (expected)"
    fi
    if curl -4 -sS -m 5 https://icanhazip.com; then
        echo "LEAK: a request by name went out without the tunnel"; rc=1
    else
        echo "BLOCKED: by name (expected)"
    fi
    step "4. down (switch off, normal Internet back)"
    cmd_down
    if curl -4 -sS -m 5 -o /dev/null https://icanhazip.com; then
        echo "Internet OK after down"
    else
        echo "No Internet after down!"; rc=1
    fi
    step "5. up again"
    cmd_up || rc=1
    step "done (log: $log)"
    if ((rc)); then echo "=== KILLTEST FAILED ==="; else echo "=== KILLTEST PASSED ==="; fi
    return $rc
}

cmd_help() {
    # Print the header comment block.
    sed -n '3,/^[^#]/{/^[^#]/d;s/^# \{0,1\}//;p}' "$0"
}

main() {
    case "${1:-}" in
        up)        shift; lock; cmd_up "$@" ;;
        down)      lock; cmd_down ;;
        status)    cmd_status ;;
        check)     cmd_check ;;
        list)      shift; cmd_list "$@" ;;
        protect)   lock; sudo_once; protect_ipv6 ;;
        unprotect) lock; sudo_once; unprotect_ipv6 ;;
        install)   shift; cmd_install "$@" ;;
        killtest)  lock; cmd_killtest ;;
        version|-V|--version) cmd_version ;;
        help|-h|--help) cmd_help ;;
        *)
            echo "Usage: ${0##*/} {up [server]|down|status|check|list [text]|protect|unprotect|install [file]|killtest|version|help}" >&2
            exit 1 ;;
    esac
}

# Run only when executed, not when sourced (tests/test.sh sources this file).
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
