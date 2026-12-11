# `vyprvpn.sh` reference

Version 1.1.1. What each command does, how the protections work, what they don't cover, and what to do when something goes wrong. The service and the client underneath are in [SERVICE.md](SERVICE.md); setup is in [INSTALL.md](INSTALL.md).

## What it adds to the client

| Protection | State | In short |
|---|---|---|
| IPv6 kill switch | permanent, until `unprotect` | all IPv6 out of every physical NIC is rejected |
| IPv4 kill switch | only while connected | a physical NIC may send only to the VPN server and the LAN |
| DNS fix | only while connected | resolver set to public DNS, reached through the tunnel; DNS to the LAN blocked |
| Router route | every `up` | the PostUp route is rewritten for the network you're on |
| Leak checks | `check`, `status`, `killtest` | IPv4 route, IPv6, DNS, firewall rules |

## Commands

| Command | Does | Password |
|---|---|---|
| `up [server]` | protections on, connect. Default server `ca1` | sudo, once |
| `down` | disconnect, DNS back, IPv4 kill switch off. IPv6 stays blocked | sudo, once |
| `status` | tunnel, routes, DNS, kill switches, IPv6 test | never |
| `check` | leak test. Exit 1 on a leak or when not connected | never |
| `list [text]` | servers with health, optionally filtered | never |
| `protect` | IPv6 kill switch on, live and saved | sudo, once |
| `unprotect` | IPv6 kill switch off, live and saved | sudo, once |
| `install [file]` | first-time setup | sudo |
| `killtest` | drops the tunnel on purpose to prove the IPv4 kill switch | sudo, once |
| `version` | script, client and WireGuard tool versions | never |
| `help` | built-in manual | never |

Exit code 0 means fine; 1 means an error, a failed check or a leak. Only one `up`, `down`, `protect`, `unprotect` or `killtest` runs at a time; a second one stops with a message.

### `up [server]`

The server is an ID or a name, in any case: `up de1`, `up germany`, `up "new york"`. Part of a name is enough when only one server matches; `up usa` lists the eight U.S. servers and stops. Zones are in [SERVERS.md](SERVERS.md).

What happens, in order:

1. Asks for the sudo password.
2. IPv6 kill switch on (already on after the first time).
3. Looks at the current state:
   - **Not connected:** lifts an old IPv4 kill switch, clears a stale session, checks the server name against VyprVPN's list, rewrites the PostUp route for the current router, sets DNS, connects, turns the IPv4 kill switch on.
   - **Connected to the server you asked for** (or you gave none): leaves the tunnel alone, restores the route to the VPN server if it is gone, fixes DNS if a resolver is outside the tunnel, and re-applies the IPv4 kill switch. This is the repair command after a Wi-Fi reconnect or a new NIC.
   - **Connected to another server:** disconnects, then connects to the new one.
4. Prints status, route, public IP, IPv6 test and DNS.

During connecting and switching the IPv4 kill switch is off for a few seconds, because the client has to reach VyprVPN's API over the normal connection. See [Limits](#limits).

### `down`

Disconnects, restores the saved DNS settings, removes the IPv4 kill switch. If the tunnel already dropped, it lifts the kill switch first so the client can close its session. The IPv6 block stays; that's what `unprotect` is for.

### `check` and `status`

`check` is the pass/fail test: connected, IPv4 routed through `wg0`, public IP reachable, IPv6 unreachable, every nameserver routed through `wg0`, kill switch rules in place. `status` shows the same things without judging, plus the raw firewall rules.

Neither asks for a password. Reading firewall rules needs root, so without an open sudo session they skip that part and say `IPv4 kill switch: NOT VERIFIED`. To include it:

```
sudo -v && vyprvpn.sh check
```

With the rules readable, `check` also fails when the IPv4 kill switch is off while connected, when it was set for a different server than the tunnel uses, or when a NIC isn't covered.

### `list [text]`

```
$ vyprvpn.sh list nether
ID    NAME                       REGION          STATUS
eu1   Netherlands                Europe          HEALTHY
```

The list comes live from VyprVPN, so it needs a working connection (with or without the tunnel).

### `killtest`

Proves the IPv4 kill switch on this machine. Five steps: `up`; `check`; set `wg0` down and try the Internet by address and by name (both must fail); `down` and confirm the Internet is back; `up` again. Everything goes to `~/vyprvpn-test.log`, ending in `KILLTEST PASSED` or `KILLTEST FAILED`. Run it in a real terminal; the Internet is off for a few seconds.

## Settings

Environment variables, per run or exported in `~/.bashrc`:

| Variable | Default | Meaning |
|---|---|---|
| `VPN_SERVER` | `ca1` | server for `up` without an argument |
| `WAN_IFACES` | every physical NIC | interfaces both kill switches cover, e.g. `"eth0 wlan0"` |
| `VPN_DNS` | `1.1.1.1 9.9.9.9` | resolvers while connected. Empty = leave DNS alone |
| `ALLOW_LAN_DNS` | unset | `1` = don't block DNS to the LAN while connected (for a resolver on your LAN) |

`VPN_DNS`, `ALLOW_LAN_DNS` and `WAN_IFACES` shape the firewall rules when `up` runs, so set them for `up`, not for `check`.

## Files

| Path | What |
|---|---|
| `vyprvpn.sh` | the script. `~/bin/vyprvpn.sh` is a symlink to it |
| `/usr/local/bin/vyprvpn-wireguard-go` | VyprVPN's client |
| `~/.config/vyprvpn/config.yaml` | login and WireGuard options, mode 600. `up` rewrites `postup`/`postdown` and keeps the previous file as `config.yaml.bak` |
| `/etc/wireguard/wg0.conf` | written by the client on every connect. Don't edit |
| `/etc/firewalld/direct.xml` | the saved IPv6 rules |
| `$XDG_RUNTIME_DIR/vyprvpn-dns-dev` | which NIC had its DNS changed, so `down` can restore it |
| `$XDG_RUNTIME_DIR/vyprvpn.lock` | one run at a time |
| `~/vyprvpn-test.log` | last `killtest` |

## How the protections work

### IPv6 kill switch

One firewalld direct rule per physical NIC:

```
ipv6 filter OUTPUT 0 -o <nic> -j REJECT
```

It is written twice: to the running firewall and to firewalld's saved configuration, so it survives reboots and `firewall-cmd --reload`. All IPv6 leaving a physical NIC is rejected, LAN included; loopback and virtual interfaces are untouched. "Physical" means the interface has a `device` entry under `/sys/class/net`, which covers wired, Wi-Fi and USB adapters and leaves out bridges, Docker and `wg0`.

It is permanent on purpose: the VPN never carries IPv6, so there is no moment when letting it out is right. `unprotect` removes every such rule, also for NICs that no longer exist.

### IPv4 kill switch

While connected, each physical NIC gets these rules, in this order:

| Priority | Rule | Why |
|---|---|---|
| 0 | allow UDP to the VPN server's address and port | the tunnel itself |
| 1 | reject port 53, UDP and TCP | no DNS outside the tunnel |
| 2 | allow `10/8`, `172.16/12`, `192.168/16`, `169.254/16`, multicast, broadcast | router, DHCP, printers, other LAN machines |
| 3 | reject everything else | the kill switch |

Traffic into `wg0` isn't touched: the rules name physical NICs only. As long as the tunnel is up, nothing changes. When `wg0` disappears or goes down, its routes go with it, the system falls back to the default route, and rule 3 rejects the packets. Programs get an immediate error instead of a silent leak. It stays that way until `up` or `down`.

The server's address and port are read from `wg0.conf` after each connect. Every rule carries the comment `vyprvpn-ks4`; the script only ever removes rules with that comment.

It is live only, never saved: a reboot clears it, so the machine can't come up with no tunnel and no Internet.

### DNS

The client is set to `ignoredns: true`, so by itself it changes nothing and lookups keep going to the router, which usually passes them to the ISP. `up` changes the running connection with `nmcli device modify`: resolvers become `VPN_DNS` and the ones from DHCP are ignored. Those addresses are public, so they're routed through the tunnel. The saved NetworkManager profile isn't touched; `down` restores it with `nmcli device reapply`.

NetworkManager puts the router back as resolver whenever the connection is re-activated (Wi-Fi reconnect, cable re-plugged). Priority 1 above exists for that moment: lookups fail instead of leaking. `check` shows it as DNS outside the tunnel; `up` repairs it.

### The route to the VPN server

The tunnel's own encrypted packets have to leave through the real router. PostUp adds a host route for the server's address to make that happen. NetworkManager removes routes it didn't add whenever it re-applies a connection, and it does that on a Wi-Fi reconnect and also in answer to the script's own DNS change. Without the route the tunnel sends its packets into itself: nothing leaks, but nothing works either.

So the DNS change is made before connecting, when there is no such route yet. On a tunnel that is already up, `up` first puts the route back, changes DNS only if a resolver is outside the tunnel, and then puts the route back again. It does this before asking the client for the connection state, because the client needs working DNS to reach VyprVPN. `check` and `status` report a missing route.

### One password per run

firewalld is guarded by polkit, which remembers a password separately from sudo, and the client calls `sudo wg-quick` on its own. Left alone that's three prompts per connect. The script runs `sudo -v` once and sends its firewalld calls through `sudo`, so everything rides on one sudo session.

## Limits

- **Connecting is unprotected for a few seconds.** `up` lifts the IPv4 kill switch while the client logs in, also when switching servers and when reconnecting after a drop. Programs that are running can reach the Internet directly in that window. If that matters, close them before `up`.
- **Docker containers aren't covered.** Their traffic is forwarded, not sent by the host, so the OUTPUT rules don't see it.
- **A NIC that appears after `up`** (USB tethering, a dock) isn't covered by the IPv4 kill switch until the next `up`. `check` with sudo reports it. The IPv6 block has the same gap until `up` or `protect`.
- **The LAN stays reachable** outside the tunnel, by design. Anything on your local network sees your real LAN address.
- **A local resolver hides its upstream.** If `/etc/resolv.conf` points at `127.0.0.53` or similar (systemd-resolved, dnsmasq), `check` can't see where lookups really go and reports DNS as outside the tunnel.
- **Programs with their own DNS** (browsers with DNS over HTTPS) don't use the system resolver. Their lookups still go through the tunnel like any other traffic.
- **No auto-reconnect.** After a drop the kill switch holds and you run `up`.
- **Needs firewalld and NetworkManager.** No support for plain nftables/iptables setups or for systemd-networkd.

## Troubleshooting

| Symptom | Cause | Do |
|---|---|---|
| No Internet at all, `wg0` gone | the tunnel dropped and the IPv4 kill switch is holding | `vyprvpn.sh up` to reconnect, or `down` for the normal connection |
| Tunnel is up but nothing loads; `check` says the route to the VPN server is gone | NetworkManager re-applied the connection (Wi-Fi reconnect) and dropped the route | `vyprvpn.sh up` |
| Names don't resolve, but `ping 1.1.1.1` works | NetworkManager put the router's DNS back and the DNS block is holding | `vyprvpn.sh up` |
| `check` says DNS is reached outside `wg0` | same, or `/etc/resolv.conf` points at a local resolver | `vyprvpn.sh up`; see Limits |
| `no server 'nl1'` | the Netherlands is `eu1` | `vyprvpn.sh list nether` |
| `sudo failed (run it in a real terminal)` | no terminal to type the password into (cron, an IDE task, an AI agent) | run it in a terminal |
| `VyprVPN connection failed` | wrong login, VyprVPN unreachable, or `wg-quick` failed | read the client's lines above the error; `vyprvpn.sh list` tests the login |
| `Could not load the server list` | offline or API down | the name is passed to the client as typed; if it fails, check the connection |
| `Another vyprvpn.sh is running` | a second `up`/`down` at the same time | wait for the first |
| "connection failure" printed during `down` | the client's normal notice on disconnect | nothing; the script judges by the real state |
| `IPv4 kill switch: NOT VERIFIED` | no open sudo session, rules not read | `sudo -v`, then `check` |
| `MISMATCH` or `NOT COVERED` in `check` | kill switch set for another server, or a new NIC | `vyprvpn.sh up` |
| `No default route - are you online?` | no network, or the uplink has no router address (some modems) | connect to a network first |
| A site still shows your real IPv6 | the IPv6 block was removed | `vyprvpn.sh protect` |
| IPv6 still dead after uninstalling | IPv6 rules still saved | `vyprvpn.sh unprotect` before removing the script, or delete the rules from `/etc/firewalld/direct.xml` and reload firewalld |

## Development

```
shellcheck -x vyprvpn.sh tests/test.sh
tests/test.sh
```

`tests/test.sh` sources the script and tests the parts that need no root, network or account: server list parsing and matching, uplink parsing, endpoint parsing, firewall rule generation.

GitHub Actions runs shellcheck once and the tests on seven images on every push and pull request: RHEL 9 (UBI), Rocky 9, Alma 9, Fedora, Debian 12, Ubuntu 22.04 and 24.04. That covers each distribution's bash, awk (GNU awk and mawk), sed and grep. It does not apply firewall rules or connect: anything that touches the firewall or the tunnel is tested by hand with `killtest`.

More in [CONTRIBUTING.md](../CONTRIBUTING.md).
