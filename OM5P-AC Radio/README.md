# OM5P-AC Radio Setup

Scripts for turning FRC-locked OpenMesh OM5P-AC v2 radios into practice robot
radios: one script here unlocks the stock FRC firmware and flashes OpenWrt, and
a shared one configures the flashed radio with team-specific networking.

1. **`unlock-and-flash.ps1`** — unlocks the FRC-locked stock firmware and
   flashes stock OpenWrt.
2. [**`configure-robot-radio.sh`**](../Robot%20Radio%20Config/README.md) — configures a freshly-flashed OpenWrt radio
   with team-specific networking (IP addressing, SSIDs, keys, hostname).

Run them in that order.

---

## 1. `unlock-and-flash.ps1`

Windows PowerShell script (must run as Administrator) that unlocks an
FRC-firmware OM5P-AC v2 and flashes stock OpenWrt onto it. This works on the
radio's FRC firmware regardless of its current state — unconfigured,
configured for competition use, or configured for practice use.

### What the unlock does

Open Mesh's stock firmware only accepts updates that are cryptographically
signed. The `om5p-ac-v2-unlocker` project found a stack-overflow
vulnerability in the U-Boot bootloader's signature-checking code, and built
an exploit that smuggles a custom U-Boot image in as a fake "signature" file.
Once that custom U-Boot runs, it wipes the RSA key check from the
bootloader entirely, permanently unlocking the radio so it will accept any
firmware — like stock OpenWrt — with no signature at all.

You can't brick the radio with this process. Once the unlock succeeds,
power-cycling is always safe, and the radio still accepts firmware normally
going forward — including the original FRC firmware, which can still be
uploaded afterward through the normal FRC Radio Configuration Utility/
tooling and process, even though the radio is now unlocked.

Background and technical details:
- [true-systems/om5p-ac-v2-unlocker wiki](https://github.com/true-systems/om5p-ac-v2-unlocker/wiki)
- ["Free Your Router, Again!" — True Systems blog post](https://blog.true.cz/2017/02/free-your-router-again/)

> **Heads up:** this unlock process can be tricky and temperamental — timing,
> port choice, and power source all matter. It's been tested successfully on
> all 3 radios available to us, but budget extra time and be ready to retry
> a step if the radio doesn't respond as expected.

### Prerequisites

- Windows 11
- PowerShell running **as Administrator**
- [Npcap](https://npcap.com/#download) installed (also bundled with
  Wireshark or the FRC Radio Configuration Utility) — required for
  `ap51-flash` to access the network adapter
- A laptop Ethernet port (Wi-Fi will not work for this)

### Required files (same directory as the script)

- **Unlocker files** — `fwupgrade.cfg` and `fwupgrade.cfg.sig`, both from the
  same release: [om5p-ac-v2-unlocker releases](https://github.com/true-systems/om5p-ac-v2-unlocker/releases)
- **OpenWrt sysupgrade firmware** — download directly from the
  [OpenWrt firmware selector for the OM5P-AC v2](https://firmware-selector.openwrt.org/?target=ath79%2Fgeneric&id=openmesh_om5p-ac-v2),
  under "Sysupgrade" (not "Factory")
- **ap51-flash** — [ap51-flash releases](https://github.com/ap51-flash/ap51-flash/releases),
  the `i686-npcap` Windows build
- **tftpd64.exe** — [PJO2/tftpd64 releases](https://github.com/PJO2/tftpd64/releases/)
  (portable build). Its config file (`Tftpd32.ini`) does **not** need to be
  downloaded — the script generates it automatically with known-working
  settings every time it runs.

The script checks for all of these on startup and refuses to proceed if any
are missing.

> **Note on `fwupgrade.cfg.sig`:** this file is intentionally ~129MB. It is
> not a real cryptographic signature — it's the exploit payload described
> above. Its size is expected and correct; if it's much smaller, you have the
> wrong file.

### Hardware requirements and port identification

The OM5P-AC v2 has two Ethernet ports plus a barrel jack for DC power.

- **Power the radio from the barrel jack**, not a passive PoE injector.
  Passive PoE fed into the closer port interferes with the data path during
  the unlock exploit and will prevent it from working.
- **Use the port closest to the barrel jack** for both the unlock phase and
  the flash phase. This is the same physical connection for the whole
  process — you do not need to move the cable between phases.
- The other port (farthest from the barrel jack) is the one used later,
  post-flash, as the normal LAN/management port (see
  [`configure-robot-radio.sh`](../Robot%20Radio%20Config/README.md)).

### Running the script

Place the script alongside the required files above, then right-click it →
**Run with PowerShell**, or open PowerShell as Administrator and run it from
there. The script walks you through every remaining step interactively
(adapter selection, when to power-cycle the radio, what to watch for), so no
separate usage walkthrough is needed here.

Because the script isn't signed, Windows SmartScreen will likely block it
the first time you try to run it. To bypass that:

- If you see a blue "Windows protected your PC" popup, click **More info**,
  then **Run anyway**.
- If PowerShell instead reports it cannot run scripts (execution policy),
  run it as: `powershell -ExecutionPolicy Bypass -File .\unlock-and-flash.ps1`

### If something goes wrong

- **Radio doesn't come up at `192.168.1.1` after flashing.** Wait the full
  60 seconds the script polls for — first boot on new firmware is slower
  than normal. If it still doesn't respond, set your adapter to
  `192.168.1.100/24` manually and try browsing to `http://192.168.1.1`
  directly; if that also fails, re-run the flash phase.
- **Firewall rule or leftover `tftpd64` process from an interrupted run.**
  The script cleans up its own firewall rule (`OM5P-AC TFTP`) and kills any
  running `tftpd64.exe` at the start of each run, so it's safe to re-run
  after a Ctrl+C or crash.

## 2. Configuration

After flashing, run the shared
[configure-robot-radio.sh](../Robot%20Radio%20Config/README.md) to set
team-specific networking. It supports both the OM5P-AC v2 and the OM5P-AN.
