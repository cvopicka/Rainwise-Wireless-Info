# LoRa link firmware (RAK4631)

Firmware for the XBee replacement planned in [docs/hardware.md](../docs/hardware.md#lora-replacement-plan). One sketch, two roles:

- **Station:** reads the station's 32-byte packets at **115200** 8N1 on the J7 header UART (RX0; the station XBee's `BD` = 7; see [XBee configuration](../docs/hardware.md#xbee-configuration)), checks header and CRC, and transmits each valid packet unchanged. It stands in for the XBee's pin-sleep handshake (CTS follows SLEEP_RQ), reports its own health over the air once a minute, and accepts handshake-mode changes over the air, so a wrong guess about the station's controller doesn't mean another ladder trip.
- **Receiver:** receives LoRa packets, checks length, header and CRC, and writes the 32 raw bytes to USB and to the J7 header UART (TX0) at **4800 8N1** by default (the Oracle display's speed, captured 2026-11-21; 9600 selectable with `B`). That's the same 32 bytes an XBee in transparent mode (`AP` = 0) delivers, so `rainwise_logger.py` and the NAS service can read it as is.

| File | What |
| --- | --- |
| `platformio.ini` | PlatformIO project: `station` and `receiver` environments, RadioLib version pinned |
| `rainwise_lora/rainwise_lora.cpp` | The sketch (plain C++ rather than `.ino`, so PlatformIO doesn't have to generate declarations). Board pins and radio settings are in blocks at the top |
| `rainwise_lora/local_config.h.example` | Template for `local_config.h` (gitignored), which holds the private remote-command key |
| `rakwireless/` | RAK4631 board definition and variant files from RAK's RAK_PATCH_V2 ([RAK WisBlock PlatformIO guide][rak-pio]), unchanged. The variant files are LGPL-2.1 (inherited from the Arduino and Adafruit cores); see their headers |
| `replay_packets.py` | Bench test: sends packets from a logger CSV to a station-role board over USB |

Status: builds clean for both roles with PlatformIO (nordicnrf52 11.0.0, Adafruit nRF52 framework 1.7.0, RadioLib 7.8.1); an earlier version also built with arduino-cli (RAK nRF52 core 1.3.3). The CRC and framing code was tested on a PC against all 19,235 packets in a logged CSV, with junk bytes inserted and 1 % of the packets corrupted: every good packet was found and every corrupted one rejected. The status and command message encoding was also tested on a PC (round trip, corrupted message rejected, never mistaken for a weather packet). **On hardware (2026-11-07):** first board flashed as station; replayed packets over USB were all transmitted (`sent 23 dropped 0`). Second board flashed as receiver: replayed packets received with header and CRC intact (`good 19 bad 0`, RSSI -19 dBm, SNR 9.25 dB at a few meters). Status messages and remote commands work over the air (`s`, `1`, `2`, `0` each confirmed within 15 s), and the handshake mode survives a power cycle. **First range check (2026-11-08):** station board hung beside the weather station with its antenna within inches of the final antenna position, receiver at the farthest indoor point it will be used (basement): three status messages in a row received at RSSI -76 to -81 dBm, SNR 7.5 to 9.25 dB (SF10, 500 kHz, kit antenna) (close-range bench readings reach 10 dB, so SNR is still informative at this distance). The USB power bank then stopped, probably its light-load auto-off (the station draws little between transmissions); use one with an always-on mode for long tests. **Three receivers at once (2026-11-08):** all four boards flashed; with the replay running, all three receivers showed `good 42 bad 0` and the same packet bytes (RSSI -13 to -25 dBm on the bench). **Logger end to end (2026-11-08):** `rainwise_logger.py` on a receiver's USB port decoded the replayed packets correctly (temperature, humidity, pressure, wind, rain counter and check byte, byte 15 volts, bytes 17-18) and wrote them to a new CSV. **Station input through J7 RX0 (2026-11-14):** the replay sent through a 3.3 V USB-serial adapter into the station's J7 RX0 at 115200 was received by a receiver over LoRa, after the firmware switched J7 to `Serial2` (see [Board pins](#board-pins-rak4631)). **Receiver J7 output (2026-11-14):** a receiver's J7 TX0 into the USB-serial adapter at 9600 showed the replayed 32-byte packets, header `33 80 00`, CRC and check byte valid. **Rain fix (bench step 7, 2026-11-14):** with a fake station restart in the replay, the rain-fix receiver kept its counter continuous (raw 240 → 0, out 240 → 241 …; `station restarts seen 1`), wrapped 255 → 0 correctly, and `R` twice resynced out to raw. On its J7 TX0 the packets carried the continued counter (byte 13 = 241 after the restart, byte 14 = 255 − 241, CRC recomputed and valid). **Handshake pins (bench step 6, 2026-11-14):** mirror and cts-low gave the expected CTS and ON/SLEEP levels on J6 SCL and J7 TX0, SLEEP_RQ on J6 SDA was read and wakes counted (a hand-held jumper bounces, so it counts several wakes per touch; a controller's clean edge counts one); in released mode CTS reads 3.3 V through the base board's pull-up. **Buck converter (2026-11-14):** the PW-D buck from a 6.7 V battery gave 5.01 V with no load and 5.01 V powering the station through the USB-C screw-terminal plug; the station ran without restarts (status `up` 76, 136, 196, 256 s). Below its rated input, from a 5 V supply, the buck gave 4.62 V with no load and 4.56 V powering the station, and the station still ran without restarts (`up` 68 to 309 s in 60 s steps, LoRa normal). **Two stations (bench step 8, 2026-11-14):** a second board flashed as station ID 1234, both fed the replay at the same moment (the worst case). A receiver ignored 1234 (counted only) until `A` was turned on, then showed both, 1234 marked `other`; `rainwise_logger.py --no-xml` tagged each row with its station ID. With the original 0-40 ms random delay, the receiver logged 14 rows from its own station but only 9 from 1234 in 30 s, though both had sent every packet (`dropped 0`), and its own packets sometimes arrived at a lower SNR (2.5-4.5 dB instead of 8-10): both stations' channel checks passed at nearly the same moment and the packets overlapped. Offsetting the replays by a second gave 20 and 19 in 40 s. After widening the delay to 0-400 ms, the lockstep test gave 30 and 29 in 60 s, `dropped 0`. Not yet tested on hardware: the buck at exactly 6.0 V (passed through at 6.7 V and 5 V, so expected fine) and the station on the real controller.

## Radio settings

Every board must use the same values ([RadioLib][radiolib-sx1262]).

| Setting | Value | Why |
| --- | --- | --- |
| Frequency | 919.0 MHz | Between the LoRaWAN US915 uplink channels (902.3-914.9 MHz) and downlink channels (923.3-927.5 MHz), so it stays out of the way of nearby LoRaWAN gateways ([LoRaWAN Regional Parameters RP002][rp002]) and away from Meshtastic's US default near 906.9 MHz |
| Bandwidth | 500 kHz | FCC 15.247 digital modulation needs a 6 dB bandwidth of at least 500 kHz ([47 CFR 15.247][ecfr-15247]). Whether a LoRa 500 kHz signal measures ≥ 500 kHz at the 6 dB points is **verify** |
| Spreading factor | 10 | Starting point. Each step up gains range and roughly doubles airtime (table below) |
| Coding rate | 4/5 | Least overhead; packets are already CRC-protected end to end |
| Sync word | 0x12 (private) | Keeps Meshtastic (0x2B) and LoRaWAN (0x34) packets from being received |
| Power | +22 dBm | SX1262 maximum ([Semtech SX1262][sx1262]). Under the 15.247 limit of 1 W with antennas up to 6 dBi |
| Current limit | 140 mA | Overcurrent protection for +22 dBm ([Semtech SX1262][sx1262] datasheet) |

**Airtime** for one weather packet on the air (2-byte station ID + 32 bytes = 34 bytes) at 500 kHz, from the Semtech formula ([Semtech forum][lora-toa]). The station also prints the exact value from RadioLib at startup. One packet goes out every 2 s.

| SF | Airtime | Share of the 2 s interval |
| --- | --- | --- |
| 7 | 19 ms | 1.0 % |
| 9 | 62 ms | 3.1 % |
| 10 | 113 ms | 5.7 % |
| 11 | 226 ms | 11.3 % |
| 12 | 412 ms | 20.6 % |

Receiver sensitivity improves about 2.5 dB per SF step. Widening from 125 to 500 kHz costs about 6 dB (10·log10(4)), because the noise floor rises with bandwidth ([Semtech AN1200.22, LoRa Modulation Basics][an1200-22]). Pick the lowest SF that holds the link at the station's distance with margin; the range test below decides it. More airtime also means more transmit current at the station: at SF12 the transmitter is on 20 % of the time.

**Security:** like the XBee link today (`EE` = 0), packets are not encrypted or authenticated. The CRC catches errors, not forgeries. Remote commands must carry a 32-bit key from `local_config.h`, which keeps the public code from controlling your station; the key is sent in the clear, so someone recording the link could replay it. The worst a command can do is change how CTS behaves, which could stop the station's data until it's set back.

## Board pins (RAK4631)

From RAK's core ([RAK-nRF52-Arduino][rak-core], `variants/WisCore_RAK4631_Board/variant.h`, the same pins as `rakwireless/variants/rak4630/variant.h` here) and Meshtastic's RAK4631 variant ([Meshtastic variant.h][mesh-variant]):

| Signal | Pin | Note |
| --- | --- | --- |
| SX1262 NSS / DIO1 / RESET / BUSY | 42 / 47 / 38 / 46 | |
| SX1262 SCK / MISO / MOSI | 43 / 45 / 44 | On its own SPI bus (SPIM2). The core's default `SPI` goes to the WisBlock IO slot, not the radio |
| RF switch power | 37 | Driven HIGH; DIO2 switches TX/RX |
| TCXO | 1.8 V from DIO3 | |
| J7 UART RX0 / TX0 | 19 / 20 (`Serial2`) | RAK19003 header J7, pin 1 (square pad) RX0, pin 2 TX0. In the station role TX0 is released from the UART and drives ON/SLEEP. **Board revision matters:** from RAK19003 rev D on (ours are Ver.E) J7 carries RX0/TX0 = pins 19/20, opened as `Serial2`; rev B carried RX1/TX1 = pins 15/16 (`Serial1`) ([RAK forum][rak-forum-uart], [Meshtastic issue][mesh-2267]). RAK's datasheet still shows the old RX1/TX1 labels. Found on the bench 2026-11-14 (`UART bytes 0` until the firmware switched to `Serial2`). Build with `-DJ7_UART=1` for a rev B board |
| Station SLEEP_RQ in / CTS out | 13 / 14 | RAK19003 header J6 SDA / SCL, used as plain GPIO (I2C isn't used). The RAK19003's other IO pins are only on its board-to-board connectors ([RAK19003 datasheet][rak19003]) |
| Green LED | 35 | Blinks once per packet; fast blink = radio failed to start |

The J7 UART runs at `STATION_UART_BAUD` (115200) in the station role. In the receiver role it runs at `RECEIVER_BAUD_DISPLAY` (4800) unless the board's saved setting picks `RECEIVER_BAUD_ALT` (9600): in text mode press `B` twice to switch, and `i` shows the current speed.

**Oracle display output.** The Oracle's receiver box sends the display the same 32-byte packet at 4800 8N1, **inverted** (line idles low), on terminal T2 of the phone cable ([docs/hardware.md](../docs/hardware.md#what-the-oracle-manual-says)). The nRF52840's UART can't invert its output ([Nordic – nRF52840 UARTE][nrf-uarte]: the CONFIG register has only flow control, parity and stop bits), so a one-transistor inverter goes between J7 TX0 and T2. It also sets the voltage the display sees. Its parts and values wait for the resistor and transistor kits and the measurement of T2's high level on adapter power (**verify**). T2 must not be loaded: a 1.9 kΩ load to ground stopped the original box.

**Station handshake.** The station XBee uses pin sleep (`SM` = 1): SLEEP_RQ (socket pin 9) high = sleep, low = awake, and the XBee answers with CTS (pin 12) low when ready ([Digi pin sleep][xbee-pinsleep]). The station role reads SLEEP_RQ on J6 SDA and drives CTS on J6 SCL. SLEEP_RQ has a pull-up, like the XBee's own inputs. Three modes, changeable over the air and remembered across power cycles (stored in the nRF52's internal flash):

| Mode | Key | CTS | ON/SLEEP | Use when |
| --- | --- | --- | --- | --- |
| mirror (default) | `0` | Low while SLEEP_RQ is low (awake), high while asleep, exactly like the XBee | High while awake, low while asleep | Normal; matches what the controller saw before |
| cts-low | `1` | Always low (always ready) | Always high (always awake) | SLEEP_RQ never changes (controller doesn't drive it, or the wire is off) but the controller waits for a ready signal |
| released | `2` | Not driven by the firmware; the RAK19003's own pull-up on J6 SCL (about 4.7 kΩ) then holds it high, which an XBee-style controller reads as "not ready" | Not driven | The controller doesn't seem to care about either line, or to rule them out |

Which lines the controller really uses is unconfirmed (**verify**); the status message shows it. The station XBee has ON/SLEEP enabled (`D9` = 1), so the controller could be watching pin 13 instead of CTS; the station role drives both. The core's `Serial2.begin()` gives the UART control of J7 TX0, so the firmware disconnects TX0 from the UART afterwards (`releaseHeaderTx()`, per the UARTE chapter of the [nRF52840 Product Specification][nrf52840-ps]) and uses it as a plain output. The status message doesn't report ON/SLEEP; check it with a meter on J7 pin 2 (bench step 6). The LED blink is non-blocking so the 64-byte UART receive buffer can't overflow at 115200.

## Station ID and several stations

Every message on the air starts with a 2-byte **station ID**, like the XBee's PAN ID. All boards of one station (the station and its receivers) are built with the same ID in `rainwise_lora/local_config.h`; a receiver accepts only its own station's ID, so it always knows which station a packet came from. Messages from other IDs are counted and dropped (a text-mode note shows the first one; `i` shows the count). Commands carry the ID of the station they are for, and the station ignores any other. The ID identifies, it doesn't authenticate: the data is not encrypted and anyone could copy an ID (commands are still protected by the command key).

- **Pick an ID** per station: `python3 -c "import secrets; print(hex(secrets.randbelow(0xFFFE) + 1))"`, then set `STATION_ID` in `local_config.h` (see `local_config.h.example`). Without it the ID is `0000`, the same as anyone else who builds this firmware unchanged.
- **Frequency:** `LORA_FREQ_MHZ` in `local_config.h` can move a station's network to another channel (915.5-922.5 MHz keeps the 500 kHz channel inside the gap between LoRaWAN uplink and downlink, room for about 14 channels). Stations on different frequencies never collide, but a receiver listens to one frequency only, so a logger needs one receiver per frequency (the NAS service takes several, see below).
- **Sharing a frequency:** each station is on the air about 6 % of the time (113 ms every 2 s). Without precautions, with N stations about 0.887^(N−1) of the packets get through (pure ALOHA, [Abramson 1970][aloha]): 89 % with 2 stations, 62 % with 5, 34 % with 10, and the channel is full at about 17. Each packet carries every reading, so temperature, humidity and pressure (30 packets a minute) and rain (a running counter) survive heavy losses; wind suffers first. A stronger station usually still gets through a collision (capture effect, [Bor et al. 2016][bor2016]; margin for the SX1262 **verify**).
- **Listen before talk (station):** to keep collisions down, the station waits a random 0-400 ms before every transmission, so two stations sending every 2 s don't stay locked in step, then checks the channel with the SX1262's channel activity detection (CAD), which on the SX126x detects a transmission anywhere in the packet, not only its preamble ([Semtech AN1200.85][an1200-85], whose example uses the RAK4631). If it hears another LoRa transmission it backs off a random 30-150 ms and checks again; after 5 tries it sends anyway, so no packet waits long enough to be replaced by the next one (worst case about 1.3 s). The channel check can't hear a transmission that starts within a few ms of its own scan (one symbol at SF10/500 kHz is 2.05 ms; exact window **verify**), so the random delay must be wide: with 0-40 ms, two bench stations in lockstep collided about a third of the time and the weaker one lost those packets; with 0-400 ms the receiver got essentially all of both (see Status). Stations too far apart to hear each other but both in range of one receiver can still collide (the "hidden node" case). `#define LBT_ENABLED 0` in `local_config.h` turns the channel check off; the random delay stays. The status message counts how often the channel was busy and how often a packet went out anyway.
- **USB output is tagged:** in raw mode a receiver writes `RWP`, the station ID (2 bytes, big-endian), then the 32-byte packet. `rainwise_logger.py` and the NAS service read the tag into a `station_id` column; anything that only looks for `33 80 00` skips it. The J7 UART (the display and IP-100) gets plain 32-byte packets, as from an XBee.
- **Station status on USB:** in raw mode a receiver also writes each status message from its station (and from other stations when listening to all) as a 44-byte frame: `RWT`, the station ID (2 bytes, big-endian), RSSI (dBm, signed byte), SNR (dB × 4, signed byte), then the 37-byte status message with its own CRC. The NAS service stores these in its `station_status` table as metadata about the weather data: restarts, handshake behavior, errors, channel use, power save, the station battery and link quality, once a minute. (Status version 2, before 2026-11-15, was 35 bytes in a 42-byte frame; the NAS service reads both.) `rainwise_logger.py` ignores them.

**Logging several frequencies:** give the NAS service one receiver per frequency: list them comma-separated in `SERIAL_PORT` (e.g. `/dev/rainwise,/dev/rainwise2`) with a `devices:` line for each in `rainwise/docker-compose.yml`. Each row records which receiver (`source`) and which station (`station_id`) it came from.

**Listening to several stations (a logger such as the NAS).** A per-board setting, saved in flash like the rain fix: in text mode press `A` twice. The receiver then also passes other stations' weather packets to USB, each tagged with its own ID, so one NAS database can log several stations (filter on `station_id`). The display output, the rain fix and commands stay with the board's own station. The stations must share the receiver's frequency. Press `A` twice again to go back to its own station only.

`i` prints the board's settings: station ID, frequency, SF, listen-all, rain fix, J7 output speed, packet counts and the last other station heard.

**Testing with a second station on the bench:** flash a spare board as a station with another ID, which overrides the one in `local_config.h`:

```
PLATFORMIO_BUILD_FLAGS="-DSTATION_ID=0x1234" pio run -e station -t upload --upload-port <port>
```

Re-flash it normally afterwards.

## Status messages and remote commands

The station sends a 37-byte status message (header `RWS`, version 3; the byte layout is in the "Status" comment in `rainwise_lora.cpp`) at startup, every 60 s, and right after any command. It goes out between weather packets and never reaches the display or the logger: receivers forward only valid 32-byte `33 80 00` packets. In text mode (`d`) a receiver prints it like this:

```
[ABCD] status: up 3600 s, handshake mirror, SLEEP_RQ high (asleep), CTS high, wakes 30 (avg 9 ms, max 12 ms),
weather packets 1800, UART bytes 57600, TX errors 0, dropped 0, channel busy 0, sent anyway 0, commands on, last command 4,
power save off, battery 6.49 V | rssi -71 snr 9.5
```

How to read it:

- **wakes about 30 per minute** with a short awake time: the controller drives SLEEP_RQ for every packet, so mirror mode is right.
- **wakes 0 and SLEEP_RQ high** while **weather packets** stay at 0: the controller isn't waking the radio, or the SLEEP_RQ wire is loose. With CTS held high the controller may be waiting; try `1` (cts-low).
- **UART bytes rising but weather packets not**: data arrives but doesn't frame, e.g. wrong baud rate.
- **Weather packets rising**: the link works; the receivers are getting data.
- **Channel busy rising**: the channel check heard something: another LoRa device on this frequency (another station, or someone else's equipment), or a false alarm from noise. On 2026-11-15 it rose on almost every transmission with no other station on the air; the scanner traced that to the station board's own channel check (see [Choose the station board](#choose-the-station-board-do-this-first)), and a different board with the threshold at 25 read 0. Each one costs only a short back-off. **Sent anyway** rising as well means the channel is really crowded, and moving to another frequency (`LORA_FREQ_MHZ`) is the fix.
- **Battery**: the station's battery voltage from byte 15 of its last weather packet (`unknown` until one arrives); the same formula as the logger's `station_v`.

Commands, typed in a receiver's text mode: `0` / `1` / `2` set the handshake mode, `P` (twice within 5 s) turns station power save on or off, `s` asks for status now. The receiver sends the command just after it next hears the station (the station listens right after its own transmissions), plus one try after 3 s of silence, and **repeats it after each station transmission until a reply carries its sequence number** (`command seq N confirmed`), up to 5 sends. The station's reply shows the new settings and the sequence number under "last command". With weather packets flowing a command is confirmed in under a second; with the station idle (status only, once a minute) it can take up to a minute. After 5 unconfirmed sends the receiver says so; type it again. Sequence numbers start at a random value when a receiver starts, so an old reply can't confirm a new command.

**Power save (station, remote setting, off by default).** In power save the station listens for commands only for 0.5 s after each of its own transmissions and puts the SX1262 to sleep (settings kept) the rest of the time, and its main loop pauses 1 ms per pass so the nRF52 can sleep between events. Receivers send commands right after hearing the station, and a command takes about 80 ms on air, so they arrive inside that window. Station data and the handshake pins are still serviced about every millisecond (the UART receives by interrupt into a 64-byte buffer that takes about 5.5 ms to fill at 115200). Weather packets are sent exactly as before. The setting is saved in flash and shown in the status message (`power save on/off`) and by `i` on a receiver (as last reported). Expected saving, from datasheets and **not yet measured**: the radio receives about 25 % of the time instead of all the time (SX1262 receive about 5 mA, sleep about 1 µA ([Semtech SX1262][sx1262])), and the processor sleeps between events. Measured 2026-11-24 from the battery side (meter in series between the battery and the buck, no replay, status message once a minute): **power save off 16.9 mA, on 11.25 mA**, of which the buck alone takes 3.7 mA; so the RAK itself draws about 13.2 mA off and 7.6 mA on. Install with power save on. Bench test 2026-11-15: 51 replayed packets, 51 good, 0 dropped, commands confirmed on the first try; with the station idle a command was confirmed on the second send, right after the next status message; the handshake pins (bench step 6 repeated with power save on) followed SLEEP_RQ at once, as in normal mode. A later "auto" setting (power save when the battery, byte 15, drops below a threshold) is planned once overnight battery readings are in.

Receiver settings keys: `i` this board's settings, `A` listen to all stations on/off (previous section), `B` J7 output 4800/9600 baud, `r` rain report, `R` rain resync, `F` rain fix on/off (next section). `A`, `B`, `R`, `F` and `P` must be pressed twice within 5 s.

All boards of a station need the same key and station ID in `rainwise_lora/local_config.h` (copy `local_config.h.example`; generate a key with `python3 -c "import secrets; print(hex(secrets.randbits(32)))"`). Without the file, the station ignores commands and receivers refuse to send them; the status message says "commands OFF".

## Rain fix for the Oracle display (receiver setting)

The station's rain counter (byte 13) restarts at 0 every time the station powers up. The IP-100 ignores that, but the Oracle display counts the drop as up to 2.55 in of rain; two station power cycles in November 2026 added several inches to its totals ([docs/protocol.md](../docs/protocol.md)). The station still sends exactly what its controller sends. The fix is a **per-board setting on the receiver that feeds the Oracle**, saved in its flash, so every receiver runs the same firmware and any one (the spare too) can take that job.

With the rain fix on, the receiver keeps its own continuous rain counter and sends that to the J7 UART (the display), with byte 14 (255 − counter) and the CRC recomputed. Its USB output stays the station's original bytes, for the logger.

- Normal packets add (new − old) mod 256 tips, so counter wraps and real rain are kept.
- After a gap of more than 30 s with no packets, a counter that went down is a station restart: only the tips since the restart (the new value) are added. Rain that falls during a radio outage is still counted.
- Without a gap, more than 10 tips in one packet (18 in/h) is also taken as a restart.
- The counter is saved in flash, so a power cut at the Oracle end doesn't cause a jump either.

Limits: a restart within 30 s of the last packet, while the counter was at 246 or above, still adds up to 0.10 in; a real counter wrap during an outage longer than 30 s loses those tips. Both should be rare.

**Turning it on (once, on the bench):** in the Oracle receiver's text mode press `F` twice. It starts level with the station's counter, so turning it on makes no jump. Only one board should have it on.

**Checking it:** `r` on the Oracle receiver prints its state; `r` on any other receiver asks it by radio, and the reply comes back after the next station packet:

```
[ABCD] rain fix: on, display counter 66, station counter 3, offset 63, station restarts seen 2, last rain command 5, up 86400 s
```

The offset is how far the display's counter has moved away from the station's; it does no harm, because the Oracle only uses the differences.

**Resync (`R` twice):** sets the display counter back to the station's. The Oracle will count the step (the offset) as rain, so do it right before clearing the Oracle's rain totals, e.g. at the 1 January reset: press `R` twice (on any receiver), wait for the confirming rain report, then clear the Oracle's totals. Works by radio like `r`.

Remote rain commands use the same key as station commands. The station ignores them.

## Building and flashing (PlatformIO in VS Code)

PlatformIO downloads the compiler, the Adafruit nRF52 framework, the upload tool (`adafruit-nrfutil`) and the pinned RadioLib version by itself ([PlatformIO `platformio.ini`][pio-ini]). The standard nordicnrf52 platform has no RAK4631 board, so `boards_dir` points at RAK's board files in `rakwireless/` ([RAK WisBlock PlatformIO guide][rak-pio]).

1. The PlatformIO extension only finds a project whose `platformio.ini` is at the top of a workspace folder. Open `lora/` as its own folder, or add it to the workspace with **File > Add Folder to Workspace**.
2. In the PlatformIO sidebar, under **Project Tasks**, pick the **station** or **receiver** environment, then **Build**, **Upload** or **Monitor**. From a terminal in `lora/`:
   ```
   pio run                          # build both roles
   pio run -e station -t upload     # build + flash the station role
   pio run -e receiver -t upload
   pio device monitor               # 115200; keys are sent as you type
   ```
   `pio device list` shows the board's port, usually `/dev/ttyACM0`. Add `--upload-port` if several boards are plugged in. Upload resets the board into its bootloader automatically ("1200 bps touch"). If that fails, double-press the reset button and try again.
3. For the replay script: `pip install -r requirements.txt` from `lora/` (just [pyserial][pyserial]).
4. Create `rainwise_lora/local_config.h` from the example before building: it holds the command key and the station ID (see above). Every board of a station needs the same file.

Uploading replaces Meshtastic but keeps RAK's bootloader. To go back, drag the Meshtastic UF2 onto the board's USB drive ([RAK4631 Quick Start][rak4631-qs]).

## Choose the station board (do this first)

**Before deciding which board becomes the station, scan every board with the scanner.** Any setup needs at least two boards, and they are not all equal: on 2026-11-15 one of four RAK4631 modules from the same order had a channel check (CAD) that reported "busy" 50-70 % of the time on an empty channel, while the others read 0-12 % (the antennas were swapped to prove it was the module, not the antenna). That board works normally as a receiver, which never runs the channel check, but as the station it made listen-before-talk useless: the channel looked busy almost every time, so packets waited for back-offs and went out anyway.

The scanner is a third build role that never transmits. It runs the channel check back to back, about 45 times a second, on seven frequencies across the band and on 919 MHz with several thresholds (10 s each, about 100 s per sweep), and prints how often each said "busy" together with the signal strength (RSSI). A real signal shows a higher RSSI at busy moments; false alarms sit at the background level.

1. Antenna on every board. Flash the scanner: `pio run -e scanner -t upload --upload-port <port>` (as many boards at once as you have USB ports; scanning side by side is the fairest comparison).
2. Read at least two sweeps: `pio device monitor -p <port>`. Each line: frequency, threshold (`peak`), number of checks, `busy`, the busy rate over all sweeps, and RSSI.
3. **Pass:** at your frequency (919 MHz unless `LORA_FREQ_MHZ` is changed) and the station's threshold (`peak 25`, `LBT_DET_PEAK`), **busy under 1 %**. Pick the cleanest passing board as the station; the others become receivers. If none passes, raise `LBT_DET_PEAK` (the 919 MHz lines at peak 27 and 30 show what that would do).
4. Flash the chosen roles (station, receiver) over the scanner. Settings saved in flash (handshake, power save, rain fix) belong to a board, so set them after choosing.

Bench results 2026-11-15, three boards side by side (busy per check):

| Board | 903-927 MHz at peak 23 (RadioLib default) | 919 MHz at peak 25 / 27 / 30 |
| --- | --- | --- |
| A (now receiverOracle) | 0-6 % | 0 / 0.2 / 0 % |
| B (now the station) | 3-12 % | 0-0.3 / 0 / 0 % |
| C (was the station, now receiverIP100) | 52-71 % | 27-29 / 13 / 1.7 % |

Background RSSI was about -95 to -101 dBm on all three, and no higher at busy moments: false alarms, not other transmitters. After the swap, the new station sent 65 replayed packets with `channel busy 0`. The station's threshold is now 25 (`LBT_DET_PEAK`) instead of RadioLib's 23, which comes from Semtech's table for 125 kHz while this link uses 500 kHz (the right value for 500 kHz is **verify**).

## Bench test (four kits)

Flash one board as **station** (S) and three as **receivers** (R1-R3), choosing the station with the scanner first (previous section). Keep them a few meters apart with antennas attached. Never transmit without an antenna, because it can damage the radio.

1. **First link.** Run `pio device monitor -p <R1 port>` and press `d` to switch R1 to text mode. In a second terminal, from the repo root, run `python lora/replay_packets.py <S port> rainwise_log.csv`. R1 should print an `ok` line with RSSI and SNR every 2 s, and the `bad` count should stay at 0.
2. **Logger end to end.** Put R1 back in raw mode (`d` again, or unplug and replug), close the monitor, and run `python rainwise_logger.py --port /dev/ttyACM1 --no-xml` on it. The rows should match the replayed CSV.
3. **Several receivers.** R2 and R3 should count the same packets as R1 at the same time.
4. **J7 UART output.** Connect a 3.3 V USB-serial adapter's RXI to R1's J7 TX0 and GND, open it at 4800 8N1 (or 9600 if `B` was set), and check that the same 32-byte packets come out. This is the output that will feed the Oracle through the inverter.
5. **Live station data (optional).** If you have a 3.3 V XBee breakout whose DOUT pin you can reach, wire XBee DOUT to S's J7 RX0 and connect the grounds. S then relays the live station packets over LoRa. A receiver-configured XBee outputs at **9600**, so build S with `STATION_UART_BAUD` set to 9600 for this test. Check that both sides are 3.3 V logic first (**verify**).
6. **Status and commands, no station needed.** With S running and R1 in text mode, a status line should appear every minute (`SLEEP_RQ high (asleep)` with nothing connected, because of the pull-up). Briefly connect S's J6 SDA to GND with a jumper: SLEEP_RQ shows `low (awake)`, and removing the jumper counts one wake. Type `1`, `2`, `0` on R1 and check that each reply shows the new mode and command number; measure J6 SCL (CTS) with the VTVM: low in cts-low, following SDA in mirror, and about 3.3 V in released, because the RAK19003 has a pull-up on SCL (measured 4.66 kΩ to J6 VDD; it is an I²C line). J7 pin 2 (TX0, ON/SLEEP) is the opposite: about 3.3 V in cts-low, floating in released, and in mirror 0 V with SDA open (asleep) and 3.3 V with SDA jumpered to GND (awake). Power-cycle S and check that the mode was remembered.
7. **Rain fix.** On the receiver that will feed the Oracle, press `F` twice (rain fix on), then run `python lora/replay_packets.py ports/station rainwise_log.csv --tip-every 3 --restart-after 20`. That adds a fake tip every 3 packets and, after 20 packets, pauses 40 s and starts the counter again at 0. In that receiver's text mode the `rain raw->out` numbers should go up together, then after the pause the raw counter drops to 0 while the out counter carries on without a jump. `r` on another receiver should show `station restarts seen 1`. Then try `R` twice and check that the out counter equals the raw one again. Last, check the J7 UART bytes with the 3.3 V USB-serial adapter (step 4): byte 13 is the out counter, and the CRC must be valid.
8. **Station ID.** Flash one spare board as a second station with another ID (`PLATFORMIO_BUILD_FLAGS="-DSTATION_ID=0x1234"`, see [Station ID](#station-id-and-several-stations)) and replay into both stations. The receivers print only their own station's lines, plus one `note: heard another station, ID 1234`; `i` counts the others. Press `A` twice on one receiver: it now shows both, the other marked `other`. In raw mode, `rainwise_logger.py --no-xml` on that receiver shows each row with its `[ID]`. With both stations replaying at once, their status lines should show `channel busy` counting up now and then (listen before talk at work) and `sent anyway` staying at or near 0, and the receivers' `bad` count should stay low. Re-flash the spare normally afterwards.
9. **Range.** Carry a laptop with a receiver in text mode toward and past the station distance. Note RSSI and SNR, then repeat at other SF values (all boards must change together).

## Station wiring: XBee breakout to RAK19003

Five signal wires plus power. The breakout ([SparkFun BOB-08276][sf-xbee-bob]) plugs into the station's XBee socket in place of the XBee, through 2 mm male headers ([PRT-10112][sf-2mm-header]), and brings the 20 XBee pins out to 0.1" (2.54 mm) holes. Pin names are from Digi's through-hole pinout ([Digi pin signals][xbee-pins-802]); the RAK19003 header pins are from its datasheet ([RAK19003 datasheet][rak19003]).

| Wire | Color | Breakout (XBee pin) | RAK19003 | Signal | Direction |
| --- | --- | --- | --- | --- | --- |
| 1 | **green** | **Pin 3** DIN | **J7 pin 1** RX0 | Station data, 115200 8N1 | station → RAK |
| 2 | **black** | **Pin 10** GND | **J7 pin 3** GND | Ground | — |
| 3 | **blue** | **Pin 9** SLEEP_RQ | **J6 pin 4** SDA | Controller wakes / sleeps the radio | station → RAK |
| 4 | **yellow** | **Pin 12** CTS | **J6 pin 3** SCL | "Ready" back to the controller | RAK → station |
| 5 | **white** | **Pin 13** ON/SLEEP | **J7 pin 2** TX0 | "Awake" back to the controller | RAK → station |

**Wire colors (project standard, use the same on the bench, in the docs and at the mast).** Red is used only for the +5 V supply and black only for ground. The two J6 wires follow SparkFun's Qwiic convention for I²C (blue SDA, yellow SCL) ([SparkFun Qwiic][qwiic]); the rest are this project's choice. Breakout pin 1 (3.3 V) gets no wire at all, so it can't be mistaken for a power feed. If a ready-made pigtail comes in other colors, label each wire with its signal name instead.

**Connectors.** Solder the wires to both boards (the station sits outdoors; push-on Dupont contacts loosen and corrode with vibration and temperature cycling) and add strain relief. To keep the RAK removable, put one **latching** 5-pin wire-to-wire connector inline for the five signals, and bring power in separately through the USB-C screw-terminal plug (below). Keeping them apart means 5 V can never be plugged onto a 3.3 V signal pin. Ground is shared in both paths, which is fine because it is one reference point. Check the lock type: JST **XH** is common in kits but has only a friction lock ([JST XH][jst-xh]); JST **SM** (the common LED-strip connector) and JST **XA** have a latch ([JST SM][jst-sm], [JST XA][jst-xa]). Any latching connector on hand works. **Chosen for now: JST-XH style (2.54 mm kits) from stock**, the sturdier of the two friction-lock types on hand (XH: 3 A, AWG 22-30; PH 2.0 mm: 2 A, AWG 24-32, [JST PH][jst-ph]). Because it only has a friction lock, hold the two halves together: a cable tie around both, or a dab of hot glue or silicone that can be peeled off.

**Station RAK board connectors (as built 2026-11-14).** Two 4-pin JST-XH-style headers are soldered into J6 and J7 from the back of the RAK19003, so the harness plugs in from the back. Each plug position sits over one header pin; name the positions by the pin's silkscreen label (front side):

| Plug | Over pin | Wire |
| --- | --- | --- |
| J6 plug | VDD (3.3 V output) | **empty** |
| J6 plug | GND | **empty** |
| J6 plug | SCL | **yellow** (CTS) |
| J6 plug | SDA | **blue** (SLEEP_RQ) |
| J7 plug | BOOT | **empty** |
| J7 plug | GND | **black** |
| J7 plug | TX0 | **white** (ON/SLEEP) |
| J7 plug | RX0 | **green** (station data) |

**Receiver connectors.** The station, receiverIP100 and receiverOracle boards all have the same J6 and J7 headers (receiverNAS has none; it only uses USB), so any of them can take either role and the station harness fits whichever board the scanner picks. A receiver uses only the J7 plug, with two wires:

| Plug | Over pin | Wire |
| --- | --- | --- |
| J7 plug | BOOT | **empty** |
| J7 plug | GND | **black** (ground) |
| J7 plug | TX0 | **white** (data out, 4800 8N1 by default; to the Oracle through the inverter) |
| J7 plug | RX0 | **empty** |

J6 is not used on a receiver. Black and white sit in the same positions as on the station's J7 plug. Where they land at the Oracle's receiver box and the IP-100 depends on tasks 3 and 4 (pinouts and logic level not yet known; the Oracle link may be 5 V logic, **verify**).

Check each plug position against its pin with the meter before first use: the J6 VDD and J7 BOOT positions must never get a wire.

**Do not connect:**

- Breakout **pin 1** (VCC 3.3 V): the station's 3.3 V supply. The RAK has its own 5 V supply.
- RAK19003 **J6 pin 1** (3.3 V): an *output* from the RAK. Joining it to the station's 3.3 V would put two supplies against each other.
- RAK19003 **J7 pin 4** (BOOT): not used.
- Every other breakout pin, including pin 2 (DOUT), which the XBee drove but the RAK doesn't. The link is one-way.

**Power:** a 5 V buck converter from the station battery feeds the RAK's USB-C or VBUS. The planned module ("PW-D", 6-24 V in, fixed 5 V out, 1.5 A, from an Amazon listing, **verify** on the bench) has no adjustment, but check its output with the meter *before* connecting it. The simplest connection is a USB-C plug with screw terminals (VBUS and GND only): no cut cable, and the RAK's USB-C socket stays undamaged. Mark + and − on the terminal block and check the polarity with the meter. A plug like this carries power only, so the board can't also talk to a PC through it. A cut USB cable also works; red is usually +5 V and black ground, but check with the meter, because cable colors aren't guaranteed. The battery's negative and the station's GND (breakout pin 10) are expected to be the same point, so the grounds join through both paths (verify with a continuity check before connecting).

**Battery connection (plan).** The station's battery leads come from the main board's *Battery* pads to quick-disconnect (Faston) terminals on the 6 V SLA. Tap the battery there with **piggyback Fastons**, which sit between the battery terminal and the station's existing connector, so the station's wiring is untouched and unplugging them undoes it. The battery is a 6 V 5 Ah AGM SLA with **F1 (0.187")** terminals ([Rainwise MK-III SLA battery][rw-battery]), so use 0.187" piggyback Fastons. Put a **1 A mini blade (ATM) fuse** in a waterproof inline holder on the + lead, close to the battery: an SLA can deliver tens of amps into a short, and the RAK draws only about 0.1 A at transmit peaks (**verify** with the current measurement). Blade rather than glass, because sealed blade holders resist moisture and vibration. This tap **bypasses the station's power switch** (the main board's *Switch* connector), so the RAK stays on when the station is switched off; pulling the fuse is the RAK's off switch. Before install, measure the RAK's current from the battery: the station firmware keeps its radio receiving between packets (about 17 mA per RAK's datasheet), where the XBee pin-sleeps, and the station has only a 0.6 W solar panel (power budget **verify**).

```mermaid
flowchart LR
  subgraph BOB["SparkFun XBee breakout (in the station's XBee socket)"]
    B3["Pin 3 · DIN"]
    B10["Pin 10 · GND"]
    B9["Pin 9 · SLEEP_RQ"]
    B12["Pin 12 · CTS"]
    B13["Pin 13 · ON/SLEEP"]
    B1["Pin 1 · VCC 3.3 V<br/>DO NOT CONNECT"]
  end
  subgraph RAK["RAK4631 on RAK19003"]
    J7_1["J7-1 · RX0"]
    J7_3["J7-3 · GND"]
    J6_4["J6-4 · SDA (pin 13)"]
    J6_3["J6-3 · SCL (pin 14)"]
    J7_2["J7-2 · TX0 (pin 20)"]
    J6_1["J6-1 · 3.3 V out<br/>DO NOT CONNECT"]
    USB["USB-C / VBUS · 5 V in"]
  end
  BAT["Station battery<br/>6 V SLA"] --> BUCK["Buck converter<br/>set to 5 V first"]
  B3 -- "1: data 115200" --> J7_1
  B10 -- "2: ground" --- J7_3
  B9 -- "3: wake / sleep" --> J6_4
  J6_3 -- "4: ready (CTS)" --> B12
  J7_2 -- "5: awake (ON/SLEEP)" --> B13
  BUCK -- "+5 V" --> USB
  BUCK -- "0 V" --- J7_3
```

**Where the pins are on the breakout.** Looking down on the XBee (and the breakout, in the same orientation), pin 1 is top-left; pins 1-10 run down the left side and pins 11-20 come back up the right side, so pin 20 sits across from pin 1 ([XBee datasheet pin drawing][xbee-s1-ds]). The five used pins are all near the ends of the rows:

```
                     XBee / breakout, top view
                       ┌─────────────────┐
  do not connect  VCC  1 ●               ● 20
                 DOUT  2 ●               ● 19
   wire 1 ──▶     DIN  3 ●               ● 18
                       4 ●               ● 17
                       5 ●               ● 16
                       6 ●               ● 15
                       7 ●               ● 14
                       8 ●               ● 13  ON/SLEEP ◀── wire 5
   wire 3 ──▶ SLEEP_RQ 9 ●               ● 12  CTS ◀── wire 4
   wire 2 ──▶     GND 10 ●               ● 11
                       └─────────────────┘
```

Pin 9 (SLEEP_RQ) and pin 12 (CTS) sit directly across from each other, one row above GND (pin 10); pin 13 (ON/SLEEP) is just above pin 12. In the station the XBee sits with its antenna end pointing down, so in the socket this drawing is upside down: pin 1 is at the bottom right (see [docs/hardware.md](../docs/hardware.md#station-main-board)). Check the breakout's silkscreen against this before soldering; the SparkFun board marks pin 1 (verify on your board).

## Station install (one trip)

Everything fiddly happens indoors; the ladder part is a swap and a plug.

**Indoors, beforehand:**
1. Solder 2.54 mm header pins or wires to the RAK19003's J6 and J7, and the 2 mm male headers to the SparkFun XBee breakout (both are small parts; use good light and a magnifier).
2. Wire the breakout to the RAK19003 as in [Station wiring](#station-wiring-xbee-breakout-to-rak19003): pin 3 (DIN) to J7 RX0, pin 10 (GND) to J7 GND, pin 9 (SLEEP_RQ) to J6 SDA, pin 12 (CTS) to J6 SCL, pin 13 (ON/SLEEP) to J7 TX0. Leave the breakout's pin 1 (3.3 V) unconnected. Label each wire.
3. Wire the 5 V buck converter's output to the RAK's USB-C (screw-terminal USB-C plug, or a cut USB cable) or VBUS, and check with the meter that it reads 5 V, with the right polarity, before connecting.
4. Flash the station role and run bench step 6 with this exact assembly. Put it in its enclosure with the antenna attached.

**At the station:**
1. Station power off. Pull the original XBee out of its socket and keep it (it's the fallback).
2. Push the breakout's headers into the XBee socket, same orientation as the XBee (pin 1 to pin 1).
3. Connect the buck converter to the battery. Station power on.
4. Watch the RAK's green LED: one short blink every 2 s means packets are flowing. No blinks: go back indoors and check the status messages on a receiver; change the handshake mode from there if needed. Fast continuous blinking means the radio failed to start.

5. Back indoors: stop the NAS logger app, delete its database file (everything in it so far is bench-replay data with current timestamps), and start it again, so the real history starts clean.

If anything is wrong and can't be fixed from indoors, the fallback is to put the original XBee back.

## References

- [RadioLib – SX1262 class reference][radiolib-sx1262]: `begin()` parameters (frequency, bandwidth, SF, CR, sync word, power, preamble, TCXO voltage).
- [RAKwireless – RAK-nRF52-Arduino core][rak-core]: board support; `variant.h` gives the UART, LED and default SPI pins.
- [Meshtastic – RAK4631 variant.h][mesh-variant]: SX1262 pins, power-enable pin 37, DIO2 RF switch, 1.8 V TCXO.
- [Nordic – nRF52840 UARTE][nrf-uarte]: the UART's CONFIG register (flow control, parity, stop bits; no output inversion).
- [RAKwireless – RAK19003 datasheet][rak19003]: 5 V input limits, J6/J7 pin order (its J7 labels RX1/TX1 are from rev B).
- [RAKwireless forum – RAK4631 on 19003/19007 serial configuration][rak-forum-uart] and [Meshtastic issue #2267][mesh-2267]: RAK19003 rev D and later bring RX0/TX0 (pins 19/20, `Serial2`) out on J7.
- [SparkFun – Qwiic][qwiic]: the I²C wire color convention (black GND, red power, blue SDA, yellow SCL) borrowed for the J6 wires.
- [JST – XH][jst-xh] and [JST – PH][jst-ph] (friction lock), [JST – SM][jst-sm] and [JST – XA][jst-xa] (latching): 2.5 mm pitch connector series for the station's signal plug.
- [SparkFun – XBee breakout][sf-xbee-bob] and [2 mm XBee header][sf-2mm-header]: plugging into the station's XBee socket.
- [Digi – XBee 802.15.4 pin signals][xbee-pins-802]: pin 3 DIN, 9 SLEEP_RQ, 10 GND, 12 CTS, 13 ON/SLEEP.
- [Digi/SparkFun – XBee Series 1 datasheet][xbee-s1-ds] (PDF): pin drawing, pin 1 top-left, pin 20 top-right.
- [RAKwireless – RAK4631 Quick Start][rak4631-qs]: Arduino setup, bootloader, restoring Meshtastic.
- [Semtech – SX1262][sx1262]: datasheet (output power, overcurrent protection, airtime formula).
- [Semtech – AN1200.22 LoRa Modulation Basics][an1200-22]: sensitivity vs. bandwidth and spreading factor (in the documents list on the SX1276 page).
- [Semtech forum – SX126x time-on-air calculation][lora-toa]
- [Digi – XBee 3 802.15.4 pin sleep][xbee-pinsleep]: SLEEP_RQ and CTS behavior the station role can mimic.
- [LoRa Alliance – RP002 Regional Parameters][rp002]: US915 channel plan.
- [eCFR – 47 CFR 15.247][ecfr-15247]: 902-928 MHz rules (500 kHz minimum 6 dB bandwidth, power, antenna gain).
- [RAKwireless – WisBlock PlatformIO guide][rak-pio]: RAK_PATCH_V2 board files used in `rakwireless/`.
- [PlatformIO – platformio.ini][pio-ini]: environments, `boards_dir`, `build_src_filter`, `lib_deps`.
- [Nordic – nRF52840 Product Specification][nrf52840-ps]: UARTE pin selection (PSEL registers may only be changed while the UARTE is disabled).
- [Adafruit nRF52 nrfutil][nrfutil]: the upload tool PlatformIO uses for this board.
- [Semtech – AN1200.85 Introduction to Channel Activity Detection][an1200-85] (PDF): CAD for listen-before-talk; SX126x detects the whole packet, SX127x only the preamble; example on a RAK4631.
- [Abramson 1970, "The ALOHA System"][aloha]: share of packets lost when unsynchronised transmitters share a channel.
- [Bor et al. 2016, "Do LoRa Low-Power Wide-Area Networks Scale?"][bor2016]: LoRa collisions and the capture effect.
- [pyserial][pyserial]

[nrf-uarte]: https://docs.nordicsemi.com/bundle/ps_nrf52840/page/uarte.html
[radiolib-sx1262]: https://jgromes.github.io/RadioLib/class_s_x1262.html
[rak-core]: https://github.com/RAKWireless/RAK-nRF52-Arduino
[mesh-variant]: https://github.com/meshtastic/firmware/blob/master/variants/nrf52840/rak4631/variant.h
[qwiic]: https://www.sparkfun.com/qwiic
[jst-xh]: https://www.jst-mfg.com/product/index.php?series=277&lang=en
[jst-ph]: https://www.jst-mfg.com/product/index.php?series=199&lang=en
[jst-sm]: https://jst-mfg.com/product/detail_e.php?series=238
[jst-xa]: https://www.jst-mfg.com/product/detail_e.php?series=272
[rw-battery]: https://rainwise.com/mk-iii-sla-battery
[rak-forum-uart]: https://forum.rakwireless.com/t/rak4631-on-19003-19007-serial-configuration/16450
[mesh-2267]: https://github.com/meshtastic/meshtastic/issues/2267
[rak19003]: https://docs.rakwireless.com/product-categories/wisblock/rak19003/datasheet/
[rak4631-qs]: https://docs.rakwireless.com/product-categories/wisblock/rak4631/quickstart/
[sx1262]: https://www.semtech.com/products/wireless-rf/lora-connect/sx1262
[an1200-22]: https://www.semtech.com/products/wireless-rf/lora-connect/sx1276
[lora-toa]: https://forum.lora-developers.semtech.com/t/sx126x-time-on-air-calculation/127
[xbee-pinsleep]: https://docs.digi.com/resources/documentation/digidocs/90002273/reference/r_mode_pin_sleep.htm
[rp002]: https://resources.lora-alliance.org/technical-specifications/rp002-1-0-4-regional-parameters
[ecfr-15247]: https://www.ecfr.gov/current/title-47/chapter-I/subchapter-A/part-15/subpart-C/section-15.247
[rak-pio]: https://github.com/RAKWireless/WisBlock/blob/master/PlatformIO/README.md
[pio-ini]: https://docs.platformio.org/en/latest/projectconf/index.html
[pyserial]: https://pyserial.readthedocs.io/
[nrfutil]: https://github.com/adafruit/Adafruit_nRF52_nrfutil
[nrf52840-ps]: https://docs.nordicsemi.com/bundle/ps_nrf52840/page/uarte.html
[an1200-85]: https://www.semtech.com/uploads/technology/LoRa/cad-ensuring-lora-packets.pdf
[aloha]: https://dl.acm.org/doi/10.1145/1478462.1478502
[bor2016]: https://dl.acm.org/doi/10.1145/2988287.2989163
[sf-xbee-bob]: https://www.sparkfun.com/breakout-board-for-xbee-module.html
[sf-2mm-header]: https://sparkfun.com/products/10112
[xbee-pins-802]: https://docs.digi.com/resources/documentation/digidocs/90001500/reference/r_pinouts_802.htm
[xbee-s1-ds]: https://cdn.sparkfun.com/assets/4/9/0/0/f/XBee-Datasheet.pdf
