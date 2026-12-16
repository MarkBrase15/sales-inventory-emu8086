; ============================================================================
; FILE:        Inventory8086.asm
; PROJECT:     16-Bit Sales & Inventory Management System
; PURPOSE:     Console-based sales and inventory manager supporting up to 10
;              products in parallel arrays, POS checkout with flat discounts,
;              and daily sales summary reporting.
; AUTHORS:     [4-Person CS Student Team — Add Member Names Here]
; ASSEMBLER:   emu8086 (Intel 8086 16-bit, .MODEL SMALL, .STACK 100h)
; SHARED DATA: data_defs.inc (constants, parallel arrays, buffers, strings)
; CONVENTIONS: CALLING_CONVENTIONS.md (registers, offsets, stack, jumps)
; ============================================================================
; PROCEDURE INDEX:
;   Entry Point:
;     MAIN                    - Initializes DS/ES and runs main menu loop
;   Console Helpers:
;     PRINT_STR               - Prints '$'-terminated string at DS:DX
;     PRINT_CRLF              - Prints CR+LF newline
;     WAIT_KEY                - Pauses until a single keypress (no echo)
;   Shared Utilities:
;     READ_NUM                - Parses unsigned 16-bit integer (0..65535)
;     PRINT_NUM               - Prints unsigned 16-bit integer in decimal
;     READ_STR                - [STUB] Reads product name into 20-byte slot
;     FIND_ITEM               - [STUB] Linear search over ITEM_CODES
;   Feature Modules:
;     MOD_ADD_ITEM            - [STUB] [1] Register a new product
;     MOD_VIEW_INVENTORY      - [STUB] [2] Display inventory & stock alerts
;     MOD_SEARCH_ITEM         - [STUB] [3] Search product by code
;     MOD_RESTOCK_ITEM        - [STUB] [4] Add stock (capped at 255)
;     MOD_PROCESS_SALE        - [5] Process POS sale / checkout
;       SALE_PRINT_SUMMARY    -     Prints subtotal, discount, and amount due
;       SALE_COMMIT_AND_RECEIPT -   Updates stock/sold/revenue & prints change
;     MOD_DAILY_REPORT        - [6] Menu entry wrapper for DAILY_REPORT
;       DAILY_REPORT          -     Displays per-product sales & total revenue
;       RPT_PRINT_NAME_COL    -     Prints 20-column padded product name
;   Removable Test Driver:
;     TEST_IO_1_3             - Interactive verification for READ_NUM/PRINT_NUM
; ============================================================================

.MODEL SMALL
.STACK 100h

; ============================================================================
; DATA SEGMENT
; ============================================================================
.DATA
    INCLUDE 'data_defs.inc'

    ; === BEGIN REMOVABLE TEST DATA (Task 1.3) ===
TEST_HDR            DB 0Dh, 0Ah, '--- TASK 1.3 TEST DRIVER (READ_NUM / PRINT_NUM) ---', 0Dh, 0Ah, '$'
TEST_DIRECT_LBL     DB 'Direct PRINT_NUM (0 9 10 100 12345 65535): $'
TEST_PROMPT_NUM     DB 0Dh, 0Ah, 'Enter unsigned integer (0-65535): $'
TEST_OK_LBL         DB 0Dh, 0Ah, 'Parsed value (CF=0): $'
TEST_AGAIN_PROMPT   DB 0Dh, 0Ah, 'Test another input? (y/n): $'
TEST_SPACE          DB ' $'
    ; === END REMOVABLE TEST DATA (Task 1.3) ===


; ============================================================================
; CODE SEGMENT
; ============================================================================
.CODE

; ============================================================================
; MAIN ENTRY POINT
; ============================================================================

; ----------------------------------------------------------------------------
; MAIN
; Purpose:   Initializes DS and ES to @DATA, displays the main menu in a loop,
;            and dispatches user selections to feature modules until exit.
; Inputs:    None (DOS program entry point).
; Outputs:   Exits cleanly to DOS via INT 21h / AX=DOS_EXIT_OK (4C00h).
; Modified:  AX, DX, DS, ES, FLAGS (top-level entry point).
; Preserved: N/A (terminates process on exit).
; ----------------------------------------------------------------------------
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
    MOV AH, DOS_READ_CHAR_ECHO
    INT 21h                     ; AL = ASCII character typed
    CALL PRINT_CRLF

    ; Dispatch menu selection ('0'..'6')
    CMP AL, KEY_ADD_ITEM
    JE  MAIN_OPT_ADD_ITEM

    CMP AL, KEY_VIEW_INV
    JE  MAIN_OPT_VIEW_INV

    CMP AL, KEY_SEARCH_ITEM
    JE  MAIN_OPT_SEARCH_ITEM

    CMP AL, KEY_RESTOCK
    JE  MAIN_OPT_RESTOCK

    CMP AL, KEY_PROCESS_SALE
    JE  MAIN_OPT_SALE

    CMP AL, KEY_DAILY_REPORT
    JE  MAIN_OPT_REPORT

    CMP AL, KEY_EXIT
    JE  MAIN_OPT_EXIT

    ; === BEGIN REMOVABLE TEST HOOK (Task 1.3) ===
    CMP AL, KEY_TEST_UPPER
    JE  MAIN_OPT_TEST_IO
    CMP AL, KEY_TEST_LOWER
    JE  MAIN_OPT_TEST_IO
    ; === END REMOVABLE TEST HOOK (Task 1.3) ===

    ; Invalid key pressed
    LEA DX, ERR_INVALID_CHOICE
    CALL PRINT_STR
    CALL WAIT_KEY
    JMP MAIN_LOOP

MAIN_OPT_ADD_ITEM:
    CALL MOD_ADD_ITEM
    CALL WAIT_KEY
    JMP MAIN_LOOP

MAIN_OPT_VIEW_INV:
    CALL MOD_VIEW_INVENTORY
    CALL WAIT_KEY
    JMP MAIN_LOOP

MAIN_OPT_SEARCH_ITEM:
    CALL MOD_SEARCH_ITEM
    CALL WAIT_KEY
    JMP MAIN_LOOP

MAIN_OPT_RESTOCK:
    CALL MOD_RESTOCK_ITEM
    CALL WAIT_KEY
    JMP MAIN_LOOP

MAIN_OPT_SALE:
    CALL MOD_PROCESS_SALE
    CALL WAIT_KEY
    JMP MAIN_LOOP

MAIN_OPT_REPORT:
    CALL MOD_DAILY_REPORT
    CALL WAIT_KEY
    JMP MAIN_LOOP

; === BEGIN REMOVABLE TEST DISPATCH (Task 1.3) ===
MAIN_OPT_TEST_IO:
    CALL TEST_IO_1_3
    CALL WAIT_KEY
    JMP MAIN_LOOP
; === END REMOVABLE TEST DISPATCH (Task 1.3) ===

MAIN_OPT_EXIT:
    LEA DX, MSG_EXIT_BYE
    CALL PRINT_STR
    MOV AX, DOS_EXIT_OK
    INT 21h
MAIN ENDP


; ============================================================================
; BASIC CONSOLE HELPERS
; ============================================================================

; ----------------------------------------------------------------------------
; PRINT_STR
; Purpose:   Prints a '$'-terminated string from DS:DX via INT 21h / AH=09h.
; Inputs:    DX = offset of '$'-terminated string in DS.
; Outputs:   String written to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
PRINT_STR PROC
    PUSH AX
    MOV AH, DOS_PRINT_STR
    INT 21h
    POP AX
    RET
PRINT_STR ENDP

; ----------------------------------------------------------------------------
; PRINT_CRLF
; Purpose:   Prints a carriage return + line feed (0Dh, 0Ah) to console.
; Inputs:    None.
; Outputs:   Newline written to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
PRINT_CRLF PROC
    PUSH AX
    PUSH DX
    LEA DX, CRLF
    MOV AH, DOS_PRINT_STR
    INT 21h
    POP DX
    POP AX
    RET
PRINT_CRLF ENDP

; ----------------------------------------------------------------------------
; WAIT_KEY
; Purpose:   Displays "Press any key to continue...", waits for one un-echoed
;            keypress (INT 21h / AH=08h), and prints a trailing newline.
; Inputs:    None.
; Outputs:   Prompt and newline written to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
WAIT_KEY PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_PRESS_KEY
    MOV AH, DOS_PRINT_STR
    INT 21h
    MOV AH, DOS_READ_CHAR_NOECHO
    INT 21h
    CALL PRINT_CRLF
    POP DX
    POP AX
    RET
WAIT_KEY ENDP


; ============================================================================
; SHARED UTILITY SUBROUTINES
; Follow the exact input/output contracts in CALLING_CONVENTIONS.md.
; ============================================================================

; ----------------------------------------------------------------------------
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
; ----------------------------------------------------------------------------
READ_NUM PROC
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    XOR BX, BX                  ; BX = running 16-bit accumulator (safe from MUL)
    XOR CX, CX                  ; CL = has_digit flag (0/1), CH = error flag (0/1)
    MOV SI, DEC_BASE            ; SI = 10 (base-10 radix multiplier)

READ_NUM_LOOP:
    MOV AH, DOS_READ_CHAR_ECHO  ; Read one echoed char into AL (INT 21h / AH=01h)
    INT 21h

    CMP AL, ASCII_CR            ; Enter pressed (0Dh)?
    JE  READ_NUM_FINALIZE       ; Yes -> finalize result

    CMP CH, FLAG_FALSE          ; Already failed on an earlier char?
    JNE READ_NUM_LOOP           ; Yes -> keep draining input until Enter

    ; Reject any character outside '0'..'9' using unsigned comparisons
    CMP AL, ASCII_ZERO
    JB  READ_NUM_MARK_ERR       ; AL < '0' (30h) -> invalid character
    CMP AL, ASCII_NINE
    JA  READ_NUM_MARK_ERR       ; AL > '9' (39h) -> invalid character

    ; Convert ASCII digit ('0'..'9') to numeric value (0..9) in DI
    ; DI is untouched by MUL SI (which clobbers AX and DX)
    SUB AL, ASCII_ZERO
    XOR AH, AH
    MOV DI, AX                  ; DI = digit (0..9)
    MOV CL, FLAG_TRUE           ; Record that at least one digit was typed

    ; Step 1: AX = accumulator * 10 (16-bit unsigned MUL clobbers AX and DX)
    MOV AX, BX                  ; Load running total from safe register BX
    MUL SI                      ; DX:AX = AX * 10; sets CF=1 if DX != 0
    JC  READ_NUM_MARK_ERR       ; Overflow check #1: product > 65535 (CF=1)
    CMP DX, 0                   ; Overflow check #2: explicit high-word check
    JNE READ_NUM_MARK_ERR       ; Product spilled into DX (> 65535)

    ; Step 2: AX = (accumulator * 10) + digit
    ADD AX, DI                  ; Add current digit (0..9)
    JC  READ_NUM_MARK_ERR       ; Overflow check #3: sum > 65535 (e.g., 65530+6)

    MOV BX, AX                  ; Store safe updated total back in BX
    JMP READ_NUM_LOOP

READ_NUM_MARK_ERR:
    MOV CH, FLAG_TRUE           ; Latch error; continue reading until ASCII_CR
    JMP READ_NUM_LOOP

READ_NUM_FINALIZE:
    CMP CH, FLAG_FALSE          ; Any invalid character or overflow detected?
    JNE READ_NUM_FAIL
    CMP CL, FLAG_FALSE          ; Empty input (Enter pressed with zero digits)?
    JE  READ_NUM_FAIL

    ; Valid number: return BX in AX with CF = 0
    MOV AX, BX
    CLC                         ; CF = 0 (success); POP/RET preserve CF
    JMP READ_NUM_DONE

READ_NUM_FAIL:
    XOR AX, AX                  ; AX = 0 on failure
    STC                         ; CF = 1 (error); POP/RET preserve CF

READ_NUM_DONE:
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    RET
READ_NUM ENDP

; ----------------------------------------------------------------------------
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
; ----------------------------------------------------------------------------
PRINT_NUM PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX

    MOV BX, DEC_BASE            ; BX = 10 (divisor)
    XOR CX, CX                  ; CX = pushed digit counter (0)

    ; Special case: AX == 0 must explicitly print '0'
    CMP AX, 0
    JNE PRINT_NUM_DIV_LOOP
    MOV DL, ASCII_ZERO          ; DL = '0' (30h)
    MOV AH, DOS_WRITE_CHAR      ; INT 21h / AH=02h prints DL
    INT 21h
    JMP PRINT_NUM_DONE

PRINT_NUM_DIV_LOOP:
    ; CRITICAL: Clear DX before EVERY 16-bit DIV instruction!
    ; 8086 16-bit DIV divides the 32-bit dividend DX:AX by BX.
    ; A stale non-zero DX from the previous remainder inflates DX:AX and
    ; triggers INT 00h (Divide Overflow) when quotient exceeds 65535.
    XOR DX, DX
    DIV BX                      ; AX = quotient (DX:AX / 10), DX = remainder (0..9)
    PUSH DX                     ; Push remainder (0..9) onto stack
    INC CX                      ; Track exact count of pushed digits (1..5)
    CMP AX, 0                   ; Any higher-order digits remaining?
    JNE PRINT_NUM_DIV_LOOP

PRINT_NUM_OUT_LOOP:
    POP DX                      ; Pop digits in MSB-first (reverse) order
    ADD DL, ASCII_ZERO          ; Convert 0..9 -> ASCII '0'..'9' (30h..39h)
    MOV AH, DOS_WRITE_CHAR      ; INT 21h / AH=02h prints DL
    INT 21h
    LOOP PRINT_NUM_OUT_LOOP     ; Decrement CX; repeat until CX == 0

PRINT_NUM_DONE:
    POP DX
    POP CX
    POP BX
    POP AX
    RET
PRINT_NUM ENDP

; ----------------------------------------------------------------------------
; READ_STR (STUB - TODO: Task 1.2)
; Purpose:   Reads a product name from the keyboard into a 20-byte slot in
;            ITEM_NAMES and terminates it with '$'.
; Inputs:    DI = destination 20-byte slot in ITEM_NAMES.
;            CX = max printable characters (MAX_NAME_LEN = 19).
; Outputs:   AX = actual characters copied (0..19); destination ends with '$'.
; Modified:  AX, FLAGS.
; Preserved: BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
READ_STR PROC
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI
    ; TODO: Read via INPUT_STR_BUF, copy into [DI], terminate with '$'
    XOR AX, AX
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    RET
READ_STR ENDP

; ----------------------------------------------------------------------------
; FIND_ITEM (STUB - TODO: Task 1.3)
; Purpose:   Linearly searches ITEM_CODES[0 .. ITEM_COUNT - 1] for a product.
; Inputs:    AX = product code to search (100..9999).
; Outputs:   Found     -> SI = logical index (0..9), CF = 0.
;            Not found -> SI = ITEM_NOT_FOUND (0FFFFh), CF = 1.
; Modified:  SI, FLAGS.
; Preserved: AX, BX, CX, DX, DI.
; ----------------------------------------------------------------------------
FIND_ITEM PROC
    PUSH BX
    PUSH CX
    ; TODO: Scan ITEM_CODES[0 .. ITEM_COUNT - 1] using BX = SI * 2
    MOV SI, ITEM_NOT_FOUND
    STC
    POP CX
    POP BX
    RET
FIND_ITEM ENDP


; ============================================================================
; FEATURE MODULES (TEAM MODULES 1 - 6)
; ============================================================================

; ----------------------------------------------------------------------------
; [1] MOD_ADD_ITEM (STUB)
; Purpose:   Registers a new product (validated code 100..9999, unique, name,
;            price 10..5000, initial stock 1..100). Currently prints stub note.
; Inputs:    None.
; Outputs:   Writes status message to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
MOD_ADD_ITEM PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
    POP AX
    RET
MOD_ADD_ITEM ENDP

; ----------------------------------------------------------------------------
; [2] MOD_VIEW_INVENTORY (STUB)
; Purpose:   Displays all registered products and flags items with stock <=
;            LOW_STOCK_THRESHOLD (5) or out of stock. Currently prints stub.
; Inputs:    None.
; Outputs:   Writes status message to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
MOD_VIEW_INVENTORY PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
    POP AX
    RET
MOD_VIEW_INVENTORY ENDP

; ----------------------------------------------------------------------------
; [3] MOD_SEARCH_ITEM (STUB)
; Purpose:   Prompts for a product code, searches via FIND_ITEM, and displays
;            matching product details. Currently prints stub notice.
; Inputs:    None.
; Outputs:   Writes status message to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
MOD_SEARCH_ITEM PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
    POP AX
    RET
MOD_SEARCH_ITEM ENDP

; ----------------------------------------------------------------------------
; [4] MOD_RESTOCK_ITEM (STUB)
; Purpose:   Adds stock to an existing product while enforcing the 8-bit
;            unsigned cap (MAX_STOCK_CAP = 255). Currently prints stub notice.
; Inputs:    None.
; Outputs:   Writes status message to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
MOD_RESTOCK_ITEM PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
    POP AX
    RET
MOD_RESTOCK_ITEM ENDP

; ----------------------------------------------------------------------------
; [5] MOD_PROCESS_SALE (Tasks 3.1 & 3.2: Process Sale / Checkout)
; Purpose:   Prompts for product code and quantity, validates stock and 16-bit
;            overflow limits, applies FLAT_DISCOUNT (100) when subtotal >=
;            DISCOUNT_THRESHOLD (1000), verifies cash tendered, and commits
;            stock, units sold, and revenue only after all checks pass.
; Inputs:    Reads ITEM_COUNT, ITEM_CODES, ITEM_PRICE, ITEM_STOCK, ITEM_SOLD,
;            and TOTAL_REVENUE from shared .DATA segment.
; Outputs:   Prints checkout summary, change, or error message; updates
;            ITEM_STOCK, ITEM_SOLD, and TOTAL_REVENUE on completed sale.
; Modified:  SALE_INDEX, SALE_QTY, SALE_SUBTOTAL, SALE_DISCOUNT,
;            SALE_FINAL_TOTAL, SALE_CASH, ITEM_STOCK, ITEM_SOLD,
;            TOTAL_REVENUE, FLAGS.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
MOD_PROCESS_SALE PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI

    ; ---- 3.1: Check that inventory contains a product ---------------------
    CMP ITEM_COUNT, 0
    JNE SALE_ASK_CODE
    LEA DX, ERR_INV_EMPTY
    JMP SALE_PRINT_MESSAGE

SALE_ASK_CODE:
    LEA DX, PROMPT_CODE
    CALL PRINT_STR
    CALL READ_NUM                   ; Returns the code in AX; carry flag means invalid input
    JNC SALE_CODE_READ_OK           ; Short jump over near JMP (8086 cond. jump limit +/-127B)
    JMP SALE_BAD_NUM
SALE_CODE_READ_OK:
    CALL FIND_ITEM                  ; Returns the product index in SI; carry flag means not found
    JNC SALE_ITEM_FOUND
    JMP SALE_NOT_FOUND
SALE_ITEM_FOUND:
    MOV SALE_INDEX, SI

    ; ---- 3.1: Check that quantity is positive and within available stock --
    LEA DX, PROMPT_SALE_QTY
    CALL PRINT_STR
    CALL READ_NUM
    JNC SALE_QTY_READ_OK
    JMP SALE_BAD_NUM
SALE_QTY_READ_OK:
    CMP AX, 0
    JNE SALE_QTY_NONZERO            ; Quantity must be greater than zero
    JMP SALE_QTY_ZERO
SALE_QTY_NONZERO:
    MOV SALE_QTY, AX

    MOV SI, SALE_INDEX
    XOR BX, BX
    MOV BL, ITEM_STOCK[SI]          ; Current stock count, zero-extended to 16 bits
    CMP AX, BX
    JBE SALE_STOCK_OK               ; Reject when (requested quantity > available stock)
    JMP SALE_NO_STOCK
SALE_STOCK_OK:

    ; ---- 3.2: Calculate subtotal and check for arithmetic overflow --------
    MOV BX, SI
    SHL BX, 1                       ; Byte offset (product index * 2)
    MOV AX, ITEM_PRICE[BX]
    MOV CX, SALE_QTY
    MUL CX                          ; Subtotal (unit price * quantity); 32-bit result in DX:AX
    CMP DX, 0                       ; DX != 0 means (subtotal > 65,535)
    JE  SALE_SUBTOTAL_OK
    JMP SALE_OVERFLOW
SALE_SUBTOTAL_OK:
    MOV SALE_SUBTOTAL, AX

    ; ---- 3.2: Apply flat discount when subtotal reaches the threshold ----
    MOV SALE_DISCOUNT, 0
    CMP AX, DISCOUNT_THRESHOLD      ; Apply discount when (subtotal >= 1,000)
    JB  SALE_SET_FINAL
    MOV SALE_DISCOUNT, FLAT_DISCOUNT
    SUB AX, FLAT_DISCOUNT           ; Amount due (subtotal - 100)
SALE_SET_FINAL:
    MOV SALE_FINAL_TOTAL, AX

    ; ---- Check revenue and units-sold totals before changing inventory ----
    MOV DX, TOTAL_REVENUE
    ADD DX, AX                      ; New revenue (current revenue + amount due)
    JNC SALE_REVENUE_OK
    JMP SALE_OVERFLOW
SALE_REVENUE_OK:
    MOV BX, SALE_INDEX
    SHL BX, 1
    MOV DX, ITEM_SOLD[BX]
    ADD DX, SALE_QTY                ; New sold count (current sold count + quantity)
    JNC SALE_SOLD_OK
    JMP SALE_OVERFLOW
SALE_SOLD_OK:

    ; ---- Print the subtotal, discount, and amount due ---------------------
    CALL SALE_PRINT_SUMMARY

    ; ---- 3.2: Require enough cash to cover the amount due -----------------
    LEA DX, SALE_PROMPT_CASH
    CALL PRINT_STR
    CALL READ_NUM
    JNC SALE_CASH_READ_OK
    JMP SALE_BAD_NUM
SALE_CASH_READ_OK:
    MOV SALE_CASH, AX
    CMP AX, SALE_FINAL_TOTAL        ; Cash received must be >= amount due (cash >= final total)
    JAE SALE_CASH_OK
    JMP SALE_CASH_SHORT
SALE_CASH_OK:

    ; ---- Commit inventory updates and print cash / change receipt ---------
    CALL SALE_COMMIT_AND_RECEIPT

    LEA DX, MSG_SALE_OK
    JMP SALE_PRINT_MESSAGE

; ---- Each error selects a message and jumps to the shared message printer -
SALE_BAD_NUM:
    LEA DX, ERR_INVALID_NUM
    JMP SALE_PRINT_MESSAGE
SALE_NOT_FOUND:
    LEA DX, ERR_NOT_FOUND
    JMP SALE_PRINT_MESSAGE
SALE_QTY_ZERO:
    LEA DX, ERR_QTY_ZERO
    JMP SALE_PRINT_MESSAGE
SALE_NO_STOCK:
    LEA DX, ERR_NO_STOCK
    JMP SALE_PRINT_MESSAGE
SALE_OVERFLOW:
    LEA DX, ERR_OVERFLOW
    JMP SALE_PRINT_MESSAGE
SALE_CASH_SHORT:
    LEA DX, SALE_ERR_CASH_SHORT

SALE_PRINT_MESSAGE:                 ; Print the selected message and return
    CALL PRINT_STR

SALE_DONE:
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
MOD_PROCESS_SALE ENDP

; ----------------------------------------------------------------------------
; SALE_PRINT_SUMMARY (Helper for MOD_PROCESS_SALE)
; Purpose:   Displays the current checkout subtotal, applied flat discount
;            (or zero discount), and final amount due.
; Inputs:    Reads SALE_SUBTOTAL, SALE_DISCOUNT, SALE_FINAL_TOTAL from .DATA.
; Outputs:   Formatted checkout summary printed to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
SALE_PRINT_SUMMARY PROC
    PUSH AX
    PUSH DX

    CALL PRINT_CRLF
    LEA DX, LBL_SUBTOTAL
    CALL PRINT_STR
    MOV AX, SALE_SUBTOTAL
    CALL PRINT_NUM

    CMP SALE_DISCOUNT, 0
    JE  SALE_SUMMARY_NO_DISC
    LEA DX, LBL_DISCOUNT
    CALL PRINT_STR
    MOV AX, SALE_DISCOUNT
    CALL PRINT_NUM
    JMP SALE_SUMMARY_FINAL

SALE_SUMMARY_NO_DISC:
    LEA DX, LBL_NO_DISCOUNT
    CALL PRINT_STR

SALE_SUMMARY_FINAL:
    LEA DX, LBL_FINAL_TOTAL
    CALL PRINT_STR
    MOV AX, SALE_FINAL_TOTAL
    CALL PRINT_NUM
    CALL PRINT_CRLF

    POP DX
    POP AX
    RET
SALE_PRINT_SUMMARY ENDP

; ----------------------------------------------------------------------------
; SALE_COMMIT_AND_RECEIPT (Helper for MOD_PROCESS_SALE)
; Purpose:   Applies validated sale updates to ITEM_STOCK, ITEM_SOLD, and
;            TOTAL_REVENUE, then prints cash tendered and change due.
; Inputs:    Reads SALE_INDEX, SALE_QTY, SALE_FINAL_TOTAL, SALE_CASH from .DATA.
; Outputs:   Updates ITEM_STOCK[SI], ITEM_SOLD[SI*2], and TOTAL_REVENUE;
;            prints cash and change lines to console.
; Modified:  ITEM_STOCK, ITEM_SOLD, TOTAL_REVENUE, FLAGS.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
SALE_COMMIT_AND_RECEIPT PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI

    ; Deduct purchased quantity from 8-bit stock slot (offset = SI * 1)
    MOV SI, SALE_INDEX
    MOV CX, SALE_QTY
    MOV AL, ITEM_STOCK[SI]
    SUB AL, CL
    MOV ITEM_STOCK[SI], AL

    ; Increment 16-bit units-sold counter (offset = SI * 2)
    MOV BX, SI
    SHL BX, 1
    MOV AX, ITEM_SOLD[BX]
    ADD AX, SALE_QTY
    MOV ITEM_SOLD[BX], AX

    ; Accumulate 16-bit grand total daily revenue
    MOV AX, TOTAL_REVENUE
    ADD AX, SALE_FINAL_TOTAL
    MOV TOTAL_REVENUE, AX

    ; Print cash received and calculated change (cash - amount due)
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

    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
SALE_COMMIT_AND_RECEIPT ENDP

; ----------------------------------------------------------------------------
; [6] MOD_DAILY_REPORT
; Purpose:   Menu dispatch wrapper that delegates directly to DAILY_REPORT.
; Inputs:    None (delegates to DAILY_REPORT).
; Outputs:   Same as DAILY_REPORT.
; Modified:  RPT_TOTAL_UNITS, RPT_UNITS_OVF, RPT_LIMIT, FLAGS.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
MOD_DAILY_REPORT PROC
    CALL DAILY_REPORT
    RET
MOD_DAILY_REPORT ENDP

; ----------------------------------------------------------------------------
; DAILY_REPORT (Task 3.3: View Daily Sales Summary)
; Purpose:   Displays a per-product daily sales summary (code, name, unit
;            price, units sold, and gross sales = price * sold) followed by
;            registered product count, total units sold, and Grand Total
;            Daily Revenue (TOTAL_REVENUE).
; Inputs:    Reads ITEM_COUNT, ITEM_CODES, ITEM_NAMES, ITEM_PRICE, ITEM_SOLD,
;            and TOTAL_REVENUE from shared .DATA segment.
; Outputs:   Formatted daily sales summary printed to console.
; Modified:  RPT_TOTAL_UNITS, RPT_UNITS_OVF, RPT_LIMIT, FLAGS.
; Preserved: AX, BX, CX, DX, SI, DI.
; Notes:     - Guards 16-bit unsigned overflow on price * sold (DX != 0) and
;              on RPT_TOTAL_UNITS accumulation (JC), printing ">65535".
;            - All conditional jumps stay strictly short (< 30 bytes).
; ----------------------------------------------------------------------------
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
    MOV RPT_UNITS_OVF, FLAG_FALSE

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
    ; 1. Print Product Code
    CALL PRINT_NUM
    LEA DX, MSG_TAB_SPACE
    CALL PRINT_STR

    ; 2. Compute name pointer DI = OFFSET ITEM_NAMES + (SI * NAME_STRIDE)
    ;    Note: MUL clobbers AX and DX; both are free here.
    MOV AX, SI
    MOV CX, NAME_STRIDE
    MUL CX                      ; DX:AX = i * 20 (max 9 * 20 = 180; DX = 0)
    LEA DI, ITEM_NAMES
    ADD DI, AX
    CALL RPT_PRINT_NAME_COL     ; Prints up to 19 chars and pads to 20 columns

    ; 3. Print Unit Price
    MOV AX, ITEM_PRICE[BX]
    CALL PRINT_NUM
    LEA DX, MSG_TAB_SPACE
    CALL PRINT_STR

    ; 4. Print Units Sold and accumulate RPT_TOTAL_UNITS
    MOV CX, ITEM_SOLD[BX]       ; CX = units sold for product i
    MOV AX, CX
    CALL PRINT_NUM
    LEA DX, MSG_TAB_SPACE
    CALL PRINT_STR

    CMP RPT_UNITS_OVF, FLAG_FALSE
    JNE RPT_CALC_GROSS
    MOV AX, RPT_TOTAL_UNITS
    ADD AX, CX                  ; Accumulate total units sold (unsigned 16-bit)
    JNC RPT_STORE_UNITS
    MOV RPT_UNITS_OVF, FLAG_TRUE ; Flag overflow if total units > 65535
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
    CMP RPT_UNITS_OVF, FLAG_FALSE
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

; ----------------------------------------------------------------------------
; RPT_PRINT_NAME_COL (Helper for DAILY_REPORT)
; Purpose:   Prints a product name from [DI] (stopping at '$', NUL, or
;            MAX_NAME_LEN) and pads with spaces to NAME_STRIDE (20) columns
;            so table columns align cleanly and never bleed past the record.
; Inputs:    DI = offset of 20-byte product name record in DS.
; Outputs:   Prints exactly NAME_STRIDE (20) characters to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
RPT_PRINT_NAME_COL PROC
    PUSH AX
    PUSH CX
    PUSH DX
    PUSH DI

    MOV CX, MAX_NAME_LEN        ; Read at most 19 printable characters
    XOR DX, DX                  ; DH = printed character count (0..19)

RPT_NAME_CHAR_LOOP:
    MOV AL, [DI]
    CMP AL, ASCII_DOLLAR        ; Stop at '$' terminator
    JE  RPT_NAME_PAD_INIT
    CMP AL, ASCII_NUL           ; Defensive stop at NUL byte
    JE  RPT_NAME_PAD_INIT
    MOV DL, AL
    MOV AH, DOS_WRITE_CHAR
    INT 21h
    INC DI
    INC DH
    LOOP RPT_NAME_CHAR_LOOP

RPT_NAME_PAD_INIT:
    MOV AL, NAME_STRIDE         ; Compute remaining padding = 20 - DH (1..20)
    SUB AL, DH
    XOR CX, CX
    MOV CL, AL
    CMP CX, 0
    JE  RPT_NAME_DONE

RPT_NAME_PAD_LOOP:
    MOV DL, ASCII_SPACE
    MOV AH, DOS_WRITE_CHAR
    INT 21h
    LOOP RPT_NAME_PAD_LOOP

RPT_NAME_DONE:
    POP DI
    POP DX
    POP CX
    POP AX
    RET
RPT_PRINT_NAME_COL ENDP


; ============================================================================
; === BEGIN REMOVABLE TEST DRIVER (Task 1.3) ===
; Invoke from Main Menu by pressing 'T' (or 't').
; Delete the 4 "REMOVABLE TEST" blocks in this file before final release.
; ============================================================================

; ----------------------------------------------------------------------------
; TEST_IO_1_3 (Removable Test Driver for Task 1.3)
; Purpose:   Runs direct PRINT_NUM cases (0, 9, 10, 100, 12345, 65535), then
;            loops interactively testing READ_NUM -> PRINT_NUM / error output.
; Inputs:    Interactive keyboard input during Part B.
; Outputs:   Test results written to console.
; Modified:  FLAGS only.
; Preserved: AX, BX, CX, DX, SI, DI.
; ----------------------------------------------------------------------------
TEST_IO_1_3 PROC
    PUSH AX
    PUSH DX

    LEA DX, TEST_HDR
    CALL PRINT_STR

    ; --- Part A: Direct PRINT_NUM verification ---
    LEA DX, TEST_DIRECT_LBL
    CALL PRINT_STR

    MOV AX, 0
    CALL PRINT_NUM
    LEA DX, TEST_SPACE
    CALL PRINT_STR

    MOV AX, 9
    CALL PRINT_NUM
    LEA DX, TEST_SPACE
    CALL PRINT_STR

    MOV AX, 10
    CALL PRINT_NUM
    LEA DX, TEST_SPACE
    CALL PRINT_STR

    MOV AX, 100
    CALL PRINT_NUM
    LEA DX, TEST_SPACE
    CALL PRINT_STR

    MOV AX, 12345
    CALL PRINT_NUM
    LEA DX, TEST_SPACE
    CALL PRINT_STR

    MOV AX, 65535
    CALL PRINT_NUM
    CALL PRINT_CRLF

    ; --- Part B: Interactive READ_NUM -> PRINT_NUM loop ---
TEST_IO_LOOP:
    LEA DX, TEST_PROMPT_NUM
    CALL PRINT_STR

    CALL READ_NUM               ; AX = parsed value, CF = 0 (ok) / 1 (error)
    JC  TEST_IO_BAD_INPUT

    LEA DX, TEST_OK_LBL
    CALL PRINT_STR
    CALL PRINT_NUM              ; Print AX returned by READ_NUM
    CALL PRINT_CRLF
    JMP TEST_IO_ASK_AGAIN

TEST_IO_BAD_INPUT:
    LEA DX, ERR_INVALID_NUM     ; Shared error string from data_defs.inc
    CALL PRINT_STR

TEST_IO_ASK_AGAIN:
    LEA DX, TEST_AGAIN_PROMPT
    CALL PRINT_STR

    MOV AH, DOS_READ_CHAR_ECHO
    INT 21h
    CALL PRINT_CRLF

    CMP AL, KEY_YES_LOWER
    JE  TEST_IO_LOOP
    CMP AL, KEY_YES_UPPER
    JE  TEST_IO_LOOP

    POP DX
    POP AX
    RET
TEST_IO_1_3 ENDP
; === END REMOVABLE TEST DRIVER (Task 1.3) ===

END MAIN
