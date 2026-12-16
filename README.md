# MIPI-DSI

UVM verification of a MIPI DSI transmitter in SystemVerilog, run under Synopsys VCS.

The design under test (DUT) takes RGB888 pixels from a display controller (DC) interface, packs each video line into a DSI long packet with a header ECC and a payload CRC, and sends it over 1 to 4 PPI data lanes. It is configured through an AHB register interface.

The transmitter RTL in `RTL/` was provided to me as the DUT. The verification environment in `VERIFY/` is my work: agents, scoreboard, reference model, assertions, coverage, sequences, tests and the regression flow. The design bugs listed under [Bugs found](#bugs-found-in-the-dut) were found during verification and confirmed in simulation; three of them are fixed in `RTL/`.

**Highlights**

- 35 tests, all passing with **two different AHB masters**: the Synopsys AHB VIP and my own AHB agent.
- The scoreboard rebuilds every DSI packet from the lane bytes and checks it against an independent reference model (ECC per DSI 9.3, CRC-16 per DSI 9.6) and the pixels the DC side sent.
- SVA on all three interfaces (AHB, DC, PPI) plus white-box checks inside the DUT.
- Functional coverage (5 covergroups), assertion coverage and code coverage merged across the regression.
- Up to 4,147,200 pixels compared per test (1920 x 1080, 2 frames).

## Repository layout

```
RTL/                     DUT (provided)
  design.sv              top level dsi #(FRAME_LENGTH, FRAME_DEPTH) and AHB register slave
  dsi_reg_block.sv       register model
  dsi_clk_gen.sv         dsi_clk generation (3x pclk)
  line_fifo.sv           buffers one line of pixels
  ecc_gen.sv             header ECC (DSI 9.3)
  crc_gen.sv             payload CRC-16, poly 0x1021, seed 0xFFFF (DSI 9.6)
  packetizer.sv          builds short and long packets
  lane_manager.sv        spreads the byte stream over 1-4 PPI lanes
VERIFY/
  bench/top.sv           testbench top, DUT instance, clocks, reset, white-box SVA
  bench/mipi_ahb_sva.sv  AHB-Lite protocol checker on the DUT's AHB ports
  uvc/agent_top/
    dc_agent/            pixel source: driver, monitor, sequences, DC SVA
    ppi_agent/           lane monitor, PPI SVA
    ahb_agent/           my AHB master agent (AHB=own) and the register sequences for both masters
  uvm_tb/
    env/                 env, dsi_cfg (programmed configuration), dsi_ref (ECC/CRC reference model)
    sb/                  scoreboard and covergroups
    test/                35 tests
  bin/                   Makefile, coverage configuration
outputs/                 regression logs, per-test summaries, coverage reports
screenshots/             Verdi waveforms
```

## Data path

```
 DC (pixel_data, data_valid, hsync, vsync)
        |
    line_fifo --> ecc_gen / crc_gen --> packetizer --> lane_manager --> PPI lanes 0-3
                                                            ^
 AHB --> register block (dsi_cmd, dsi_lng, dsi_ctrl0 ...) --+
```

Each line goes out as three short packets, one long packet and a closing short packet:

```
short : CC FF | DI FE CA ECC | FF DD
long  : AA FF | DI WC_lo WC_hi ECC | payload (WC bytes) | CRC_lo CRC_hi | FF BB
```

## Two AHB masters: Synopsys VIP and my own agent

The DUT is programmed over AHB, and the testbench can drive that bus with either of two masters. I built my own AHB agent next to the Synopsys VIP for three reasons: to run the full regression where no VIP licence is available, to check that the tests do not depend on one master's timing (the VIP sends transfers back to back, my agent leaves idle cycles), and to show the agent can be written from the AMBA spec.

| | `AHB=vip` (default) | `AHB=own` |
|---|---|---|
| AHB master | Synopsys AMBA AHB VIP (`svt_ahb_system_env`) | my `ahb_agent`: `ahb_driver`, `ahb_monitor`, `ahb_seqr` |
| Protocol checking | VIP built-in checkers + `mipi_ahb_sva` | `ahb_monitor` (HRESP OKAY, no X/Z on HADDR/HWDATA/HRDATA, aligned word transfers) + `mipi_ahb_sva` |
| Transfers | back to back, pipelined (one per clock) | single NONSEQ word transfers, two idle cycles between them (one per 3 clocks) |
| Needs the Synopsys VIP | yes | no, VCS only |
| Result | 35 / 35 pass | 35 / 35 pass |
| Overall coverage | 91.48 % | 89.89 % |

**Similarities:** both masters write the same registers with the same values, so the DUT ends up configured identically. From there the video path is the same: the same packets, lane behaviour, scoreboard checks and 100 % functional and assertion coverage. The two runs differ only in the random pixel values.

**Differences:** the VIP pipelines its transfers, one per clock, while my agent sends one transfer every three clocks. Programming the DUT therefore takes 55 ns with the VIP and 165 ns with my agent, and the whole video flow starts about 110 ns later. Only the VIP reads a register in the cycle right after writing it, which is the one AHB-slave path (`hrdata <= hwdata`) my agent does not cover. Screenshots 1 and 2 below show the two side by side.

Everything else is shared: DUT, `dc_agent`, `ppi_agent`, scoreboard, coverage, sequences and all 35 tests. The sequences call `write_reg()` / `read_reg()` in `ahb_seqs.sv`, which issue a VIP transaction or an `ahb_xtn` depending on the build, and every test starts them on `e_h.ahb_sqr`. `mipi_ahb_sva` sits on the DUT's own AHB ports, so the same protocol assertions check the bus with either master.

```
cd VERIFY/bin
make regress SEED=1                     # VIP (default)
make regress SEED=1 AHB=own             # my AHB agent
make run UVM_TEST=lane_3_test AHB=own   # one test
make run_test25 AHB=own                 # numbered targets take it too
```

- The choice is made at compile time: `AHB=own` compiles with `+define+MIPI_OWN_AHB`, and only one master is built into `simv`.
- `make compile` records which master it built (`VERIFY/bin/.ahb_build`), and `make run` recompiles first if you ask for the other one.
- `make info` prints the current choice. In a test log, the UVM topology lists `ahb_agth` as `svt_ahb_system_env` (VIP) or `ahb_agent` (own).

Files of my agent, all in `VERIFY/uvc/agent_top/ahb_agent/`: `ahb_if.sv`, `ahb_xtn.sv`, `ahb_cfg.sv`, `ahb_seqr.sv`, `ahb_driver.sv`, `ahb_monitor.sv`, `ahb_agent.sv`. The register sequences shared by both masters are in `ahb_seqs.sv`.

## Testbench architecture

```
                 +--------------------------- env ----------------------------+
 ahb_seqs -----> | AHB master (VIP or own agent) ----AHB----+                 |
                 |                                          v                 |
 dc_seqs ------> | dc_agent: driver ---- DC (pixels, syncs) --> DUT --> PPI lanes 0-3
                 |           monitor --- dc_xtn per line --+          |       |
                 |                                         v          v       |
                 |                                  scoreboard <-- ppi_agent  |
                 |                    (dsi_cfg + dsi_ref)       monitor       |
                 +------------------------------------------------------------+
```

- **dc_agent** drives frames of random or fixed pixels with configurable VSYNC/HSYNC widths and resolution (NORMAL 10x3, VGA, HD, Full HD, or CUSTOM line lengths of 1-64 pixels). Its monitor sends one transaction per video line, with frame and line number and the measured sync widths.
- **ppi_agent** is passive and samples the four lanes and their enables on every `dsi_clk`.
- **dsi_cfg** records what the AHB set-up sequence programmed (data identifier, word count, lane count), so the scoreboard knows what to expect.
- **dsi_ref** is the reference model of the header ECC and payload CRC. The scoreboard uses it, and so do sequences that aim for particular CRC values.

## Scoreboard checks

The scoreboard parses the lane bytes with a packet state machine (IDLE, SHORT, LONG_HDR, PAYLOAD, TRAILER) and checks every transmission:

| Check | What is compared |
|---|---|
| Lanes | enables contiguous from lane 0, never more lanes than `dsi_ctrl0` sets, only the last beat may use fewer, no X/Z data on an enabled lane |
| Short packets | every byte: `CC FF DI FE CA ECC FF DD` |
| Long packet header | `AA FF`, DI = `dsi_cmd[8:1]`, WC = `dsi_lng[16:1]` = 3 x pixels of the DC line |
| ECC | header ECC recomputed over {WC, DI} by `dsi_ref` (DSI 9.3) |
| Payload | every pixel against the DC line, in wire order R G B |
| CRC | CRC-16 recomputed over the payload by `dsi_ref` (DSI 9.6), trailer `FF BB` |
| Stream | exactly 3 + 1 + 1 packets and 42 + WC bytes per line, no byte outside a packet |
| End of test | every DC line came out on the lanes, the parser is not in the middle of a packet |

Logging detail is switchable at the top of `sb.sv`: `SB_LOG_MIN` prints a PASS/FAIL verdict per line, every mismatch and the matched pixels of the first N lines (`+SB_PIX_LINES=<n>`); `SB_LOG_FULL` prints every pixel, ECC and CRC comparison. With neither defined, the log shows one `SB_MATCH` line per line and the totals.

## Assertions

| Where | Assertions | What they check |
|---|---|---|
| `mipi_ahb_sva.sv` (DUT AHB ports) | AHB_A1-A8 | NONSEQ after IDLE, no X/Z on address/control, HWDATA and HRDATA known in the data phase, aligned word transfers, HRESP OKAY, address inside the register map, no transfer in reset |
| `dc_if` | DC_A1-A4 | pixel data known when valid, HSYNC follows VSYNC, no active video during HSYNC or VSYNC |
| `ppi_if` | PPI_A2-A8 | known data on every enabled lane, legal enable patterns, all lanes stop together, lane count only drops on the last beat |
| `top.sv` (white box) | A_LINE_TO_PACKET, A_PACKET_DONE_PULSE | every closed line becomes a packet within 64 `dsi_clk` cycles, `packet_done` is a one-cycle pulse |

Cover properties check that every lane pattern (1, 2, 3 and 4 lanes), every last-beat drop, black pixels, frames, lines and the AHB write, read and write-then-read sequences actually occur.

## Coverage

Functional coverage is in five covergroups in the scoreboard:

| Covergroup | Covers |
|---|---|
| `lane_cg` | lane counts and last-beat lane patterns |
| `tx_cg` | transmissions per lane count and line length class |
| `pkt_cg` | payload bytes equal to framing bytes, CRC bytes equal to `AA` |
| `line_cg` | line lengths, frame and line positions, sync width classes |
| `pix_cg` | pixel value classes (black, white, primaries, random) |

Code coverage (line, condition, branch, FSM) is collected on the DUT only (`cm_hier.cfg`), and assertion coverage on all SVA. Each test writes its own coverage name, and `urg` merges the regression.

Merged coverage of each 35-test regression (full reports in `outputs/ahb_vip/coverage/` and `outputs/ahb_own/coverage/`):

| Metric | `AHB=vip` | `AHB=own` |
|---|---|---|
| Functional (covergroups) | 100.00 % | 100.00 % |
| Assertions | 100.00 % | 100.00 % |
| Line (DUT) | 100.00 % | 99.47 % |
| Branch (DUT) | 96.30 % | 94.44 % |
| Condition (DUT) | 61.11 % | 55.56 % |
| Overall score | 91.48 % | 89.89 % |

Both masters reach full functional and assertion coverage. The difference in DUT code coverage is one path in the AHB slave (`design.sv`, `hrdata <= hwdata`): a read of a register directly after a write to the same register, with no idle cycle between them. Only the VIP issues back-to-back pipelined transfers like that. My agent sends single transfers with idle cycles between them, so that line and its branch and condition are not hit with `AHB=own`.

```
make report      # urg HTML report in mipi_urg_report/
```

## Verification plan

| Feature | Tests | Checked by |
|---|---|---|
| Register access | ahb_payloadreg, ahb_dsicmdreg, ahb_dsilngreg, ahb_ctrl0reg, ahb_allreg | read-back compare, reset values, read-only `rd_cmd_err`, AHB_A1-A8 |
| 1 to 4 lanes | lane_0 ... lane_3, lane1 ... lane4_sweep | scoreboard lane checks, PPI_A2-A8, `lane_cg` |
| Every last-beat lane pattern | lane1 ... lane4_sweep (line lengths chosen per lane count) | PPI_A8, last-beat covers |
| Packet format, ECC, CRC | all video tests | scoreboard + `dsi_ref` |
| Payload that looks like framing | pixel_marker_test | scoreboard counts WC bytes, `pkt_cg` |
| Pixel values | pixel_random, white, black, red, green, blue, low, high | scoreboard compare, `pix_cg` |
| Sync timing | vsync_5, vsync_10, vsync_random, sync_sweep | DC_A2-A4, `line_cg` |
| Multiple frames | dsi_frame5, frame_10 | scoreboard frame/line numbering |
| Resolutions | resol_normal, vga, hd, fullhd, random | full-frame pixel compare |
| Random mix | random_stream_test (random lanes, line length, frames, syncs, pixels) | all of the above |

## Bugs found in the DUT

### Fixed in `RTL/`

| Block | Bug | How it showed up | Fix |
|---|---|---|---|
| `design.sv` (AHB slave) | Writes were taken in the address phase. AHB is pipelined and HWDATA only arrives one cycle later, so every write stored the previous transfer's data. HTRANS was also ignored, so IDLE cycles with HWRITE high still wrote. | Back-to-back writes read back the wrong value; with idle cycles between writes the bug mostly hid. | Register HADDR and the write flag in the address phase (only for NONSEQ/SEQ with HREADY high) and write HWDATA in the data phase. A read straight after a write to the same register is forwarded (`hrdata <= hwdata`). |
| `design.sv` (AHB slave) | Register decode off by one: 0x04 decoded to `payload` a second time, so every register above it was one word off and `rd_cmd_err` could not be reached. | Not as a register error but downstream: the lane count landed in `dsi_lng`, so WC became 1 and 43-byte packets went out. | One register per word in the documented order; `rd_cmd_err` read-only. |
| `packetizer` | The CRC and `FF BB` trailer were placed after `FRAME_LENGTH x 3` bytes, but only WC + 10 bytes are sent, so for any line shorter than the buffer the CRC was never sent and stale buffer bytes went out instead. | SB_CRC and trailer errors whenever WC < 3 x FRAME_LENGTH. A build where the line exactly fills the buffer passed, which is why line lengths and buffer sizes are swept. | The checksum and trailer follow the WC payload bytes (DSI 8.4). |

### Found and left in the RTL

These were confirmed in simulation but are design decisions of the provided RTL, so the testbench works with them (see also [Known limitations](#known-limitations-of-the-dut)):

| Block | Finding | How it showed up | How the testbench handles it |
|---|---|---|---|
| `lane_manager` | Only one pending packet and no backpressure: with very short blanking on 1-2 lanes, a new line overwrites the one waiting to be sent. | A stress run with minimum blanking: a packet carried another line's pixels. | The tests leave enough blanking between lines; the scoreboard would flag a lost or mixed line. |
| `line_fifo` | No reset, and `!data_valid` with `data_valid = X` takes the capture branch. | An X `data_valid` at power-up raised `fifo_done` and sent a phantom packet of X bytes before any video. | `dc_if` drives `data_valid = 0` from time 0; the scoreboard and PPI assertions flag X bytes on an enabled lane. |
| `packetizer` | The short packet reuses the long packet's data type (`0x3E`) and header ECC instead of its own. The ECC for the short packet's own header would be `0x1B`, but it carries `0x32`. | Checking the short packets against the DSI ECC rule. | Treated as part of this design's custom framing: the scoreboard checks that every short packet carries the line's header ECC. |

The testbench also found a bug in its own stimulus, which is fixed: a VSYNC/HSYNC setting left HSYNC high through the whole line, caught by DC_A3.

## Known limitations of the DUT

Found during verification and left as they are, because they are design decisions of the provided RTL:

- The framing bytes (`AA FF`, `FF BB`, `CC`, `DD`) and the 8-byte short packet with fixed `CA FE` data are this design's own format, not DSI. In real DSI, SoT/EoT belong to the PHY, and a short packet is 4 bytes (DI, two data bytes, ECC).
- `hsync` and `vsync` are not used by the DUT, so no VSS/HSS/HSE sync events are sent.
- The RTL is behavioural (class-based register file, `#` delays in the clock generator, `forever` loops inside `always` blocks) and is not synthesisable as written.
- `lane_manager` holds only one pending line. The tests leave enough blanking between lines; with very short blanking on one lane, lines would be lost.

## Requirements and setup

The testbench needs licensed Synopsys tools. Nothing from them is included in this repository.

| Tool | Version used | Makefile variable |
|---|---|---|
| VCS (with UVM 1.2) | R-2020.12-SP2 | `VCS_HOME` |
| Verdi (waveforms, GUI) | R-2020.12-SP2 | `VERDI_HOME` |
| VC VIP, AMBA AHB (only for AHB=vip) | V-2023.12 | `DESIGNWARE_HOME`, `VIP_VERSION` |
| Licence server | | `SNPSLMD_LICENSE_FILE` |

With `AHB=vip` the first `make compile` runs `dw_vip_setup` from `$DESIGNWARE_HOME/bin` to generate the VIP model directory in `VERIFY/bin/vip/` (ignored by git). With `AHB=own` only VCS (and Verdi for waveforms) is needed.

The defaults point to `/tools/synopsys/...` and a licence server on port 27000 of the local host. Override them in the environment or on the command line:

```
make compile VCS_HOME=/opt/synopsys/vcs/R-2020.12-SP2 \
             VERDI_HOME=/opt/synopsys/verdi/R-2020.12-SP2 \
             DESIGNWARE_HOME=/opt/synopsys/vip VIP_VERSION=V-2023.12 \
             SNPSLMD_LICENSE_FILE=27000@licserver
make info        # shows the paths that will be used
```

## Running

```
cd VERIFY/bin
make compile                       # first run with AHB=vip also generates the VIP model dir (make vip)
make run UVM_TEST=lane_3_test SEED=1
make regress SEED=1                # all 35 tests, one log per test in logs/
make regress SEED=1 AHB=own        # same tests with my AHB agent
make run UVM_TEST=lane_0_test GUI=1   # Verdi
make report                        # merged coverage report
make help                          # all targets and tests
```

| Option | Values | Default |
|---|---|---|
| `UVM_TEST` | test class name | `mipi_test` |
| `SEED` | `random` or a number | `random` |
| `AHB` | `vip` or `own` | `vip` |
| `GUI` | `1` opens Verdi | `0` |
| `DUMP` | `1` writes `mydump.fsdb` | `1` (`0` for the VGA/HD/Full HD tests) |
| `VERBOSITY` | UVM verbosity | `UVM_MEDIUM` (`UVM_LOW` for the VGA/HD/Full HD tests) |

Logs go to `VERIFY/bin/logs/<test>.log` and waveforms to `VERIFY/bin/mydump.fsdb` (overwritten by each run). Run `make clean` when switching between `AHB=vip` and `AHB=own` or after editing testbench files.

## Tests

| Group | Tests |
|---|---|
| Base | mipi_test |
| Lanes | lane_0_test ... lane_3_test (1 to 4 lanes) |
| Frames | dsi_frame5_test, frame_10_test |
| Sync | vsync_random_test, vsync_5_test, vsync_10_test |
| Pixels | pixel_random, white, black, red, green, blue, low, high |
| Resolution | resol_normal_test, resol_vga_test, resol_hd_test, resol_fullhd_test, resol_random_test |
| Registers | ahb_payloadreg_test, ahb_dsicmdreg_test, ahb_dsilngreg_test, ahb_ctrl0reg_test, ahb_allreg_test |
| Sweeps | lane1_sweep_test ... lane4_sweep_test (every last-beat case), sync_sweep_test |
| Stress | pixel_marker_test (payload bytes equal to framing bytes), random_stream_test |

## Results

All 35 tests pass with both AHB masters, with no UVM errors and no assertion failures:

| AHB master | Seed | Pass | UVM_ERROR | UVM_FATAL | SVA failures |
|---|---|---|---|---|---|
| `AHB=vip` (Synopsys VIP) | random, one per test (listed in `summary.txt`) | 35 / 35 | 0 | 0 | 0 |
| `AHB=own` (my agent) | random, one per test (listed in `summary.txt`) | 35 / 35 | 0 | 0 | 0 |

The Full HD test compares 4,147,200 pixels and checks 2,160 CRCs. Per-test summaries and logs for both runs are in [`outputs/`](outputs/).

## Waveforms

Verdi nWave views from the `AHB=vip` regression. Each test was re-run with the seed of its regression run (see `outputs/ahb_vip/summary.txt`), so the waveforms show exactly what the logs report. Every full-flow view has the same signals: the DC input (`vsync`, `hsync`, `data_valid`, `pixel_data`), the DUT's `fifo_done` and `packet_done`, and the enable and data of the four PPI lanes. The dsi_clk beat is 4 ns, and the cursor is on the first pixel of the line.

**1. AHB register write and read-back, Synopsys VIP** (`ahb_allreg_test`, 320-640 ns). From 335 to 455 ns the VIP writes `ffff_ffff` to the twelve registers `4000_0000` ... `4000_002c` as back-to-back NONSEQ transfers (HTRANS = 2, HWRITE = 1). From 465 ns it reads them back one at a time, and HRDATA returns `ffff_ffff`.

![AHB write and read-back with the VIP](screenshots/01_ahb_vip_write_readback.png)

**2. The same register test with my AHB agent** (`ahb_allreg_test`, `AHB=own`, 400-960 ns). My agent writes the same `ffff_ffff` to the same twelve registers, but each transfer is one NONSEQ cycle followed by two IDLE cycles (HTRANS 2, 0, 0). The writes take 416-756 ns instead of the VIP's 120 ns. The read-back starts at 776 ns, and HRDATA returns `ffff_ffff` from 785 ns. My agent also keeps HADDR on the last address during the idle cycles, while the VIP returns it to 0.

![AHB write and read-back with my agent](screenshots/02_ahb_own_write_readback.png)

**3. One full line on 1 lane** (`lane_0_test`, 320-770 ns). Ten pixels go in from 336 to 436 ns: `01_84f9`, `c6_1780`, `f9_f016`, ..., `a1_32de`. After `fifo_done` and `packet_done`, lane 0 sends the line byte by byte from 467 to 755 ns:

- three short packets `cc ff 3e fe ca 32 ff dd`;
- the long-packet header `aa ff 3e 1e 00 32` (DI `0x3E`, WC 30 bytes, ECC `0x32`);
- the payload `01 84 f9 c6 17 80 ... a1 32 de`, the same pixel values as the input, R G B first;
- the CRC `da 1b` and the trailer `ff bb`;
- the closing short packet.

The next line's pixels are already coming in from 646 ns while this one is still on the lane.

![Full line on 1 lane](screenshots/03_full_line_1_lane.png)

**4. One full line on 2 lanes** (`lane_1_test`, 320-625 ns). The same 72 bytes are split over lanes 0 and 1, so they take 36 beats (467-611 ns). Ten pixels make an even byte count, so both lanes stop together.

![Full line on 2 lanes](screenshots/04_full_line_2_lanes.png)

**5. One full line on 3 lanes** (`lane_2_test`, 320-580 ns). There are 24 beats (467-563 ns). A line is always `42 + 3 x pixels` bytes, which divides by 3, so with 3 lanes the last beat is always full.

![Full line on 3 lanes](screenshots/05_full_line_3_lanes.png)

**6. One full line on 4 lanes** (`lane_3_test`, 320-550 ns). The 10 input pixels are `70_9998`, `9a_8368`, ..., `7a_b57b`. The bytes go out round-robin, four per beat (byte 0 on lane 0, byte 1 on lane 1, ...), so the 72-byte line takes 18 beats (467-539 ns):

| Beat (ns) | lane 0 | lane 1 | lane 2 | lane 3 |
|---|---|---|---|---|
| 467-487 | `cc` / `ca` | `ff` / `32` | `3e` / `ff` | `fe` / `dd` (three short packets) |
| 491 | `aa` | `ff` | `3e` | `1e` (long header) |
| 495 | `00` | `32` | `70` | `99` (WC high, ECC, first pixel starts) |
| 499 | `98` | `9a` | `83` | `68` |
| ... | | | | |
| 523 | `01` | `7a` | `b5` | `7b` (last pixel) |
| 527 | `c8` | `3d` | `ff` | `bb` (CRC and trailer) |
| 531-535 | `cc` / `ca` | `ff` / `32` | `3e` / `ff` | `fe` / `dd` (closing short packet) |

The first pixel `70_9998` is split across lanes: `70 99` goes out on lanes 2 and 3, and `98` on lane 0 in the next beat.

![Full line on 4 lanes](screenshots/06_full_line_4_lanes.png)

**7. Partial last beat on 4 lanes** (`lane4_sweep_test`, frame 1 line 0, 1350-1520 ns). A 5-pixel line is 57 bytes: 14 full beats plus 1 byte. Lanes 1-3 drop their enable at 1503 ns, and lane 0 sends the last byte `dd` alone in the final beat. The sweep test picks line lengths so that the last beat uses 4, 3, 2 and 1 lanes, and the scoreboard and PPI assertions check that only the highest lanes drop, and only on the last beat.

![Partial last beat on 4 lanes](screenshots/07_lane4_partial_last_beat.png)

**8. Odd pixel count on 2 lanes** (`lane2_sweep_test`, 1530-1725 ns). Three pixels (`42_d221`, `43_ccf0`, `86_2c12`) make 51 bytes. Lane 1 stops at 1707 ns, and lane 0 sends the last `dd` alone. The header shows WC `09 00` and ECC `0x31`.

![Odd pixel count on 2 lanes](screenshots/08_lane2_odd_pixels.png)

**9. Pixel bytes equal to the framing bytes** (`pixel_marker_test`, 330-560 ns). The pixels are built from `aa`, `bb`, `cc`, `dd` and `ff` (`ff_00aa`, `ff_bbaa`, `aa_ffaa`, `cc_ffdd`, ...), so the payload is full of the same bytes that mark packet starts and ends. The DUT still sends the packet correctly: the payload is exactly WC bytes, followed by the CRC and `ff bb`. The scoreboard reads the payload by WC, not by searching for markers, and passes.

![Payload bytes equal to framing bytes](screenshots/09_payload_marker_bytes.png)
