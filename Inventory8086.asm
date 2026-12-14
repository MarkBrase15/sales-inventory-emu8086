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
; READ_NUM (TODO: Task 1.2)
; Output:    AX = parsed unsigned 16-bit integer (0..65535)
;            CF = 0 if valid, CF = 1 if invalid or overflow
; Preserves: BX, CX, DX, SI, DI
; ----------------------------------------------------------------------------
READ_NUM PROC
    PUSH BX
    PUSH CX
    PUSH DX
    ; TODO: Read via INPUT_NUM_BUF (INT 21h / AH=0Ah) and convert ASCII -> AX
    XOR AX, AX
    STC                         ; Mark invalid until implemented
    POP DX
    POP CX
    POP BX
    RET
READ_NUM ENDP

; ----------------------------------------------------------------------------
; PRINT_NUM (TODO: Task 1.2)
; Input:     AX = unsigned 16-bit integer (0..65535)
; Output:    Prints decimal digits to console
; Preserves: AX, BX, CX, DX, SI, DI
; ----------------------------------------------------------------------------
PRINT_NUM PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    ; TODO: Repeatedly DIV by 10 (with XOR DX, DX), push remainders, print
    POP DX
    POP CX
    POP BX
    POP AX
    RET
PRINT_NUM ENDP

; ----------------------------------------------------------------------------
; READ_STR (TODO: Task 1.2)
; Input:     DI = destination 20-byte slot in ITEM_NAMES
;            CX = max characters (MAX_NAME_LEN = 19)
; Output:    AX = actual characters copied (0..19); destination ends with '$'
; Preserves: BX, CX, DX, SI, DI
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
; FIND_ITEM (TODO: Task 1.3)
; Input:     AX = product code to search (100..9999)
; Output:    SI = matching index (0..9) and CF = 0 if found
;            SI = ITEM_NOT_FOUND (0FFFFh) and CF = 1 if not found
; Preserves: AX, BX, CX, DX, DI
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
; FEATURE MODULE STUBS (TEAM MODULES 1 - 6)
; Each teammate implements their assigned procedure(s) and merges cleanly.
; ============================================================================

; [1] Add New Product (Validate code 100-9999, unique, name, price, stock)
MOD_ADD_ITEM PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
    POP AX
    RET
MOD_ADD_ITEM ENDP

; [2] View Inventory & Low-Stock Alerts (stock <= LOW_STOCK_THRESHOLD)
MOD_VIEW_INVENTORY PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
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
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
    POP AX
    RET
MOD_RESTOCK_ITEM ENDP

; [5] Process Sale / Checkout (Check stock, apply FLAT_DISCOUNT if >= 1000)
MOD_PROCESS_SALE PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
    POP AX
    RET
MOD_PROCESS_SALE ENDP

; [6] Daily Sales Summary Report (Registered count, units sold, TOTAL_REVENUE)
MOD_DAILY_REPORT PROC
    PUSH AX
    PUSH DX
    LEA DX, MSG_STUB_NOTICE
    CALL PRINT_STR
    POP DX
    POP AX
    RET
MOD_DAILY_REPORT ENDP

END MAIN
