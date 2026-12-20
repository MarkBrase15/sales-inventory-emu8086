# 8086 Calling Conventions & Memory Layout (`Inventory8086.asm`)

**Target:** Intel 8086 (`emu8086`) · `.MODEL SMALL` · `.STACK 100h` · `.DATA` · `.CODE`  
**Shared Data File:** `data_defs.inc`

This specification keeps all 4 team members' modules compatible so they can be merged cleanly into `Inventory8086.asm` without register corruption, misaligned offsets, or stack crashes.

---

## 1. Standard Program Skeleton

Every teammate tests against the same `.MODEL SMALL` setup:

```asm
.MODEL SMALL
.STACK 100h

.DATA
    INCLUDE 'data_defs.inc'

.CODE
MAIN PROC
    MOV AX, @DATA
    MOV DS, AX          ; Mandatory: point DS to our shared .DATA segment

    ; Call menu / module procedures here

    MOV AX, 4C00h       ; Return to DOS cleanly
    INT 21h
MAIN ENDP

; INCLUDE teammate procedure files here
END MAIN
```

> **Segment Rule:** Keep `DS` pointing to `@DATA` at all times. If you use string instructions like `MOVSB`/`STOSB` that write via `ES:DI`, initialize `ES = DS` once (`MOV AX, DS` / `MOV ES, AX`) or preserve `ES`.

---

## 2. Register Roles Across Subroutines

| Register | Primary Role in This Project | Notes & Pitfalls |
| :--- | :--- | :--- |
| **`AX`** (`AH`/`AL`) | Accumulator, primary **return value**, DOS function number (`AH`), math (`MUL`/`DIV`) | Always clobbered by `INT 21h`, `MUL`, and `DIV`. |
| **`BX`** | Base register / scaled **word-array offset** (`i * 2`) | One of the few 8086 registers allowed inside `[...]` addressing (`[BX]`, `[SI]`, `[DI]`, `[BP]`). |
| **`CX`** | Loop counter (`LOOP`), shift count (`CL`), max string length | `LOOP` decrements `CX` and jumps if `CX != 0`; never enter `LOOP` with `CX = 0` (loops 65,536 times!). |
| **`DX`** | String pointer for `INT 21h / AH=09h`, high word of `MUL`/`DIV` | **Trap:** 16-bit `MUL` writes high 16 bits into `DX`, and 16-bit `DIV` reads `DX:AX` (always `XOR DX, DX` before unsigned `DIV`!). |
| **`SI`** | Logical **item index** `i` (`0..9`) or source string pointer | Direct offset for 1-byte arrays (`ITEM_STOCK[SI]`). |
| **`DI`** | Destination pointer (e.g., target 20-byte slot in `ITEM_NAMES`) | Used by `READ_STR` and string-copy loops. |
| **`SP`** | Hardware stack pointer (managed by `PUSH`, `POP`, `CALL`, `RET`) | **Never** modify `SP` manually. Every `PUSH` MUST have a matching `POP` on every exit path. |
| **`BP`** | Stack frame base pointer (optional for local stack access) | If used, save/restore with `PUSH BP` / `POP BP`. |

---

## 3. Shared Helper Contracts (Inputs, Outputs, Preserved Registers)

All shared utilities follow **callee-saves** for every register **not** listed as an output.

### `READ_NUM`
Reads a decimal unsigned integer (`0–65535`) from the keyboard into `AX`, one character at a time via `INT 21h / AH=01h` until Enter (`ASCII_CR = 0Dh`).
- **Inputs:** None (accepts digits `'0'..'9'` only; leading zeros allowed, e.g., `00042` -> `42`).
- **Outputs:**
  - **Success:** `AX` = parsed 16-bit unsigned integer (`0..65535`), `CF = 0` (`CLC`).
  - **Failure:** `AX = 0`, `CF = 1` (`STC`) on empty input (Enter only), any non-digit character, or 16-bit overflow (`> 65535`). On error, remaining characters are drained until `0Dh` so nothing leaks into the next prompt.
- **Modified:** `AX`, `FLAGS`.
- **Preserved:** `BX, CX, DX, SI, DI` (caller checks `JC` immediately after `CALL READ_NUM` and emits `CRLF` or a `CRLF`-prefixed message).

### `PRINT_NUM`
Prints a 16-bit unsigned integer (`0–65535`) in decimal to the console without leading zeros.
- **Inputs:** `AX` = unsigned 16-bit integer to print.
- **Outputs:** Decimal ASCII digits written via `INT 21h / AH=02h` (`AX = 0` prints `'0'`; `XOR DX, DX` executes before every 16-bit `DIV`).
- **Modified:** `FLAGS` only.
- **Preserved:** `AX, BX, CX, DX, SI, DI`.

### `PRINT_NUM_COL`
Prints a 16-bit unsigned integer (`0–65535`) left-aligned in a fixed-width column by padding trailing spaces.
- **Inputs:** `AX` = unsigned 16-bit integer to print, `CX` = fixed column width.
- **Outputs:** Decimal ASCII digits + trailing spaces written via `PRINT_NUM` and `INT 21h / AH=02h`.
- **Modified:** `FLAGS` only.
- **Preserved:** `AX, BX, CX, DX, SI, DI`.

### `READ_STR`
Reads a bounded product name from the keyboard via `INT 21h / AH=08h` (no-echo, supports Backspace, rejects `'$'` and extended arrow/Fn scan codes), stores it into a fixed 20-byte slot pre-filled with `'$'` so `AH=09h` never bleeds into the next record.
- **Inputs:**
  - `DI` = destination offset in `DS` (e.g., `OFFSET ITEM_NAMES + (i * 20)`).
  - `CX` = maximum printable characters allowed (pass `MAX_NAME_LEN` = `19`; clamped to `MAX_NAME_LEN`).
- **Outputs:**
  - `[DI .. DI+AX-1]` = typed printable ASCII characters (`20h..7Eh`, excluding `'$'`); `[DI+AX .. DI+19]` = `'$'`.
  - `AX` = actual number of characters typed (`0..19`). Caller rejects empty names with `CMP AX, 0` / `JE ERR_EMPTY`.
- **Modified:** `AX`, `FLAGS`.
- **Preserved:** `BX, CX, DX, SI, DI`.

### `FIND_ITEM`
Linearly searches `ITEM_CODES[0 .. ITEM_COUNT - 1]` for a product code.
- **Inputs:** `AX` = product code to locate (`100..9999`).
- **Outputs:**
  - **Found:** `SI` = logical array index `i` (`0..9`), `CF = 0` (`CLC`).
  - **Not Found:** `SI` = `ITEM_NOT_FOUND` (`0FFFFh`), `CF = 1` (`STC`).
- **Preserved:** `AX, BX, CX, DX, DI`.

---

## 4. Parallel Array Offset Formulas (Index `i`, where `0 <= i < 10`)

Always keep the **logical index `i` (`0..9`)** in `SI`, and compute byte offsets according to element size:

### A. 1-Byte Arrays (`ITEM_STOCK`, `ITEM_COUNT`) — Offset = `i * 1`
Because each element is 1 byte (`DB`), `SI` is already the byte offset:
```asm
; Assumes SI = index i (0..9)
MOV AL, ITEM_STOCK[SI]      ; Read 8-bit stock count into AL
MOV ITEM_STOCK[SI], AL      ; Write updated 8-bit stock count back
```
> **Note:** `ITEM_COUNT` is a single byte scalar (`MOV AL, ITEM_COUNT` / `INC ITEM_COUNT`).

### B. 2-Byte Word Arrays (`ITEM_CODES`, `ITEM_PRICE`, `ITEM_SOLD`) — Offset = `i * 2`
Each `DW` occupies **2 bytes**. Using `[SI]` directly is a bug (it reads misaligned half-words!). Scale by 2 using `SHL BX, 1`:
```asm
; Assumes SI = index i (0..9)
MOV BX, SI                  ; Copy logical index
SHL BX, 1                   ; BX = i * 2 (byte offset for DW array)
MOV AX, ITEM_CODES[BX]      ; Read 16-bit product code
MOV DX, ITEM_PRICE[BX]      ; Read 16-bit unit price
MOV CX, ITEM_SOLD[BX]       ; Read 16-bit units sold
```

### C. 20-Byte Name Array (`ITEM_NAMES`) — Offset = `i * 20`
Each name occupies `NAME_STRIDE` (`20`) bytes. Two safe 8086 ways to compute `DI = OFFSET ITEM_NAMES + (i * 20)`:

**Option 1 — Using `MUL` (Shortest, clobbers `AX` and `DX`!):**
```asm
; WARNING: 16-bit MUL r16 computes DX:AX = AX * r16, so it ALWAYS clobbers
; BOTH AX and DX! Save AX and DX first if you still need them.
PUSH AX
PUSH CX
PUSH DX
MOV AX, SI                  ; AX = index i (0..9)
MOV CX, NAME_STRIDE         ; CX = 20
MUL CX                      ; DX:AX = i * 20 (DX becomes 0; AX = 0..180)
LEA DI, ITEM_NAMES          ; DI = base address of ITEM_NAMES
ADD DI, AX                  ; DI = OFFSET ITEM_NAMES + (i * 20)
POP DX
POP CX
POP AX
```

**Option 2 — Pure `SHL` + `ADD` Math (`i * 20 = i * 16 + i * 4`, does NOT clobber `DX`):**
*(On real 8086, shift counts > 1 use `CL` or repeated `SHL reg, 1`.)*
```asm
; Computes DI = OFFSET ITEM_NAMES + (SI * 20) without touching DX
PUSH AX
PUSH BX
MOV AX, SI                  ; AX = i
SHL AX, 1                   ; AX = i * 2
SHL AX, 1                   ; AX = i * 4
MOV BX, AX                  ; BX = i * 4 (save partial)
SHL AX, 1                   ; AX = i * 8
SHL AX, 1                   ; AX = i * 16
ADD AX, BX                  ; AX = (i * 16) + (i * 4) = i * 20
LEA DI, ITEM_NAMES
ADD DI, AX                  ; DI = address of item i's 20-byte name slot
POP BX
POP AX
```

Printing item `i`'s name once `DI` points to its 20-byte slot:
```asm
MOV DX, DI
MOV AH, 09h
INT 21h                     ; Stops cleanly at '$' inside the 20-byte record
```

---

## 5. Strict `PUSH` / `POP` Save-and-Restore Discipline

Every subroutine MUST follow strict LIFO (Last-In, First-Out) symmetry:

```asm
MY_SUBROUTINE PROC
    ; 1. Push every register you will modify (except output registers)
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI

    ; 2. Procedure body
    ;    - On early exit / error, ALWAYS jump to the shared cleanup label!
    CMP AX, MIN_PRICE
    JB  MY_SUB_FAIL

    ; ... normal work ...
    CLC                     ; Indicate success
    JMP MY_SUB_DONE

MY_SUB_FAIL:
    STC                     ; Indicate error

MY_SUB_DONE:
    ; 3. Pop in EXACT reverse order before RET
    POP SI
    POP DX
    POP CX
    POP BX
    RET
MY_SUBROUTINE ENDP
```

### Stack Safety Rules
1. **Single Exit Point:** Never put a raw `RET` in the middle of a procedure before popping saved registers. Jump to a single `*_DONE:` label instead.
2. **Balanced Loops:** Never `PUSH` inside a loop unless the matching `POP` executes on **every** iteration (including `JMP` / `JE` breaks out of the loop).
3. **Why it matters:** `RET` pops the 16-bit return address (`IP`) from the top of the stack. One leftover `PUSH` makes the CPU jump to garbage memory and hang `emu8086`.

---

## 6. Unsigned Conditional Jump Reference (8086)

All quantities in this system (codes `100–9999`, prices `10–5000`, stock `0–255`, revenue `0–65535`) are **unsigned**.  
**Do NOT use signed jumps (`JL`, `JLE`, `JG`, `JGE`)** — for example, `ITEM_STOCK` value `200` (`0C8h`) looks negative (`-56`) to `JL`!

| Comparison (after `CMP A, B`) | Unsigned Jump | Opposite Jump | Example in Inventory8086 |
| :--- | :--- | :--- | :--- |
| `A == B` | **`JE`** | **`JNE`** | Check `ITEM_COUNT == MAX_ITEMS` (`CMP AL, MAX_ITEMS` / `JE INV_FULL`) |
| `A < B` | **`JB`** (Below) | **`JAE`** (Above/Equal) | Reject price `< 10` (`CMP AX, MIN_PRICE` / `JB BAD_PRICE`) |
| `A <= B` | **`JBE`** (Below/Equal) | **`JA`** (Above) | Low-stock alert `<= 5` (`CMP AL, LOW_STOCK_THRESHOLD` / `JBE SHOW_LOW`) |
| `A > B` | **`JA`** (Above) | **`JBE`** (Below/Equal) | Reject price `> 5000` (`CMP AX, MAX_PRICE` / `JA BAD_PRICE`) |
| `A >= B` | **`JAE`** (Above/Equal) | **`JB`** (Below) | Apply discount `>= 1000` (`CMP AX, DISCOUNT_THRESHOLD` / `JB NO_DISC`) |
| Overflow / Carry | **`JC`** (Carry Set) | **`JNC`** (No Carry) | Guard `ADD` on 8-bit `ITEM_STOCK` (> 255) or 16-bit `TOTAL_REVENUE` (> 65535) |

### Common Guard Patterns

**1. Range Validation (`MIN_PRICE <= AX <= MAX_PRICE`):**
```asm
CMP AX, MIN_PRICE
JB  INVALID_PRICE           ; Unsigned: AX < 10
CMP AX, MAX_PRICE
JA  INVALID_PRICE           ; Unsigned: AX > 5000
```

**2. 8-Bit Stock Restock Cap (`<= 255`):**
```asm
; Assumes AL = current ITEM_STOCK[SI], BL = quantity to add (1..255)
ADD AL, BL                  ; 8-bit unsigned addition
JC  STOCK_EXCEEDS_255       ; CF=1 means sum > 255!
MOV ITEM_STOCK[SI], AL
```

**3. 16-Bit Sale Subtotal & Discount (`>= 1000` gets `-100`):**
```asm
; Assumes AX = ITEM_PRICE[BX], CX = TMP_QTY
XOR DX, DX
MUL CX                      ; DX:AX = price * qty
CMP DX, 0
JNE SALE_OVERFLOW           ; Exceeded 16-bit unsigned max (65535)
MOV TMP_SUBTOTAL, AX

MOV TMP_DISCOUNT, 0
CMP AX, DISCOUNT_THRESHOLD  ; Subtotal >= 1000?
JB  NO_DISCOUNT
MOV TMP_DISCOUNT, FLAT_DISCOUNT
SUB AX, FLAT_DISCOUNT       ; AX = final payable
NO_DISCOUNT:
MOV TMP_FINAL_TOTAL, AX

; Safely accumulate TOTAL_REVENUE
MOV DX, TOTAL_REVENUE
ADD DX, AX
JC  REVENUE_OVERFLOW        ; Guard against 65535 wraparound
MOV TOTAL_REVENUE, DX
```

---

## 7. Team Merge Checklist (`Inventory8086.asm`)

Before pushing your module to the shared repository:
- [ ] All constants come from `data_defs.inc` (no hard-coded `10`, `20`, `255`, `1000`).
- [ ] All new labels are prefixed with your module name (e.g., `ADD_*`, `VIEW_*`, `SALE_*`, `RPT_*`) to prevent duplicate label errors during merge.
- [ ] Every `PROC` saves/restores modified registers in strict LIFO order and exits via one cleanup label.
- [ ] Every `CMP` on codes, prices, stock, or totals uses unsigned jumps (`JB`, `JBE`, `JA`, `JAE`, `JE`, `JNE`, `JC`).
- [ ] Every string written into `ITEM_NAMES` is terminated with `'$'` within its 20-byte slot (`index 0..19`).
