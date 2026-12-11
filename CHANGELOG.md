# Changelog

## 1.1.1 (2026-12-10)

### Fixed

- **`up` on a connected tunnel killed it.** Found by the first `killtest` run. In 1.1.0, `up` while already connected re-applied the DNS settings. NetworkManager answers a DNS change by re-applying the whole connection, and that removes routes it didn't add, including the host route to the VPN server that PostUp created. The tunnel then sent its own encrypted packets into itself: nothing leaked, but nothing worked, and `killtest` stopped at step 1 with "No Internet through the tunnel". Now `up` changes DNS only when a resolver is actually outside the tunnel, and puts the route to the server back afterwards.
- **A Wi-Fi reconnect left the tunnel dead** for the same reason (the route goes when the connection is re-activated), and the router came back as resolver, which the kill switch blocks. `up` now restores the route and the resolver before it asks the client whether it is connected, so it repairs the tunnel with the kill switch on instead of reconnecting with it lifted.

### Added

- `check` fails, and `status` says so, when the route to the VPN server is gone. No sudo needed.
- Three more unit checks (31).

### Tested

`killtest` passed with this version on Rocky Linux 9: the kill switch held with the tunnel dropped (blocked by address and by name), `down` restored the normal connection, `up` reconnected, and `check` with the firewall rules read passed. That run also exercised the new rule order, the DNS block and `ip route replace` from 1.1.0. Server switching (`up de1` from `ca1`) worked on the same machine afterwards, and so did `up` after a Wi-Fi reconnect, though by a full reconnect: the in-place repair described above was added after that run and has not run yet.

### Also in this release (no change to behaviour)

- Licence (MIT), `SECURITY.md`, `CONTRIBUTING.md`.
- README rewritten: what the script changes, requirements, an honest status section, badges.
- `docs/INSTALL.md`: Debian and Ubuntu section, HTTPS clone address.
- CI: the unit tests run on RHEL 9 (UBI), Rocky 9, Alma 9, Fedora, Debian 12, Ubuntu 22.04 and 24.04; manual trigger; `actions/checkout` v7.
- Examples use generic addresses and interface names.

## 1.1.0 (2026-12-10)

Review of 1.0.0, fixes and additions. The firewall and tunnel changes are not yet run on a real connection: see "Needs a run" at the end.

### Fixed

- **Leftover route broke reconnecting.** PostUp used `ip route add`, which fails when the route to the VPN server is still there after a dropped tunnel, and `wg-quick` then refuses to bring the tunnel up. Now `ip route replace`.
- **Wrong router on uplinks without one.** The router address was read as the third word of the default route, which is the interface name on a point-to-point link. Router and interface are now read by keyword, from the same route.
- **"Already connected" didn't repair DNS.** After a Wi-Fi reconnect NetworkManager puts the router's DNS back; a second `up` re-applied the kill switch but not the resolver. Now it does both.
- **IPv6 test could pass on broken DNS.** It looked up a name first; if the lookup failed, the result read "blocked". It now tries a literal IPv6 address first.
- **State file in `/tmp`.** Without `XDG_RUNTIME_DIR` the DNS state went to a fixed name in `/tmp`, where another user could plant it. Now `~/.cache`.
- `check` asked the client for status twice. `killtest` always exited 0. An empty `/etc/resolv.conf` passed the DNS check. A missing `postdown:` line was silently ignored.

### Added

- **DNS to the LAN is blocked while connected** (IPv4 kill switch, port 53). If the resolver falls back to the router, lookups fail instead of going to the ISP. `ALLOW_LAN_DNS=1` turns it off.
- **`up <server>` switches servers** when connected to another one.
- **Server names:** `up germany`, `up "new york"`. The name is checked against VyprVPN's list before anything is torn down; an unknown or ambiguous name stops with the candidates.
- **`list [text]`:** a compact table with health, filtered by text.
- **`check` with sudo** also fails when the IPv4 kill switch is set for a different server than the tunnel uses, or a NIC isn't covered.
- **`version`** command; `killtest` tests by address and by name and ends in PASSED/FAILED with an exit code.
- **One run at a time** (`flock`) for commands that change the firewall.
- **arm64** checksum and binary check in `install`; `apt-get` as well as `dnf`.
- `tests/test.sh` (28 checks, no root needed) and a GitHub Actions workflow running shellcheck and the tests.
- Documentation: `docs/INSTALL.md`, `docs/SCRIPT.md`, `docs/SERVICE.md`, `docs/SERVERS.md`.

### Needs a run

Tested: lint, the 28 unit checks, and `list`, `check`, `status`, `version`, `help` against a live `ca1` connection. Not run, because they need the sudo password in a terminal: the new firewall rule order and DNS block, server switching, `ip route replace`, the lock, and `install` on arm64 or with `apt-get`. `vyprvpn.sh killtest` covers the first four.

## 1.0.0 (2026-12-10)

First version in git: `up`, `down`, `status`, `check`, `list`, `protect`, `unprotect`, `install`, `killtest`; permanent IPv6 kill switch, live IPv4 kill switch, DNS fix, PostUp route rewrite, one password per run.
