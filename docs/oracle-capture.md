# Oracle data-line capture (logic analyzer)

A complete, standalone procedure for capturing the data the Oracle's receiver box sends to the display on terminal **T2**, with the HiLetgo 8-channel logic analyzer and PulseView on a Linux laptop. Copy this one file to the laptop; everything needed is here.

**What you bring back:** one `.sr` capture file and the filled-in [results sheet](#9-results-sheet).

**Why:** the capture shows the format of the box-to-display link (baud rate, whether the line is inverted, and whether it carries the same 32-byte packets as the XBee), which decides how the RAK receiver will drive the display. Background and earlier measurements: [hardware.md, "What the Oracle manual says"](hardware.md#what-the-oracle-manual-says).

## 1. What you need

| Item | Notes |
| --- | --- |
| Laptop with Linux (written for Linux Mint 22 / Ubuntu 24.04) and a free USB port | Other distributions: same packages, names may differ |
| HiLetgo 24 MHz 8-channel logic analyzer + its USB cable | Inputs are rated **0-5 V only** |
| Test hook clips (Goupchn set) or jumper wires | Two leads: CH0 and GND |
| Resistors: two 470 Ω and one 1 kΩ | Series resistance between T2 and the analyzer (current limit) |
| Soldering iron and solder (or tightly twisted leads) | Two joints in the resistor chain |
| Multimeter | Safety checks before the analyzer is connected |
| Duplex (splitter) phone adapter + screw-terminal RJ11 jack | Same setup as the 2026-11-20 readings |
| The Oracle display (batteries in), its receiver box and the phone cable | The 9 V adapter is **not** used during the capture |

## 2. Laptop setup (one time)

Open a terminal.

1. **Install PulseView and the analyzer firmware:**

   ```
   sudo apt update
   sudo apt install pulseview sigrok-firmware-fx2lafw
   ```

   PulseView brings in libsigrok, which installs the USB permission rules (`/lib/udev/rules.d/60-libsigrok.rules` and friends). The desktop used PulseView 0.4.2 and sigrok-firmware-fx2lafw 0.1.7; any similar version works.

2. **Permissions.** The analyzer is a USB device, not a serial port, so it does **not** use the `dialout` group (that one is for serial ports such as the RAK boards and USB-serial adapters). libsigrok's rules give access two ways: automatically to whoever is logged in at the laptop's screen (the `uaccess` rule), and to members of the `plugdev` group. Make sure you're in `plugdev` too, as a fallback:

   ```
   groups
   ```

   If `plugdev` isn't listed:

   ```
   sudo usermod -aG plugdev $USER
   ```

   then log out and back in. While you're here, `dialout` is worth adding as well if you'll ever flash or monitor a RAK board from this laptop: `sudo usermod -aG dialout $USER` (log out and in again).

3. **Reload the rules** (or just reboot):

   ```
   sudo udevadm control --reload-rules && sudo udevadm trigger
   ```

4. **Check the analyzer is seen.** Plug it in, then:

   ```
   lsusb
   ```

   Look for a new line. These clones usually show as `0925:3881` ("Lakeview Research Saleae Logic") before PulseView loads its firmware, and as `1d50:608c` ("fx2lafw") after (**verify**: the exact ID depends on the clone). Either means the laptop sees it.

5. **Test PulseView with nothing connected** to the inputs: start `pulseview`, click the device selector at the top left ("Connect to Device"), choose driver **fx2lafw (generic driver for FX2 based LAs)**, interface **USB**, click **Scan for devices**, pick the device it finds, then **OK**. Click **Run**: you should get flat lines on D0-D7. If the scan finds nothing, see [Troubleshooting](#10-troubleshooting).

## 3. Safety rules (read before wiring)

- **Never connect the analyzer to T1 or T4.** They carry 5.5-9 V, more than the analyzer's 5 V limit.
- **The 9 V adapter stays unplugged for the whole capture.** On batteries nothing on the cable is above about 5.5 V (T1, the box's supply), so T2 can't go higher; the series resistors limit any current into the analyzer. On the adapter T2 could reach about 8 V: too high.
- **Nothing from T2 to ground.** A 1.9 kΩ divider to ground (the first attempt, 2026-11-21) loaded T2 so much that the box stopped sending. T2 tolerates only a very light load; the analyzer's input is one.
- **Ground first, signal second.** Connect the analyzer's GND lead before CH0, and remove CH0 first.
- **Do the meter checks in step 6 before the analyzer is connected.**

## 4. Terminal numbering

On the screw-terminal jack, with the locking clip facing **down**, terminals are numbered 1-4 left to right; terminal 4 has the red wire.

| Terminal | What it is (measured 2026-11-20) |
| :---: | --- |
| T1 | Supply from the display back to the box: about +8.2 V on the adapter, about +5.45 V on batteries |
| T2 | **Data, box to display.** Rests near 0 V |
| T3 | Ground |
| T4 | 9 V from the adapter to the display (near 0 V on batteries) |

## 5. Build the series resistor chain

```
T2 ──[470 Ω]──[1 kΩ]──[470 Ω]──► analyzer CH0      (nothing from the chain to T3)
T3 ─────────────────────────────► analyzer GND
```

- The three resistors in **series** (about 1940 Ω) only limit current; the analyzer's input draws almost nothing, so T2 sees no load. This is what worked on 2026-11-21.
- Solder (or twist tightly) the two joints. Check with the meter: about 1940 Ω end to end.
- One end goes under the **T2** screw; the other end gets the analyzer's **CH0** clip. **No resistor goes to T3.**
- Abort rule: if the box light stops flashing when CH0 is connected, unclip CH0.

## 6. Procedure

**Oracle counters (before the capture, adapter still plugged in):**

1. Normal setup: 9 V adapter → box → splitter → display, display on.
2. Enter diagnostic mode: press **MIN**, then **SELECT**.
3. Go to **TIME** (good packets right, bad packets left). Press **WIND SPEED** to reset the counters. Write down what TIME shows.
4. Exit diagnostic mode. **Do not press BAROMETER in diagnostic mode: it is a factory reset that erases all data.**

**Switch to batteries and check voltages (analyzer NOT connected yet):**

5. **Unplug the 9 V adapter** from the box. The display goes dark; that's expected. The box keeps running on the display's batteries: its light should still flash about every 2 s. Write down whether it flashes.
6. Screw-terminal jack on the splitter's spare port, resistor chain on T2 (step 5). With the meter on DC volts, black probe on T3:
   - **T1 should read about 5.2-5.5 V.** If it reads above 5.5 V (about 8 V means the adapter is still connected): stop.
   - **T4 should read under 1 V.**
   - **The free end of the chain should read under 1 V** (T2 mostly idle, low).

   Write all three down.

**Capture:**

7. Plug the analyzer into the laptop. Connect its **GND** lead to **T3**, then **CH0** to the free end of the chain. Check the box light is still flashing. (On the HiLetgo board the inputs may be labeled CH1-CH8, which PulseView shows as D0-D7: the first input is D0. **Verify** with the labels on yours.)
8. In PulseView (device connected as in setup step 5):
   - Sample rate: **1 MHz** (more than 100 samples per bit at 9600 baud).
   - Number of samples: **10 M** (10 seconds, about five packets).
   - Click **Run** and wait for it to finish.
9. You should see bursts on D0 about every 2 seconds. Zoom into one burst: it should look like a run of short pulses.
10. **Save:** File → Save As, name it `oracle_t2_battery_YYYYMMDD.sr` (today's date), into a folder you'll remember.
11. If nothing moved on D0, check the clips and try once more; save that try too (`..._try2.sr`).

**Finish:**

12. Disconnect **CH0** first, then GND. Unplug the analyzer.
13. Plug the 9 V adapter back in. The display comes back on.
14. Enter diagnostic mode (MIN, then SELECT), go to TIME and write down the good and bad counts. (Whether the counters survived the switch to batteries is unknown; just record what you see.)
15. Remove the resistor chain and screw-terminal jack; put the setup back to normal. Check the display is showing live wind.

## 7. Optional: decode it yourself

In PulseView, click the decoder button (the yellow and green "add protocol decoder" icon), choose **UART**, and set:

- RX: **D0**
- Baud rate: **4800**, data bits 8, parity none, stop bits 1, **Invert RX: yes**
- Data format: **hex**

Result from 2026-11-21: **4800 baud, Invert RX = yes**; each burst then starts `33 80 00`, the XBee's packet unchanged. Use those settings; if a later capture differs, try 9600 and Invert RX = no. Note what you saw on the results sheet. Not required; the `.sr` file is enough for the desktop to decode.

## 8. Bring back

- The `.sr` file(s), copied into the project folder on the desktop (a `captures/` folder is fine).
- The results sheet below, filled in.

## 9. Results sheet

| Item | Value |
| --- | --- |
| Date and time | |
| Oracle TIME before the capture (good / bad), after the reset | |
| Box light flashing on batteries? | |
| T1 to T3 on batteries (V) | |
| T4 to T3 on batteries (V) | |
| Chain free end to T3 (V) | |
| Saw bursts on D0 about every 2 s? | |
| Capture file name(s) | |
| Optional decode: `33 80 00` seen at 4800, inverted? | |
| Oracle TIME after the capture (good / bad) | |
| Display back to normal? | |
| Anything odd | |

## 10. Troubleshooting

| Problem | Try |
| --- | --- |
| PulseView "Scan for devices" finds nothing | Unplug and replug the analyzer; check `lsusb`; check `groups` shows `plugdev` (log out and in after adding it); run `sudo udevadm control --reload-rules && sudo udevadm trigger`; try another USB port or cable |
| PulseView says it can't upload firmware | Check `sigrok-firmware-fx2lafw` is installed: `dpkg -l sigrok-firmware-fx2lafw` |
| D0 is flat the whole capture | Box light flashing? Clips on the right points? CH0 on the right input (CH1 label = D0)? Is the analyzer's GND on T3? |
| D0 shows constant high | CH0 may be on T1 or T4: disconnect it right away and recheck the wiring |
| Box light stops when the chain or CH0 is connected | Something is loading T2: make sure nothing from the chain goes to T3 |
| Display doesn't come back after the adapter is plugged in | Check the splitter and cables are fully seated; unplug and replug the adapter |

## References

- [sigrok – PulseView][pulseview]: the capture software and its user manual.
- [sigrok – fx2lafw][fx2lafw]: the open firmware and driver for FX2-based analyzers such as this one, including the clones' USB IDs.
- [sigrok – UART decoder][uart-pd]: the decoder's options, including inverting RX.
- [sigrok – Supported hardware][fx2-clones]: the list of analyzers sigrok supports, including the generic FX2 24 MHz 8-channel boards.
- [Rainwise – Weather Oracle User's Guide][oracle-guide]: diagnostic mode, and the warning about BAROMETER.

[pulseview]: https://sigrok.org/wiki/PulseView
[fx2lafw]: https://sigrok.org/wiki/Fx2lafw
[uart-pd]: https://sigrok.org/wiki/Protocol_decoder:Uart
[fx2-clones]: https://sigrok.org/wiki/Supported_hardware
[oracle-guide]: https://rainwise.com/mwdownloads/download/link/id/424
