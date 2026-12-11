# Contributing

Bug reports, test results from other distributions, and fixes are welcome.

## Reporting a problem

Open an issue with:

- the distribution and version, and the output of `vyprvpn.sh version`
- the command you ran and its full output
- for leak or firewall problems: `sudo -v && vyprvpn.sh check`

Remove your public IP address if you don't want it in the issue. Never paste `config.yaml`, `wg0.conf` or the output of `vyprvpn-wireguard-go status -verbose`: they contain your password and keys.

A way to make traffic leak is a security bug: report it privately, see [SECURITY.md](SECURITY.md).

## Changing the code

```
shellcheck -x vyprvpn.sh tests/test.sh
tests/test.sh
```

Both must pass; CI runs them on RHEL 9 (UBI), Rocky 9, Alma 9, Fedora, Debian 12 and Ubuntu 22.04 and 24.04.

- One script, plain bash (4.4 or newer), no dependencies beyond those in [docs/INSTALL.md](docs/INSTALL.md).
- Parsing and rule generation go into small functions that read stdin or take arguments, with a check in `tests/test.sh`.
- The tests can't touch a firewall or a tunnel. If you change anything in `up`, `down` or the kill switches, run `vyprvpn.sh killtest` on a real machine and say so in the pull request, with the distribution.
- The header comment of `vyprvpn.sh` is what `help` prints. Keep it, `docs/SCRIPT.md` and `CHANGELOG.md` in step with the code.
- Work on a branch and open a pull request against `main`.
