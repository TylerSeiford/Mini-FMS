# Robot Radio Configuration

**`configure-robot-radio.sh`** configures a freshly-flashed OpenWrt radio as a
team-specific practice robot radio: field uplink, local AP, IP addressing and
hostname. It supports the [OM5P-AC v2](../OM5P-AC%20Radio/README.md) and the
[OM5P-AN](../OM5P-AN%20Radio/README.md); flash the radio first using that
model's instructions.

It's a bash script (run from WSL or Linux) that SSHes into the radio. It's
provided purely as a convenience to get a radio into a configuration that
mostly mirrors a real FRC field setup, and it's not required. A flashed radio
is just a plain OpenWrt device, so you're free to configure it by hand (via
LuCI/SSH) instead.

## Prerequisites

- The radio must already have a **root password set** via LuCI (the OpenWrt
  web UI), since stock OpenWrt blocks passwordless remote SSH. The script's
  SSH command will prompt for this password interactively.
- The radio doesn't need to be at its default address or default config. The
  script works as long as either your laptop's current DHCP-assigned default
  gateway is the radio, or you know the IP to SSH into it at (you can enter it
  manually at the prompt).
- Laptop connected to the radio's **LAN port (farthest from the barrel
  jack)**, not the port used for flashing.
- `ssh` available (WSL, Linux, or any environment with an SSH client).

## What it configures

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
  supplied local key. This AP exists so a driver station laptop can connect
  and drive the robot directly over Wi-Fi when there's no field network
  available.
- **LAN IP**: set from team number using FIRST's `10.TE.AM.x` convention (see
  below), replicating Freesy Arena's subnet logic. This sets the radio's own
  IP (`10.TE.AM.1`); the roboRIO is handled by the DHCP entry below.
- **DHCP**: hands out gateway/DNS options pointing at `10.TE.AM.4`, with a
  pool of `10.TE.AM.200`–`10.TE.AM.219` (`start=200`, `limit=20`). The roboRIO
  is pinned to `10.TE.AM.2` by a DHCP host entry matching the hostname it
  sends (`roboRIO-TEAM-FRC`), so it needs no manual setup.
- **DHCP isolation**: since everything is bridged, DHCP broadcasts would
  otherwise reach both this radio and the field gateway (which usually answers
  first). A bridge-level nftables filter
  (`/etc/nftables.d/10-dhcp-isolate.nft`) drops UDP 67/68 in both directions
  on the uplink port (named `uplink`), so ethernet and 2.4 GHz clients get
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

## IP addressing

The script computes the radio's IP from the team number using FIRST's standard
`10.TE.AM.x` field addressing convention. See
[WPILib: IP Configurations — TE.AM notation](https://docs.wpilib.org/en/stable/docs/networking/networking-introduction/ip-configurations.html#te-am-ip-address-notation)
and the [FMS Whitepaper](https://fms-manual.readthedocs.io/en/latest/fms-whitepaper/fms-whitepaper.html)
for the full convention this replicates.

## Usage

1. Connect your laptop to the radio's LAN port (farthest from the barrel
   jack). The radio should still be at its OpenWrt default address
   (`192.168.1.1`) with a root password already set via LuCI.
2. Run the script: `./configure-robot-radio.sh`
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
   detects the model, applies the `uci` changes, commits, and reboots the
   radio to apply them cleanly (a live service restart over the same
   session/interface being reconfigured is unreliable).
6. The radio comes up at its new `10.TE.AM.1` address. If you were connected
   via the radio's LAN port, you'll lose connectivity to it momentarily during
   the restart. Reconnect at the new IP.

## Troubleshooting

- **SSH prompts for a password you don't know / connection refused.** The
  radio needs a root password set once via LuCI (`http://192.168.1.1`) before
  SSH will accept it. Stock OpenWrt has SSH enabled but blocks login with a
  blank password.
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
