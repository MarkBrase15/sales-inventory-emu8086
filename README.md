# Sales & Inventory Management System (8086 Assembly)

A 16-bit console-based **Sales & Inventory Management System** written in **Intel 8086 Assembly** for **emu8086** (`.MODEL SMALL`, `.STACK 100h`, `.DATA`, `.CODE`), built collaboratively by a 4-person CS student team.

---

## Features & Menu Modules

| Option | Module | Status | Description |
| :---: | :--- | :---: | :--- |
| `[1]` | **Add New Product** (`ADD_PRODUCT`) | Implemented | Register up to 10 products with validated unique code (`100–9999`), name (max 19 chars), unit price (`10–5000`), and initial stock (`1–100`). |
| `[2]` | **View Inventory & Stock Alerts** (`MOD_VIEW_INVENTORY`) | Stub (TODO) | Display all registered products with automatic `[LOW STOCK]` (`<= 5`) and `[OUT OF STOCK]` status tags. |
| `[3]` | **Search Product by Code** (`MOD_SEARCH_ITEM`) | Stub (TODO) | Look up any product by its code and inspect price, stock, and units sold. |
| `[4]` | **Restock Product / Update Price** (`RESTOCK_ITEM`) | Implemented | Add stock to an existing product with an 8-bit unsigned ceiling guard (`MAX_STOCK_CAP = 255`) or update unit price (`10–5000`). |
| `[5]` | **Process Sale / Checkout** (`MOD_PROCESS_SALE`) | Implemented | Deduct purchased quantity, apply a flat `-100` discount when subtotal `>= 1000`, verify cash & print change, update `ITEM_SOLD`, and accumulate `TOTAL_REVENUE`. |
| `[6]` | **Daily Sales Summary Report** (`DAILY_REPORT`) | Implemented | View per-product units sold and gross sales, total registered products, total units sold, and grand total daily revenue (`TOTAL_REVENUE`). |
| `[0]` | **Exit System** (`OPT_EXIT`) | Implemented | Clean DOS exit (`INT 21h / AH=4Ch`). |

---

## Project Files

- **`Inventory8086.asm`** — Master assembly source file containing `.MODEL SMALL`, `.DATA` include, main menu dispatch loop, console helpers (`PRINT_STR`, `PRINT_CRLF`, `WAIT_KEY`), shared utilities (`READ_NUM`, `PRINT_NUM`, `READ_STR`, `FIND_ITEM`), implemented feature modules (`ADD_PRODUCT`, `RESTOCK_ITEM`, `MOD_PROCESS_SALE`, `DAILY_REPORT`, `RPT_PRINT_NAME_COL`), remaining stubs (`MOD_VIEW_INVENTORY`, `MOD_SEARCH_ITEM`), and the removable Task 1.3 I/O test driver (`TEST_IO_1_3`).
- **`data_defs.inc`** — Shared `.DATA` segment with symbolic `EQU` constants, parallel inventory arrays (`ITEM_CODES`, `ITEM_NAMES`, `ITEM_PRICE`, `ITEM_STOCK`, `ITEM_SOLD`, `TOTAL_REVENUE`, `ITEM_COUNT`), DOS input buffers, scratch variables, and `$`-terminated strings.
- **`CALLING_CONVENTIONS.md`** — Team engineering spec covering register roles, shared helper contracts (`READ_NUM`, `PRINT_NUM`, `READ_STR`, `FIND_ITEM`), array offset formulas (`i*1`, `i*2`, `i*20`), strict LIFO `PUSH`/`POP` rules, and unsigned conditional jump pairs.
- **`Inventory8086.txt`** — Plain-text starter overview and task plan.

---

## Shared Data Model (`data_defs.inc`)

| Symbol | Type | Size | Rules / Range |
| :--- | :--- | :--- | :--- |
| `ITEM_CODES` | `DW 10 DUP(0)` | 20 bytes | Product codes `100–9999` (`0` = empty slot) |
| `ITEM_NAMES` | `DB 200 DUP(0)` | 200 bytes | 10 records × 20-byte stride (max 19 chars + `'$'`) |
| `ITEM_PRICE` | `DW 10 DUP(0)` | 20 bytes | Unsigned 16-bit unit price (`10–5000`) |
| `ITEM_STOCK` | `DB 10 DUP(0)` | 10 bytes | Unsigned 8-bit stock (init `1–100`, cap `255`, low `<= 5`) |
| `ITEM_SOLD` | `DW 10 DUP(0)` | 20 bytes | Unsigned 16-bit units-sold counter |
| `TOTAL_REVENUE` | `DW 0` | 2 bytes | Unsigned 16-bit daily revenue (`0–65535`) |
| `ITEM_COUNT` | `DB 0` | 1 byte | Current registered product count (`0–10`) |

---

## Shared Utilities (Tasks 1.3 & 1.4)

Implemented in [`Inventory8086.asm`](./Inventory8086.asm) using DOS `INT 21h` only (no `emu8086.inc`) and symbolic `EQU` constants in [`data_defs.inc`](./data_defs.inc):

- **`READ_NUM`** — Reads echoed characters via `INT 21h / AH=01h` until Enter (`0Dh`), accepting only `'0'..'9'` and accumulating `result = result * 10 + digit`.
  - **Calling convention:** Inputs: none · Outputs: `AX` = value (`0..65535`), `CF = 0` on success · Modified: `AX`, `FLAGS` · Preserved: `BX, CX, DX, SI, DI`.
  - **Error behavior:** On empty input, any non-digit character, or overflow (`> 65535` detected via `CF`/`DX` after `MUL` and `CF` after `ADD`), latches an error flag, drains remaining characters until Enter (`0Dh`) so the next prompt is never corrupted, and returns `AX = 0`, `CF = 1`.
- **`PRINT_NUM`** — Converts unsigned 16-bit `AX` (`0..65535`) to decimal via repeated `DIV` by `10` (`XOR DX, DX` before every `DIV`), pushes remainders onto the stack, and prints them in reverse via `INT 21h / AH=02h`.
  - **Calling convention:** Input: `AX` = unsigned 16-bit integer · Output: console decimal digits (`AX = 0` prints `0`, no leading zeros) · Modified: `FLAGS` only · Preserved: `AX, BX, CX, DX, SI, DI`.
- **`READ_STR`** — Reads a bounded product name via `INT 21h / AH=08h` (no-echo, supports Backspace, ignores `'$'` and extended arrow/Fn scan codes) and pre-fills the 20-byte slot with `'$'`.
  - **Calling convention:** Inputs: `DI` = destination 20-byte slot in `ITEM_NAMES`, `CX` = max length (`MAX_NAME_LEN = 19`) · Outputs: `AX` = stored char count (`0..19`), slot guaranteed `'$'`-terminated · Preserved: `BX, CX, DX, SI, DI`.
- **`FIND_ITEM`** — Linearly scans `ITEM_CODES[0 .. ITEM_COUNT - 1]` (using `BX = i * 2`) for product code `AX`.
  - **Calling convention:** Input: `AX` = product code (`100..9999`) · Outputs: `SI` = logical index (`0..9`) and `CF = 0` if found, or `SI = ITEM_NOT_FOUND` (`0FFFFh`) and `CF = 1` if not found · Preserved: `AX, BX, CX, DX, DI`.
- **How to test I/O in emu8086:** Open `Inventory8086.asm`, click **emulate → run**, and press **`T`** at the main menu to run the removable `TEST_IO_1_3` test driver (automatically prints direct `PRINT_NUM` cases `0, 9, 10, 100, 12345, 65535`, then loops interactively through `READ_NUM` → `PRINT_NUM` / `ERR_INVALID_NUM`). Remove the four `REMOVABLE TEST` blocks before final submission.

---

## How to Run in emu8086

1. Clone the repository:
   ```bash
   git clone https://github.com/MarkBrase15/sales-inventory-emu8086.git
   ```
2. Keep `Inventory8086.asm` and `data_defs.inc` in the **same folder**.
3. Open `Inventory8086.asm` in **emu8086**.
4. Click **emulate** → **run** to launch the console menu.

---

## Team Workflow & Guidelines

Before editing or merging your assigned module into `Inventory8086.asm`, read [`CALLING_CONVENTIONS.md`](./CALLING_CONVENTIONS.md):

1. Always run `git pull` before making changes.
2. Never hard-code sizes or limits—use constants from `data_defs.inc` (`MAX_ITEMS`, `NAME_STRIDE`, `DISCOUNT_THRESHOLD`, etc.).
3. Prefix module-local labels with your module name (`ADD_*`, `VIEW_*`, `SALE_*`, `RPT_*`) to avoid collisions.
4. Preserve modified registers with balanced LIFO `PUSH`/`POP` and use **unsigned** jumps (`JB`, `JBE`, `JA`, `JAE`, `JE`, `JNE`, `JC`).
