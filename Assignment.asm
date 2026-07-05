; ============================================================
; CSC 2207 - Group Assignment
; Inventory Data Recovery System
; Phases 2 & 3: Core processing + Search / Validation / Hex dump
; ============================================================
;
; DATA MODEL
; ----------
; Each inventory record is 8 bytes:
;   Byte 0-5 : Item name       (6 ASCII bytes)
;   Byte 6-7 : Price           (16-bit, little-endian)
;
; Two independent corruption checks are performed:
;   (a) STRUCTURAL corruption -> first byte of the record is 0x00.
;       The whole record is unreliable, so it is skipped entirely
;       (name is not printed, price is not read).
;   (b) PRICE corruption      -> price field equals 0xFFFF.
;       The record's name IS still shown (it is readable), but the
;       price is marked "CORRUPTED" and excluded from sum/average.
;
; NOTE ON THE DATA SET:
;   The first 5 rows are exactly the 5 rows given in the assignment
;   brief. A 6th row ("TESTER", price 0xFFFF) has been appended
;   purely so that Phase 3 requirement #2 (0xFFFF price handling)
;   and Phase 4 Test Case 4 can actually be exercised and screenshotted
;   -- the original 5 rows alone never trigger that condition.
; ============================================================

.MODEL SMALL
.STACK 100H

.DATA

InventoryData LABEL BYTE
    DB 45H,78H,61H,6DH,70H,6CH,65H,20H   ; Record 0
    DB 44H,61H,74H,61H,20H,00H,12H,34H   ; Record 1
    DB 56H,78H,9AH,0BCH,0DEH,0F0H,12H,34H ; Record 2
    DB 0ABH,0CDH,0EFH,01H,23H,45H,67H,89H ; Record 3
    DB 00H,00H,00H,00H,00H,00H,00H,00H   ; Record 4  (structurally corrupted)
    DB 54H,45H,53H,54H,45H,52H,0FFH,0FFH ; Record 5  "TESTER" price=0xFFFF (test row)

TOTAL_RECORDS EQU 6
RECORD_SIZE   EQU 8
NAME_LEN      EQU 6
TOTAL_BYTES   EQU TOTAL_RECORDS*RECORD_SIZE

; ---------------- Messages ----------------
HEADER_MSG        DB 13,10,'Inventory Data Recovery System',13,10
                   DB '===============================',13,10,'$'
ITEM_MSG          DB 13,10,'Item Name: $'
PRICE_MSG         DB '   Price: $'
CORRUPT_MSG       DB ' -- SKIPPED (structurally corrupted)$'
PRICE_CORRUPT_MSG DB 'CORRUPTED (0xFFFF)$'
NEWLINE           DB 13,10,'$'

TOTAL_MSG            DB 13,10,'Total records scanned : $'
VALID_MSG            DB 13,10,'Valid items counted   : $'
CORRUPTED_MSG        DB 13,10,'Structurally corrupted: $'
PRICE_CORRUPTED_MSG  DB 13,10,'Price-corrupted items : $'
SUM_MSG              DB 13,10,'Sum of valid prices   : $'
AVG_MSG              DB 13,10,'Average valid price   : $'

HEXDUMP_HDR   DB 13,10,13,10,'--- HEX DUMP OF DATA SEGMENT ---',13,10,'$'

SEARCH_PROMPT DB 13,10,13,10,'Enter item name to search (exactly 6 chars, ENTER to skip): $'
FOUND_MSG     DB 13,10,'MATCH FOUND -> Name: $'
NOTFOUND_MSG  DB 13,10,'Item not found.$'

item_count           DB 0
valid_count          DB 0
corrupted_count      DB 0
price_corrupted_count DB 0
price_sum_lo         DW 0        ; 32-bit sum, split into two words to avoid
price_sum_hi         DW 0        ; 16-bit overflow (max sum here exceeds 65535)

; Buffered-input structure for INT 21h / AH=0AH:
;   byte0 = max chars allowed, byte1 = DOS fills in actual count,
;   byte2.. = typed characters (NOT null terminated)
input_buf DB 8, 0, 8 DUP('$')

.CODE
START:
    MOV AX, @DATA
    MOV DS, AX

    LEA DX, HEADER_MSG
    MOV AH, 09H
    INT 21H

    CALL PROCESS_ALL        ; Phase 2 + Phase 3 item #2: main loop, validation
    CALL DISPLAY_STATS      ; Phase 3 item #3: summary statistics
    CALL HEX_DUMP           ; Phase 3 item #4: hex dump
    CALL SEARCH_ITEM        ; Phase 3 item #1: search by name

    MOV AH, 4CH
    INT 21H

; ============================================================
; PROCESS_ALL
; Loops through every record, validates it, displays name+price,
; and updates all the running counters/sum.
; Addressing modes used: register-indirect [SI], indexed [SI+6],
; immediate, direct memory (counters).
; ============================================================
PROCESS_ALL PROC
    MOV SI, OFFSET InventoryData
    MOV CX, TOTAL_RECORDS

PROCESS_LOOP:
    INC item_count

    CMP BYTE PTR [SI], 00H          ; structural-corruption check
    JE MARK_STRUCT_CORRUPT

    LEA DX, ITEM_MSG
    MOV AH, 09H
    INT 21H

    PUSH CX                         ; save outer record counter
    MOV CX, NAME_LEN
    MOV BX, SI
PRINT_NAME_LOOP:
    MOV DL, [BX]
    MOV AH, 02H
    INT 21H
    INC BX
    LOOP PRINT_NAME_LOOP
    POP CX                          ; restore outer record counter

    MOV AX, [SI+6]                  ; price (indexed addressing)
    CMP AX, 0FFFFH                  ; price-corruption check
    JE MARK_PRICE_CORRUPT

    PUSH AX                         ; save price -- MOV AH,09H below would clobber it
    LEA DX, PRICE_MSG
    MOV AH, 09H
    INT 21H
    POP AX                          ; restore price before printing/summing it
    CALL DECIMAL_OUT

    ADD price_sum_lo, AX
    JNC NO_SUM_CARRY
    INC price_sum_hi
NO_SUM_CARRY:
    INC valid_count
    JMP RECORD_DONE

MARK_PRICE_CORRUPT:
    LEA DX, PRICE_MSG
    MOV AH, 09H
    INT 21H
    LEA DX, PRICE_CORRUPT_MSG
    MOV AH, 09H
    INT 21H
    INC price_corrupted_count
    JMP RECORD_DONE

MARK_STRUCT_CORRUPT:
    LEA DX, ITEM_MSG
    MOV AH, 09H
    INT 21H
    LEA DX, CORRUPT_MSG
    MOV AH, 09H
    INT 21H
    INC corrupted_count

RECORD_DONE:
    ADD SI, RECORD_SIZE
    LOOP PROCESS_LOOP
    RET
PROCESS_ALL ENDP

; ============================================================
; DISPLAY_STATS
; Prints totals and the rounded average of valid prices.
; ============================================================
DISPLAY_STATS PROC
    LEA DX, TOTAL_MSG
    MOV AH, 09H
    INT 21H
    MOV AL, item_count
    MOV AH, 0
    CALL DECIMAL_OUT

    LEA DX, VALID_MSG
    MOV AH, 09H
    INT 21H
    MOV AL, valid_count
    MOV AH, 0
    CALL DECIMAL_OUT

    LEA DX, CORRUPTED_MSG
    MOV AH, 09H
    INT 21H
    MOV AL, corrupted_count
    MOV AH, 0
    CALL DECIMAL_OUT

    LEA DX, PRICE_CORRUPTED_MSG
    MOV AH, 09H
    INT 21H
    MOV AL, price_corrupted_count
    MOV AH, 0
    CALL DECIMAL_OUT

    LEA DX, SUM_MSG
    MOV AH, 09H
    INT 21H
    MOV AX, price_sum_lo
    MOV DX, price_sum_hi
    CALL DECIMAL_OUT32

    LEA DX, AVG_MSG
    MOV AH, 09H
    INT 21H

    CMP valid_count, 0
    JE AVG_IS_ZERO

    MOV AX, price_sum_lo
    MOV DX, price_sum_hi
    MOV BL, valid_count
    MOV BH, 0
    DIV BX                   ; AX = quotient, DX = remainder
    SHL DX, 1                ; round to nearest: if remainder*2 >= divisor, round up
    CMP DX, BX
    JB AVG_NO_ROUND
    INC AX
AVG_NO_ROUND:
    CALL DECIMAL_OUT
    JMP AVG_DONE

AVG_IS_ZERO:
    MOV AX, 0
    CALL DECIMAL_OUT

AVG_DONE:
    RET
DISPLAY_STATS ENDP

; ============================================================
; HEX_DUMP
; Dumps the whole raw data segment, 8 bytes per line, using
; HEX_BYTE for each byte.
; ============================================================
HEX_DUMP PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI

    LEA DX, HEXDUMP_HDR
    MOV AH, 09H
    INT 21H

    MOV SI, OFFSET InventoryData
    MOV CX, TOTAL_BYTES
    MOV BX, 0                ; column counter

HEXDUMP_LOOP:
    MOV AL, [SI]
    CALL HEX_BYTE
    MOV DL, ' '
    MOV AH, 02H
    INT 21H

    INC SI
    INC BX
    CMP BX, RECORD_SIZE
    JNE HEXDUMP_CONT
    CALL NEWLINE_PROC
    MOV BX, 0
HEXDUMP_CONT:
    LOOP HEXDUMP_LOOP

    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
HEX_DUMP ENDP

; ============================================================
; SEARCH_ITEM
; Prompts for a 6-character name and linearly scans all records.
; ============================================================
SEARCH_ITEM PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    LEA DX, SEARCH_PROMPT
    MOV AH, 09H
    INT 21H

    LEA DX, input_buf
    MOV AH, 0AH
    INT 21H
    CALL NEWLINE_PROC

    MOV AL, input_buf+1      ; number of characters actually typed
    CMP AL, 0
    JE SEARCH_DONE           ; user pressed Enter -> skip searching

    CMP AL, NAME_LEN
    JNE SEARCH_NOTFOUND      ; must be exactly 6 chars to compare against names

    MOV SI, OFFSET InventoryData
    MOV CX, TOTAL_RECORDS

SEARCH_LOOP:
    MOV DI, OFFSET input_buf+2
    MOV BX, SI
    PUSH CX
    MOV CX, NAME_LEN
COMPARE_LOOP:
    MOV AL, [BX]
    MOV AH, [DI]
    CMP AL, AH
    JNE COMPARE_FAIL
    INC BX
    INC DI
    LOOP COMPARE_LOOP
    POP CX
    JMP SEARCH_FOUND          ; all 6 characters matched

COMPARE_FAIL:
    POP CX
    ADD SI, RECORD_SIZE
    LOOP SEARCH_LOOP
    JMP SEARCH_NOTFOUND

SEARCH_FOUND:
    LEA DX, FOUND_MSG
    MOV AH, 09H
    INT 21H

    MOV CX, NAME_LEN
    MOV BX, SI
PRINT_FOUND_NAME:
    MOV DL, [BX]
    MOV AH, 02H
    INT 21H
    INC BX
    LOOP PRINT_FOUND_NAME

    LEA DX, PRICE_MSG
    MOV AH, 09H
    INT 21H
    MOV AX, [SI+6]
    CMP AX, 0FFFFH
    JE FOUND_PRICE_CORRUPT
    CALL DECIMAL_OUT
    JMP SEARCH_DONE
FOUND_PRICE_CORRUPT:
    LEA DX, PRICE_CORRUPT_MSG
    MOV AH, 09H
    INT 21H
    JMP SEARCH_DONE

SEARCH_NOTFOUND:
    LEA DX, NOTFOUND_MSG
    MOV AH, 09H
    INT 21H

SEARCH_DONE:
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
SEARCH_ITEM ENDP

; ============================================================
; NEWLINE_PROC - prints CR/LF
; ============================================================
NEWLINE_PROC PROC
    PUSH AX
    PUSH DX
    LEA DX, NEWLINE
    MOV AH, 09H
    INT 21H
    POP DX
    POP AX
    RET
NEWLINE_PROC ENDP

; ============================================================
; HEX_BYTE - prints AL as a 2-digit hex string (e.g. 4EH -> "4E")
; ============================================================
HEX_BYTE PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX

    MOV BL, AL
    MOV CL, 4
    SHR AL, CL             ; high nibble
    CALL PRINT_NIBBLE

    MOV AL, BL
    AND AL, 0FH            ; low nibble
    CALL PRINT_NIBBLE

    POP DX
    POP CX
    POP BX
    POP AX
    RET
HEX_BYTE ENDP

PRINT_NIBBLE PROC
    ; Input: AL = 0-15, prints the matching hex character
    CMP AL, 9
    JLE NIBBLE_IS_DIGIT
    ADD AL, 'A'-10
    JMP PRINT_NIBBLE_CHAR
NIBBLE_IS_DIGIT:
    ADD AL, '0'
PRINT_NIBBLE_CHAR:
    MOV DL, AL
    MOV AH, 02H
    INT 21H
    RET
PRINT_NIBBLE ENDP

; ============================================================
; DECIMAL_OUT - prints AX (unsigned 16-bit) as a decimal number
; ============================================================
DECIMAL_OUT PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX

    MOV CX, 0
    CMP AX, 0
    JNE DEC_CONVERT
    MOV DL, '0'
    MOV AH, 02H
    INT 21H
    JMP DEC_DONE

DEC_CONVERT:
    MOV BX, 10
DEC_DIVIDE:
    CMP AX, 0
    JE DEC_PRINT
    XOR DX, DX
    DIV BX               ; AX = AX/10, DX = remainder (next digit)
    PUSH DX
    INC CX
    JMP DEC_DIVIDE

DEC_PRINT:
    CMP CX, 0
    JE DEC_DONE
    POP DX
    ADD DL, '0'
    MOV AH, 02H
    INT 21H
    DEC CX
    JMP DEC_PRINT

DEC_DONE:
    POP DX
    POP CX
    POP BX
    POP AX
    RET
DECIMAL_OUT ENDP

; ============================================================
; DECIMAL_OUT32 - prints DX:AX (unsigned 32-bit) as decimal.
; Only the FIRST division needs the true 32-bit dividend; after
; one divide-by-10, the quotient is guaranteed to fit in 16 bits,
; so every division after that reuses the same logic as DECIMAL_OUT.
; ============================================================
DECIMAL_OUT32 PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX

    MOV CX, 0
    MOV BX, 10

    CMP DX, 0
    JNE VAL32_NONZERO
    CMP AX, 0
    JNE VAL32_NONZERO
    MOV DL, '0'
    MOV AH, 02H
    INT 21H
    JMP DEC32_DONE

VAL32_NONZERO:
DEC32_LOOP:
    CMP DX, 0
    JNE DEC32_BIGDIV        ; high word still nonzero -> true 32-bit divide
    CMP AX, 0
    JE DEC32_PRINT
    DIV BX                  ; plain 16-bit divide (DX already 0)
    PUSH DX
    INC CX
    JMP DEC32_LOOP

DEC32_BIGDIV:
    DIV BX                  ; DX:AX / 10 -> quotient AX, remainder DX (0-9)
    PUSH DX
    INC CX
    MOV DX, 0                ; quotient in AX now fits in 16 bits alone
    JMP DEC32_LOOP

DEC32_PRINT:
    CMP CX, 0
    JE DEC32_DONE
    POP DX
    ADD DL, '0'
    MOV AH, 02H
    INT 21H
    DEC CX
    JMP DEC32_PRINT

DEC32_DONE:
    POP DX
    POP CX
    POP BX
    POP AX
    RET
DECIMAL_OUT32 ENDP

END START
