; ============================================================================
; FILE:        Inventory8086.asm
; PROJECT:     16-Bit Sales & Inventory Management System (emu8086)
; TARGET:      Intel 8086 (.MODEL SMALL, .STACK 100h, .DATA, .CODE)
; DESCRIPTION: Beginning/starter master file with .DATA include, main menu
;              loop, and modular procedure stubs for the 4-person CS team.
; ============================================================================
; HOW TO RUN IN emu8086:
;   1. Keep Inventory8086.asm and data_defs.inc in the same folder.
;   2. Open Inventory8086.asm in emu8086.
;   3. Click "emulate" -> "run" to test the menu shell right away.
;   4. Replace each stub procedure (or INCLUDE teammate .inc files) as tasks
;      are completed, following CALLING_CONVENTIONS.md.
; ============================================================================

.MODEL SMALL
.STACK 100h

; ============================================================================
; DATA SEGMENT
; ============================================================================
.DATA
    INCLUDE 'data_defs.inc'
    
    ; Temporary notice used only while feature modules are still stubs
MSG_STUB_NOTICE     DB 0Dh, 0Ah, '[TODO] This module is not implemented yet.', 0Dh, 0Ah, '$'

    ; === BEGIN REMOVABLE TEST DATA (Task 1.3) ===
TEST_HDR            DB 0Dh, 0Ah, '--- TASK 1.3 TEST DRIVER (READ_NUM / PRINT_NUM) ---', 0Dh, 0Ah, '$'
TEST_DIRECT_LBL     DB 'Direct PRINT_NUM (0 9 10 100 12345 65535): $'
TEST_PROMPT_NUM     DB 0Dh, 0Ah, 'Enter unsigned integer (0-65535): $'
TEST_OK_LBL         DB 0Dh, 0Ah, 'Parsed value (CF=0): $'
TEST_AGAIN_PROMPT   DB 0Dh, 0Ah, 'Test another input? (y/n): $'
TEST_SPACE          DB ' $'
    ; === END REMOVABLE TEST DATA (Task 1.3) ===

; === Task 2.2 module data (RES_ prefix) ===
RES_LBL_ITEM        DB 0Dh, 0Ah, 'Item: $'
RES_LBL_STOCK       DB ' | Current Stock: $'
RES_LBL_PRICE       DB ' | Price: $'
RES_PROMPT_CHOICE   DB 0Dh, 0Ah, '[1] Add Stock  [2] Update Price. Choice: $'
RES_PROMPT_NEWPRICE DB 0Dh, 0Ah, 'Enter New Unit Price (10-5000): $'
RES_MSG_STOCK_OK    DB 0Dh, 0Ah, '[OK] Stock updated. New Stock: $'
RES_MSG_UNITS       DB ' units.', 0Dh, 0Ah, '$'
RES_MSG_PRICE_OK    DB 0Dh, 0Ah, '[OK] Unit price updated.', 0Dh, 0Ah, '$'


; === Task 2.3: View Inventory data ===

VIEW_HDR DB 0Dh, 0Ah
         DB '============================================================', 0Dh, 0Ah
         DB '              CURRENT INVENTORY & STOCK STATUS', 0Dh, 0Ah
         DB '============================================================', 0Dh, 0Ah, '$'

VIEW_COL_HDR DB 'CODE   ITEM NAME            PRICE    STOCK    STATUS', 0Dh, 0Ah
             DB '------------------------------------------------------------', 0Dh, 0Ah, '$'

VIEW_LOW_MSG DB ' [LOW STOCK]$'
VIEW_OK_MSG  DB ' OK$'

VIEW_NO_ITEMS DB 0Dh, 0Ah, '[INFO] No products in inventory.', 0Dh, 0Ah, '$'

VIEW_FOOTER DB 0Dh, 0Ah
            DB '============================================================', 0Dh, 0Ah, '$'

VIEW_SPACE DB '  $'

VIEW_LOW_STOCK EQU 5

; ============================================================================
; CODE SEGMENT
; ============================================================================
.CODE

; ----------------------------------------------------------------------------
; MAIN ENTRY POINT
; Initializes DS (and ES) to @DATA, then runs the interactive menu loop.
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

    ; === BEGIN REMOVABLE TEST HOOK (Task 1.3) ===
    CMP AL, 'T'
    JE  OPT_TEST_IO
    CMP AL, 't'
    JE  OPT_TEST_IO
    ; === END REMOVABLE TEST HOOK (Task 1.3) ===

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

; === BEGIN REMOVABLE TEST DISPATCH (Task 1.3) ===
OPT_TEST_IO:
    CALL TEST_IO_1_3
    CALL WAIT_KEY
    JMP MAIN_LOOP
; === END REMOVABLE TEST DISPATCH (Task 1.3) ===

OPT_EXIT:
    LEA DX, MSG_EXIT_BYE
    CALL PRINT_STR
    MOV AX, 4C00h               ; DOS Terminate Program (exit code 0)
    INT 21h
MAIN ENDP


; ============================================================================
; BASIC CONSOLE HELPERS (WORKING OUT OF THE BOX)
; ============================================================================

; ----------------------------------------------------------------------------
; PRINT_STR
; Input:     DX = offset of '$'-terminated string in DS
; Output:    Prints string to console
; Preserves: AX, BX, CX, DX, SI, DI
; ----------------------------------------------------------------------------
PRINT_STR PROC
    PUSH AX
    MOV AH, 09h
    INT 21h
    POP AX
    RET
PRINT_STR ENDP

; ----------------------------------------------------------------------------
; PRINT_CRLF
; Input:     None
; Output:    Prints carriage return + line feed (0Dh, 0Ah)
; Preserves: AX, BX, CX, DX, SI, DI
; ----------------------------------------------------------------------------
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

; ----------------------------------------------------------------------------
; WAIT_KEY
; Input:     None
; Output:    Prompts "Press any key to continue..." and waits for 1 keypress
; Preserves: AX, BX, CX, DX, SI, DI
; ----------------------------------------------------------------------------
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


; ============================================================================
; SHARED UTILITY SUBROUTINES (STUBS - TO BE IMPLEMENTED NEXT)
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

; ----------------------------------------------------------------------------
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
; ----------------------------------------------------------------------------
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

; ----------------------------------------------------------------------------
; FIND_ITEM (Task 1.4)
; Input:     AX = product code to search (100..9999)
; Output:    SI = matching index (0..9) and CF = 0 if found
;            SI = ITEM_NOT_FOUND (0FFFFh) and CF = 1 if not found
; Preserves: AX, BX, CX, DX, DI
; Offset:    BX = i * 2 (ITEM_CODES is a DW array); SI = BX / 2 when found.
; ----------------------------------------------------------------------------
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


; ============================================================================
; FEATURE MODULE STUBS (TEAM MODULES 1 - 6)
; Each teammate implements their assigned procedure(s) and merges cleanly.
; ============================================================================

; [1] Add New Product
MOD_ADD_ITEM PROC
    CALL ADD_PRODUCT
    RET
MOD_ADD_ITEM ENDP

; ----------------------------------------------------------------------------
; ADD_PRODUCT (Task 2.1)
; Checks, in order: ITEM_COUNT < MAX_ITEMS, code 100-9999, code unique,
; name not empty (max 19 chars), price MIN_PRICE..MAX_PRICE, stock 1-100.
; Nothing is written to the arrays until every check passes.
; The new product goes into slot i = ITEM_COUNT.
; Name slot: DI = OFFSET ITEM_NAMES + (i * NAME_STRIDE)
; Word arrays: BX = i * 2 | Byte array: SI = i
; ----------------------------------------------------------------------------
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
    ; ---- Code: numeric, range, unique ----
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

    ; ---- Name: DI = ITEM_NAMES + ITEM_COUNT * NAME_STRIDE ----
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

    ; ---- Price ----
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

    ; ---- Initial stock ----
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

    ; ---- Commit ----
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

; [2] View Inventory & Low-Stock Alerts (stock <= LOW_STOCK_THRESHOLD)

; ============================================================
; FEATURE 4: VIEW INVENTORY & LOW-STOCK ALERTS
; Task 2.3
;
; Displays:
;   Product Code
;   Product Name
;   Unit Price
;   Remaining Stock
;   [LOW STOCK] when stock <= 5
;
; Register usage:
;   SI = Product index (0-9)
;   BX = Word-array byte offset (index * 2)
;   DI = Product name address
;   AX = Numeric values for printing
; ============================================================

MOD_VIEW_INVENTORY PROC

    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    ; Display inventory heading
    LEA DX, VIEW_HDR
    CALL PRINT_STR

    LEA DX, VIEW_COL_HDR
    CALL PRINT_STR

    ; Check if inventory is empty
    CMP ITEM_COUNT, 0
    JNE VIEW_START

    LEA DX, VIEW_NO_ITEMS
    CALL PRINT_STR
    JMP VIEW_FINISH

VIEW_START:

    XOR SI, SI                  ; SI = product index

VIEW_LOOP:

    ; Stop when SI reaches ITEM_COUNT
    CMP SI, 0
    ; SI is the current product index
    MOV AX, SI
    CMP AL, ITEM_COUNT
    JB VIEW_PROCESS
    JMP VIEW_FINISH

VIEW_PROCESS:

    ; BX = SI * 2 (word-array offset)
    MOV BX, SI
    SHL BX, 1

    ; --------------------------------
    ; Display Product Code
    ; --------------------------------
    MOV AX, ITEM_CODES[BX]
    CALL PRINT_NUM

    LEA DX, VIEW_SPACE
    CALL PRINT_STR

    ; --------------------------------
    ; Display Product Name
    ; DI = ITEM_NAMES + (SI * 20)
    ; --------------------------------
    MOV AX, SI
    MOV CX, NAME_STRIDE
    MUL CX

    LEA DI, ITEM_NAMES
    ADD DI, AX

    MOV DX, DI
    CALL PRINT_STR

    LEA DX, VIEW_SPACE
    CALL PRINT_STR

    ; --------------------------------
    ; Display Unit Price
    ; --------------------------------
    MOV AX, ITEM_PRICE[BX]
    CALL PRINT_NUM

    LEA DX, VIEW_SPACE
    CALL PRINT_STR

    ; --------------------------------
    ; Display Remaining Stock
    ; --------------------------------
    XOR AX, AX
    MOV AL, ITEM_STOCK[SI]
    CALL PRINT_NUM

    LEA DX, VIEW_SPACE
    CALL PRINT_STR

    ; --------------------------------
    ; Low-stock check: Stock <= 5
    ; --------------------------------
    XOR AX, AX
    MOV AL, ITEM_STOCK[SI]

    CMP AL, VIEW_LOW_STOCK
    JA VIEW_NORMAL_STOCK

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

MOD_VIEW_INVENTORY ENDP

; [3] Search Product by Code (Uses READ_NUM + FIND_ITEM)
MOD_SEARCH_ITEM PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
    POP AX
    RET
MOD_SEARCH_ITEM ENDP

; [4] Restock Product (Enforce 8-bit cap <= MAX_STOCK_CAP = 255)
MOD_RESTOCK_ITEM PROC
    CALL RESTOCK_ITEM
    RET
MOD_RESTOCK_ITEM ENDP

; RESTOCK_ITEM: find by code, then [1] add stock (cap 255) or [2] update price.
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

    ; ---- Show: Item: <name> | Current Stock: n | Price: p ----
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

    ; ---- Choose action ----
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
    LEA DX, ERR_INVALID_CHOICE
    JMP RES_PRINT_MSG

    ; ---- Option 1: add stock ----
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

    ; ---- Option 2: update price ----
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

; [5] Process Sale / Checkout
; Flow: ask for a product code, find it, request a quantity, and check stock.
;       Calculate the total and discount, collect enough cash, update the
;       inventory, and print the change.
; Inventory and revenue stay unchanged until every check has passed.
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
    JNC SALE_REV_OK
    JMP SALE_OVERFLOW
SALE_REV_OK:
    MOV BX, SALE_INDEX
    SHL BX, 1
    MOV DX, ITEM_SOLD[BX]
    ADD DX, SALE_QTY                ; New sold count (current sold count + quantity)
    JNC SALE_SOLD_OK
    JMP SALE_OVERFLOW
SALE_SOLD_OK:

    ; ---- Print the subtotal, discount, and amount due ---------------------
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

    ; ---- Update inventory after every check has passed --------------------
    MOV SI, SALE_INDEX
    MOV CX, SALE_QTY
    MOV AL, ITEM_STOCK[SI]
    SUB AL, CL                      ; New stock (previous stock - requested quantity)
    MOV ITEM_STOCK[SI], AL

    MOV BX, SI
    SHL BX, 1
    MOV AX, ITEM_SOLD[BX]
    ADD AX, SALE_QTY
    MOV ITEM_SOLD[BX], AX           ; New sold count (previous count + quantity)

    MOV AX, TOTAL_REVENUE
    ADD AX, SALE_FINAL_TOTAL
    MOV TOTAL_REVENUE, AX           ; New revenue (previous revenue + amount due)

    ; ---- Print the cash received and the change to return -----------------
    LEA DX, SALE_LBL_CASH
    CALL PRINT_STR
    MOV AX, SALE_CASH
    CALL PRINT_NUM

    LEA DX, SALE_LBL_CHANGE
    CALL PRINT_STR
    MOV AX, SALE_CASH
    SUB AX, SALE_FINAL_TOTAL        ; Change (cash received - amount due)
    CALL PRINT_NUM
    CALL PRINT_CRLF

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
; ----------------------------------------------------------------------------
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


; ============================================================================
; === BEGIN REMOVABLE TEST DRIVER (Task 1.3) ===
; Invoke from Main Menu by pressing 'T' (or 't').
; Runs direct PRINT_NUM cases (0, 9, 10, 100, 12345, 65535), then loops
; interactively calling READ_NUM -> PRINT_NUM (or ERR_INVALID_NUM on CF=1).
; Delete the 4 "REMOVABLE TEST" blocks in this file before final release.
; ============================================================================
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
TIO_LOOP:
    LEA DX, TEST_PROMPT_NUM
    CALL PRINT_STR

    CALL READ_NUM               ; AX = parsed value, CF = 0 (ok) / 1 (error)
    JC  TIO_BAD_INPUT

    LEA DX, TEST_OK_LBL
    CALL PRINT_STR
    CALL PRINT_NUM              ; Print AX returned by READ_NUM
    CALL PRINT_CRLF
    JMP TIO_ASK_AGAIN

TIO_BAD_INPUT:
    LEA DX, ERR_INVALID_NUM     ; Shared error string from data_defs.inc
    CALL PRINT_STR

TIO_ASK_AGAIN:
    LEA DX, TEST_AGAIN_PROMPT
    CALL PRINT_STR

    MOV AH, DOS_READ_CHAR_ECHO
    INT 21h
    CALL PRINT_CRLF

    CMP AL, 'y'
    JE  TIO_LOOP
    CMP AL, 'Y'
    JE  TIO_LOOP

    POP DX
    POP AX
    RET
TEST_IO_1_3 ENDP
; === END REMOVABLE TEST DRIVER (Task 1.3) ===

END MAIN
