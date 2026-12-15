#Requires -RunAsAdministrator
# flash-om5p-an.ps1
# Flashes stock OpenWrt onto an OpenMesh OM5P-AN. No unlock step or TFTP
# server is needed - ap51-flash talks to the bootloader directly.
#
# Place in same directory as:
#   - openwrt-25.12.5-ath79-generic-openmesh_om5p-an-squashfs-sysupgrade.bin
#   - ap51-flash-2025.0-i686-npcap.exe
#
# Requirements:
#   - Windows 11
#   - Npcap installed (comes with Wireshark or FRC Radio Configuration Utility)
#   - Run PowerShell as Administrator

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$DefaultOpenWrtBin = "openwrt-25.12.5-ath79-generic-openmesh_om5p-an-squashfs-sysupgrade.bin"
$DefaultAp51Bin = "ap51-flash-2025.0-i686-npcap.exe"
$RadioIp = "192.168.1.1"
$LaptopIp = "192.168.1.100"
$BootAttempts = 60

# --- Helper functions ---
function Write-Step($step, $total, $message) {
    Write-Host ""
    Write-Host "[$step/$total] $message" -ForegroundColor Cyan
}

function Write-Info($message) {
    Write-Host "      $message" -ForegroundColor White
}

function Write-Success($message) {
    Write-Host "      $message" -ForegroundColor Green
}

function Write-Warn($message) {
    Write-Host "WARNING: $message" -ForegroundColor Yellow
}

function Write-Err($message) {
    Write-Host "ERROR: $message" -ForegroundColor Red
}

# Stock OpenWrt's web root redirects to LuCI. A ping is not enough: FRC
# firmware also answers on 192.168.1.1.
function Test-LuCI {
    try {
        $response = Invoke-WebRequest -Uri "http://$RadioIp/" `
            -UseBasicParsing -TimeoutSec 3
        return ($response.Content -match "luci")
    } catch {
        return $false
    }
}

# --- Banner ---
Clear-Host
Write-Host "=================================================" -ForegroundColor Cyan
Write-Host "  OM5P-AN OpenWrt Flasher" -ForegroundColor Cyan
Write-Host "=================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  Power the radio from the BARREL JACK." -ForegroundColor Yellow
Write-Host "  Connect ethernet to the port CLOSEST to the barrel jack." `
    -ForegroundColor Yellow

# --- Step 1: Prerequisites ---
Write-Step 1 5 "Checking prerequisites..."

if ($null -eq (Get-Service -Name "npcap" -ErrorAction SilentlyContinue)) {
    Write-Err "Npcap is not installed."
    Write-Info "Install it from https://npcap.com/#download (also bundled with"
    Write-Info "Wireshark and the FRC Radio Configuration Utility)."
    exit 1
}
Write-Success "Npcap is installed."

# --- Step 2: Files ---
Write-Step 2 5 "File configuration..."
Write-Host ""

$OpenWrtBin = Read-Host "      OpenWrt sysupgrade bin [$DefaultOpenWrtBin]"
if ([string]::IsNullOrWhiteSpace($OpenWrtBin)) { $OpenWrtBin = $DefaultOpenWrtBin }

$Ap51Bin = Read-Host "      ap51-flash binary [$DefaultAp51Bin]"
if ([string]::IsNullOrWhiteSpace($Ap51Bin)) { $Ap51Bin = $DefaultAp51Bin }

$OpenWrtPath = Join-Path $ScriptDir $OpenWrtBin
$Ap51Path = Join-Path $ScriptDir $Ap51Bin

$AllFound = $true
foreach ($path in @($OpenWrtPath, $Ap51Path)) {
    if (Test-Path $path) {
        Write-Success "Found: $(Split-Path -Leaf $path)"
    } else {
        Write-Err "Missing: $path"
        $AllFound = $false
    }
}
if (-not $AllFound) { exit 1 }

# --- Step 3: Select network adapter ---
Write-Step 3 5 "Select network adapter..."
Write-Host ""
Write-Host "      Power the radio on and wait for it to boot (60-90 seconds) so" `
    -ForegroundColor Yellow
Write-Host "      the adapter it's plugged into shows as active." `
    -ForegroundColor Yellow
Write-Host ""
Read-Host "      Press Enter once the radio has finished booting"
Write-Host ""

$Adapters = @(Get-NetAdapter | Where-Object {
    $_.MediaType -eq "802.3" -and $_.Status -eq "Up" })
if ($Adapters.Count -eq 0) {
    Write-Err "No active ethernet adapters found. Plug in your ethernet cable and try again."
    exit 1
}

for ($i = 0; $i -lt $Adapters.Count; $i++) {
    Write-Info "[$($i + 1)] $($Adapters[$i].Name) - $($Adapters[$i].InterfaceDescription)"
}

Write-Host ""
do {
    $selection = Read-Host "      Enter adapter number"
    $selInt = 0
    $valid = [int]::TryParse($selection, [ref]$selInt) -and `
             $selInt -ge 1 -and $selInt -le $Adapters.Count
    if (-not $valid) { Write-Warn "Invalid selection, try again." }
} while (-not $valid)

$Adapter = $Adapters[$selInt - 1]
$AdapterIndex = $Adapter.InterfaceIndex
# ap51-flash uses Npcap and identifies interfaces by device path, not the
# Windows friendly name.
$AdapterNpf = "\Device\NPF_$($Adapter.InterfaceGuid)"
Write-Success "Using adapter: $($Adapter.Name)"

# --- Step 4: Flash ---
Write-Step 4 5 "Flashing OpenWrt..."

# ap51-flash writes straight to this console. Don't redirect its output to a
# pipe: its messages don't show up that way.
Write-Host ""
Write-Host "      ap51-flash is about to start. Once it is running:" -ForegroundColor Yellow
Write-Host "        1. Power cycle the radio (unplug and replug the barrel jack)." `
    -ForegroundColor Yellow
Write-Host "        2. Do NOT remove power again while it is flashing." `
    -ForegroundColor Yellow
Write-Host "        3. Wait for 'flash complete. Device ready to unplug.'" `
    -ForegroundColor Yellow
Write-Host "        4. Press Enter. Leave the radio powered." -ForegroundColor Yellow
Write-Host ""

$ap51 = Start-Process -FilePath $Ap51Path -NoNewWindow -PassThru `
    -ArgumentList "`"$AdapterNpf`"", "`"$OpenWrtPath`""
try {
    Read-Host | Out-Null
} finally {
    # ap51-flash keeps listening after a flash; it never exits on its own.
    if (-not $ap51.HasExited) {
        $ap51.Kill()
        $ap51.WaitForExit(5000) | Out-Null
    }
}

# --- Step 5: Verify ---
Write-Step 5 5 "Verifying..."
Write-Info "ap51-flash estimates completion from a timer, so check that OpenWrt"
Write-Info "actually boots. Leave the radio powered."
Write-Host ""
# OpenWrt makes the port used for flashing WAN, which blocks the web page.
Write-Host "      Move the ethernet cable to the radio's OTHER port, FARTHEST from" `
    -ForegroundColor Yellow
Write-Host "      the barrel jack (LAN). Do not unplug power." -ForegroundColor Yellow
Write-Host ""
Read-Host "      Press Enter once the cable is moved"

$UsedDhcp = (Get-NetIPInterface -InterfaceIndex $AdapterIndex `
    -AddressFamily IPv4).Dhcp -eq "Enabled"
$OriginalIps = @(Get-NetIPAddress -InterfaceIndex $AdapterIndex `
    -AddressFamily IPv4 -ErrorAction SilentlyContinue)
$OriginalRoutes = @(Get-NetRoute -InterfaceIndex $AdapterIndex `
    -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue)

$RadioUp = $false
try {
    Write-Info "Temporarily setting adapter IP to $LaptopIp..."
    Remove-NetIPAddress -InterfaceIndex $AdapterIndex -AddressFamily IPv4 `
        -Confirm:$false -ErrorAction SilentlyContinue
    Remove-NetRoute -InterfaceIndex $AdapterIndex -DestinationPrefix "0.0.0.0/0" `
        -Confirm:$false -ErrorAction SilentlyContinue
    New-NetIPAddress -InterfaceIndex $AdapterIndex `
        -IPAddress $LaptopIp -PrefixLength 24 | Out-Null

    Write-Info "Waiting for OpenWrt at $RadioIp (first boot can take a few minutes)..."
    for ($i = 1; $i -le $BootAttempts; $i++) {
        if (Test-LuCI) {
            $RadioUp = $true
            break
        }
        if ($i % 10 -eq 0) { Write-Info "Still waiting... attempt $i/$BootAttempts" }
        Start-Sleep -Seconds 3
    }
} finally {
    Write-Info "Restoring network adapter..."
    try {
        Remove-NetIPAddress -InterfaceIndex $AdapterIndex -AddressFamily IPv4 `
            -Confirm:$false -ErrorAction SilentlyContinue
        if ($UsedDhcp) {
            Set-NetIPInterface -InterfaceIndex $AdapterIndex -Dhcp Enabled
        } else {
            foreach ($ip in $OriginalIps) {
                New-NetIPAddress -InterfaceIndex $AdapterIndex `
                    -IPAddress $ip.IPAddress -PrefixLength $ip.PrefixLength | Out-Null
            }
            foreach ($route in $OriginalRoutes) {
                New-NetRoute -InterfaceIndex $AdapterIndex `
                    -DestinationPrefix "0.0.0.0/0" -NextHop $route.NextHop | Out-Null
            }
        }
    } catch {
        Write-Warn "Could not fully restore adapter: $_"
        Write-Info "You may need to manually reset your ethernet adapter."
    }
}

Write-Host ""
if ($RadioUp) {
    Write-Success "SUCCESS - the radio is running stock OpenWrt at $RadioIp."
    Write-Host ""
    Write-Info "Next: set your adapter to $LaptopIp/24, open http://$RadioIp"
    Write-Info "and set a root password (it is blank by default)."
} else {
    Write-Warn "OpenWrt did not answer at $RadioIp."
    Write-Info "Set your adapter to $LaptopIp/24 and try http://$RadioIp from the"
    Write-Info "port farthest from the barrel jack. If it still doesn't load, run"
    Write-Info "this script again."
}

Write-Host ""
Read-Host "Press Enter to exit"
