; ============================================================================
; FILE:        data_defs.inc
; PROJECT:     16-Bit Sales & Inventory Management System (Inventory8086.asm)
; TARGET:      Intel 8086 / emu8086 (.MODEL SMALL, .STACK 100h, .DATA, .CODE)
; TASK:        1.1 - Shared Data Segment Layout & Constants
; ============================================================================
; HOW TO INCLUDE IN Inventory8086.asm:
;
;     .MODEL SMALL
;     .STACK 100h
;
;     .DATA
;         INCLUDE 'data_defs.inc'
;
;     .CODE
;     MAIN PROC
;         MOV AX, @DATA
;         MOV DS, AX
;         ; ... call modules ...
;         MOV AX, 4C00h
;         INT 21h
;     MAIN ENDP
;     END MAIN
;
; IMPORTANT TEAM RULES:
;   1. Do NOT redefine any label below in your own module file.
;   2. All strings printed via INT 21h / AH=09h MUST end with '$'.
;   3. Always use UNSIGNED jumps (JB, JBE, JA, JAE, JC) for codes, prices,
;      stock counts, quantities, and revenue.
;   4. See CALLING_CONVENTIONS.md for register contracts & array offset math.
; ============================================================================


; ----------------------------------------------------------------------------
; 1. SYSTEM CONSTANTS (EQU)
;    Use these symbolic names instead of magic numbers across all modules.
; ----------------------------------------------------------------------------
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

; Numeric I/O & DOS service constants
DEC_BASE            EQU 10      ; Base-10 radix for decimal MUL / DIV
ASCII_NUL           EQU 00h     ; ASCII NUL byte (defensive string stop)
ASCII_CR            EQU 0Dh     ; Carriage Return (Enter key terminates input)
ASCII_SPACE         EQU 20h     ; ASCII space character for report padding
ASCII_DOLLAR        EQU 24h     ; ASCII '$' string terminator
ASCII_ZERO          EQU 30h     ; ASCII '0' (lower bound for decimal digits)
ASCII_NINE          EQU 39h     ; ASCII '9' (upper bound for decimal digits)

DOS_READ_CHAR_ECHO  EQU 01h     ; INT 21h service: read char with echo into AL
DOS_WRITE_CHAR      EQU 02h     ; INT 21h service: write char in DL to console
DOS_READ_CHAR_NOECHO EQU 08h    ; INT 21h service: read char without echo
DOS_PRINT_STR       EQU 09h     ; INT 21h service: print '$'-terminated string
DOS_EXIT_OK         EQU 4C00h   ; INT 21h service: terminate program (code 0)

; Boolean flags and interactive menu / prompt keys
FLAG_FALSE          EQU 0       ; 8-bit boolean false
FLAG_TRUE           EQU 1       ; 8-bit boolean true

KEY_EXIT            EQU '0'     ; Main menu: Exit System
KEY_ADD_ITEM        EQU '1'     ; Main menu: Add New Product
KEY_VIEW_INV        EQU '2'     ; Main menu: View Inventory & Stock Alerts
KEY_SEARCH_ITEM     EQU '3'     ; Main menu: Search Product by Code
KEY_RESTOCK         EQU '4'     ; Main menu: Restock Product
KEY_PROCESS_SALE    EQU '5'     ; Main menu: Process Sale / Checkout
KEY_DAILY_REPORT    EQU '6'     ; Main menu: Daily Sales Summary Report
KEY_TEST_UPPER      EQU 'T'     ; Removable Task 1.3 test driver trigger
KEY_TEST_LOWER      EQU 't'     ; Removable Task 1.3 test driver trigger
KEY_YES_UPPER       EQU 'Y'     ; Confirmation key (uppercase)
KEY_YES_LOWER       EQU 'y'     ; Confirmation key (lowercase)


; ----------------------------------------------------------------------------
; 2. CORE PARALLEL INVENTORY ARRAYS & SYSTEM STATE
;    All 5 parallel arrays share the same logical index i (0 <= i < MAX_ITEMS).
;    Memory Offset Reference for index i in SI (0..9):
;      - Byte array (ITEM_STOCK):              offset = i * 1  -> ITEM_STOCK[SI]
;      - Word array (ITEM_CODES/PRICE/SOLD):   offset = i * 2  -> BX=SI; SHL BX,1
;      - Name array (ITEM_NAMES):              offset = i * 20 -> AX=SI; MUL 20
; ----------------------------------------------------------------------------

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


; ----------------------------------------------------------------------------
; 3. KEYBOARD INPUT BUFFERS (DOS INT 21h / AH=0Ah FORMAT)
;    Format: Byte 0 = max buffer size (includes trailing 0Dh Enter key)
;            Byte 1 = actual characters typed (written by DOS)
;            Byte 2+ = typed characters terminated by 0Dh
; ----------------------------------------------------------------------------

; For READ_STR: accepts up to 19 chars + Enter (20 bytes capacity).
INPUT_STR_BUF       DB 20, 0, 20 DUP(0)

; For READ_NUM: accepts up to 5 digits (0..65535) + Enter (6 bytes capacity).
INPUT_NUM_BUF       DB 6, 0, 6 DUP(0)

; Scratch ASCII output buffer if a helper formats digits before printing.
NUM_STR_BUF         DB 6 DUP('$')


; ----------------------------------------------------------------------------
; 4. TEMPORARY SCRATCH VARIABLES
;    WARNING: Scratch variables are SHARED and VOLATILE.
;    Do NOT expect their values to survive across calls to another module.
;    Always initialize before use inside your own procedure.
; ----------------------------------------------------------------------------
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

; State reserved for the sale procedure and kept across calls to other procedures.
SALE_INDEX          DW 0        ; Product index returned by the product-search helper
SALE_QTY            DW 0        ; Requested quantity
SALE_SUBTOTAL       DW 0        ; Unit price multiplied by quantity
SALE_DISCOUNT       DW 0        ; Applied discount (0 or FLAT_DISCOUNT)
SALE_FINAL_TOTAL    DW 0        ; Amount due after discount
SALE_CASH           DW 0        ; Cash tendered by the customer

; State reserved for DAILY_REPORT (Task 3.3)
RPT_TOTAL_UNITS     DW 0        ; Sum of ITEM_SOLD across all registered products
RPT_UNITS_OVF       DB 0        ; 1 if RPT_TOTAL_UNITS exceeded 65535
RPT_LIMIT           DW 0        ; Loop bound (ITEM_COUNT zero-extended to 16 bits)


; ----------------------------------------------------------------------------
; 5. FORMATTING & REUSABLE UI STRINGS (ALL '$'-TERMINATED FOR AH=09h)
; ----------------------------------------------------------------------------
CRLF                DB 0Dh, 0Ah, '$'
MSG_DIVIDER         DB 0Dh, 0Ah, '========================================================', 0Dh, 0Ah, '$'
MSG_THIN_LINE       DB 0Dh, 0Ah, '--------------------------------------------------------', 0Dh, 0Ah, '$'
MSG_TAB_SPACE       DB '   $'
MSG_COLON_SP        DB ': $'
MSG_PRESS_KEY       DB 0Dh, 0Ah, 'Press any key to continue...$'
MSG_STUB_NOTICE     DB 0Dh, 0Ah, '[TODO] This module is not implemented yet.', 0Dh, 0Ah, '$'


; ----------------------------------------------------------------------------
; 6. MAIN MENU STRINGS
; ----------------------------------------------------------------------------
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


; ----------------------------------------------------------------------------
; 7. MODULE PROMPT STRINGS
; ----------------------------------------------------------------------------
PROMPT_CODE         DB 0Dh, 0Ah, 'Enter Product Code (100-9999): $'
PROMPT_NAME         DB 0Dh, 0Ah, 'Enter Product Name (max 19 chars): $'
PROMPT_PRICE        DB 0Dh, 0Ah, 'Enter Unit Price (10-5000): $'
PROMPT_INIT_STOCK   DB 0Dh, 0Ah, 'Enter Initial Stock (1-100): $'
PROMPT_ADD_STOCK    DB 0Dh, 0Ah, 'Enter Quantity to Add (Restock): $'
PROMPT_SALE_QTY     DB 0Dh, 0Ah, 'Enter Quantity to Purchase: $'


; ----------------------------------------------------------------------------
; 8. TABLE HEADERS, STATUS & REPORT LABELS
; ----------------------------------------------------------------------------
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


; ----------------------------------------------------------------------------
; 9. SUCCESS & VALIDATION / ERROR MESSAGES
; ----------------------------------------------------------------------------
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

; ----------------------------------------------------------------------------
; 10. POINT-OF-SALE CHECKOUT STRINGS (TASKS 3.1 & 3.2)
; ----------------------------------------------------------------------------
SALE_PROMPT_CASH    DB 0Dh, 0Ah, 'Enter Cash Tendered: $'
SALE_LBL_CASH       DB 0Dh, 0Ah, '  Cash           : $'
SALE_LBL_CHANGE     DB 0Dh, 0Ah, '  Change         : $'
SALE_ERR_CASH_SHORT DB 0Dh, 0Ah, '[ERR] Cash is less than amount due. Sale cancelled.', 0Dh, 0Ah, '$'

; ----------------------------------------------------------------------------
; 11. DAILY SALES SUMMARY REPORT STRINGS (TASK 3.3)
; ----------------------------------------------------------------------------
RPT_HDR_COLS        DB 0Dh, 0Ah, 'CODE   NAME                PRICE   SOLD   GROSS SALES'
                    DB 0Dh, 0Ah, '--------------------------------------------------------', 0Dh, 0Ah, '$'
RPT_LBL_TOTAL_UNITS DB 0Dh, 0Ah, '  Total Units Sold    : $'
RPT_OVERFLOW_TAG    DB '>65535$'
RPT_NOTE_DISCOUNT   DB 0Dh, 0Ah, '  (Grand Total Revenue is net of any -100 discounts.)', 0Dh, 0Ah, '$'
