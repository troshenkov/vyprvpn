# vyprvpn.sh

A bash wrapper around VyprVPN's official Linux client (`vyprvpn-wireguard-go`) for RHEL, Rocky, Alma 9 and Fedora. It adds what the client doesn't do:

- an IPv6 kill switch (the tunnel is IPv4-only, so without it IPv6 goes around the VPN)
- an IPv4 kill switch while connected
- a DNS leak fix
- the route to whatever router you're on
- leak checks

Everything else, including install steps, commands, requirements and limits, is in the script itself:

```
./vyprvpn.sh help
```

Typical install: put the script on your PATH (for example a symlink in `~/bin`), download the client from VyprVPN, then run `vyprvpn.sh install <path-to-client>`.
