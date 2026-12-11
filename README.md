# vyprvpn.sh

[![ci](https://github.com/troshenkov/vyprvpn/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/troshenkov/vyprvpn/actions/workflows/ci.yml)
[![version](https://img.shields.io/badge/version-1.1.1-blue)](CHANGELOG.md)
[![bash](https://img.shields.io/badge/bash-4.4%2B-4EAA25?logo=gnubash&logoColor=white)](vyprvpn.sh)
[![RHEL family](https://img.shields.io/badge/RHEL%20%7C%20Rocky%20%7C%20Alma%209%20%7C%20Fedora-supported-2ea44f?logo=redhat&logoColor=white)](docs/INSTALL.md)
[![Debian and Ubuntu](https://img.shields.io/badge/Debian%20%7C%20Ubuntu-unit--tested%20in%20CI%2C%20needs%20firewalld-blue?logo=ubuntu&logoColor=white)](docs/INSTALL.md)
[![client](https://img.shields.io/badge/vyprvpn--wireguard--go-0.2.2-informational)](docs/SERVICE.md)
[![servers](https://img.shields.io/badge/servers-73%20zones-success)](docs/SERVERS.md)
[![license](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

A bash wrapper around VyprVPN's official Linux client (`vyprvpn-wireguard-go`). The client connects; this script closes the leaks it leaves open:

| Without the script | With it |
|---|---|
| The tunnel is IPv4-only, so IPv6 traffic goes around the VPN with your real address | **IPv6 kill switch**: all IPv6 out of the physical network cards is blocked, permanently, across reboots |
| If the tunnel drops, traffic silently continues over your normal connection | **IPv4 kill switch** while connected: nothing leaves except to the VPN server and your LAN |
| DNS lookups keep going to your router, and from there to your ISP | **DNS through the tunnel**, and DNS to the router blocked while connected |
| The router's address is typed into a config file, so it breaks on another network | **Rewritten on every connect** for the network you're on |
| No way to tell whether anything leaks | **`check`** tests IPv4, IPv6, DNS and the firewall rules; **`killtest`** drops the tunnel on purpose |

It also switches servers in one command, takes server names (`up germany`), and asks for your password once per run instead of three times.

> **Not an official VyprVPN product.** A personal project with no warranty: read [Status](#status) before you rely on it.

## Quick start

You need a VyprVPN account and the client binary from [VyprVPN's setup page](https://support.vyprvpn.com/hc/en-us/articles/43750934530317) (links at the bottom of that page).

```
git clone https://github.com/troshenkov/vyprvpn.git
cd vyprvpn
mkdir -p ~/bin && ln -s "$PWD/vyprvpn.sh" ~/bin/vyprvpn.sh

vyprvpn.sh install ~/Downloads/vyprvpn-wireguard-go-x86_64
vyprvpn.sh up              # connect (default: ca1, Canada)
vyprvpn.sh check           # leak test
vyprvpn.sh killtest        # once per machine: proves the kill switch, cuts the Internet for a few seconds
vyprvpn.sh down
```

Details: [docs/INSTALL.md](docs/INSTALL.md).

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

Settings are environment variables: `VPN_SERVER`, `WAN_IFACES`, `VPN_DNS`, `ALLOW_LAN_DNS`. See [docs/SCRIPT.md](docs/SCRIPT.md#settings).

## Requirements

- Linux with **firewalld** (running) and **NetworkManager**. Both kill switches are firewalld rules and the DNS fix uses `nmcli`.
- `wireguard-tools`, `curl`, `file`, `flock`, `sudo`, bash 4.4 or newer.
- A VyprVPN account and VyprVPN's client, v0.2.2.

RHEL, Rocky and Alma 9 and Fedora have all of this by default. Debian and Ubuntu need firewalld installed in place of `ufw`; see [docs/INSTALL.md](docs/INSTALL.md#debian-and-ubuntu).

## Status

Version 1.1.1. What has and hasn't been tested:

| | |
|---|---|
| Real use | one machine, Rocky Linux 9: `up`, `down`, `check`, `status`, `list`, the IPv6 kill switch across a reboot, the DNS fix |
| Kill switch test | `killtest` passed on that machine with 1.1.1 (2026-12-10): with the tunnel dropped, requests by address and by name were both blocked; `down` brought the normal connection back; `up` reconnected |
| CI | shellcheck, and 31 unit checks of parsing and firewall rule generation on RHEL 9 (UBI), Rocky 9, Alma 9, Fedora, Debian 12, Ubuntu 22.04 and 24.04. CI applies no firewall rules and makes no connection |
| Also run there | switching servers with `up de1` from `ca1`; `up` after a Wi-Fi reconnect (it reconnected; the in-place repair was added afterwards) |
| **Not yet verified** | the in-place repair after a Wi-Fi reconnect (route and resolver restored without reconnecting) |
| Never run | on Debian or Ubuntu, or on arm64 |

One machine is not proof for yours: run `vyprvpn.sh killtest` before you trust the IPv4 kill switch, and please report the result.

Known limits, in short: the IPv4 kill switch is off for a few seconds while connecting; Docker containers aren't covered; the LAN stays reachable; no auto-reconnect. Full list: [docs/SCRIPT.md](docs/SCRIPT.md#limits).

## Documentation

| | |
|---|---|
| [docs/INSTALL.md](docs/INSTALL.md) | requirements, install, update, remove |
| [docs/SCRIPT.md](docs/SCRIPT.md) | every command, how the kill switches and DNS fix work, limits, troubleshooting |
| [docs/SERVICE.md](docs/SERVICE.md) | the VyprVPN service and its client: commands, `config.yaml`, what it doesn't do |
| [docs/SERVERS.md](docs/SERVERS.md) | all 73 server zones: ID, country, city, hostname |
| [CHANGELOG.md](CHANGELOG.md) | what changed |
| [CONTRIBUTING.md](CONTRIBUTING.md) | reporting problems, tests, pull requests |
| [SECURITY.md](SECURITY.md) | reporting a leak or other security bug |

`vyprvpn.sh help` prints the short version of all of it.

## Licence and disclaimer

[MIT](LICENSE). The software is provided as is, without warranty of any kind. A VPN wrapper can fail in ways that expose your real address; verify it on your own machine with `check` and `killtest`.

This project is not affiliated with, endorsed by or supported by VyprVPN. VyprVPN is a trademark of its owner. The client binary is not included or redistributed here: you download it from VyprVPN.
