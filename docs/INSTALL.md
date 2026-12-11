# Install

For RHEL, Rocky and Alma 9 and Fedora. Debian and Ubuntu need two extra steps first: see [Debian and Ubuntu](#debian-and-ubuntu).

## What you need

| Needed | Why | Package |
|---|---|---|
| firewalld, running | both kill switches are firewalld direct rules | `firewalld` |
| NetworkManager (`nmcli`) | the DNS fix | `NetworkManager` |
| `curl`, `file`, `flock`, `sudo` | leak tests, binary check, one run at a time, root for `wg-quick` and firewalld | `curl file util-linux sudo` |
| WireGuard tools | `wg-quick` brings the tunnel up | `wireguard-tools` (installed by `install`) |
| a VyprVPN account | email and password | |

## Steps

1. **Get the script** and put it on your PATH:

   ```
   git clone https://github.com/troshenkov/vyprvpn.git ~/vyprvpn
   mkdir -p ~/bin && ln -s ~/vyprvpn/vyprvpn.sh ~/bin/vyprvpn.sh
   ```

   `~/bin` must be on your PATH (it is by default on RHEL and Fedora; check with `echo $PATH`). Or skip the symlink and run `~/vyprvpn/vyprvpn.sh`.

2. **Download the client** from VyprVPN's [setup page](https://support.vyprvpn.com/hc/en-us/articles/43750934530317) (links at the bottom): `vyprvpn-wireguard-go-x86_64` for a PC, `-arm64` for a Raspberry Pi.

3. **Run the installer:**

   ```
   vyprvpn.sh install ~/Downloads/vyprvpn-wireguard-go-x86_64
   ```

   It checks the requirements, installs `wireguard-tools`, checks the download's sha256 against the official one for v0.2.2 (and asks before installing anything else), copies it to `/usr/local/bin/vyprvpn-wireguard-go`, creates `/etc/wireguard/wg0.conf` owned by you, asks for your VyprVPN email and password, writes `~/.config/vyprvpn/config.yaml` (mode 600), and tests the login by loading the server list.

4. **Connect and check:**

   ```
   vyprvpn.sh up
   vyprvpn.sh check
   ```

5. **Test the kill switch once** on each machine: `vyprvpn.sh killtest`. It cuts the Internet for a few seconds. See [SCRIPT.md](SCRIPT.md#killtest).

The same steps by hand are in `vyprvpn.sh help`.

## Debian and Ubuntu

Not run on these yet: the unit tests pass there in CI, but nobody has connected with it. If you try it, please report how it went.

The script needs firewalld and NetworkManager. Ubuntu Desktop has NetworkManager but uses `ufw` as firewall; Ubuntu Server and Debian may have neither. Running `ufw` and firewalld together is not supported, so switch:

```
sudo ufw disable
sudo apt install firewalld network-manager curl file
sudo systemctl enable --now firewalld
```

Two things to check before going on:

- **firewalld's default zone blocks incoming connections** except SSH and a few others. If the machine offers services (a web server, file sharing), open them in firewalld first, or you'll lock them out.
- **The network must be managed by NetworkManager.** `nmcli device status` should show your network card as `connected`. If it shows `unmanaged` (common on servers set up with netplan and systemd-networkd), the DNS fix can't work: run with `VPN_DNS=""` and handle DNS yourself, or move the connection to NetworkManager.

Then continue with step 3 above. `install` uses `apt-get` for `wireguard-tools`.

## Updating

- **The script:** `git pull` in the repo. The symlink picks it up.
- **The client:** download the new file and run `vyprvpn.sh install <file>` again. The checksum in the script is for v0.2.2, so a newer file triggers the "checksum differs" question: compare the file's `sha256sum` with the one on the setup page, then answer `y`. Your `config.yaml` is left alone.

## Removing

```
vyprvpn.sh down
vyprvpn.sh unprotect                       # IPv6 back, live and saved
sudo rm /usr/local/bin/vyprvpn-wireguard-go /etc/wireguard/wg0.conf
rm -r ~/.config/vyprvpn ~/bin/vyprvpn.sh
```
