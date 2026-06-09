# BNC 525/575 Series Pulse Generator - SCPI Command Reference

Source: [BNC 575 Series Operating Manual](https://www.manualslib.com/manual/780266/Bnc-575-Series.html)

Full PDF: https://old.berkeleynucleonics.com/sites/default/files/products/resources/575_manual.pdf

BNC 525 Manual: https://www.manualslib.com/manual/2627777/Bnc-525.html

## Local Device Info

- **Model**: BNC 525
- **Serial**: 37350
- **Firmware**: 1.0.5-0.0.0.13
- **Port**: `/dev/ttyACM0`
- **Symlink**: `/dev/serial/by-id/usb-Berkeley_Nucleonics_Corp_BNC-Pulse_Generator-if00`

## Serial Communication Settings

- **Interface**: USB CDC (Microchip CDC RS-232 Emulation)
- **Device**: Appears as `/dev/ttyACM0` on Linux
- **Line Termination**: CR+LF (ASCII 13 + ASCII 10, hex 0x0D 0x0A)
- **Command Format**: Text-based SCPI and IEEE 488.2 commands
- **Response**: Device responds to every command with result + CR+LF (or "ok" + CR+LF for set commands)

## Command Types

1. **IEEE 488.2 Common Commands** - Begin with asterisk `*`
2. **SCPI Commands** - Standard Commands for Programmable Instruments

---

## Global Run/Stop Commands

### System State Query
```
:SYSTem:STATe?
```
Query only. Returns "1" if armed/generating pulses, "0" if disarmed.

### T0 (Master) Control - RUN/STOP
**Preferred method for BNC 525** - directly control PULSe0:
```
:PULSe0:STATe ON       ; Start pulse generation (RUN)
:PULSe0:STATe OFF      ; Stop pulse generation (STOP)
:PULSe0:STATe?         ; Query T0 state
```

Alternative (may not work on all models):
```
:INSTrument:SELect T0
:STATe ON|OFF
```

---

## Channel Enable/Disable

### Channel Selection
```
:INSTrument:NSELect <n>      ; Numeric: 0=T0, 1=ChA, 2=ChB, etc.
:INSTrument:SELect <name>    ; String: T0, CHA, CHB, CHC, CHD, CHE, CHF, CHG, CHH
```

### Channel State
```
:PULSe[n]:STATe ON|OFF       ; Enable/disable channel output
:PULSe[n]:STATe?             ; Query channel state
```
Where `[n]` is channel number (1=ChA, 2=ChB, etc.)

---

## Channel Delay Settings

### Set Delay
```
:PULSe[n]:DELay <value>      ; Sets delay from T0 to first pulse edge
```
- Range: -999.99999999975s to +999.99999999975s
- Resolution: 250 ps
- Units: seconds (can use suffix like "ns", "us", "ms")

### Query Delay
```
:PULSe[n]:DELay?
```

---

## Pulse Width

```
:PULSe[n]:WIDTh <value>      ; Set pulse width/duration
:PULSe[n]:WIDTh?             ; Query width
```
- Units: seconds (can use suffix like "ns", "us", "ms")

---

## Channel Mode and Duty Cycle

Source: [575 Instrument Commands (SCPI Command Summary) - Page 37](https://www.manualslib.com/manual/780266/Bnc-575-Series.html?page=37)

### Channel Mode
```
:PULSe[n]:MODe SINGle|BURSt|DCYCle   ; Set channel pulse series output mode
:PULSe[n]:MODe?                       ; Query channel mode
```

**Note**: Output channels (1-8) use abbreviated mode names. "NORMAL" is NOT valid for output channels.

Valid modes for output channels:
- **SINGle** (abbrev: SING) - Single pulse per trigger
- **BURSt** (abbrev: BURS) - Burst of pulses (count set by BCOunter)
- **DCYCle** (abbrev: DCYC) - Duty cycle mode with on/off pulse counting

The service maps GUI names to SCPI abbreviations:
- NORMAL/SINGLE → SING
- BURST → BURS
- DCYCLE → DCYC

### Duty Cycle Counters (for DCYCLE mode)

```
:PULSe[n]:PCOunter <n>       ; Pulse Counter - pulses during ON cycle (1-9,999,999)
:PULSe[n]:PCOunter?          ; Query pulse counter
:PULSe[n]:OCOunter <n>       ; Off Counter - pulses to skip during OFF cycle (1-9,999,999)
:PULSe[n]:OCOunter?          ; Query off counter
```

In DCYCLE mode, the channel outputs `PCOunter` pulses, then inhibits output for `OCOunter` pulses, and repeats.

**Example**: For 50% duty cycle with T0 at 1kHz:
- PCOunter = 5 (output 5 pulses)
- OCOunter = 5 (skip 5 pulses)
- Result: 5ms on, 5ms off, repeating

---

## Additional Channel Commands

### Pulse Polarity
```
:PULSe[n]:POLarity NORMal|COMPlement|INVerted
```

### Sync Source
```
:PULSe[n]:SYNC <source>
```

---

## System Pulse (T0) Commands

### Period/Mode
```
:PULSe[0]:PERiod <value>           ; Range: 100ns - 5000s
:PULSe[0]:PERiod:MODe NORMAL|SINGLE|BURST|DCYCLE
```

### Burst Counter
```
:PULSe[0]:BCOunter <n>             ; 1 - 9,999,999 pulses
```

### Trigger
```
:PULSe[0]:TRIGger:MODe ON|OFF      ; Enable/disable triggering
:PULSe[0]:TRIGger:LOGic RISING|FALLING
:PULSe[0]:TRIGger:LEVel <value>    ; -0.20V to 15V
```

### Gate
```
:PULSe[0]:GATe:MODe DISABLED|PULSE|OUTPUT|CHANNEL
:PULSe[0]:GATe:LOGic LOW|HIGH
:PULSe[0]:GATe:LEVel <value>       ; -0.20V to 15V
```

---

## Configuration Save/Recall (IEEE 488.2)

### Save Configuration
```
*SAV <n>                     ; Store current state to memory block (1-12)
```

### Label Configuration
```
*LBL "<label>"               ; Set label for next *SAV (max 14 chars)
```

### Recall Configuration
```
*RCL <n>                     ; Recall from memory block (0-12)
                             ; 0 = factory default
```

**IMPORTANT**: Do not save to memory block 1 during testing - this is typically the user's default configuration.

---

## System Information Commands

```
*IDN?                        ; Query device identification
:SYSTem:VERSion?             ; SCPI version (format: YYYY.V)
:SYSTem:SERN?                ; Serial number
:SYSTem:INFOrmation?         ; Model, serial, firmware, FPGA version
```

---

## System Settings

### Auto-Run
```
:SYSTem:AUTorun ON|OFF       ; Auto-start pulse generation after power-up
```

### Beeper
```
:SYSTem:BEEPer:STATe ON|OFF
:SYSTem:BEEPer:VOLume <0-100>
```

---

## Error Handling

Query error queue:
```
:SYSTem:ERRor?
```

---

## Example Command Sequences

### Enable Channel A with 1us delay
```
:INSTrument:NSELect 1
:PULSe1:DELay 1us
:PULSe1:STATe ON
```

### Start pulse generation (global run)
```
:INSTrument:SELect T0
:STATe ON
```

### Stop all outputs
```
:INSTrument:SELect T0
:STATe OFF
```

### Query all channel delays
```
:PULSe1:DELay?
:PULSe2:DELay?
:PULSe3:DELay?
:PULSe4:DELay?
```

### Set Channel A to 50% duty cycle (5 pulses on, 5 off)
```
:PULSe1:MODe DCYCLE
:PULSe1:PCOunter 5
:PULSe1:OCOunter 5
:PULSe1:STATe ON
```

### Set pulse width to 10 microseconds
```
:PULSe1:WIDTh 10us
```
