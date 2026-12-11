# The VyprVPN service and its Linux client

What VyprVPN gives you on Linux, how its official client works, and where it stops. `vyprvpn.sh` is built on top of this; its own reference is [SCRIPT.md](SCRIPT.md).

Facts here come from two places, both read on 2026-12-10: VyprVPN's support pages (linked below) and the client itself (v0.2.2) running on Rocky Linux 9. Where the support pages say nothing, the text says "observed".

## The service

VyprVPN is a commercial VPN service (the client's hostnames still carry the name of Golden Frog, the company that built it). One account (email and password) gives access to 73 server locations; see [SERVERS.md](SERVERS.md). On Linux, VyprVPN offers a WireGuard command-line client, which this project uses, and separate guides for OpenVPN.

| Support page | What's on it |
|---|---|
| [VyprVPN WireGuard Go Client](https://support.vyprvpn.com/hc/en-us/articles/43814149850765) | using the client: commands, disconnect note, IPv6 note |
| [VyprVPN WireGuard Go Client Setup](https://support.vyprvpn.com/hc/en-us/articles/43750934530317) | downloads, checksums, install steps, `config.yaml` |
| [What are the VyprVPN server addresses?](https://support.vyprvpn.com/hc/en-us/articles/360037728912) | all server locations and hostnames |
| [How do I disable IPv6 on Linux?](https://support.vyprvpn.com/hc/articles/360038553552) | VyprVPN's own answer to IPv6 going around the tunnel |

## The client: `vyprvpn-wireguard-go`

One static Go binary. It logs in to VyprVPN's WireGuard API with your account, gets a WireGuard configuration for the server you chose, writes it to a file, and brings the tunnel up with `wg-quick`.

| | |
|---|---|
| Version | 0.2.2 |
| x86_64 (PCs, laptops) | [download](https://support.vyprvpn.com/hc/article_attachments/44520639682445), sha256 `b882eaf0a5c8042e962dc8cbd4c0f35ae03500d329b4b10eef13c340df8951ca` |
| arm64 (Raspberry Pi, tablets) | [download](https://support.vyprvpn.com/hc/article_attachments/44514697251213), sha256 `2b861806a5ff8eab370951a2eb134e702f89bb5b04386f686344319718e8c706` |
| Needs | the WireGuard kernel module and `wg-quick` (package `wireguard-tools`) |
| Installed as | `/usr/local/bin/vyprvpn-wireguard-go` |

VyprVPN wrote its guide on Ubuntu and says the client works on most distributions. Two slips in that guide: its `mv` command names the file `...-x64` while the download is `...-x86_64`, and its example `connect -server "USA - Washington"` uses the client's name for `us2`, which the server page spells "U.S. - Washington, DC".

### Commands

From the client's own `help`:

```
vyprvpn-wireguard-go help [-verbose]        usage
vyprvpn-wireguard-go list                   available locations, with health
vyprvpn-wireguard-go connect [options]      start a WireGuard connection
vyprvpn-wireguard-go disconnect             disconnect
vyprvpn-wireguard-go status [-verbose]      connection status
```

| Option | Meaning |
|---|---|
| `-server <id>` | server to connect to: short ID (`us4`) or name (`"USA - Miami"`) |
| `-config <path>` | YAML config file (default `~/.config/vyprvpn/config.yaml`) |
| `-user <user>` | account username |
| `-wgfilename <path>` | WireGuard config file to write |
| `-ignoredns` | leave DNS servers out of the WireGuard config; the host's DNS is used |
| `-wg-quick` | use `wg-quick` to manage the connection |
| `-postup <cmd>`, `-postdown <cmd>` | WireGuard PostUp / PostDown command |
| `-verbose` | more output for `help` and `status` |

`status` is not on the support pages but is in the client. Plain `status` asks VyprVPN's API and prints four lines:

```
Connected State: true
VyprVPN IP Address: 203.0.113.5
Connected Server: ca1
Geo Location: Toronto CAN
```

`status -verbose` adds the local side: the connection ID from the config file, the API address (`https://api.vyprvpn.com/vyprvpn/spokes/<id>/wg/connections`), and the interface state from `sudo wg`. Its output includes the preshared key, so don't paste it anywhere.

### `config.yaml`

`~/.config/vyprvpn/config.yaml`. It holds the account password in plain text: keep it mode 600.

```yaml
account:
  username: 'you@example.com'
  password: 'your-vyprvpn-password'

wireguard-config:
  filename: /etc/wireguard/wg0.conf
  wg-quick: true
  ignoredns: true
  postup: ip route replace %s/32 via 192.168.1.1 dev eth0
  postdown: ip route del %s/32
```

| Key | Meaning |
|---|---|
| `account.username`, `account.password` | your VyprVPN login |
| `filename` | the WireGuard config the client writes on every connect. The file name is the interface name: `wg0.conf` gives `wg0`. The file must exist and be writable by you, because the client runs as you, not as root |
| `wg-quick` | bring the tunnel up and down with `sudo wg-quick`. This is the only place root is needed |
| `ignoredns` | don't write `DNS =` lines; the host keeps its own resolver settings |
| `postup`, `postdown` | commands `wg-quick` runs as root after the tunnel comes up / goes down. `%s` becomes the VPN server's IP |

Why `postup` matters: the tunnel takes over all IPv4 traffic, and that would include the encrypted packets to the VPN server itself. The PostUp route sends the server's address through your real router instead. VyprVPN's guide uses `ip route add %s/32 via x.x.x.x` with your router's address typed in. `vyprvpn.sh` rewrites the line for the network you're on, and uses `replace` so a leftover route can't block the next connect.

### What a connection looks like

Observed with `ca1`:

- Interface `wg0`, with a private `10.x` address from VyprVPN.
- Two routes, `0.0.0.0/1` and `128.0.0.0/1`, through `wg0`. Together they cover all of IPv4 and win over the default route, which stays in place and still points at your router.
- One host route for the VPN server through the router (from PostUp).
- **Nothing for IPv6.** The tunnel is IPv4-only.

## Where the client stops

| Gap | What happens | VyprVPN's answer | `vyprvpn.sh` |
|---|---|---|---|
| IPv6 | the tunnel is IPv4-only, so on a network with IPv6, traffic to IPv6 sites goes straight out with your real address | disable IPv6 on the machine | IPv6 kill switch: firewall rules on every physical NIC, kept across reboots |
| Kill switch | if `wg0` goes away, its routes go with it and everything falls back to the normal connection, silently | none on these pages | IPv4 kill switch while connected |
| DNS | with `ignoredns: true` the resolver stays the router's, which usually hands lookups to your ISP, outside the tunnel | none on these pages | points the resolver at public DNS reached through the tunnel; blocks DNS to the LAN while connected |
| Router address | `postup` has the router's IP typed in, so it breaks on another network | edit the file | rewritten on every `up` |
| Switching servers | while connected you must disconnect before connecting elsewhere | disconnect by hand | `up <other>` does both |
| Disconnect message | `disconnect` may print a "connection failure" notice. VyprVPN: expected, `wg0` doesn't know the drop was on purpose | ignore it | judged by the real state afterwards |
| Stale session | after a dropped tunnel the API can still say "connected" and refuse a new connect (observed) | | cleared before connecting |
| Password prompts | the client calls `sudo wg-quick` itself | | one prompt per run |

## Security notes

- **The password is in a plain file.** `config.yaml` and its `.bak` are mode 600; the script fixes the mode if it's looser.
- **`wg0.conf` is yours to write, and `wg-quick` runs its PostUp as root.** That is VyprVPN's design. It means a passwordless sudo rule for `wg-quick` would hand root to anything running as you, so this project asks for the password instead.
- **Checksums.** The setup page publishes a sha256 for each download; `vyprvpn.sh install` compares before installing.
