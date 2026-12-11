# Security

This script exists to stop traffic leaking around a VPN, so a way to make it leak is a security bug. So is anything that lets another local user or program gain root or read the VyprVPN password through it.

## Reporting

Please report privately, not in a public issue: on the repository page, **Security → Report a vulnerability**. Include the distribution and version, the output of `vyprvpn.sh version`, and the steps that show the leak (`vyprvpn.sh check` output helps).

This is a personal project maintained in spare time. Expect an answer within about a week.

Problems in VyprVPN's own client or service go to VyprVPN: <https://support.vyprvpn.com>.

## What is and isn't covered

The limits the script documents are known and are not vulnerabilities by themselves: see [docs/SCRIPT.md, Limits](docs/SCRIPT.md#limits). The main ones:

- the IPv4 kill switch is off for a few seconds while connecting or switching servers
- Docker containers are not covered
- the LAN stays reachable outside the tunnel
- a network card added after `up` is not covered until the next `up`

## Things to know before you trust it

- The VyprVPN password is stored in plain text in `~/.config/vyprvpn/config.yaml` (mode 600). That is how VyprVPN's client works.
- `/etc/wireguard/wg0.conf` is writable by your user and `wg-quick` runs its PostUp line as root. That is also VyprVPN's design. Never add a passwordless sudo rule for `wg-quick`: it would give root to anything running as you.
- `vyprvpn.sh install` checks the client download against the checksum VyprVPN publishes, for v0.2.2 only. For any other version, compare the checksum with VyprVPN's setup page yourself.
