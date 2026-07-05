# Inventory Data Recovery System

**CSC 2207 — Assembly Language Programming**
**Scenario:** Corrupted Data Recovery (Forensic Computing Assignment)

A 16-bit x86 (8086/DOS) assembly program that reads a raw, partially-corrupted
inventory data segment, validates each record, displays recovered items,
computes summary statistics, and supports searching and a raw hex dump for
debugging.

---

## Table of Contents

1. [Overview](#overview)
2. [Data Model](#data-model)
3. [Features](#features)
4. [Requirements](#requirements)
5. [Setup — Building the Toolchain](#setup--building-the-toolchain)
6. [Building and Running the Program](#building-and-running-the-program)
7. [Usage / Sample Session](#usage--sample-session)
8. [Program Structure](#program-structure)
9. [Addressing Modes Used](#addressing-modes-used)
10. [Known Bugs Found and Fixed](#known-bugs-found-and-fixed)
11. [Known Limitations](#known-limitations)
12. [Troubleshooting](#troubleshooting)
13. [File Structure](#file-structure)
14. [Team](#team)

---

## Overview

A simulated power surge has corrupted part of a legacy inventory database.
The raw bytes have been recovered, but must be parsed, validated, and
displayed correctly — some records are unrecoverable, and some individual
fields within otherwise-good records are corrupted in a different way. This
program:

- Parses a fixed-format raw data segment into individual inventory records
- Detects **two distinct kinds of corruption** and handles each appropriately
- Displays recovered item names and prices
- Computes total/valid/corrupted counts, sum, and rounded average price
- Supports searching for an item by name
- Prints a hex dump of the raw data segment for debugging

## Data Model

Each inventory record is exactly **8 bytes**:

| Bytes | Field | Format |
|-------|-------|--------|
| 0–5   | Item name | 6 raw ASCII bytes |
| 6–7   | Price | 16-bit unsigned integer, little-endian |

Two independent corruption conditions are checked, at two different points
in the program, because they represent different severities of data loss:

| Type | Condition | Handling |
|------|-----------|----------|
| **Structural corruption** | First byte of the record is `0x00` | Entire record is skipped — name is not printed, price is not read, counted only in "total records scanned" |
| **Price corruption** | Price field equals `0xFFFF` | Name is still displayed (it's readable); price is shown as `CORRUPTED (0xFFFF)` and excluded from sum/average |

> **Note on test data:** the 5 records given in the original assignment brief
> never actually produce a `0xFFFF` price, so a 6th record (`"TESTER"`, price
> `0xFFFF`) was deliberately appended to the data segment purely so that
> price-corruption handling could be exercised and screenshotted. This is
> documented inline in the source as a comment.

## Features

- ✅ Iterates all inventory records and validates each one
- ✅ Displays item name + price for every valid record
- ✅ Skips and flags structurally corrupted records
- ✅ Flags price-corrupted records without discarding the name
- ✅ Counts: total scanned, valid, structurally corrupted, price corrupted
- ✅ Computes sum and **rounded** average of valid prices (32-bit safe — see [Known Bugs](#known-bugs-found-and-fixed))
- ✅ Search for an item by exact 6-character name (`INT 21h, AH=0AH` buffered input)
- ✅ Full hex dump of the raw data segment, 8 bytes per line
- ✅ Two reusable, independently-testable subroutines: `HEX_BYTE` and `DECIMAL_OUT` / `DECIMAL_OUT32`

## Requirements

This is a **16-bit DOS program** (`.MODEL SMALL`, `INT 21H` DOS interrupts).
It will **not** run natively on modern 64-bit Windows, macOS, or Linux — it
needs a DOS environment or emulator, plus an assembler/linker.

You need:

- **[DOSBox](https://www.dosbox.com/)** (or DOSBox-X) — DOS emulator
- **MASM 6.11** (`MASM.EXE` + `ML.EXE`) and **LINK.EXE** — Microsoft's 16-bit
  assembler/linker, *or* Borland **TASM**/`TLINK` as an alternative
- A text editor (e.g. VS Code) to edit the `.asm` source

## Setup — Building the Toolchain

If you don't already have a working MASM + DOSBox setup, here's the full
path, including the non-obvious dependencies MASM 6.11 needs that aren't
in the main `BIN` folder by default:

1. **Install DOSBox.**
2. **Install MASM 6.11** using its original multi-disk installer:
   ```
   MOUNT C: "C:\path\to\extracted\masm611"
   C:
   CD DISK1
   SETUP.EXE
   ```
   Choose **"Install the Macro Assembler using defaults"**, target directory
   e.g. `C:\MASM611`.
3. **Collect the required executables.** After installation, gather these
   files from wherever the installer placed them inside `C:\MASM611\...`
   (they aren't always all in one folder):
   - `MASM.EXE`
   - `ML.EXE` (MASM.EXE is a compatibility wrapper that internally invokes this)
   - `LINK.EXE`
   - `DOSXNT.EXE` (DOS extender — `ML.EXE` will refuse to run without it)
   - `ML.ERR` (error-message text file `ML.EXE` reads from — a *different*
     file from `ML.ERR`'s compressed installer counterpart `ML.ER$`)
4. **Copy all five files** into the **same folder** as your `.asm` source
   file. DOSBox only sees files inside the folder you mount.

## Building and Running the Program

Every time you start a fresh DOSBox session:

```
MOUNT C: "C:\path\to\your\Assignment\folder"
C:
DIR
```

Confirm you see your `.asm` file, `MASM.EXE`, `ML.EXE`, `LINK.EXE`,
`DOSXNT.EXE`, and `ML.ERR` listed.

> **Long filename note:** MASM in DOSBox may fail to open a file by its full
> long name (`fatal error A1000: cannot open file`). If that happens, use the
> DOS 8.3 short name shown in the `DIR` listing instead (e.g. `ASSIGN~1.ASM`).

Then assemble, link, and run:

```
MASM ASSIGN~1.ASM;
LINK ASSIGN~1.OBJ;
ASSIGN~1.EXE
```

- The trailing `;` tells MASM/LINK to accept default options without prompting.
- `LINK` will show a startup banner, then may pause for `Run File`, `List
  File`, and `Libraries` prompts — just press **Enter** at each to accept
  defaults.

### One-click build (optional)

Save this as `run.bat` in the same folder, and run it (or bind it to a VS
Code task) instead of typing the above manually each time:

```bat
@echo off
"C:\Program Files (x86)\DOSBox-0.74-3\DOSBox.exe" -c "MOUNT C: %~dp0" -c "C:" -c "MASM ASSIGN~1.ASM;" -c "LINK ASSIGN~1.OBJ;" -c "ASSIGN~1.EXE" -c "PAUSE"
```
(Adjust the DOSBox path and filename to match your setup.)

## Usage / Sample Session

Running the `.exe` with no search input:

```
Inventory Data Recovery System
===============================

Item Name: Exampl   Price: 8293
Item Name: Data      Price: 13330
Item Name: V×úª╣     Price: 13330
Item Name: ½=ñ@#£    Price: 35175
Item Name:  -- SKIPPED (structurally corrupted)
Item Name: TESTER    Price: CORRUPTED (0xFFFF)

Total records scanned : 6
Valid items counted   : 4
Structurally corrupted: 1
Price-corrupted items : 1
Sum of valid prices   : 70128
Average valid price   : 17532

--- HEX DUMP OF DATA SEGMENT ---
45 78 61 6D 70 6C 65 20
44 61 74 61 20 00 12 34
56 78 9A BC DE F0 12 34
AB CD EF 01 23 45 67 89
00 00 00 00 00 00 00 00
54 45 53 54 45 52 FF FF

Enter item name to search (exactly 6 chars, ENTER to skip):
```

Typing an existing name (e.g. `Exampl` or `TESTER`) and pressing Enter prints:
```
MATCH FOUND -> Name: Exampl   Price: 8293
```

Typing a non-existent 6-character name prints:
```
Item not found.
```

## Program Structure

| Routine | Purpose |
|---------|---------|
| `START` | Entry point; sets up `DS`, prints header, calls the four routines below in order |
| `PROCESS_ALL` | Main loop — iterates every record, applies both corruption checks, displays name/price, updates counters and sum |
| `DISPLAY_STATS` | Prints total/valid/corrupted counts, sum, and rounded average |
| `HEX_DUMP` | Prints the entire raw data segment in hex, 8 bytes per line |
| `SEARCH_ITEM` | Prompts for a name via buffered input and linearly scans records for a match |
| `NEWLINE_PROC` | Prints CR/LF |
| `HEX_BYTE` / `PRINT_NIBBLE` | Print one byte as 2 hex characters |
| `DECIMAL_OUT` | Print a 16-bit unsigned value as decimal |
| `DECIMAL_OUT32` | Print a 32-bit unsigned value as decimal (needed because the price sum can exceed 65535) |

## Addressing Modes Used

| Mode | Example | Where / why |
|------|---------|-------------|
| Immediate | `MOV CX, TOTAL_RECORDS` | Loading a fixed constant |
| Register | `MOV BX, SI` | Copying between registers |
| Direct (memory) | `INC item_count` | Reading/updating a named variable |
| Register-indirect | `MOV DL, [BX]` | Walking through record bytes via a pointer |
| Indexed | `MOV AX, [SI+6]` | Jumping straight to the price field without moving the base pointer |

## Known Bugs Found and Fixed

These were real bugs caught during testing — documented here (and in the
Phase 5 report) since they're a normal part of the debugging process, not
just a list of finished features:

1. **Register clobbering (`AX` overwritten mid-calculation).** The price was
   read into `AX`, but the very next instruction to print the price *label*
   (`MOV AH, 09H` for the DOS print-string call) overwrote the upper byte of
   that same register, since `AX` = `AH`+`AL`. This produced plausible but
   wrong numbers (e.g. `8293` displayed as `2405`). **Fix:** `PUSH AX` before
   any `INT 21h` call that sets `AH`, `POP AX` immediately after.

2. **16-bit sum overflow.** `price_sum` was declared as a single 16-bit word
   (max value 65535), but the true sum of valid prices (70128) exceeds that,
   causing silent wraparound (`70128 − 65536 = 4592` — exactly the wrong
   value that was displayed). **Fix:** widened the sum to 32 bits across two
   words (`price_sum_lo` / `price_sum_hi`) with carry propagation, and added
   `DECIMAL_OUT32` to print it correctly.

## Known Limitations

- The search function requires an **exact 6-character** name match (case-
  sensitive, no partial matches, no padding for shorter names).
- `DECIMAL_OUT32`'s multi-word division assumes the *quotient* of each step
  fits in 16 bits, which holds for realistic inventory-scale data but is not
  a fully general arbitrary-precision routine.
- The program is single-pass per execution — testing multiple search terms
  requires re-running the `.exe` each time.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| `Illegal command: MASM` | Not on the mounted drive, or `MASM.EXE` not in the current folder | `MOUNT C: "path"` then `C:`, confirm with `DIR` |
| `we require DOSXNT.EXE` | Extender not installed alongside `ML.EXE` | Locate `DOSXNT.EXE` inside your MASM install folder, copy it next to `MASM.EXE` |
| `cannot run ML.EXE` | `ML.EXE` missing from the working folder | Copy `ML.EXE` in from the MASM install directory |
| `cannot open file: .\ML.err` | `ML.ERR` missing | Copy `ML.ERR` (not the compressed `ML.ER$`) into the working folder |
| `fatal error A1000: cannot open file` | DOSBox failed to resolve the long filename | Use the DOS 8.3 short name shown in `DIR` (e.g. `ASSIGN~1.ASM`) |
| Wrong/garbled prices | Register clobbered by an `INT 21h` call | See [Known Bugs](#known-bugs-found-and-fixed) #1 |
| Sum/average look far too low | 16-bit overflow | See [Known Bugs](#known-bugs-found-and-fixed) #2 |

## File Structure

```
Assignment/
├── GroupX_CSC2207_Assignment.asm   # Main source file
├── MASM.EXE                        # Assembler (compatibility driver)
├── ML.EXE                          # Assembler (actual engine)
├── ML.ERR                          # Error-message text for ML.EXE
├── LINK.EXE                        # Linker
├── DOSXNT.EXE                      # DOS extender required by ML.EXE
├── run.bat                         # Optional one-click build/run script
└── README.md                       # This file
```

## Team

- [ Name — role/section worked on ]
- [ Name — role/section worked on ]
- [ Name — role/section worked on ]

---
*CSC 2207 — Assembly Language Programming — Corrupted Data Recovery Assignment*