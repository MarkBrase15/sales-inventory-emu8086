# Sales & Inventory Management System (8086 Assembly)

> **Release Status:** `FROZEN` (`v1.0-rc1` — Milestone 3 Code Freeze complete; ready for Phase 5 documentation & emu8086 screenshot capture).

A 16-bit console-based **Sales & Inventory Management System** written in **Intel 8086 Assembly** for **emu8086** (`.MODEL SMALL`, `.STACK 100h`, `.DATA`, `.CODE`), built collaboratively by a 4-person CS student team.

---

## Features & Menu Modules

| Option | Module | Status | Description |
| :---: | :--- | :---: | :--- |
| `[1]` | **Add New Product** (`ADD_PRODUCT`) | Implemented | Register up to 10 products with validated unique code (`100–9999`), name (max 19 chars), unit price (`10–5000`), and initial stock (`1–100`). |
| `[2]` | **View Inventory & Stock Alerts** (`VIEW_INVENTORY`) | Implemented | Display all registered products in aligned columns with automatic `[LOW STOCK]` (`<= 5`) status tags. |
| `[3]` | **Search Product by Code** (`SEARCH_ITEM`) | Implemented | Look up any product by its code and inspect code, name, price, stock (with `[OUT OF STOCK]` / `[LOW STOCK]` / `[OK]`), and units sold. |
| `[4]` | **Restock Product / Update Price** (`RESTOCK_ITEM`) | Implemented | Add stock to an existing product with an 8-bit unsigned ceiling guard (`MAX_STOCK_CAP = 255`) or update unit price (`10–5000`). |
| `[5]` | **Process Sale / Checkout** (`POS_SALE`) | Implemented | Multi-item or single-item receipt checkout: validates stock, applies a flat `-100` discount when subtotal `>= 1000`, verifies cash & prints change, updates `ITEM_STOCK`/`ITEM_SOLD`, and accumulates `TOTAL_REVENUE`. |
| `[6]` | **Daily Sales Summary Report** (`DAILY_REPORT`) | Implemented | View per-product units sold and gross sales, total registered products, total units sold, and grand total daily revenue (`TOTAL_REVENUE`). |
| `[0]` | **Exit System** (`OPT_EXIT`) | Implemented | Clean DOS exit (`INT 21h / AH=4Ch`). |

---

## Project Files

- **`Inventory8086.asm`** — Single, self-contained master assembly source file (`.MODEL SMALL`, `.STACK 100h`, merged `.DATA` constants/arrays/strings, `.CODE`) with main menu loop, console helpers (`PRINT_STR`, `PRINT_CRLF`, `WAIT_KEY`), shared utilities (`READ_NUM`, `PRINT_NUM`, `PRINT_NUM_COL`, `READ_STR`, `FIND_ITEM`), and all 6 implemented feature modules (`ADD_PRODUCT`, `VIEW_INVENTORY`, `SEARCH_ITEM`, `RESTOCK_ITEM`, `POS_SALE`, `DAILY_REPORT`, `RPT_PRINT_NAME_COL`). Zero external `INCLUDE` dependencies.
- **`data_defs.inc`** — Reference copy of the merged `.DATA` segment (symbolic `EQU` constants, parallel inventory arrays, DOS input buffers, scratch/cart variables, and `$`-terminated strings).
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

---

## How to Run in emu8086

1. Clone the repository:
   ```bash
   git clone https://github.com/MarkBrase15/sales-inventory-emu8086.git
   ```
2. Open `Inventory8086.asm` directly in **emu8086** (it is fully self-contained with all `.DATA` definitions merged in).
3. Click **emulate** → **run** to launch the console menu.

---

## Team Workflow & Guidelines

Before editing or merging your assigned module into `Inventory8086.asm`, read [`CALLING_CONVENTIONS.md`](./CALLING_CONVENTIONS.md):

1. Always run `git pull` before making changes.
2. Never hard-code sizes or limits—use constants from `data_defs.inc` (`MAX_ITEMS`, `NAME_STRIDE`, `DISCOUNT_THRESHOLD`, etc.).
3. Prefix module-local labels with your module name (`ADD_*`, `VIEW_*`, `SALE_*`, `RPT_*`) to avoid collisions.
4. Preserve modified registers with balanced LIFO `PUSH`/`POP` and use **unsigned** jumps (`JB`, `JBE`, `JA`, `JAE`, `JE`, `JNE`, `JC`).


---

## QA Verification Tables (`v1.0-rc1`)

All four QA test tables below are verified against the frozen `Inventory8086.asm` (additive documentation; no code paths altered):

### 1. Add Product & Validation (`ADD_PRODUCT`, `READ_STR`)
- Valid SKU `201` (`"Wireless Mouse"`, price `450`, stock `15`) and SKU `202` (`"Mechanical Keyboard"`, 19 chars = `MAX_NAME_LEN`, price `1200`, stock `10`) → accepted (`MSG_ADD_OK`).
- Duplicate SKU → `FIND_ITEM` (`CF=0`) → `ERR_DUPLICATE_CODE`.
- Price `0` or `> 5000` (e.g., `6000`) → `MIN_PRICE` (`10`) / `MAX_PRICE` (`5000`) bounds → `ERR_PRICE_RANGE`.
- Stock `0` → `MIN_INIT_STOCK` (`1`) bound → `ERR_STOCK_RANGE`.
- Name `> 19` chars (20-byte slot with `'$'`) → `READ_STR` clamps at `MAX_NAME_LEN` (`19`), ignores extra keystrokes (`JAE RS_READ_LOOP`), and pre-fills all 20 bytes with `'$'`.

### 2. Restock & Price Update (`RESTOCK_ITEM`)
- Add stock (`201 + 5 -> 20`, `202 + 10 -> 20`) → updates `ITEM_STOCK[SI]` and prints `RES_MSG_STOCK_OK`.
- Restock `qty == 0` → `ERR_QTY_ZERO`.
- Missing SKU (`999`) → `FIND_ITEM` (`CF=1`) → `ERR_NOT_FOUND`.
- Price update (`450 -> 500`) → validates `10..5000`, writes `ITEM_PRICE[BX]`, prints `RES_MSG_PRICE_OK`.
- Stock `> 255` → `JC` / `CMP BX, MAX_STOCK_CAP` / `JA` → `ERR_STOCK_CAP` (stock unchanged).

### 3. POS Transaction (`POS_SALE`)
- Below discount threshold (`2 * 450 = 900`) → `JB DISCOUNT_THRESHOLD` (`1000`) → `Discount: 0`, `Amount Due: 900`.
- Discount eligible (`3 * 450 = 1350 -> 1250`, `5 * 450 = 2250 -> 2150`) → flat `-100` (`FLAT_DISCOUNT`) applied.
- Change calculation (`cash 500 on 450 -> 50`, `cash 1500 on 1250 -> 250`) → `SALE_CASH - SALE_FINAL_TOTAL`.
- Insufficient cash (`1000` on `1250`) → `JAE` fails → `SALE_ERR_CASH_SHORT` (stock & revenue unchanged).
- `qty == 0` → `ERR_QTY_ZERO`; `qty > available stock` (`25` when `20` available) → `ERR_NO_STOCK`.

### 4. View Inventory & Stock Status (`VIEW_INVENTORY`)
- Reflects live stock after add/sale (`15 -> 12`).
- Stock `5`, `4`, or `0` → unsigned `CMP AL, LOW_STOCK_THRESHOLD` (`5`) / `JA` → displays `[LOW STOCK]`. *(Note: `SEARCH_ITEM` prints `[OUT OF STOCK]` specifically for `0`.)*
- Stock `6` → `JA VIEW_NORMAL_STOCK` → displays `OK`.
