# ATG DisplayStation

In-house camera display appliance built by Applied Technology Group (ATG) to replace Eagle Eye's retired DisplayStation. It runs an auto-starting grid of RTSP camera streams (ffplay) on an Intel NUC running Zorin OS 18.

> This software is maintained in-house and may have bugs. Report issues to Edward Roche — edwardr@atgfw.com.

---

## Hardware

| Cameras on screen at once | Minimum NUC |
|---|---|
| Up to 16 | Intel i3, 8 GB RAM |
| More than 16 | Higher-spec NUC (i5/i7, 16 GB) — test the layout before deploying |

---

## Setup

### 1. Install Zorin OS 18
- Install Zorin OS 18 on the NUC and create the local user that will run the display.
- Auto-login is enabled by the installer (step 4), so it doesn't need to be set during the OS install.

### 2. Set the BIOS to power on after an outage
- In the NUC BIOS: **Power → After Power Failure → Power On** (wording varies slightly by model).
- This makes the DisplayStation come back on its own after a power loss.

### 3. Log in to the Xorg session
- On the login screen, click the gear icon and choose **Zorin Desktop on Xorg** before logging in for the first time.
- The installer also sets `WaylandEnable=false`, so after the first reboot Xorg is the only session. Xorg is required for reliable remote access (RustDesk).

### 4. Install the DisplayStation software
Open a terminal and run:

```bash
sudo apt update
sudo apt install -y git curl
bash <(curl -fsSL https://raw.githubusercontent.com/ImAChicken/DisplayStation/main/install.sh)
```

- The installer will ask for the user's sudo password.
- It installs dependencies, creates the **DisplayStation** desktop icon, sets the display to start on login, and configures Zorin as an appliance:
  - Auto-login enabled, Wayland disabled
  - Screen blanking, sleep, and screen lock disabled
  - Taskbar set to Intellihide
  - **All automatic OS updates disabled** (updates must be applied manually during maintenance)

### 5. Verify the taskbar settings
The installer sets these automatically, but confirm them:
- **Taskbar Settings → Panel Intellihide**: enabled
- Uncheck **"Only hide the panel from windows: Overlapping"**
- **"The panel only hides from"**: All Windows

### 6. Restore defaults
- Double-click the **DisplayStation** desktop icon → **Restore Defaults** → **DEFAULT**.
- The software deploys preloaded with the ATG office cameras and layouts. Restore Defaults clears them so the NUC is ready for the customer's cameras.

### 7. Add cameras
- Double-click the **DisplayStation** desktop icon → **Add / Remove Cameras**.
- If the top list is already populated, Restore Defaults (step 6) was missed.
- Give every camera a clear, descriptive name — it makes building layouts much easier.
- If no cameras are discovered, check the NUC's network settings (same subnet/VLAN as the cameras, ONVIF enabled on the cameras).

### 8. Create a layout
- DisplayStation icon → **New Camera Layout**.
- An interactive menu walks through building the grid. Consider showing the customer how to do this so they can make their own layouts.

### 9. Select the layout
- DisplayStation icon → **Set Camera Layout** and choose the layout you just created.

### 10. Review `SETTINGS.txt`
Located in `~/DisplayStation/SETTINGS.txt`:

| Setting | Default | Notes |
|---|---|---|
| `REBOOT_TIMER` | `2h` | How long each stream runs before it is refreshed. Values under ~20 seconds cause severe performance problems. |
| `RESTART_TIME` | `20:00` | **The NUC reboots daily at this time.** Confirm with the customer that this doesn't fall during hours they rely on the display. |
| `RUN_INDEFINITE` | `1` | `0` is test mode (each stream cycles 5 times). |

### 11. Set up remote access (RustDesk)
```bash
bash ~/DisplayStation/scripts/installRustDesk.sh
```
- Installs the latest RustDesk client using RustDesk's public servers and enables the background service so it survives reboots.
- **Prompts for the remote connection password** (minimum 12 characters, entered twice). Leave it blank to have the script generate a random 128-character password and print it.
- Prints the **RustDesk ID** at the end.
- **Record the ID and password in Passportal** under the client, as a credential for this NUC. The password is not saved anywhere on the device.

### 12. Launch and test
- DisplayStation icon → **Start DisplayStation**. It should work right away without a reboot.
- **Then test a real power loss:** unplug the NUC, plug it back in, and confirm it powers on, logs in, and opens the camera layout on its own. This checks the BIOS setting, auto-login, and autostart together.
- Connect once via RustDesk from the office to confirm remote access.

---

## Maintenance

- **Software updates:** DisplayStation icon → **Check for Updates**. Local cameras, layouts, and settings are kept unless you choose to overwrite them.
- **OS and RustDesk updates:** automatic updates are disabled. Apply them manually during scheduled maintenance:
  ```bash
  sudo apt update && sudo apt upgrade -y
  bash ~/DisplayStation/scripts/installRustDesk.sh --update-only
  ```
- **Devices deployed before RustDesk was added (December 2026):** "Check for Updates" downloads the new scripts but does not run them. On each older device, update first, then open a terminal and run:
  ```bash
  echo $XDG_SESSION_TYPE                            # "x11" = skip the next line, "wayland" = run it
  bash ~/DisplayStation/scripts/configureZorin.sh   # switches the login to Xorg (safe to re-run)
  bash ~/DisplayStation/scripts/installRustDesk.sh  # installs RustDesk and prompts for the password
  sudo reboot
  ```
  Record the RustDesk ID and password in Passportal, then confirm the cameras come back up after the reboot and that you can connect remotely.
- **Starting over:** DisplayStation icon → **Restore Defaults** deletes all cameras and layouts.

---

## Configuration files (not shared between sites)

| File | Contents |
|---|---|
| `RTSP1.txt` | Cameras for this site, **including camera credentials**. |
| `onvifScan.txt` | Latest ONVIF discovery results for this site. |
| `customLayouts/` | Layout files |
| `SETTINGS.txt` | Site settings (see step 10) |

Never commit a site's real `RTSP1.txt` or `onvifScan.txt` back to this repository.
