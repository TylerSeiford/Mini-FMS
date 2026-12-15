# Mini-FMS

## UX7 / UniFi

### Role of the UX7

The UX7 is the field router, UniFi controller, and Wi-Fi AP for the practice
robots and all driver stations.

- Routes and serves DHCP for the Admin, Management, and practice VLANs.
- Does **not** route the competition VLANs (10–60) or 998/999. Those are
  defined in UniFi as "Third-party Gateway" networks. The NUC running Freesy
  Arena routes 10–60, and SmartRouter handles 998/999 (not deployed yet).
- **Hardware constraint:** the UX7 LAN port always carries VLAN 1 as native,
  so the UniFi management VLAN stays on VLAN 1. Downstream trunks are
  designed around this.

### WAN

- Currently the UX7 WAN connects to a VLAN 999 (venue internet) port on the
  Flex Mini, bypassing SmartRouter.
- Planned: move the WAN to the VLAN 998 port once SmartRouter is running,
  giving an intentional double NAT so team IP space never conflicts with the
  venue's network.

### Networks

| VLAN | Name | Gateway | Subnet / notes |
| --- | --- | --- | --- |
| 1 | Management | UX7 | `10.0.0.0/24`, UniFi device management |
| 100 | Admin | UX7 | `10.0.100.0/24`, FMS server `.5`, VH-113 `.2` |
| 210 | BYOD-NEXUS | UX7 | `192.168.208.0/20` |
| 10–60 | RED1–BLUE3 | Third-party (NUC) | Competition alliance stations |
| 998 | SMARTROUTER-INT | Third-party | Not yet in use |
| 999 | VENUE-INTERNET | Third-party | Venue internet in |
| 2016, 2018, 2020, 2024, 2026, 2846 | Practice robots | UX7 | `10.TE.AM.0/24` per team number |
| 1001–1004 | XRP mini bots | UX7 | TODO: confirm subnets and XRP static IPs |

### Practice VLAN addressing

Follows FIRST's `10.TE.AM.x` conventions (see
[Robot Radio Config/README.md](Robot%20Radio%20Config/README.md#ip-addressing)):

- UX7 router address is `10.TE.AM.4`, matching the field gateway convention.
- UX7 DHCP pool is `.20`–`.199`, the same range the field DHCP uses.
- Robot radio is `.1`. Its DHCP pool `.200`–`.219` serves robot-side devices.
- roboRIO gets `.2` via a DHCP reservation for hostname `roboRIO-TEAM-FRC`
  (see PR #4).
- All of a team's devices share one flat /24 with no NAT, so driver stations
  and robots talk directly.
- **DHCP isolation (radio-side, PR #5):** the radio bridges everything onto
  the field subnet, so DHCP broadcasts would reach both the radio and the UX7.
  The radio's nftables filter drops UDP 67/68 both ways on its uplink port, so
  field Wi-Fi clients get leases only from the UX7 (`.20`–`.199`) and
  robot-side clients only from the radio (`.200`–`.219`). This needs no UX7
  configuration; see the
  [radio README](Robot%20Radio%20Config/README.md#what-it-configures).

### Wi-Fi networks

**`2846-Field`** (2.4 + 5 GHz, WPA2 with PPSKs): one SSID with a separate key
per VLAN, covering the practice robot VLANs, the 7 competition-mode networks,
XRP VLANs, driver stations, and other clients. The key decides the VLAN.
OM5P practice radios join it as 5 GHz WDS clients. Keys are not stored in
this repo.

Required **Advanced WiFi settings** on `2846-Field`:

- **Multicast to Unicast: off.** With it on, the AP converts ARP broadcasts
  into unicast frames addressed to each client's own MAC. An OM5P radio,
  a 4-address WDS client bridging the robot's wired network, then drops ARP
  requests meant for the roboRIO behind it, so a DS on UX7 Wi-Fi can reach
  `.1` and `.4` but not `.2`.
- **Proxy ARP: off.** It fails the same way for devices behind a bridge,
  since the AP only proxies for IPs it has learned directly.

**Symptom if either gets re-enabled:** DS on UX7 Wi-Fi can't reach `.2`, and
`arp -a` shows no entry or an incomplete entry for it. Control still works
from the radio's own 2.4 GHz AP or its wired port.

**`2026-Firebird`** and **`2846-FireBear`** (6 GHz): dedicated SSIDs that act
as a VH-113-style practice AP, so those teams' VH-109 radios connect
unmodified. Vivid Hosting radio limits apply: SSID suffix max 8 characters,
password 8–16 characters, letters and numbers only. Passwords follow the
`TEAMSuffix` pattern.

### Related hardware notes

- The VH-113 only passes VLANs 10–60 and native 100, so nothing else can be
  trunked through it.
- The GS308E drops any VLAN it doesn't have defined, so new VLANs must be
  added there before traffic will pass.

### TODO / unconfirmed

- XRP VLAN subnets and the XRP static IP plan.
- Whether any custom UX7 firewall rules exist beyond the defaults.
