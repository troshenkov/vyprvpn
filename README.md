# vyprvpn.sh

A bash wrapper around VyprVPN's official Linux client (`vyprvpn-wireguard-go`) for RHEL, Rocky, Alma 9 and Fedora. The client connects; this script closes the leaks it leaves open:

- **IPv6 kill switch.** The tunnel is IPv4-only, so without it IPv6 traffic goes around the VPN. Permanent, survives reboots.
- **IPv4 kill switch** while connected. If the tunnel drops, nothing goes out directly.
- **DNS leak fix.** Lookups go through the tunnel, and DNS to the router is blocked while connected.
- **The route to whatever router you're on**, so it works at home, at work and on a hotspot without editing files.
- **Leak checks**, and a test that drops the tunnel on purpose.

## Quick start

```
ln -s "$PWD/vyprvpn.sh" ~/bin/vyprvpn.sh
vyprvpn.sh install ~/Downloads/vyprvpn-wireguard-go-x86_64    # client from VyprVPN's site
vyprvpn.sh up              # connect (default: ca1, Canada)
vyprvpn.sh check           # leak test
vyprvpn.sh down
```

## Commands

| Command | Does |
|---|---|
| `up [server]` | protections on, connect. `up de1`, `up germany`, `up "new york"`. Switches if connected elsewhere |
| `down` | disconnect, DNS back, IPv4 kill switch off (IPv6 stays blocked) |
| `status` | tunnel, routes, DNS, kill switches |
| `check` | leak test, exit 1 on a leak |
| `list [text]` | servers with health: `list europe`, `list us` |
| `protect` / `unprotect` | IPv6 kill switch on / off, live and saved |
| `install [file]` | first-time setup |
| `killtest` | drop the tunnel on purpose and prove nothing leaks |
| `version`, `help` | versions; the built-in manual |

Settings (environment): `VPN_SERVER`, `WAN_IFACES`, `VPN_DNS`, `ALLOW_LAN_DNS`.

## Documentation

| | |
|---|---|
| [docs/INSTALL.md](docs/INSTALL.md) | requirements, install, update, remove |
| [docs/SCRIPT.md](docs/SCRIPT.md) | every command, how the kill switches and DNS fix work, limits, troubleshooting |
| [docs/SERVICE.md](docs/SERVICE.md) | the VyprVPN service and its client: commands, `config.yaml`, what it doesn't do |
| [docs/SERVERS.md](docs/SERVERS.md) | all 73 server zones: ID, country, city, hostname |
| [CHANGELOG.md](CHANGELOG.md) | what changed |

`vyprvpn.sh help` prints the short version of all of it.

## Needs

firewalld (running), NetworkManager, `curl`, `file`, `flock`, `sudo`, `wireguard-tools`, and a VyprVPN account. Not an official VyprVPN product.
