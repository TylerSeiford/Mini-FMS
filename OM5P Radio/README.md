# OM5P Practice Robot Radios

Scripts for turning FRC OpenMesh OM5P radios into practice robot radios:
flash stock OpenWrt, then configure team-specific networking.

| Radio | 1. Flash | 2. Configure |
| --- | --- | --- |
| OM5P-AC v2 | [`flash-om5p-ac.ps1`](#flashing-the-om5p-ac-v2) | [`configure-om5p.sh`](#configuration) |
| OM5P-AN | [`flash-om5p-an.ps1`](#flashing-the-om5p-an) | [`configure-om5p.sh`](#configuration) |

The flash scripts differ because the OM5P-AC v2 has to be unlocked first and
the OM5P-AN we tested did not.

## Before you flash

### PC requirements

- Windows 11
- PowerShell running **as Administrator**
- [Npcap](https://npcap.com/#download) installed (also bundled with Wireshark
  or the FRC Radio Configuration Utility), required for `ap51-flash` to access
  the network adapter
- A laptop Ethernet port (Wi-Fi will not work for this)

### Required files

Put these in this directory, next to the scripts.

| File | AC | AN | Source |
| --- | --- | --- | --- |
| `ap51-flash` | yes | yes | [ap51-flash releases](https://github.com/ap51-flash/ap51-flash/releases), the `i686-npcap` Windows build |
| OpenWrt sysupgrade image for the AC v2 | yes | | [Firmware selector: OM5P-AC v2](https://firmware-selector.openwrt.org/?target=ath79%2Fgeneric&id=openmesh_om5p-ac-v2), under "Sysupgrade" (not "Factory") |
| OpenWrt sysupgrade image for the AN | | yes | [Firmware selector: OM5P-AN](https://firmware-selector.openwrt.org/?target=ath79%2Fgeneric&id=openmesh_om5p-an), under "Sysupgrade" |
| `fwupgrade.cfg` and `fwupgrade.cfg.sig` | yes | | Both from the same release of [om5p-ac-v2-unlocker](https://github.com/true-systems/om5p-ac-v2-unlocker/releases) |
| `tftpd64.exe` | yes | | [PJO2/tftpd64 releases](https://github.com/PJO2/tftpd64/releases/), portable build |

The scripts check for their files on startup and refuse to proceed if any are
missing. `tftpd64`'s config file (`Tftpd32.ini`) does **not** need to be
downloaded; the AC script generates it with known-working settings every run.

> **Note on `fwupgrade.cfg.sig`:** this file is intentionally ~129MB. It is not
> a real cryptographic signature; it's the exploit payload described
> [below](#what-the-unlock-does). Its size is expected and correct. If it's
> much smaller, you have the wrong file.

### Cabling and power

Both models have two Ethernet ports plus a barrel jack for DC power.

- **Power the radio from the barrel jack**, not a passive PoE injector.
- **Flash through the port closest to the barrel jack.**
- After flashing, use the port **farthest from the barrel jack** as the
  LAN/management port.

### Running a script

From an Administrator PowerShell in this directory:

```powershell
powershell -ExecutionPolicy Bypass -File .\flash-om5p-an.ps1
```

Use `.\flash-om5p-ac.ps1` for the AC. You can also right-click the script and
choose **Run with PowerShell**. Because the scripts aren't signed, Windows
SmartScreen may show "Windows protected your PC"; click **More info**, then
**Run anyway**. Each script walks you through the remaining steps (adapter
selection, when to power-cycle, what to watch for).

## Flashing the OM5P-AC v2

`flash-om5p-ac.ps1` unlocks an FRC-firmware OM5P-AC v2 and flashes stock
OpenWrt onto it. This works on the radio's FRC firmware regardless of its
current state: unconfigured, configured for competition use, or configured for
practice use.

### What the unlock does

Open Mesh's stock firmware only accepts updates that are cryptographically
signed. The `om5p-ac-v2-unlocker` project found a stack-overflow vulnerability
in the U-Boot bootloader's signature-checking code, and built an exploit that
smuggles a custom U-Boot image in as a fake "signature" file. Once that custom
U-Boot runs, it wipes the RSA key check from the bootloader entirely,
permanently unlocking the radio so it will accept any firmware, like stock
OpenWrt, with no signature at all.

You can't brick the radio with this process. Once the unlock succeeds,
power-cycling is always safe, and the radio still accepts firmware normally
going forward, including the original FRC firmware, which can still be
uploaded afterward through the normal FRC Radio Configuration Utility/tooling
and process, even though the radio is now unlocked.

Background and technical details:

- [true-systems/om5p-ac-v2-unlocker wiki](https://github.com/true-systems/om5p-ac-v2-unlocker/wiki)
- ["Free Your Router, Again!" — True Systems blog post](https://blog.true.cz/2017/02/free-your-router-again/)

> **Heads up:** this unlock process can be tricky and temperamental. Timing,
> port choice, and power source all matter. It's been tested successfully on
> all 3 radios available to us, but budget extra time and be ready to retry a
> step if the radio doesn't respond as expected.

The unlock and flash phases use the same port, so you don't need to move the
cable. Passive PoE fed into that port interferes with the data path during the
exploit and will prevent it from working.

### If something goes wrong

- **Radio doesn't come up at `192.168.1.1` after flashing.** Wait the full 60
  seconds the script polls for; first boot on new firmware is slower than
  normal. If it still doesn't respond, set your adapter to `192.168.1.100/24`
  manually and try browsing to `http://192.168.1.1` directly; if that also
  fails, re-run the flash phase.
- **Firewall rule or leftover `tftpd64` process from an interrupted run.** The
  script cleans up its own firewall rule (`OM5P-AC TFTP`) and kills any running
  `tftpd64.exe` at the start of each run, so it's safe to re-run after a Ctrl+C
  or crash.

## Flashing the OM5P-AN

`flash-om5p-an.ps1` flashes stock OpenWrt onto an OM5P-AN running FRC
firmware. The radio we tested accepted unsigned firmware from
[`ap51-flash`](https://github.com/ap51-flash/ap51-flash) directly, so no
unlocker or TFTP server is needed.

This has been tested on one radio. Open Mesh
[locked down some devices](https://github.com/true-systems/om5p-ac-v2-unlocker/wiki/Lock-down-of-Open-Mesh-devices)
to signed firmware from around mid-2016, so another unit could refuse the
image. The OM5P-AC v2 unlocker does not support the OM5P-AN.

`ap51-flash` prints its progress in the script's window. Press Enter once it
reports `flash complete`, and the script stops it.

After the flash, the script asks you to move the cable to the port farthest
from the barrel jack, because OpenWrt makes the flashing port WAN and blocks
web access on it. It then checks that the OpenWrt web page loads, setting the
adapter to `192.168.1.100/24` for the check and restoring it afterward.

### If something goes wrong

- **No OM5P-AN detected.** Check that the cable is in the port closest to the
  barrel jack, that you picked the right adapter, and power cycle again while
  `ap51-flash` is running.
- **`redboot` device "that we have no image for".** A different device on the
  same link; ignore it.
- **Flash completes but OpenWrt never loads.** `ap51-flash` reports completion
  on a timer, so this can mean the radio rejected the image. FRC firmware also
  answers on `192.168.1.1`, so a successful ping proves nothing.
- **Going back to FRC firmware.** Use "Load Firmware" in the
  [FRC Radio Configuration Utility](https://docs.wpilib.org/en/latest/docs/zero-to-robot/step-3/openmesh.html).

## Configuration

`configure-om5p.sh` configures a freshly-flashed OpenWrt radio as a
team-specific practice robot radio: field uplink, local AP, IP addressing and
hostname. It's a bash script (run from WSL or Linux) that SSHes into the radio.

It's provided purely as a convenience to get a radio into a configuration that
mostly mirrors a real FRC field setup, and it's not required. A flashed radio
is just a plain OpenWrt device, so you're free to configure it by hand (via
LuCI/SSH) instead.

### Prerequisites

- The radio must already have a **root password set** via LuCI (the OpenWrt
  web UI), since stock OpenWrt blocks passwordless remote SSH. The script's SSH
  command will prompt for this password interactively.
- The radio doesn't need to be at its default address or default config. The
  script works as long as either your laptop's current DHCP-assigned default
  gateway is the radio, or you know the IP to SSH into it at (you can enter it
  manually at the prompt).
- Laptop connected to the radio's **LAN port (farthest from the barrel
  jack)**, not the port used for flashing.
- `ssh` available (WSL, Linux, or any environment with an SSH client).

### Usage

1. Connect your laptop to the radio's LAN port. The radio should still be at
   its OpenWrt default address (`192.168.1.1`) with a root password already set
   via LuCI.
2. Run the script: `./configure-om5p.sh`
3. It auto-detects your current default gateway (usually the radio's IP) and
   your OS timezone as defaults. Accept or override each prompt:
   - Timezone (IANA name)
   - Current radio IP address
   - Team number (1–25699)
   - Local AP SSID (default `<TEAM>-Robot`)
   - Local AP WPA key (defaults to the AP SSID)
   - Field uplink SSID (default `2846-Field`)
   - Field uplink PPSK (defaults to the AP SSID)
   - Hostname (leave blank for `<model>_<AP SSID>`)
4. Review the configuration summary and confirm with `yes`.
5. The script SSHes in (host key checking disabled, since these radios get
   re-imaged often and reuse IPs, so a fixed known-hosts entry isn't useful),
   detects the model, applies the `uci` changes, commits, and reboots the radio
   to apply them cleanly (a live service restart over the same session/interface
   being reconfigured is unreliable).
6. The radio comes up at its new `10.TE.AM.1` address. If you were connected via
   the radio's LAN port, you'll lose connectivity to it momentarily during the
   restart. Reconnect at the new IP.

### What it configures

The script reads the model from the radio and stops without changing anything
if it isn't one of these:

| | OM5P-AC v2 | OM5P-AN |
| --- | --- | --- |
| 5 GHz field uplink | `radio0`, VHT80 | `radio1`, HT40 |
| 2.4 GHz local AP | `radio1`, HT20 | `radio0`, HT20 |

- **5 GHz radio**: WDS client (`sta` mode) uplink to the field AP's SSID (e.g.
  `2846-Field`), auto channel, WPA2-PSK with the supplied field PPSK. Channel
  is auto (not fixed) so it can associate regardless of whatever channel the
  field AP actually uses.
- **2.4 GHz radio**: local AP, auto channel, SAE-mixed (WPA3/WPA2) with the
  supplied local key. This AP exists so a driver station laptop can connect and
  drive the robot directly over Wi-Fi when there's no field network available.
- **LAN IP**: set from team number using FIRST's `10.TE.AM.x` convention (see
  [IP addressing](#ip-addressing)), replicating Freesy Arena's subnet logic.
  This sets the radio's own IP (`10.TE.AM.1`); the roboRIO is handled by the
  DHCP entry below.
- **DHCP**: hands out gateway/DNS options pointing at `10.TE.AM.4`, with a pool
  of `10.TE.AM.200`–`10.TE.AM.219` (`start=200`, `limit=20`). The roboRIO is
  pinned to `10.TE.AM.2` by a DHCP host entry matching the hostname it sends
  (`roboRIO-TEAM-FRC`), so it needs no manual setup.
- **DHCP isolation**: since everything is bridged, DHCP broadcasts would
  otherwise reach both this radio and the field gateway (which usually answers
  first). A bridge-level nftables filter
  (`/etc/nftables.d/10-dhcp-isolate.nft`) drops UDP 67/68 in both directions on
  the uplink port (named `uplink`), so ethernet and 2.4 GHz clients get
  addresses only from this radio and field wifi clients only from the field
  gateway. Verify on the radio with `nft list table bridge dhcp_isolate` and
  `bridge link` (should show a port named `uplink`).
- **Firewall**: the radio is a bridge, not a router. The stock `wan` zone and
  forwarding rules are removed, and the `lan` zone is set fully permissive
  (accept/accept/accept). All interfaces end up bridged onto one flat subnet
  with no NAT, matching the real FRC field network.
- **Ethernet ports**: both physical ports are bridged into `br-lan`, so either
  port works identically afterward.
- **Hostname and timezone**: timezone is auto-detected from the host OS
  (Windows via `tzutil`, or `/etc/localtime` on Linux) with a North American
  IANA zone table; hostname defaults to `<model>_<AP SSID>`, e.g.
  `OM5P-AN_2846-Robot`.

### IP addressing

The script computes the radio's IP from the team number using FIRST's standard
`10.TE.AM.x` field addressing convention. See
[WPILib: IP Configurations — TE.AM notation](https://docs.wpilib.org/en/stable/docs/networking/networking-introduction/ip-configurations.html#te-am-ip-address-notation)
and the [FMS Whitepaper](https://fms-manual.readthedocs.io/en/latest/fms-whitepaper/fms-whitepaper.html)
for the full convention this replicates.

### Troubleshooting

- **SSH prompts for a password you don't know / connection refused.** The radio
  needs a root password set once via LuCI (`http://192.168.1.1`) before SSH
  will accept it. Stock OpenWrt has SSH enabled but blocks login with a blank
  password.
- **"Unsupported radio".** The model the radio reports isn't one listed above.
  Nothing on the radio was changed.
- **"Unknown zone" when entering a timezone.** Only a fixed table of North
  American IANA zones is supported (see the script's `TZ_TABLE`). Use one of
  the zones listed in the error, e.g. `America/Chicago`.
- **Auto-detected gateway/timezone is wrong.** These are only defaults; just
  type the correct value at the prompt.
- **Lose connectivity partway through and can't tell if it applied.** The
  `uci commit` and reboot are triggered before the connection drops, so the
  config did apply. Reconnect at the new `10.TE.AM.1` address (or the radio's
  previous IP if something failed before commit) to confirm.
- **Radio isn't reachable at the new IP afterward.** Confirm your laptop's
  adapter is on a compatible subnet, or connect through the Unifi UX7/field
  network instead of directly, since the radio's LAN IP has changed away from
  `192.168.1.1`.
