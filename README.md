# Sales & Inventory Management System (8086 Assembly)

A 16-bit console-based **Sales & Inventory Management System** written in **Intel 8086 Assembly** for **emu8086** (`.MODEL SMALL`, `.STACK 100h`, `.DATA`, `.CODE`), built collaboratively by a 4-person CS student team.

---

## Features & Menu Modules

| Option | Module | Description |
| :---: | :--- | :--- |
| `[1]` | **Add New Product** | Register up to 10 products with validated code (`100–9999`), name (max 19 chars), unit price (`10–5000`), and initial stock (`1–100`). |
| `[2]` | **View Inventory & Stock Alerts** | Display all registered products with automatic `[LOW STOCK]` (`<= 5`) and `[OUT OF STOCK]` status tags. |
| `[3]` | **Search Product by Code** | Look up any product by its code and inspect price, stock, and units sold. |
| `[4]` | **Restock Product** | Add stock to an existing product with an 8-bit unsigned ceiling guard (`MAX_STOCK_CAP = 255`). |
| `[5]` | **Process Sale / Checkout** | Deduct purchased quantity, apply a flat `-100` discount when subtotal `>= 1000`, update `ITEM_SOLD`, and accumulate `TOTAL_REVENUE`. |
| `[6]` | **Daily Sales Summary Report** | View total registered products, units sold, and grand total daily revenue. |
| `[0]` | **Exit System** | Clean DOS exit (`INT 21h / AH=4Ch`). |

---

## Project Files

- **`Inventory8086.asm`** — Master assembly source file containing `.MODEL SMALL`, `.DATA` include, main menu dispatch loop, console helpers (`PRINT_STR`, `PRINT_CRLF`, `WAIT_KEY`), and module procedure stubs.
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
