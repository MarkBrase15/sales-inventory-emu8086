; FILE:        Inventory8086.asm
; PROJECT:     16-Bit Sales & Inventory Management System (emu8086)
; TARGET:      Intel 8086 (.MODEL SMALL, .STACK 100h, .DATA, .CODE)
; STATUS:      FROZEN (Milestone 3 / v1.0-rc1 — Code Freeze for Phase 5 QA & Docs)
; DESCRIPTION: Single, self-contained emu8086 release source file containing
;              all .DATA constants/arrays/strings (merged from data_defs.inc),
;              main menu loop, console & numeric/string I/O helpers, and all
;              6 feature modules with zero external INCLUDE dependencies.
; REGISTER ROLES:
;   AX = accumulator, return value, DOS service (AH), MUL/DIV operand
;   BX = base register / word-array byte offset (SI * 2 via SHL BX, 1)
;   CX = loop counter (LOOP), shift count, max string length
;   DX = string pointer (INT 21h / AH=09h), high word of MUL/DIV
;   SI = logical product index i (0..9); byte-array offset (ITEM_STOCK[SI])
;   DI = destination/name pointer (OFFSET ITEM_NAMES + SI * 20)
; ARRAY OFFSET FORMULAS (index i in SI, 0 <= i < 10):
;   1-byte array  (ITEM_STOCK):             offset = SI * 1
;   2-byte arrays (ITEM_CODES/PRICE/SOLD):  BX = SI; SHL BX, 1  (offset = SI * 2)
;   20-byte names (ITEM_NAMES):             AX = SI; MUL 20     (offset = SI * 20)
; JUMP RULES: All quantities are unsigned (use JB/JAE, JBE/JA, JE/JNE, JC).
; PROCEDURES (22):
;   MAIN, PRINT_STR, PRINT_CRLF, WAIT_KEY, READ_NUM, PRINT_NUM, PRINT_NUM_COL,
;   READ_STR, FIND_ITEM, MOD_ADD_ITEM, ADD_PRODUCT, MOD_VIEW_INVENTORY,
;   VIEW_INVENTORY, MOD_SEARCH_ITEM, SEARCH_ITEM, MOD_RESTOCK_ITEM,
;   RESTOCK_ITEM, MOD_PROCESS_SALE, POS_SALE, MOD_DAILY_REPORT, DAILY_REPORT,
;   RPT_PRINT_NAME_COL

.MODEL SMALL
.STACK 100h

; DATA SEGMENT
.DATA
; 1. SYSTEM CONSTANTS (EQU)
;    Use these symbolic names instead of magic numbers across all modules.
MAX_ITEMS           EQU 10      ; Maximum registered products (indices 0..9)
NAME_STRIDE         EQU 20      ; Bytes per product name slot (19 chars + '$')
MAX_NAME_LEN        EQU 19      ; Max printable characters in a product name

MIN_CODE            EQU 100     ; Minimum valid product code (inclusive)
MAX_CODE            EQU 9999    ; Maximum valid product code (inclusive)
EMPTY_SLOT          EQU 0       ; Value in ITEM_CODES[i*2] marking unused slot
ITEM_NOT_FOUND      EQU 0FFFFh  ; Sentinel returned in SI by FIND_ITEM

MIN_PRICE           EQU 10      ; Minimum valid unit price (inclusive)
MAX_PRICE           EQU 5000    ; Maximum valid unit price (inclusive)

MIN_INIT_STOCK      EQU 1       ; Minimum initial stock on Add Item
MAX_INIT_STOCK      EQU 100     ; Maximum initial stock on Add Item
LOW_STOCK_THRESHOLD EQU 5       ; Flag item as [LOW STOCK] when stock <= 5
MAX_STOCK_CAP       EQU 255     ; Hard 8-bit unsigned ceiling on restock

DISCOUNT_THRESHOLD  EQU 1000    ; Subtotal >= 1000 qualifies for flat discount
FLAT_DISCOUNT       EQU 100     ; Flat discount subtracted from qualifying sale

; Numeric I/O constants (Task 1.3: READ_NUM / PRINT_NUM)
DEC_BASE            EQU 10      ; Base-10 radix for decimal MUL / DIV
ASCII_ZERO          EQU 30h     ; ASCII '0' (lower bound for decimal digits)
ASCII_NINE          EQU 39h     ; ASCII '9' (upper bound for decimal digits)
ASCII_CR            EQU 0Dh     ; Carriage Return (Enter key terminates input)
DOS_READ_CHAR_ECHO  EQU 01h     ; INT 21h service: read char with echo into AL
DOS_WRITE_CHAR      EQU 02h     ; INT 21h service: write char in DL to console
ASCII_SPACE         EQU 20h     ; ASCII space character for report padding
ASCII_DOLLAR        EQU 24h     ; ASCII '$' string terminator


; 2. CORE PARALLEL INVENTORY ARRAYS & SYSTEM STATE
;    All 5 parallel arrays share the same logical index i (0 <= i < MAX_ITEMS).
;    Memory Offset Reference for index i in SI (0..9):
;      - Byte array (ITEM_STOCK):              offset = i * 1  -> ITEM_STOCK[SI]
;      - Word array (ITEM_CODES/PRICE/SOLD):   offset = i * 2  -> BX=SI; SHL BX,1
;      - Name array (ITEM_NAMES):              offset = i * 20 -> AX=SI; MUL 20

; 10 product codes (16-bit unsigned, 2 bytes each = 20 bytes total).
; Valid range when registered: 100..9999. Value 0 indicates an empty slot.
ITEM_CODES          DW 10 DUP(0)

; 10 product names x 20 bytes per record = 200 bytes total.
; Record i starts at: OFFSET ITEM_NAMES + (i * NAME_STRIDE).
; Max 19 characters + mandatory '$' terminator so INT 21h / AH=09h never
; bleeds into the next record. READ_STR must always write '$' at the end
; (and at index 19 at the latest).
ITEM_NAMES          DB 200 DUP(0)

; 10 unit prices (16-bit unsigned, 2 bytes each = 20 bytes total).
; Valid range: MIN_PRICE (10) .. MAX_PRICE (5000).
ITEM_PRICE          DW 10 DUP(0)

; 10 stock counts (8-bit unsigned, 1 byte each = 10 bytes total).
; Initial range: 1..100. Restock must check 8-bit carry/cap at 255.
ITEM_STOCK          DB 10 DUP(0)

; 10 units-sold counters (16-bit unsigned, 2 bytes each = 20 bytes total).
ITEM_SOLD           DW 10 DUP(0)

; Grand total daily revenue across all completed sales (16-bit unsigned).
; Range: 0..65535. Check CF (JC) after ADD to guard against 16-bit wraparound.
TOTAL_REVENUE       DW 0

; Current number of registered products (8-bit unsigned, 0..10).
ITEM_COUNT          DB 0


; 3. KEYBOARD INPUT BUFFERS (DOS INT 21h / AH=0Ah FORMAT)
;    Format: Byte 0 = max buffer size (includes trailing 0Dh Enter key)
;            Byte 1 = actual characters typed (written by DOS)
;            Byte 2+ = typed characters terminated by 0Dh

; For READ_STR: accepts up to 19 chars + Enter (20 bytes capacity).
INPUT_STR_BUF       DB 20, 0, 20 DUP(0)

; For READ_NUM: accepts up to 5 digits (0..65535) + Enter (6 bytes capacity).
INPUT_NUM_BUF       DB 6, 0, 6 DUP(0)

; Scratch ASCII output buffer if a helper formats digits before printing.
NUM_STR_BUF         DB 6 DUP('$')


; 4. TEMPORARY SCRATCH VARIABLES
;    WARNING: Scratch variables are SHARED and VOLATILE.
;    Do NOT expect their values to survive across calls to another module.
;    Always initialize before use inside your own procedure.
TMP_INDEX           DW 0        ; Active array index (0..9) or ITEM_NOT_FOUND
TMP_OFFSET          DW 0        ; Computed byte offset (i*2 or i*20)
TMP_CODE            DW 0        ; Temporary product code during add/search
TMP_PRICE           DW 0        ; Temporary unit price during add/sale
TMP_QTY             DW 0        ; Temporary quantity during sale/restock
TMP_SUBTOTAL        DW 0        ; Sale subtotal = unit price * qty
TMP_DISCOUNT        DW 0        ; Applied discount (0 or FLAT_DISCOUNT)
TMP_FINAL_TOTAL     DW 0        ; Final payable = subtotal - discount
TMP_VAL             DW 0        ; General 16-bit scratch for numeric helpers
TMP_FLAG            DB 0        ; General 8-bit boolean flag (0=false, 1=true)

; State reserved for POS_SALE and kept across calls to other procedures.
SALE_INDEX          DW 0        ; Product index returned by FIND_ITEM
SALE_QTY            DW 0        ; Requested quantity for current line item
SALE_SUBTOTAL       DW 0        ; Running receipt subtotal across all line items
SALE_DISCOUNT       DW 0        ; Applied discount (0 or FLAT_DISCOUNT)
SALE_FINAL_TOTAL    DW 0        ; Amount due after discount
SALE_CASH           DW 0        ; Cash tendered by the customer
SALE_CART_QTY       DW 10 DUP(0); Per-product queued qty for multi-item receipt
SALE_ITEM_COUNT     DB 0        ; Number of line items added to current receipt

; State reserved for DAILY_REPORT (Task 3.3)
RPT_TOTAL_UNITS     DW 0        ; Sum of ITEM_SOLD across all registered products
RPT_UNITS_OVF       DB 0        ; 1 if RPT_TOTAL_UNITS exceeded 65535
RPT_LIMIT           DW 0        ; Loop bound (ITEM_COUNT zero-extended to 16 bits)


; 5. FORMATTING & REUSABLE UI STRINGS (ALL '$'-TERMINATED FOR AH=09h)
CRLF                DB 0Dh, 0Ah, '$'
MSG_DIVIDER         DB 0Dh, 0Ah, '========================================================', 0Dh, 0Ah, '$'
MSG_THIN_LINE       DB 0Dh, 0Ah, '--------------------------------------------------------', 0Dh, 0Ah, '$'
MSG_TAB_SPACE       DB '   $'
MSG_COLON_SP        DB ': $'
MSG_PRESS_KEY       DB 0Dh, 0Ah, 'Press any key to continue...$'


; 6. MAIN MENU STRINGS
MSG_APP_BANNER      DB 0Dh, 0Ah, '========================================================'
                    DB 0Dh, 0Ah, '      SALES & INVENTORY MANAGEMENT SYSTEM (8086)        '
                    DB 0Dh, 0Ah, '========================================================', 0Dh, 0Ah, '$'

MSG_MAIN_MENU       DB 0Dh, 0Ah, '  [1] Add New Product'
                    DB 0Dh, 0Ah, '  [2] View Inventory & Stock Alerts'
                    DB 0Dh, 0Ah, '  [3] Search Product by Code'
                    DB 0Dh, 0Ah, '  [4] Restock Product'
                    DB 0Dh, 0Ah, '  [5] Process Sale / Checkout'
                    DB 0Dh, 0Ah, '  [6] Daily Sales Summary Report'
                    DB 0Dh, 0Ah, '  [0] Exit System'
                    DB 0Dh, 0Ah, 0Dh, 0Ah, 'Enter choice (0-6): $'

MSG_EXIT_BYE        DB 0Dh, 0Ah, 'Exiting Sales & Inventory System. Goodbye!', 0Dh, 0Ah, '$'


; 7. MODULE PROMPT STRINGS
PROMPT_CODE         DB 0Dh, 0Ah, 'Enter Product Code (100-9999): $'
PROMPT_NAME         DB 0Dh, 0Ah, 'Enter Product Name (max 19 chars): $'
PROMPT_PRICE        DB 0Dh, 0Ah, 'Enter Unit Price (10-5000): $'
PROMPT_INIT_STOCK   DB 0Dh, 0Ah, 'Enter Initial Stock (1-100): $'
PROMPT_ADD_STOCK    DB 0Dh, 0Ah, 'Enter Quantity to Add (Restock): $'
PROMPT_SALE_QTY     DB 0Dh, 0Ah, 'Enter Quantity to Purchase: $'


; 8. TABLE HEADERS, STATUS & REPORT LABELS
HDR_INVENTORY       DB 0Dh, 0Ah, 'CODE   NAME                 PRICE   STOCK  SOLD   STATUS'
                    DB 0Dh, 0Ah, '--------------------------------------------------------', 0Dh, 0Ah, '$'

HDR_REPORT          DB 0Dh, 0Ah, '================= DAILY SALES REPORT ===================', 0Dh, 0Ah, '$'

LBL_ITEM_FOUND      DB 0Dh, 0Ah, 'Product Found:', 0Dh, 0Ah, '$'
LBL_CODE            DB '  Code  : $'
LBL_NAME            DB 0Dh, 0Ah, '  Name  : $'
LBL_PRICE           DB 0Dh, 0Ah, '  Price : $'
LBL_STOCK           DB 0Dh, 0Ah, '  Stock : $'
LBL_SOLD            DB 0Dh, 0Ah, '  Sold  : $'

LBL_LOW_STOCK       DB ' [LOW STOCK]$'
LBL_OUT_OF_STOCK    DB ' [OUT OF STOCK]$'
LBL_STOCK_OK        DB ' [OK]$'

LBL_SUBTOTAL        DB 0Dh, 0Ah, '  Subtotal       : $'
LBL_DISCOUNT        DB 0Dh, 0Ah, '  Discount (-100): $'
LBL_NO_DISCOUNT     DB 0Dh, 0Ah, '  Discount       : 0$'
LBL_FINAL_TOTAL     DB 0Dh, 0Ah, '  Amount Due     : $'

LBL_TOTAL_ITEMS     DB 0Dh, 0Ah, '  Registered Products : $'
LBL_TOTAL_REVENUE   DB 0Dh, 0Ah, '  Grand Total Revenue : $'


; 9. SUCCESS & VALIDATION / ERROR MESSAGES
MSG_ADD_OK          DB 0Dh, 0Ah, '[OK] Product registered successfully.', 0Dh, 0Ah, '$'
MSG_RESTOCK_OK      DB 0Dh, 0Ah, '[OK] Stock updated successfully.', 0Dh, 0Ah, '$'
MSG_SALE_OK         DB 0Dh, 0Ah, '[OK] Sale completed and recorded.', 0Dh, 0Ah, '$'

ERR_INVALID_CHOICE  DB 0Dh, 0Ah, '[ERR] Invalid menu option. Choose 0-6.', 0Dh, 0Ah, '$'
ERR_INVALID_NUM     DB 0Dh, 0Ah, '[ERR] Invalid number. Enter digits only (0-65535).', 0Dh, 0Ah, '$'
ERR_INV_FULL        DB 0Dh, 0Ah, '[ERR] Inventory full (max 10 products reached).', 0Dh, 0Ah, '$'
ERR_INV_EMPTY       DB 0Dh, 0Ah, '[INFO] No products registered yet.', 0Dh, 0Ah, '$'
ERR_CODE_RANGE      DB 0Dh, 0Ah, '[ERR] Product code must be between 100 and 9999.', 0Dh, 0Ah, '$'
ERR_DUPLICATE_CODE  DB 0Dh, 0Ah, '[ERR] Product code already exists.', 0Dh, 0Ah, '$'
ERR_EMPTY_NAME      DB 0Dh, 0Ah, '[ERR] Product name cannot be empty.', 0Dh, 0Ah, '$'
ERR_PRICE_RANGE     DB 0Dh, 0Ah, '[ERR] Unit price must be between 10 and 5000.', 0Dh, 0Ah, '$'
ERR_STOCK_RANGE     DB 0Dh, 0Ah, '[ERR] Initial stock must be between 1 and 100.', 0Dh, 0Ah, '$'
ERR_QTY_ZERO        DB 0Dh, 0Ah, '[ERR] Quantity must be greater than 0.', 0Dh, 0Ah, '$'
ERR_NOT_FOUND       DB 0Dh, 0Ah, '[ERR] Product code not found.', 0Dh, 0Ah, '$'
ERR_STOCK_CAP       DB 0Dh, 0Ah, '[ERR] Restock exceeds 255 cap. Stock capped/rejected.', 0Dh, 0Ah, '$'
ERR_NO_STOCK        DB 0Dh, 0Ah, '[ERR] Insufficient stock for requested quantity.', 0Dh, 0Ah, '$'
ERR_OVERFLOW        DB 0Dh, 0Ah, '[ERR] Arithmetic overflow (value exceeds 65535).', 0Dh, 0Ah, '$'

; 10. POINT-OF-SALE CHECKOUT STRINGS (TASKS 3.1 & 3.2)
SALE_PROMPT_MORE    DB 0Dh, 0Ah, 'Add another item to this sale? (Y/N): $'
SALE_MSG_ADDED      DB 0Dh, 0Ah, '[OK] Item added to receipt. Running Subtotal: $'
SALE_PROMPT_CASH    DB 0Dh, 0Ah, 'Enter Cash Tendered: $'
SALE_LBL_CASH       DB 0Dh, 0Ah, '  Cash           : $'
SALE_LBL_CHANGE     DB 0Dh, 0Ah, '  Change         : $'
SALE_ERR_CASH_SHORT DB 0Dh, 0Ah, '[ERR] Cash is less than amount due. Sale cancelled.', 0Dh, 0Ah, '$'

; 11. DAILY SALES SUMMARY REPORT STRINGS (TASK 3.3)
RPT_HDR_COLS        DB 0Dh, 0Ah, 'CODE   NAME                PRICE   SOLD   GROSS SALES'
                    DB 0Dh, 0Ah, '--------------------------------------------------------', 0Dh, 0Ah, '$'
RPT_LBL_TOTAL_UNITS DB 0Dh, 0Ah, '  Total Units Sold    : $'
RPT_OVERFLOW_TAG    DB '>65535$'
RPT_NOTE_DISCOUNT   DB 0Dh, 0Ah, '  (Grand Total Revenue is net of any -100 discounts.)', 0Dh, 0Ah, '$'

; 12. RESTOCK & UPDATE PRICE STRINGS (TASK 2.2)
RES_LBL_ITEM        DB 0Dh, 0Ah, 'Item: $'
RES_LBL_STOCK       DB ' | Current Stock: $'
RES_LBL_PRICE       DB ' | Price: $'
RES_PROMPT_CHOICE   DB 0Dh, 0Ah, '[1] Add Stock  [2] Update Price. Choice: $'
RES_PROMPT_NEWPRICE DB 0Dh, 0Ah, 'Enter New Unit Price (10-5000): $'
RES_MSG_STOCK_OK    DB 0Dh, 0Ah, '[OK] Stock updated. New Stock: $'
RES_MSG_UNITS       DB ' units.', 0Dh, 0Ah, '$'
RES_MSG_PRICE_OK    DB 0Dh, 0Ah, '[OK] Unit price updated.', 0Dh, 0Ah, '$'
RES_ERR_CHOICE      DB 0Dh, 0Ah, '[ERR] Invalid choice. Choose 1 or 2.', 0Dh, 0Ah, '$'

; 13. VIEW INVENTORY STRINGS (TASK 2.3)
VIEW_HDR            DB 0Dh, 0Ah
                    DB '============================================================', 0Dh, 0Ah
                    DB '              CURRENT INVENTORY & STOCK STATUS', 0Dh, 0Ah
                    DB '============================================================', 0Dh, 0Ah, '$'
VIEW_COL_HDR        DB 'CODE   ITEM NAME           PRICE    STOCK    STATUS', 0Dh, 0Ah
                    DB '------------------------------------------------------------', 0Dh, 0Ah, '$'
VIEW_LOW_MSG        DB '[LOW STOCK]$'
VIEW_OK_MSG         DB 'OK$'
VIEW_NO_ITEMS       DB 0Dh, 0Ah, '[INFO] No products in inventory.', 0Dh, 0Ah, '$'
VIEW_FOOTER         DB 0Dh, 0Ah
                    DB '============================================================', 0Dh, 0Ah, '$'

; CODE SEGMENT
.CODE

; MAIN
; Purpose:   Initializes DS and ES to @DATA, displays the main menu loop, and
;            dispatches options '1'..'6' (modules) or '0' (clean DOS exit).
; Inputs:    None (DOS entry point; reads single menu key via INT 21h/AH=01h).
; Outputs:   Exits cleanly to DOS via INT 21h / AX=4C00h.
; Clobbered: AX, DX, DS, ES, FLAGS (top-level entry point).
; Preserved: N/A (terminates process on exit).
MAIN PROC
    MOV AX, @DATA
    MOV DS, AX
    MOV ES, AX                  ; Keep ES = DS for any future string ops

MAIN_LOOP:
    ; Display application banner and menu options
    LEA DX, MSG_APP_BANNER
    CALL PRINT_STR

    LEA DX, MSG_MAIN_MENU
    CALL PRINT_STR

    ; Read single menu key (echoed to console)
    MOV AH, 01h
    INT 21h                     ; AL = ASCII character typed
    CALL PRINT_CRLF

    ; Dispatch menu selection ('0'..'6')
    CMP AL, '1'
    JE  OPT_ADD_ITEM

    CMP AL, '2'
    JE  OPT_VIEW_INV

    CMP AL, '3'
    JE  OPT_SEARCH_ITEM

    CMP AL, '4'
    JE  OPT_RESTOCK

    CMP AL, '5'
    JE  OPT_SALE

    CMP AL, '6'
    JE  OPT_REPORT

    CMP AL, '0'
    JE  OPT_EXIT

    ; Invalid key pressed
    LEA DX, ERR_INVALID_CHOICE
    CALL PRINT_STR
    CALL WAIT_KEY
    JMP MAIN_LOOP

OPT_ADD_ITEM:
    CALL MOD_ADD_ITEM
    CALL WAIT_KEY
    JMP MAIN_LOOP

OPT_VIEW_INV:
    CALL MOD_VIEW_INVENTORY
    CALL WAIT_KEY
    JMP MAIN_LOOP

OPT_SEARCH_ITEM:
    CALL MOD_SEARCH_ITEM
    CALL WAIT_KEY
    JMP MAIN_LOOP

OPT_RESTOCK:
    CALL MOD_RESTOCK_ITEM
    CALL WAIT_KEY
    JMP MAIN_LOOP

OPT_SALE:
    CALL MOD_PROCESS_SALE
    CALL WAIT_KEY
    JMP MAIN_LOOP

OPT_REPORT:
    CALL MOD_DAILY_REPORT
    CALL WAIT_KEY
    JMP MAIN_LOOP

OPT_EXIT:
    LEA DX, MSG_EXIT_BYE
    CALL PRINT_STR
    MOV AX, 4C00h               ; DOS Terminate Program (exit code 0)
    INT 21h
MAIN ENDP


; BASIC CONSOLE HELPERS

; PRINT_STR
; Purpose:   Prints a '$'-terminated string from DS:DX via INT 21h / AH=09h.
; Inputs:    DX = offset of '$'-terminated string in DS.
; Outputs:   String written to console.
; Clobbered: FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
PRINT_STR PROC
    PUSH AX
    MOV AH, 09h
    INT 21h
    POP AX
    RET
PRINT_STR ENDP

; PRINT_CRLF
; Purpose:   Prints carriage return + line feed (0Dh, 0Ah) to console.
; Inputs:    None.
; Outputs:   Newline written to console.
; Clobbered: FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
PRINT_CRLF PROC
    PUSH AX
    PUSH DX
    LEA DX, CRLF
    MOV AH, 09h
    INT 21h
    POP DX
    POP AX
    RET
PRINT_CRLF ENDP

; WAIT_KEY
; Purpose:   Prompts "Press any key to continue...", waits for one un-echoed
;            keypress (INT 21h / AH=08h), and prints a trailing newline.
; Inputs:    None.
; Outputs:   Prompt and newline written to console.
; Clobbered: FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
WAIT_KEY PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_PRESS_KEY
    MOV AH, 09h
    INT 21h
    MOV AH, 08h                 ; Read character without echo
    INT 21h
    CALL PRINT_CRLF
    POP DX
    POP AX
    RET
WAIT_KEY ENDP


; SHARED UTILITY SUBROUTINES
; Follow the exact input/output contracts in CALLING_CONVENTIONS.md.

; READ_NUM (Task 1.3: Multi-Digit Unsigned Input)
; Purpose:   Reads an unsigned decimal integer (0..65535) from the console
;            one character at a time via DOS INT 21h / AH=01h, terminating
;            on Enter (ASCII_CR = 0Dh).
; Inputs:    None (reads echoed characters directly from keyboard).
; Outputs:   Success -> AX = parsed unsigned 16-bit integer, CF = 0.
;            Failure -> AX = 0, CF = 1 (empty input, non-digit char, or >65535).
; Modified:  AX, FLAGS (CF signals error/success).
; Preserved: BX, CX, DX, SI, DI.
; Error Behavior:
;            - Accepts ONLY '0'..'9' (ASCII_ZERO..ASCII_NINE).
;            - On invalid char or 16-bit overflow, sets error flag (CH=1) and
;              drains remaining keystrokes until ASCII_CR so no leftover chars
;              corrupt the next prompt, then returns AX = 0 with CF = 1.
;            - Does not emit a trailing LF; caller prints CRLF or a
;              CRLF-prefixed message (such as ERR_INVALID_NUM).
READ_NUM PROC
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    XOR BX, BX                  ; BX = running 16-bit accumulator (safe from MUL)
    XOR CX, CX                  ; CL = has_digit flag (0/1), CH = error flag (0/1)
    MOV SI, DEC_BASE            ; SI = 10 (base-10 radix multiplier)

RN_READ_LOOP:
    MOV AH, DOS_READ_CHAR_ECHO  ; Read one echoed char into AL (INT 21h / AH=01h)
    INT 21h

    CMP AL, ASCII_CR            ; Enter pressed (0Dh)?
    JE  RN_END_INPUT            ; Yes -> finalize result

    CMP CH, 0                   ; Already failed on an earlier char?
    JNE RN_READ_LOOP            ; Yes -> keep draining input until Enter

    ; Reject any character outside '0'..'9' using unsigned comparisons
    CMP AL, ASCII_ZERO
    JB  RN_MARK_ERR             ; AL < '0' (30h) -> invalid character
    CMP AL, ASCII_NINE
    JA  RN_MARK_ERR             ; AL > '9' (39h) -> invalid character

    ; Convert ASCII digit ('0'..'9') to numeric value (0..9) in DI
    ; DI is untouched by MUL SI (which clobbers AX and DX)
    SUB AL, ASCII_ZERO
    XOR AH, AH
    MOV DI, AX                  ; DI = digit (0..9)
    MOV CL, 1                   ; Record that at least one digit was typed

    ; Step 1: AX = accumulator * 10 (16-bit unsigned MUL clobbers AX and DX)
    MOV AX, BX                  ; Load running total from safe register BX
    MUL SI                      ; DX:AX = AX * 10; sets CF=1 if DX != 0
    JC  RN_MARK_ERR             ; Overflow check #1: product > 65535 (CF=1)
    CMP DX, 0                   ; Overflow check #2: explicit high-word check
    JNE RN_MARK_ERR             ; Product spilled into DX (> 65535)

    ; Step 2: AX = (accumulator * 10) + digit
    ADD AX, DI                  ; Add current digit (0..9)
    JC  RN_MARK_ERR             ; Overflow check #3: sum > 65535 (e.g., 65530+6)

    MOV BX, AX                  ; Store safe updated total back in BX
    JMP RN_READ_LOOP

RN_MARK_ERR:
    MOV CH, 1                   ; Latch error; continue reading until ASCII_CR
    JMP RN_READ_LOOP

RN_END_INPUT:
    CMP CH, 0                   ; Any invalid character or overflow detected?
    JNE RN_FAIL
    CMP CL, 0                   ; Empty input (Enter pressed with zero digits)?
    JE  RN_FAIL

    ; Valid number: return BX in AX with CF = 0
    MOV AX, BX
    CLC                         ; CF = 0 (success); POP/RET preserve CF
    JMP RN_DONE

RN_FAIL:
    XOR AX, AX                  ; AX = 0 on failure
    STC                         ; CF = 1 (error); POP/RET preserve CF

RN_DONE:
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    RET
READ_NUM ENDP

; PRINT_NUM (Task 1.3: Multi-Digit Unsigned Output)
; Purpose:   Prints a 16-bit unsigned integer (0..65535) in decimal without
;            leading zeros using DOS INT 21h / AH=02h.
; Inputs:    AX = unsigned 16-bit integer to print (0..65535).
; Outputs:   Decimal ASCII characters written to console (AX=0 prints '0').
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; Notes:     Uses repeated DIV by DEC_BASE (10), pushing remainders onto the
;            stack and popping CX digits in reverse order. Stack is strictly
;            balanced on all exit paths.
PRINT_NUM PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX

    MOV BX, DEC_BASE            ; BX = 10 (divisor)
    XOR CX, CX                  ; CX = pushed digit counter (0)

    ; Special case: AX == 0 must explicitly print '0'
    CMP AX, 0
    JNE PN_DIV_LOOP
    MOV DL, ASCII_ZERO          ; DL = '0' (30h)
    MOV AH, DOS_WRITE_CHAR      ; INT 21h / AH=02h prints DL
    INT 21h
    JMP PN_DONE

PN_DIV_LOOP:
    ; CRITICAL: Clear DX before EVERY 16-bit DIV instruction!
    ; 8086 16-bit DIV divides the 32-bit dividend DX:AX by BX.
    ; A stale non-zero DX from the previous remainder inflates DX:AX and
    ; triggers INT 00h (Divide Overflow) when quotient exceeds 65535.
    XOR DX, DX
    DIV BX                      ; AX = quotient (DX:AX / 10), DX = remainder (0..9)
    PUSH DX                     ; Push remainder (0..9) onto stack
    INC CX                      ; Track exact count of pushed digits (1..5)
    CMP AX, 0                   ; Any higher-order digits remaining?
    JNE PN_DIV_LOOP

PN_PRINT_LOOP:
    POP DX                      ; Pop digits in MSB-first (reverse) order
    ADD DL, ASCII_ZERO          ; Convert 0..9 -> ASCII '0'..'9' (30h..39h)
    MOV AH, DOS_WRITE_CHAR      ; INT 21h / AH=02h prints DL
    INT 21h
    LOOP PN_PRINT_LOOP          ; Decrement CX; repeat until CX == 0

PN_DONE:
    POP DX
    POP CX
    POP BX
    POP AX
    RET
PRINT_NUM ENDP

; PRINT_NUM_COL
; Purpose:   Prints unsigned 16-bit AX left-aligned in a fixed-width column
;            of CX characters by appending trailing spaces.
; Inputs:    AX = unsigned 16-bit integer (0..65535), CX = column width.
; Outputs:   Decimal digits + padding spaces written to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
PRINT_NUM_COL PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX

    CALL PRINT_NUM              ; Print decimal digits of AX

    ; Determine decimal digit count (1..5) using unsigned thresholds
    MOV BX, 1
    CMP AX, 10
    JB  PNC_PAD_CALC
    INC BX
    CMP AX, 100
    JB  PNC_PAD_CALC
    INC BX
    CMP AX, 1000
    JB  PNC_PAD_CALC
    INC BX
    CMP AX, 10000
    JB  PNC_PAD_CALC
    INC BX

PNC_PAD_CALC:
    CMP CX, BX                  ; Guarantee at least 1 space separator
    JA  PNC_DO_PAD
    MOV CX, 1
    JMP PNC_SPACE_LOOP
PNC_DO_PAD:
    SUB CX, BX                  ; CX = trailing spaces needed to fill column

PNC_SPACE_LOOP:
    MOV DL, ASCII_SPACE
    MOV AH, DOS_WRITE_CHAR
    INT 21h
    LOOP PNC_SPACE_LOOP

    POP DX
    POP CX
    POP BX
    POP AX
    RET
PRINT_NUM_COL ENDP

; READ_STR (Task 1.4: Bounded String Input)
; Input:     DI = destination 20-byte slot in ITEM_NAMES
;            CX = max characters (MAX_NAME_LEN = 19)
; Output:    AX = characters stored (0..19); slot is filled with '$' so the
;            name is always '$'-terminated inside its 20-byte stride.
; Preserves: BX, CX, DX, SI, DI
; Notes:     Uses INT 21h / AH=08h (no echo) so only ACCEPTED characters are
;            echoed. Extra characters past the limit are ignored (no overflow),
;            Backspace is supported, and '$' is rejected because it would end
;            the string early for AH=09h.
READ_STR PROC
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    MOV SI, CX                  ; SI = max allowed characters
    CMP SI, MAX_NAME_LEN        ; Clamp so '$' always fits inside the 20-byte slot
    JBE RS_LIMIT_OK
    MOV SI, MAX_NAME_LEN
RS_LIMIT_OK:

    XOR BX, BX                  ; BX = fill index, then character count
RS_FILL:
    MOV BYTE PTR [BX+DI], ASCII_DOLLAR   ; Pre-fill the whole slot with '$'
    INC BX
    CMP BX, NAME_STRIDE
    JB  RS_FILL

    XOR BX, BX                  ; BX = number of characters typed so far

RS_READ_LOOP:
    MOV AH, 08h                 ; Read one char, no echo -> AL
    INT 21h

    CMP AL, 0                   ; Extended key (arrows/Fn)? Discard 2nd byte
    JNE RS_CHECK_CR
    MOV AH, 08h
    INT 21h
    JMP RS_READ_LOOP

RS_CHECK_CR:
    CMP AL, ASCII_CR            ; Enter ends input
    JE  RS_END

    CMP AL, 08h                 ; Backspace?
    JE  RS_BACKSPACE

    CMP AL, ASCII_SPACE         ; Ignore control chars (< 20h)
    JB  RS_READ_LOOP
    CMP AL, 7Eh                 ; Ignore anything above '~'
    JA  RS_READ_LOOP
    CMP AL, ASCII_DOLLAR        ; '$' would terminate AH=09h printing early
    JE  RS_READ_LOOP

    CMP BX, SI                  ; Buffer full? ignore extra characters
    JAE RS_READ_LOOP

    MOV [BX+DI], AL             ; Store accepted character
    INC BX
    MOV DL, AL                  ; Echo it
    MOV AH, DOS_WRITE_CHAR
    INT 21h
    JMP RS_READ_LOOP

RS_BACKSPACE:
    CMP BX, 0                   ; Nothing to erase
    JE  RS_READ_LOOP
    DEC BX
    MOV BYTE PTR [BX+DI], ASCII_DOLLAR
    MOV AH, DOS_WRITE_CHAR      ; Erase on screen: BS, space, BS
    MOV DL, 08h
    INT 21h
    MOV DL, ASCII_SPACE
    INT 21h
    MOV DL, 08h
    INT 21h
    JMP RS_READ_LOOP

RS_END:
    MOV AX, BX                  ; Return character count

    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    RET
READ_STR ENDP

; FIND_ITEM (Task 1.4)
; Input:     AX = product code to search (100..9999)
; Output:    SI = matching index (0..9) and CF = 0 if found
;            SI = ITEM_NOT_FOUND (0FFFFh) and CF = 1 if not found
; Preserves: AX, BX, CX, DX, DI
; Offset:    BX = i * 2 (ITEM_CODES is a DW array); SI = BX / 2 when found.
FIND_ITEM PROC
    PUSH BX
    PUSH CX

    XOR CX, CX
    MOV CL, ITEM_COUNT          ; CX = number of registered products
    CMP CX, 0                   ; Never enter LOOP with CX = 0
    JE  FI_NOT_FOUND

    XOR BX, BX                  ; BX = byte offset (i * 2)
FI_LOOP:
    CMP AX, ITEM_CODES[BX]
    JE  FI_FOUND
    ADD BX, 2
    LOOP FI_LOOP

FI_NOT_FOUND:
    MOV SI, ITEM_NOT_FOUND
    STC
    JMP FI_DONE

FI_FOUND:
    MOV SI, BX
    SHR SI, 1                   ; SI = BX / 2 = logical index i
    CLC

FI_DONE:
    POP CX
    POP BX                      ; POP/RET do not change CF
    RET
FIND_ITEM ENDP


; FEATURE MODULES (MENU OPTIONS 1 - 6)

; [1] MOD_ADD_ITEM
; Purpose:   Menu dispatch wrapper delegating to ADD_PRODUCT.
; Inputs:    None.
; Outputs:   Same as ADD_PRODUCT.
; Clobbered: TMP_CODE, TMP_PRICE, TMP_VAL, inventory arrays, FLAGS.
; Preserved: AX, BX, CX, DX, SI, DI.
MOD_ADD_ITEM PROC
    CALL ADD_PRODUCT
    RET
MOD_ADD_ITEM ENDP

; ADD_PRODUCT (Task 2.1)
; Checks, in order: ITEM_COUNT < MAX_ITEMS, code 100-9999, code unique,
; name not empty (max 19 chars), price MIN_PRICE..MAX_PRICE, stock 1-100.
; Nothing is written to the arrays until every check passes.
; The new product goes into slot i = ITEM_COUNT.
; Name slot: DI = OFFSET ITEM_NAMES + (i * NAME_STRIDE)
; Word arrays: BX = i * 2 | Byte array: SI = i
ADD_PRODUCT PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    MOV AL, ITEM_COUNT
    CMP AL, MAX_ITEMS
    JB  ADD_HAS_ROOM
    LEA DX, ERR_INV_FULL
    JMP ADD_PRINT_MSG

ADD_HAS_ROOM:
    ; Code: numeric, range, unique
    LEA DX, PROMPT_CODE
    CALL PRINT_STR
    CALL READ_NUM
    JNC ADD_CODE_NUM_OK
    JMP ADD_BAD_NUM
ADD_CODE_NUM_OK:
    CMP AX, MIN_CODE
    JAE ADD_CODE_MIN_OK
    JMP ADD_BAD_CODE
ADD_CODE_MIN_OK:
    CMP AX, MAX_CODE
    JBE ADD_CODE_RANGE_OK
    JMP ADD_BAD_CODE
ADD_CODE_RANGE_OK:
    MOV TMP_CODE, AX
    CALL FIND_ITEM              ; CF = 1 means not found (code is unique)
    JC  ADD_CODE_UNIQUE
    JMP ADD_DUP_CODE
ADD_CODE_UNIQUE:

    ; Name: DI = ITEM_NAMES + ITEM_COUNT * NAME_STRIDE
    XOR AX, AX
    MOV AL, ITEM_COUNT
    MOV CX, NAME_STRIDE
    MUL CX                      ; DX:AX = i * 20 (DX = 0)
    LEA DI, ITEM_NAMES
    ADD DI, AX

    LEA DX, PROMPT_NAME
    CALL PRINT_STR
    MOV CX, MAX_NAME_LEN
    CALL READ_STR               ; AX = characters typed
    CMP AX, 0
    JNE ADD_NAME_OK
    JMP ADD_EMPTY_NAME
ADD_NAME_OK:

    ; Price
    LEA DX, PROMPT_PRICE
    CALL PRINT_STR
    CALL READ_NUM
    JNC ADD_PRICE_NUM_OK
    JMP ADD_BAD_NUM
ADD_PRICE_NUM_OK:
    CMP AX, MIN_PRICE
    JAE ADD_PRICE_MIN_OK
    JMP ADD_BAD_PRICE
ADD_PRICE_MIN_OK:
    CMP AX, MAX_PRICE
    JBE ADD_PRICE_RANGE_OK
    JMP ADD_BAD_PRICE
ADD_PRICE_RANGE_OK:
    MOV TMP_PRICE, AX

    ; Initial stock
    LEA DX, PROMPT_INIT_STOCK
    CALL PRINT_STR
    CALL READ_NUM
    JNC ADD_STOCK_NUM_OK
    JMP ADD_BAD_NUM
ADD_STOCK_NUM_OK:
    CMP AX, MIN_INIT_STOCK
    JAE ADD_STOCK_MIN_OK
    JMP ADD_BAD_STOCK
ADD_STOCK_MIN_OK:
    CMP AX, MAX_INIT_STOCK
    JBE ADD_STOCK_RANGE_OK
    JMP ADD_BAD_STOCK
ADD_STOCK_RANGE_OK:
    MOV TMP_VAL, AX

    ; Commit
    XOR BX, BX
    MOV BL, ITEM_COUNT
    MOV SI, BX                  ; SI = i
    MOV AX, TMP_VAL
    MOV ITEM_STOCK[SI], AL

    SHL BX, 1                   ; BX = i * 2
    MOV AX, TMP_CODE
    MOV ITEM_CODES[BX], AX
    MOV AX, TMP_PRICE
    MOV ITEM_PRICE[BX], AX
    MOV ITEM_SOLD[BX], 0
    INC ITEM_COUNT

    LEA DX, MSG_ADD_OK
    JMP ADD_PRINT_MSG

ADD_BAD_NUM:
    LEA DX, ERR_INVALID_NUM
    JMP ADD_PRINT_MSG
ADD_BAD_CODE:
    LEA DX, ERR_CODE_RANGE
    JMP ADD_PRINT_MSG
ADD_DUP_CODE:
    LEA DX, ERR_DUPLICATE_CODE
    JMP ADD_PRINT_MSG
ADD_EMPTY_NAME:
    LEA DX, ERR_EMPTY_NAME
    JMP ADD_PRINT_MSG
ADD_BAD_PRICE:
    LEA DX, ERR_PRICE_RANGE
    JMP ADD_PRINT_MSG
ADD_BAD_STOCK:
    LEA DX, ERR_STOCK_RANGE

ADD_PRINT_MSG:
    CALL PRINT_STR

ADD_DONE:
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
ADD_PRODUCT ENDP

; [2] MOD_VIEW_INVENTORY
; Purpose:   Menu dispatch wrapper delegating to VIEW_INVENTORY.
; Inputs:    None.
; Outputs:   Same as VIEW_INVENTORY.
; Clobbered: FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
MOD_VIEW_INVENTORY PROC
    CALL VIEW_INVENTORY
    RET
MOD_VIEW_INVENTORY ENDP

; FEATURE 4: VIEW INVENTORY & LOW-STOCK ALERTS (Task 2.3)
; Displays Product Code, Name (20-col padded), Unit Price, Remaining Stock,
; and [LOW STOCK] when stock <= LOW_STOCK_THRESHOLD (5).
; Register usage:
;   SI = Product index (0..9)
;   BX = Word-array byte offset (index * 2)
;   DI = Product name address (ITEM_NAMES + index * 20)
;   AX = Numeric values for printing
; Preserves: AX, BX, CX, DX, SI, DI
VIEW_INVENTORY PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    ; Display inventory heading
    LEA DX, VIEW_HDR
    CALL PRINT_STR

    ; Check if inventory is empty
    CMP ITEM_COUNT, 0
    JNE VIEW_START

    LEA DX, VIEW_NO_ITEMS
    CALL PRINT_STR
    JMP VIEW_FINISH

VIEW_START:
    LEA DX, VIEW_COL_HDR
    CALL PRINT_STR

    XOR SI, SI                  ; SI = product index

VIEW_LOOP:
    ; Stop when SI reaches ITEM_COUNT
    MOV AX, SI
    CMP AL, ITEM_COUNT
    JB  VIEW_PROCESS
    JMP VIEW_FINISH

VIEW_PROCESS:
    ; BX = SI * 2 (word-array offset)
    MOV BX, SI
    SHL BX, 1

    ; Display Product Code (7-char column)
    MOV AX, ITEM_CODES[BX]
    MOV CX, 7
    CALL PRINT_NUM_COL

    ; Display Product Name: DI = ITEM_NAMES + (SI * 20), padded to 20 columns
    MOV AX, SI
    MOV CX, NAME_STRIDE
    MUL CX

    LEA DI, ITEM_NAMES
    ADD DI, AX
    CALL RPT_PRINT_NAME_COL

    ; Display Unit Price (9-char column)
    MOV AX, ITEM_PRICE[BX]
    MOV CX, 9
    CALL PRINT_NUM_COL

    ; Display Remaining Stock (9-char column)
    XOR AX, AX
    MOV AL, ITEM_STOCK[SI]
    MOV CX, 9
    CALL PRINT_NUM_COL

    ; Low-stock check: Stock <= LOW_STOCK_THRESHOLD (unsigned)
    XOR AX, AX
    MOV AL, ITEM_STOCK[SI]

    CMP AL, LOW_STOCK_THRESHOLD
    JA  VIEW_NORMAL_STOCK

    ; Display LOW STOCK warning
    LEA DX, VIEW_LOW_MSG
    CALL PRINT_STR
    JMP VIEW_NEXT_ROW

VIEW_NORMAL_STOCK:
    LEA DX, VIEW_OK_MSG
    CALL PRINT_STR

VIEW_NEXT_ROW:
    CALL PRINT_CRLF

    INC SI
    JMP VIEW_LOOP

VIEW_FINISH:
    LEA DX, VIEW_FOOTER
    CALL PRINT_STR

    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
VIEW_INVENTORY ENDP

; [3] MOD_SEARCH_ITEM
; Purpose:   Menu dispatch wrapper delegating to SEARCH_ITEM.
; Inputs:    None.
; Outputs:   Same as SEARCH_ITEM.
; Clobbered: FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
MOD_SEARCH_ITEM PROC
    CALL SEARCH_ITEM
    RET
MOD_SEARCH_ITEM ENDP

; SEARCH_ITEM: Looks up a product by code and displays its code, name,
; unit price, stock (with [OUT OF STOCK] / [LOW STOCK] / [OK] tag), and sold.
; Register usage:
;   SI = Logical product index (0..9) returned by FIND_ITEM
;   BX = Word-array byte offset (SI * 2)
;   DI = Product name slot (OFFSET ITEM_NAMES + SI * NAME_STRIDE)
; Preserves: AX, BX, CX, DX, SI, DI
SEARCH_ITEM PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    CMP ITEM_COUNT, 0
    JNE SRCH_ASK_CODE
    LEA DX, ERR_INV_EMPTY
    JMP SRCH_PRINT_MSG

SRCH_ASK_CODE:
    LEA DX, PROMPT_CODE
    CALL PRINT_STR
    CALL READ_NUM
    JNC SRCH_CODE_OK
    JMP SRCH_BAD_NUM
SRCH_CODE_OK:
    CALL FIND_ITEM              ; SI = logical index (0..9), CF = 1 if not found
    JNC SRCH_FOUND
    JMP SRCH_NOT_FOUND

SRCH_FOUND:
    ; Word-array byte offset: BX = SI * 2
    MOV BX, SI
    SHL BX, 1

    LEA DX, LBL_ITEM_FOUND
    CALL PRINT_STR

    ; Product Code
    LEA DX, LBL_CODE
    CALL PRINT_STR
    MOV AX, ITEM_CODES[BX]
    CALL PRINT_NUM

    ; Product Name: DI = OFFSET ITEM_NAMES + (SI * NAME_STRIDE)
    LEA DX, LBL_NAME
    CALL PRINT_STR
    MOV AX, SI
    MOV CX, NAME_STRIDE
    MUL CX                      ; DX:AX = i * 20 (DX = 0)
    LEA DI, ITEM_NAMES
    ADD DI, AX
    MOV DX, DI
    CALL PRINT_STR

    ; Unit Price
    LEA DX, LBL_PRICE
    CALL PRINT_STR
    MOV AX, ITEM_PRICE[BX]
    CALL PRINT_NUM

    ; Stock count + status tag (unsigned comparisons)
    LEA DX, LBL_STOCK
    CALL PRINT_STR
    XOR AX, AX
    MOV AL, ITEM_STOCK[SI]
    CALL PRINT_NUM

    CMP AL, 0
    JE  SRCH_STOCK_OUT
    CMP AL, LOW_STOCK_THRESHOLD
    JBE SRCH_STOCK_LOW
    LEA DX, LBL_STOCK_OK
    JMP SRCH_PRINT_STATUS
SRCH_STOCK_OUT:
    LEA DX, LBL_OUT_OF_STOCK
    JMP SRCH_PRINT_STATUS
SRCH_STOCK_LOW:
    LEA DX, LBL_LOW_STOCK
SRCH_PRINT_STATUS:
    CALL PRINT_STR

    ; Units Sold
    LEA DX, LBL_SOLD
    CALL PRINT_STR
    MOV AX, ITEM_SOLD[BX]
    CALL PRINT_NUM
    CALL PRINT_CRLF
    JMP SRCH_DONE

SRCH_BAD_NUM:
    LEA DX, ERR_INVALID_NUM
    JMP SRCH_PRINT_MSG
SRCH_NOT_FOUND:
    LEA DX, ERR_NOT_FOUND

SRCH_PRINT_MSG:
    CALL PRINT_STR

SRCH_DONE:
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
SEARCH_ITEM ENDP

; [4] MOD_RESTOCK_ITEM
; Purpose:   Menu dispatch wrapper delegating to RESTOCK_ITEM.
; Inputs:    None.
; Outputs:   Same as RESTOCK_ITEM.
; Clobbered: TMP_INDEX, ITEM_STOCK, ITEM_PRICE, FLAGS.
; Preserved: AX, BX, CX, DX, SI, DI.
MOD_RESTOCK_ITEM PROC
    CALL RESTOCK_ITEM
    RET
MOD_RESTOCK_ITEM ENDP

; RESTOCK_ITEM (Task 2.2: Feature 2 - Restock & Update Price)
; Purpose:   Locates a product by code, displays current stock & price, and
;            allows [1] adding stock (8-bit cap <= MAX_STOCK_CAP = 255) or
;            [2] updating unit price (MIN_PRICE..MAX_PRICE = 10..5000).
; Inputs:    Interactive code, action choice, and quantity/price.
; Outputs:   Updates ITEM_STOCK[SI] or ITEM_PRICE[SI*2] and prints status.
; Clobbered: TMP_INDEX, ITEM_STOCK, ITEM_PRICE, FLAGS.
; Preserved: AX, BX, CX, DX, SI, DI.
; Offsets:   ITEM_STOCK[SI] (i*1), ITEM_PRICE[BX] (BX=i*2),
;            ITEM_NAMES + (SI * NAME_STRIDE) (i*20, '$'-terminated).
RESTOCK_ITEM PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    CMP ITEM_COUNT, 0
    JNE RES_ASK_CODE
    LEA DX, ERR_INV_EMPTY
    JMP RES_PRINT_MSG

RES_ASK_CODE:
    LEA DX, PROMPT_CODE
    CALL PRINT_STR
    CALL READ_NUM
    JNC RES_CODE_READ_OK
    JMP RES_BAD_NUM
RES_CODE_READ_OK:
    CALL FIND_ITEM              ; SI = index, CF = 1 if not found
    JNC RES_FOUND
    JMP RES_NOT_FOUND
RES_FOUND:
    MOV TMP_INDEX, SI

    ; Show: Item: <name> | Current Stock: n | Price: p
    LEA DX, RES_LBL_ITEM
    CALL PRINT_STR
    MOV AX, SI
    MOV CX, NAME_STRIDE
    MUL CX                      ; AX = i * 20
    LEA DI, ITEM_NAMES
    ADD DI, AX
    MOV DX, DI
    CALL PRINT_STR              ; Stops at '$' inside the slot

    LEA DX, RES_LBL_STOCK
    CALL PRINT_STR
    XOR AX, AX
    MOV AL, ITEM_STOCK[SI]
    CALL PRINT_NUM

    LEA DX, RES_LBL_PRICE
    CALL PRINT_STR
    MOV BX, SI
    SHL BX, 1
    MOV AX, ITEM_PRICE[BX]
    CALL PRINT_NUM

    ; Choose action
    LEA DX, RES_PROMPT_CHOICE
    CALL PRINT_STR
    MOV AH, DOS_READ_CHAR_ECHO
    INT 21h                     ; AL = key

    CMP AL, '1'
    JNE RES_CHECK_PRICE
    JMP RES_DO_STOCK
RES_CHECK_PRICE:
    CMP AL, '2'
    JNE RES_BAD_CHOICE
    JMP RES_DO_PRICE
RES_BAD_CHOICE:
    LEA DX, RES_ERR_CHOICE
    JMP RES_PRINT_MSG

    ; Option 1: add stock
RES_DO_STOCK:
    LEA DX, PROMPT_ADD_STOCK
    CALL PRINT_STR
    CALL READ_NUM
    JNC RES_QTY_READ_OK
    JMP RES_BAD_NUM
RES_QTY_READ_OK:
    CMP AX, 0
    JNE RES_QTY_NONZERO
    JMP RES_QTY_ZERO
RES_QTY_NONZERO:
    MOV SI, TMP_INDEX
    XOR BX, BX
    MOV BL, ITEM_STOCK[SI]      ; BX = current stock
    ADD BX, AX                  ; 16-bit sum
    JC  RES_OVER_CAP
    CMP BX, MAX_STOCK_CAP
    JA  RES_OVER_CAP            ; New total > 255
    MOV ITEM_STOCK[SI], BL

    LEA DX, RES_MSG_STOCK_OK
    CALL PRINT_STR
    MOV AX, BX
    CALL PRINT_NUM
    LEA DX, RES_MSG_UNITS
    JMP RES_PRINT_MSG

RES_OVER_CAP:
    LEA DX, ERR_STOCK_CAP
    JMP RES_PRINT_MSG

    ; Option 2: update price
RES_DO_PRICE:
    LEA DX, RES_PROMPT_NEWPRICE
    CALL PRINT_STR
    CALL READ_NUM
    JNC RES_PRICE_READ_OK
    JMP RES_BAD_NUM
RES_PRICE_READ_OK:
    CMP AX, MIN_PRICE
    JAE RES_PRICE_MIN_OK
    JMP RES_BAD_PRICE
RES_PRICE_MIN_OK:
    CMP AX, MAX_PRICE
    JBE RES_PRICE_RANGE_OK
    JMP RES_BAD_PRICE
RES_PRICE_RANGE_OK:
    MOV BX, TMP_INDEX
    SHL BX, 1
    MOV ITEM_PRICE[BX], AX
    LEA DX, RES_MSG_PRICE_OK
    JMP RES_PRINT_MSG

RES_BAD_PRICE:
    LEA DX, ERR_PRICE_RANGE
    JMP RES_PRINT_MSG
RES_QTY_ZERO:
    LEA DX, ERR_QTY_ZERO
    JMP RES_PRINT_MSG
RES_NOT_FOUND:
    LEA DX, ERR_NOT_FOUND
    JMP RES_PRINT_MSG
RES_BAD_NUM:
    LEA DX, ERR_INVALID_NUM

RES_PRINT_MSG:
    CALL PRINT_STR

RES_DONE:
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
RESTOCK_ITEM ENDP

; [5] MOD_PROCESS_SALE
; Purpose:   Menu dispatch wrapper delegating to POS_SALE.
; Inputs:    None.
; Outputs:   Same as POS_SALE.
; Clobbered: SALE_* state, ITEM_STOCK, ITEM_SOLD, TOTAL_REVENUE, FLAGS.
; Preserved: AX, BX, CX, DX, SI, DI.
MOD_PROCESS_SALE PROC
    CALL POS_SALE
    RET
MOD_PROCESS_SALE ENDP

; POS_SALE (Tasks 3.1 & 3.2: Multi-Item Point-of-Sale Checkout)
; Supports 1 or more line items per receipt using SALE_CART_QTY[0..9].
; Validates SKU, 1 <= Qty <= remaining stock, DX == 0 on MUL, running subtotal
; overflow, ITEM_SOLD overflow, TOTAL_REVENUE overflow, flat -100 discount
; when subtotal >= DISCOUNT_THRESHOLD (1000), and Cash >= Final Amount Due.
; Inventory and revenue remain unchanged until every check passes.
; Preserves: AX, BX, CX, DX, SI, DI
POS_SALE PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    ; 3.1: Ensure at least one product is registered
    CMP ITEM_COUNT, 0
    JNE SALE_INIT_CART
    LEA DX, ERR_INV_EMPTY
    JMP SALE_PRINT_MESSAGE

SALE_INIT_CART:
    ; Zero per-product cart quantities and receipt accumulators
    XOR BX, BX
    MOV CX, MAX_ITEMS
SALE_CLEAR_CART:
    MOV SALE_CART_QTY[BX], 0
    ADD BX, 2
    LOOP SALE_CLEAR_CART
    MOV SALE_SUBTOTAL, 0
    MOV SALE_ITEM_COUNT, 0

SALE_ITEM_LOOP:
    ; 3.1: Prompt for product code and validate via FIND_ITEM
    LEA DX, PROMPT_CODE
    CALL PRINT_STR
    CALL READ_NUM
    JNC SALE_CODE_READ_OK
    JMP SALE_ITEM_BAD_NUM
SALE_CODE_READ_OK:
    CALL FIND_ITEM
    JNC SALE_ITEM_FOUND
    JMP SALE_ITEM_NOT_FOUND
SALE_ITEM_FOUND:
    MOV SALE_INDEX, SI

    ; 3.1: Prompt for quantity and check 1 <= Qty <= remaining stock
    LEA DX, PROMPT_SALE_QTY
    CALL PRINT_STR
    CALL READ_NUM
    JNC SALE_QTY_READ_OK
    JMP SALE_ITEM_BAD_NUM
SALE_QTY_READ_OK:
    CMP AX, 0
    JNE SALE_QTY_NONZERO
    JMP SALE_ITEM_QTY_ZERO
SALE_QTY_NONZERO:
    MOV SALE_QTY, AX

    MOV SI, SALE_INDEX
    MOV BX, SI
    SHL BX, 1                       ; BX = SI * 2 (word-array offset)
    XOR AX, AX
    MOV AL, ITEM_STOCK[SI]          ; Current stock count (0..255)
    SUB AX, SALE_CART_QTY[BX]       ; Remaining stock after queued cart qty
    CMP SALE_QTY, AX
    JBE SALE_STOCK_OK
    JMP SALE_ITEM_NO_STOCK
SALE_STOCK_OK:

    ; 3.2: Line subtotal = ITEM_PRICE[BX] * SALE_QTY with DX == 0 guard
    MOV AX, ITEM_PRICE[BX]
    MOV CX, SALE_QTY
    MUL CX                          ; DX:AX = unit price * qty
    CMP DX, 0
    JE  SALE_LINE_SUB_OK
    JMP SALE_ITEM_OVERFLOW
SALE_LINE_SUB_OK:

    ; Guard running receipt subtotal against 16-bit unsigned overflow
    MOV DX, SALE_SUBTOTAL
    ADD DX, AX
    JNC SALE_RUN_SUB_OK
    JMP SALE_ITEM_OVERFLOW
SALE_RUN_SUB_OK:

    ; Guard ITEM_SOLD[BX] + queued qty + SALE_QTY against 16-bit overflow
    MOV CX, ITEM_SOLD[BX]
    ADD CX, SALE_CART_QTY[BX]
    JC  SALE_SOLD_OVF
    ADD CX, SALE_QTY
    JNC SALE_SOLD_OK
SALE_SOLD_OVF:
    JMP SALE_ITEM_OVERFLOW
SALE_SOLD_OK:

    ; Queue validated line item into cart and update running subtotal
    MOV SALE_SUBTOTAL, DX
    MOV AX, SALE_CART_QTY[BX]
    ADD AX, SALE_QTY
    MOV SALE_CART_QTY[BX], AX
    INC SALE_ITEM_COUNT

    LEA DX, SALE_MSG_ADDED
    CALL PRINT_STR
    MOV AX, SALE_SUBTOTAL
    CALL PRINT_NUM
    CALL PRINT_CRLF

SALE_ASK_MORE:
    ; Optional multi-item receipt prompt
    LEA DX, SALE_PROMPT_MORE
    CALL PRINT_STR
    MOV AH, DOS_READ_CHAR_ECHO
    INT 21h
    CALL PRINT_CRLF
    CMP AL, 'Y'
    JNE SALE_CHK_MORE_LOW
    JMP SALE_ITEM_LOOP
SALE_CHK_MORE_LOW:
    CMP AL, 'y'
    JNE SALE_CHECKOUT
    JMP SALE_ITEM_LOOP

SALE_CHECKOUT:
    ; 3.2: Apply flat discount when receipt subtotal >= DISCOUNT_THRESHOLD
    MOV AX, SALE_SUBTOTAL
    MOV SALE_DISCOUNT, 0
    CMP AX, DISCOUNT_THRESHOLD
    JB  SALE_SET_FINAL
    MOV SALE_DISCOUNT, FLAT_DISCOUNT
    SUB AX, FLAT_DISCOUNT
SALE_SET_FINAL:
    MOV SALE_FINAL_TOTAL, AX

    ; Pre-check TOTAL_REVENUE + SALE_FINAL_TOTAL before printing/committing
    MOV DX, TOTAL_REVENUE
    ADD DX, AX
    JNC SALE_REV_OK
    JMP SALE_CHECKOUT_OVF
SALE_REV_OK:

    ; Print receipt subtotal, discount, and amount due
    CALL PRINT_CRLF
    LEA DX, LBL_SUBTOTAL
    CALL PRINT_STR
    MOV AX, SALE_SUBTOTAL
    CALL PRINT_NUM

    CMP SALE_DISCOUNT, 0
    JE  SALE_PRINT_NODISC
    LEA DX, LBL_DISCOUNT
    CALL PRINT_STR
    MOV AX, SALE_DISCOUNT
    CALL PRINT_NUM
    JMP SALE_PRINT_FINAL
SALE_PRINT_NODISC:
    LEA DX, LBL_NO_DISCOUNT
    CALL PRINT_STR
SALE_PRINT_FINAL:
    LEA DX, LBL_FINAL_TOTAL
    CALL PRINT_STR
    MOV AX, SALE_FINAL_TOTAL
    CALL PRINT_NUM
    CALL PRINT_CRLF

    ; 3.2: Collect cash and verify Cash >= Amount Due
    LEA DX, SALE_PROMPT_CASH
    CALL PRINT_STR
    CALL READ_NUM
    JNC SALE_CASH_READ_OK
    JMP SALE_CASH_BAD_NUM
SALE_CASH_READ_OK:
    MOV SALE_CASH, AX
    CMP AX, SALE_FINAL_TOTAL
    JAE SALE_CASH_OK
    JMP SALE_CASH_SHORT
SALE_CASH_OK:

    ; Atomically commit all queued cart items to ITEM_STOCK and ITEM_SOLD
    XOR SI, SI
    XOR CX, CX
    MOV CL, ITEM_COUNT
SALE_COMMIT_LOOP:
    MOV BX, SI
    SHL BX, 1
    MOV AX, SALE_CART_QTY[BX]
    CMP AX, 0
    JE  SALE_COMMIT_NEXT
    SUB ITEM_STOCK[SI], AL          ; Safe: queued qty <= ITEM_STOCK[SI] <= 255
    ADD ITEM_SOLD[BX], AX
SALE_COMMIT_NEXT:
    INC SI
    LOOP SALE_COMMIT_LOOP

    ; Update grand total daily revenue
    MOV AX, TOTAL_REVENUE
    ADD AX, SALE_FINAL_TOTAL
    MOV TOTAL_REVENUE, AX

    ; Print cash tendered and change due
    LEA DX, SALE_LBL_CASH
    CALL PRINT_STR
    MOV AX, SALE_CASH
    CALL PRINT_NUM

    LEA DX, SALE_LBL_CHANGE
    CALL PRINT_STR
    MOV AX, SALE_CASH
    SUB AX, SALE_FINAL_TOTAL
    CALL PRINT_NUM
    CALL PRINT_CRLF

    LEA DX, MSG_SALE_OK
    JMP SALE_PRINT_MESSAGE

; Line-item error handlers: exit immediately if cart empty, else ask more
SALE_ITEM_BAD_NUM:
    LEA DX, ERR_INVALID_NUM
    JMP SALE_ITEM_ERR_HANDLE
SALE_ITEM_NOT_FOUND:
    LEA DX, ERR_NOT_FOUND
    JMP SALE_ITEM_ERR_HANDLE
SALE_ITEM_QTY_ZERO:
    LEA DX, ERR_QTY_ZERO
    JMP SALE_ITEM_ERR_HANDLE
SALE_ITEM_NO_STOCK:
    LEA DX, ERR_NO_STOCK
    JMP SALE_ITEM_ERR_HANDLE
SALE_ITEM_OVERFLOW:
    LEA DX, ERR_OVERFLOW
SALE_ITEM_ERR_HANDLE:
    CALL PRINT_STR
    CMP SALE_ITEM_COUNT, 0
    JE  SALE_DONE
    JMP SALE_ASK_MORE

; Checkout-stage error handlers (cancel without altering inventory/revenue)
SALE_CASH_BAD_NUM:
    LEA DX, ERR_INVALID_NUM
    JMP SALE_PRINT_MESSAGE
SALE_CHECKOUT_OVF:
    LEA DX, ERR_OVERFLOW
    JMP SALE_PRINT_MESSAGE
SALE_CASH_SHORT:
    LEA DX, SALE_ERR_CASH_SHORT

SALE_PRINT_MESSAGE:
    CALL PRINT_STR

SALE_DONE:
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
POS_SALE ENDP

; [6] MOD_DAILY_REPORT / DAILY_REPORT (Task 3.3: View Daily Sales Summary)
; Purpose:   Displays a per-product daily sales summary (code, name, unit
;            price, units sold, and gross sales = price * sold) followed by
;            registered product count, total units sold, and Grand Total
;            Daily Revenue (TOTAL_REVENUE).
; Inputs:    Reads ITEM_COUNT, ITEM_CODES, ITEM_NAMES, ITEM_PRICE, ITEM_SOLD,
;            and TOTAL_REVENUE from shared .DATA segment.
; Outputs:   Formatted daily sales summary printed to console.
; Modified:  RPT_TOTAL_UNITS, RPT_UNITS_OVF, RPT_LIMIT, FLAGS.
; Preserved: AX, BX, CX, DX, SI, DI.
; Notes:     - MOD_DAILY_REPORT delegates directly to DAILY_REPORT so both
;              menu dispatch and direct calls to DAILY_REPORT work identically.
;            - Guards 16-bit unsigned overflow on price * sold (DX != 0) and
;              on RPT_TOTAL_UNITS accumulation (JC), printing ">65535".
;            - All conditional jumps stay strictly short (< 30 bytes).
MOD_DAILY_REPORT PROC
    CALL DAILY_REPORT
    RET
MOD_DAILY_REPORT ENDP

DAILY_REPORT PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    ; Print report banner
    LEA DX, HDR_REPORT
    CALL PRINT_STR

    ; Reset summary accumulators
    MOV RPT_TOTAL_UNITS, 0
    MOV RPT_UNITS_OVF, 0

    ; Check whether any products are registered
    XOR AX, AX
    MOV AL, ITEM_COUNT
    CMP AX, 0
    JNE RPT_HAS_ITEMS
    LEA DX, ERR_INV_EMPTY
    CALL PRINT_STR
    JMP RPT_PRINT_SUMMARY

RPT_HAS_ITEMS:
    ; Clamp loop limit defensively to MAX_ITEMS (10)
    CMP AX, MAX_ITEMS
    JBE RPT_LIMIT_OK
    MOV AX, MAX_ITEMS
RPT_LIMIT_OK:
    MOV RPT_LIMIT, AX

    ; Print per-product table header
    LEA DX, RPT_HDR_COLS
    CALL PRINT_STR

    XOR SI, SI                  ; SI = logical product index i (0 .. RPT_LIMIT - 1)

RPT_ITEM_LOOP:
    CMP SI, RPT_LIMIT
    JB  RPT_PROCESS_ROW
    JMP RPT_PRINT_SUMMARY

RPT_PROCESS_ROW:
    ; Compute word-array byte offset: BX = SI * 2
    MOV BX, SI
    SHL BX, 1

    ; Defensive check: skip empty slot if ITEM_CODES[BX] == EMPTY_SLOT (0)
    MOV AX, ITEM_CODES[BX]
    CMP AX, EMPTY_SLOT
    JNE RPT_ROW_ACTIVE
    JMP RPT_NEXT_ITEM

RPT_ROW_ACTIVE:
    ; 1. Print Product Code (7-char column)
    MOV CX, 7
    CALL PRINT_NUM_COL

    ; 2. Compute name pointer DI = OFFSET ITEM_NAMES + (SI * NAME_STRIDE)
    ;    Note: MUL clobbers AX and DX; both are free here.
    MOV AX, SI
    MOV CX, NAME_STRIDE
    MUL CX                      ; DX:AX = i * 20 (max 9 * 20 = 180; DX = 0)
    LEA DI, ITEM_NAMES
    ADD DI, AX
    CALL RPT_PRINT_NAME_COL     ; Prints up to 19 chars and pads to 20 columns

    ; 3. Print Unit Price (8-char column)
    MOV AX, ITEM_PRICE[BX]
    MOV CX, 8
    CALL PRINT_NUM_COL

    ; 4. Print Units Sold (7-char column) and accumulate RPT_TOTAL_UNITS
    MOV CX, ITEM_SOLD[BX]       ; CX = units sold for product i
    MOV AX, CX
    PUSH CX
    MOV CX, 7
    CALL PRINT_NUM_COL
    POP CX

    CMP RPT_UNITS_OVF, 0
    JNE RPT_CALC_GROSS
    MOV AX, RPT_TOTAL_UNITS
    ADD AX, CX                  ; Accumulate total units sold (unsigned 16-bit)
    JNC RPT_STORE_UNITS
    MOV RPT_UNITS_OVF, 1        ; Flag overflow if total units > 65535
    JMP RPT_CALC_GROSS
RPT_STORE_UNITS:
    MOV RPT_TOTAL_UNITS, AX

RPT_CALC_GROSS:
    ; 5. Compute Gross Sales = ITEM_PRICE[BX] * ITEM_SOLD[BX]
    MOV AX, ITEM_PRICE[BX]
    MUL CX                      ; DX:AX = price * sold (clobbers AX and DX)
    CMP DX, 0                   ; DX != 0 means product sales > 65535
    JE  RPT_GROSS_OK
    LEA DX, RPT_OVERFLOW_TAG
    CALL PRINT_STR
    JMP RPT_ROW_END
RPT_GROSS_OK:
    CALL PRINT_NUM

RPT_ROW_END:
    CALL PRINT_CRLF

RPT_NEXT_ITEM:
    INC SI
    JMP RPT_ITEM_LOOP

RPT_PRINT_SUMMARY:
    ; Print divider and grand summary lines
    LEA DX, MSG_THIN_LINE
    CALL PRINT_STR

    ; Registered Products count
    LEA DX, LBL_TOTAL_ITEMS
    CALL PRINT_STR
    XOR AX, AX
    MOV AL, ITEM_COUNT
    CALL PRINT_NUM

    ; Total Units Sold across all products
    LEA DX, RPT_LBL_TOTAL_UNITS
    CALL PRINT_STR
    CMP RPT_UNITS_OVF, 0
    JE  RPT_SHOW_UNITS
    LEA DX, RPT_OVERFLOW_TAG
    CALL PRINT_STR
    JMP RPT_SHOW_REVENUE
RPT_SHOW_UNITS:
    MOV AX, RPT_TOTAL_UNITS
    CALL PRINT_NUM

RPT_SHOW_REVENUE:
    ; Grand Total Daily Revenue (TOTAL_REVENUE)
    LEA DX, LBL_TOTAL_REVENUE
    CALL PRINT_STR
    MOV AX, TOTAL_REVENUE
    CALL PRINT_NUM
    CALL PRINT_CRLF

    LEA DX, RPT_NOTE_DISCOUNT
    CALL PRINT_STR

    LEA DX, MSG_DIVIDER
    CALL PRINT_STR

RPT_DONE:
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
DAILY_REPORT ENDP

; RPT_PRINT_NAME_COL (Helper for DAILY_REPORT)
; Purpose:   Prints a product name from [DI] (stopping at '$', NUL, or
;            MAX_NAME_LEN) and pads with spaces to NAME_STRIDE (20) columns
;            so table columns align cleanly and never bleed past the record.
; Inputs:    DI = offset of 20-byte product name record in DS.
; Outputs:   Prints exactly NAME_STRIDE (20) characters to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
RPT_PRINT_NAME_COL PROC
    PUSH AX
    PUSH CX
    PUSH DX
    PUSH DI

    MOV CX, MAX_NAME_LEN        ; Read at most 19 printable characters
    XOR DX, DX                  ; DH = printed character count (0..19)

RPT_NC_LOOP:
    MOV AL, [DI]
    CMP AL, ASCII_DOLLAR        ; Stop at '$' terminator
    JE  RPT_NC_PAD
    CMP AL, 0                   ; Defensive stop at NUL byte
    JE  RPT_NC_PAD
    MOV DL, AL
    MOV AH, DOS_WRITE_CHAR
    INT 21h
    INC DI
    INC DH
    LOOP RPT_NC_LOOP

RPT_NC_PAD:
    MOV AL, NAME_STRIDE         ; Compute remaining padding = 20 - DH (1..20)
    SUB AL, DH
    XOR CX, CX
    MOV CL, AL
    CMP CX, 0
    JE  RPT_NC_DONE

RPT_NC_SPACE_LOOP:
    MOV DL, ASCII_SPACE
    MOV AH, DOS_WRITE_CHAR
    INT 21h
    LOOP RPT_NC_SPACE_LOOP

RPT_NC_DONE:
    POP DI
    POP DX
    POP CX
    POP AX
    RET
RPT_PRINT_NAME_COL ENDP

END MAIN
