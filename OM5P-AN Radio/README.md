# OM5P-AN Radio Setup

**`flash.ps1`** flashes stock OpenWrt onto an OpenMesh OM5P-AN radio running
FRC firmware. After flashing, run the shared
[configure-robot-radio.sh](../Robot%20Radio%20Config/README.md) to set
team-specific networking.

## No unlock step

Unlike the OM5P-AC v2, the OM5P-AN we tested accepted unsigned firmware from
[`ap51-flash`](https://github.com/ap51-flash/ap51-flash) directly, so no
unlocker or TFTP server is needed.

This has been tested on one radio. Open Mesh
[locked down some devices](https://github.com/true-systems/om5p-ac-v2-unlocker/wiki/Lock-down-of-Open-Mesh-devices)
to signed firmware from around mid-2016, so another unit could refuse the
image. The OM5P-AC v2 unlocker does not support the OM5P-AN.

## Prerequisites

- Windows 11
- PowerShell running **as Administrator**
- [Npcap](https://npcap.com/#download) installed (also bundled with Wireshark
  or the FRC Radio Configuration Utility)
- A laptop Ethernet port

## Required files (same directory as the script)

- **OpenWrt sysupgrade firmware** from the
  [OpenWrt firmware selector for the OM5P-AN](https://firmware-selector.openwrt.org/?target=ath79%2Fgeneric&id=openmesh_om5p-an),
  under "Sysupgrade"
- **ap51-flash** from the
  [ap51-flash releases](https://github.com/ap51-flash/ap51-flash/releases), the
  `i686-npcap` Windows build

## Running the script

Power the radio from the barrel jack and connect the laptop to the port
**closest to the barrel jack**. Then, from an Administrator PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\flash.ps1
```

The script walks through adapter selection and the power cycle and flashes the
radio. It then asks you to move the cable to the port **farthest from the
barrel jack** and checks that the OpenWrt web page loads, setting the adapter to
`192.168.1.100/24` for the check and restoring it afterward.

## Ports after flashing

| Port | OpenWrt interface | Default role |
| --- | --- | --- |
| Farthest from the barrel jack | `eth0` | LAN, `192.168.1.1` |
| Closest to the barrel jack (used for flashing) | `eth1` | WAN, web and SSH blocked |

## If something goes wrong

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
