[org 0x0100]
		jmp start

; CODE FOR SMART PARKING LOT MANAGER

;constants

SLOT_COUNT  equ 25
QUEUE_SIZE  equ 10
RECORD_SIZE equ 6

CAR   equ 1
BIKE  equ 2
LARGE equ 3

CAR_RATE   equ 20
BIKE_RATE  equ 10
LARGE_RATE equ 40

; parking statuses where:
; 0 = Empty, 1 = Occupied

slotStatus: times SLOT_COUNT db 0

; Record:
; +0 = Vehicle ID (word)
; +2 = Vehicle Type
; +3 = Priority
; +4 = Entry Time (word)

slotRecords: times SLOT_COUNT*RECORD_SIZE db 0

; current vehicle

currentID:
    dw 0

currentType:
    db 0

currentPriority:
    db 0

currentEntry:
    dw 0

; clock for current vehicle

currentTime:
    dw 0

; waiting queue

queueRecords:
    times QUEUE_SIZE*RECORD_SIZE db 0

queueFront:
    db 0

queueRear:
    db 0

queueCount:
    db 0

; temp variables

tempID:
    dw 0

tempIndex:
    dw 0

tempDest:
    dw 0

tempSrc:
    dw 0

targetSlot:
    dw 0

lastDuration:
    dw 0

lastFee:
    dw 0

result:
    db 0

; result legend:
; 1 = Parked successfully
; 2 = Added to waiting queue
; 3 = Duplicate ID
; 4 = Queue full
; 5 = Invalid vehicle type
; 6 = Vehicle not found



; FIND FREE SLOT
;
; INPUT:
; currentType = 1, 2, or 3
;
; OUTPUT:
; AX = free slot number (if found warna AX = FFFFh)
;
; Car:   0-9
; Bike:  10-19
; Large: 20-24

FindFreeSlot:
    push bx
    push cx
    push dx

    mov bx, 0
    mov cx, 0

    cmp byte [currentType], CAR
    je FFS_car

    cmp byte [currentType], BIKE
    je FFS_bike

    cmp byte [currentType], LARGE
    je FFS_large

    jmp FFS_not_found

FFS_car:
    mov bx, 0
    mov cx, 10
    jmp FFS_search

FFS_bike:
    mov bx, 10
    mov cx, 10
    jmp FFS_search

FFS_large:
    mov bx, 20
    mov cx, 5

FFS_search:
    cmp byte [slotStatus+bx], 0
    je FFS_found

    inc bx
    loop FFS_search

FFS_not_found:
    mov ax, 0FFFFh
    jmp FFS_exit

FFS_found:
    mov ax, bx

FFS_exit:
    pop dx
    pop cx
    pop bx
    ret


; FIND PLATE / VEHICLE ID
;
; INPUT:
; DS:SI = address of 2-byte vehicle ID
;
; OUTPUT:
; AX = 1 if found or else 0
;
; BX = slot index (if parked), FFFEh if in queue, FFFFh if not found

FindPlate:
    push cx
    push dx
    push si
    push di
    push bp

    ; Save requested ID

    mov ax, [si]
    mov [tempID], ax

    ; Search parking slots

    xor bx, bx

FP_slot_loop:
	cmp bx, SLOT_COUNT
    jae FP_queue_start

    cmp byte [slotStatus+bx], 0
    je FP_next_slot

    ; Calculate slot record address

    mov ax, bx
    mov cx, RECORD_SIZE
    mul cx

    mov si, ax
    add si, slotRecords

    ; Compare ID

    mov ax, [si]
    cmp ax, [tempID]
    je FP_slot_found

FP_next_slot:
    inc bx
    jmp FP_slot_loop

FP_slot_found:
    mov ax, 1
    jmp FP_exit

    ; Search waiting queue

FP_queue_start:
    xor bp, bp

FP_queue_loop:
    cmp bp, 0
    ; No special handling required
    mov ax, 0
    mov al, [queueCount]
    cmp bp, ax
    jae FP_not_found
    ; Physical index = front + logical index
    xor dx, dx
    mov dl, [queueFront]
    add dx, bp
    cmp dx, QUEUE_SIZE
    jb FP_queue_index
    sub dx, QUEUE_SIZE

FP_queue_index:
    ; Calculate queue record address
    mov ax, dx
    mov cx, RECORD_SIZE
    mul cx

    mov si, ax
    add si, queueRecords

    ; Compare ID

    mov ax, [si]
    cmp ax, [tempID]
    je FP_queue_found

    inc bp
    jmp FP_queue_loop

FP_queue_found:
    mov ax, 1
    mov bx, 0FFFEh
    jmp FP_exit

FP_not_found:
    xor ax, ax
    mov bx, 0FFFFh

FP_exit:
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    ret

; PARK VEHICLE
;
; INPUT:
; currentID
; currentType
; currentPriority
;
; OUTPUT:
; result legend:
; 1 = Parked
; 2 = Waiting
; 3 = Duplicate ID
; 4 = Queue full
; 5 = Invalid type

ParkVehicle:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    ; Validate vehicle ID

    cmp word [currentID], 1
    jb PV_invalid

    cmp word [currentID], 9999
    ja PV_invalid

    ; Validate type

    cmp byte [currentType], CAR
    je PV_check_priority

    cmp byte [currentType], BIKE
    je PV_check_priority

    cmp byte [currentType], LARGE
    jne PV_invalid

PV_check_priority:
    cmp byte [currentPriority], 1
    ja PV_invalid

    ; Check duplicate ID

    mov si, currentID
    call FindPlate

    cmp ax, 1
    je PV_duplicate

    ; Find compatible slot

    call FindFreeSlot

    cmp ax, 0FFFFh
    je PV_waiting

    mov bx, ax

    ; Set entry time

    mov ax, [currentTime]
    mov [currentEntry], ax

    ; Mark occupied

    mov byte [slotStatus+bx], 1

    ; Calculate record address

    mov ax, bx
    mov cx, RECORD_SIZE
    mul cx

    mov di, ax
    add di, slotRecords

    ; Store ID

    mov ax, [currentID]
    mov [di], ax
    add di, 2

    ; Store vehicle type

    mov al, [currentType]
    mov [di], al
    inc di

    ; Store priority

    mov al, [currentPriority]
    mov [di], al
    inc di

    ; Store entry time

    mov ax, [currentEntry]
    mov [di], ax

    mov byte [result], 1
    jmp PV_exit

PV_waiting:
    ; Add vehicle to waiting queue

    call Enqueue

    cmp ax, 1
    je PV_queued

    mov byte [result], 4
    jmp PV_exit

PV_queued:
    mov byte [result], 2
    jmp PV_exit

PV_duplicate:
    mov byte [result], 3
    jmp PV_exit

PV_invalid:
    mov byte [result], 5

PV_exit:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ENQUEUE
;
; Adds current vehicle to circular queue.
;
; OUTPUT:
; AX = 1 success
; AX = 0 queue full

Enqueue:
    push bx
    push cx
    push dx
    push si
    push di

    cmp byte [queueCount], QUEUE_SIZE
    jae EN_full

    ; Calculate rear address

    xor ax, ax
    mov al, [queueRear]

    mov cx, RECORD_SIZE
    mul cx

    mov di, ax
    add di, queueRecords

    ; Store ID

    mov ax, [currentID]
    mov [di], ax
    add di, 2

    ; Store type

    mov al, [currentType]
    mov [di], al
    inc di

    ; Store priority

    mov al, [currentPriority]
    mov [di], al
    inc di

    ; Store time

    mov ax, [currentTime]
    mov [di], ax

    ; Advance rear pointer

    inc byte [queueRear]

    cmp byte [queueRear], QUEUE_SIZE
    jb EN_increment

    mov byte [queueRear], 0

EN_increment:
    inc byte [queueCount]

    mov ax, 1
    jmp EN_exit

EN_full:
    xor ax, ax

EN_exit:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    ret

; DEQUEUE
;
; Removes oldest waiting vehicle.
;
; OUTPUT:
; currentID
; currentType
; currentPriority
; currentEntry
;
; AX = 1 success
; AX = 0 queue empty

Dequeue:
    push bx
    push cx
    push si
    push di

    cmp byte [queueCount], 0
    je DQ_empty

    ; Calculate front address

    xor ax, ax
    mov al, [queueFront]

    mov cx, RECORD_SIZE
    mul cx

    mov si, ax
    add si, queueRecords

    ; Copy complete record

    mov di, currentID
    mov cx, RECORD_SIZE

DQ_copy:
    mov al, [si]
    mov [di], al
    inc si
    inc di
    loop DQ_copy

    ; Advance front

    inc byte [queueFront]

    cmp byte [queueFront], QUEUE_SIZE
    jb DQ_decrement

    mov byte [queueFront], 0

DQ_decrement:
    dec byte [queueCount]

    mov ax, 1
    jmp DQ_exit

DQ_empty:
    xor ax, ax

DQ_exit:
    pop di
    pop si
    pop bx
    ret


; DEQUEUE PRIORITY
;
; INPUT:
; currentType = required vehicle type
;
; Selects first compatible priority vehicle.
; If none exists, selects first compatible
; normal vehicle.
;
; Preserves order of remaining queue entries.
;
; OUTPUT:
; currentID, currentType, currentPriority,
; currentEntry
;
; AX = 1 if success or else 0

DequeuePriority:
    push bx
    push cx
    push dx
    push si
    push di
    push bp

    cmp byte [queueCount], 0
    je DP_empty

    ; Save requested type

    mov al, [currentType]
    mov [tempDest], al

    ; First pass: priority vehicles

    xor bp, bp

DP_priority_search:
    xor ax, ax
    mov al, [queueCount]

    cmp bp, ax
    jae DP_normal_start

    ; Physical queue index

    xor dx, dx
    mov dl, [queueFront]
    add dx, bp

    cmp dx, QUEUE_SIZE
    jb DP_priority_index

    sub dx, QUEUE_SIZE

DP_priority_index:
    mov ax, dx
    mov cx, RECORD_SIZE
    mul cx

    mov si, ax
    add si, queueRecords

    ; Check vehicle type

    mov al, [si+2]
    cmp al, [tempDest]
    jne DP_priority_next

    ; Check priority

    cmp byte [si+3], 1
    je DP_selected

DP_priority_next:
    inc bp
    jmp DP_priority_search


; Second pass: normal vehicles

DP_normal_start:
    xor bp, bp

DP_normal_search:
    xor ax, ax
    mov al, [queueCount]

    cmp bp, ax
    jae DP_empty

    ; Calculate physical index

    xor dx, dx
    mov dl, [queueFront]
    add dx, bp

    cmp dx, QUEUE_SIZE
    jb DP_normal_index

    sub dx, QUEUE_SIZE

DP_normal_index:
    mov ax, dx
    mov cx, RECORD_SIZE
    mul cx

    mov si, ax
    add si, queueRecords

    ; Check vehicle type

    mov al, [si+2]
    cmp al, [tempDest]
    jne DP_normal_next

    ; Must be normal priority

    cmp byte [si+3], 0
    je DP_selected

DP_normal_next:
    inc bp
    jmp DP_normal_search


; Matching queue entry selected
DP_selected:
    ; Save complete record

    mov di, currentID
    mov cx, RECORD_SIZE

DP_save:
    mov al, [si]
    mov [di], al
    inc si
    inc di
    loop DP_save

    ; Remove selected logical position.
    ; Shift subsequent entries one position left.

    mov [tempIndex], bp

DP_shift:
    xor ax, ax
    mov al, [queueCount]
    dec ax

    cmp [tempIndex], ax
    jae DP_shift_done

    ; Destination physical index:
    ; (front + tempIndex) modulo 10

    xor ax, ax
    mov al, [queueFront]
    add ax, [tempIndex]

    cmp ax, QUEUE_SIZE
    jb DP_dest_ready

    sub ax, QUEUE_SIZE

DP_dest_ready:
    mov [tempDest], ax

    ; Source physical index:
    ; (destination + 1) modulo 10

    inc ax

    cmp ax, QUEUE_SIZE
    jb DP_src_ready

    sub ax, QUEUE_SIZE

DP_src_ready:
    mov [tempSrc], ax

    ; Destination record address

    mov ax, [tempDest]
    mov cx, RECORD_SIZE
    mul cx

    mov di, ax
    add di, queueRecords

    ; Source record address

    mov ax, [tempSrc]
    mov cx, RECORD_SIZE
    mul cx

    mov si, ax
    add si, queueRecords

    ; Copy record

    mov cx, RECORD_SIZE

DP_move:
    mov al, [si]
    mov [di], al
    inc si
    inc di
    loop DP_move

    inc word [tempIndex]
    jmp DP_shift

DP_shift_done:
    ; Decrease queue count

    dec byte [queueCount]

    ; Rear moves backward circularly

    cmp byte [queueRear], 0
    jne DP_rear_decrement

    mov byte [queueRear], QUEUE_SIZE

DP_rear_decrement:
    dec byte [queueRear]

    mov ax, 1
    jmp DP_exit

DP_empty:
    xor ax, ax

DP_exit:
    pop bp
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    ret

; UNPARK VEHICLE
;
; INPUT:
; DS:SI = address of 2-byte vehicle ID
;
; OUTPUT:
; AX = parking fee
; AX = FFFFh if vehicle not found
;
; result:
; 1 = success
; 6 = not found
;
; lastDuration = minutes parked
; lastFee = calculated fee

UnparkVehicle:
    push bx
    push cx
    push dx
    push si
    push di

    ; Save requested ID

    mov ax, [si]
    mov [tempID], ax

    ; Search parking slots

    xor bx, bx

UV_search:
    cmp bx, SLOT_COUNT
    jae UV_not_found

    cmp byte [slotStatus+bx], 0
    je UV_next

    ; Calculate record address

    mov ax, bx
    mov cx, RECORD_SIZE
    mul cx

    mov di, ax
    add di, slotRecords

    ; Compare ID

    mov ax, [di]
    cmp ax, [tempID]
    je UV_found

UV_next:
    inc bx
    jmp UV_search



; Vehicle found

UV_found:
    ; Save slot number

    mov [targetSlot], bx

    ; Read vehicle information

    mov ax, [di+4]
    mov [lastDuration], ax

    mov al, [di+2]
    mov [currentType], al

    ; Calculate duration:
    ; currentTime - entryTime

    mov ax, [currentTime]
    sub ax, [di+4]

    ; Prevent negative duration

    jnc UV_duration_ok

    xor ax, ax

UV_duration_ok:
    mov [lastDuration], ax

    ; Calculate billable hours:
    ; Divide by 60.
    ; Add one if remainder is nonzero.
    ; Minimum is one hour.

    xor dx, dx
    mov bx, 60
    div bx

    cmp dx, 0
    je UV_hours_ready

    inc ax

UV_hours_ready:
    cmp ax, 1
    jae UV_rate

    mov ax, 1

UV_rate:
    ; Select hourly rate

    mov bl, CAR_RATE

    cmp byte [currentType], CAR
    je UV_calculate

    mov bl, BIKE_RATE

    cmp byte [currentType], BIKE
    je UV_calculate

    mov bl, LARGE_RATE

UV_calculate:
    xor bh, bh
    mul bx

    ; AX = final fee

    mov [lastFee], ax

    ; Clear parking occupancy

    mov bx, [targetSlot]
    mov byte [slotStatus+bx], 0

    ; Clear parking record

    mov ax, bx
    mov cx, RECORD_SIZE
    mul cx

    mov di, ax
    add di, slotRecords

    mov cx, RECORD_SIZE
    xor al, al

UV_clear:
    mov [di], al
    inc di
    loop UV_clear

    ; Automatically promote waiting vehicle

    call PromoteFromQueue

    mov ax, [lastFee]
    mov byte [result], 1

    jmp UV_exit


UV_not_found:
    mov byte [result], 6
    mov ax, 0FFFFh

UV_exit:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    ret

; PROMOTE FROM QUEUE
;
; Called after every successful exit.
;
; Uses the freed slot's vehicle zone.
; Priority compatible vehicles are promoted first.

PromoteFromQueue:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    ; Check queue

    cmp byte [queueCount], 0
    je PQ_exit

    ; Determine compatible vehicle type
    ; based on freed slot.

    mov bx, [targetSlot]

    cmp bx, 10
    jb PQ_car

    cmp bx, 20
    jb PQ_bike

    mov byte [currentType], LARGE
    jmp PQ_dequeue

PQ_car:
    mov byte [currentType], CAR
    jmp PQ_dequeue

PQ_bike:
    mov byte [currentType], BIKE

PQ_dequeue:
    ; Select compatible priority vehicle,
    ; otherwise compatible normal vehicle.

    call DequeuePriority

    cmp ax, 1
    jne PQ_exit

    ; Record destination address

    mov ax, [targetSlot]
    mov cx, RECORD_SIZE
    mul cx

    mov di, ax
    add di, slotRecords

    ; Store vehicle ID

    mov ax, [currentID]
    mov [di], ax
    add di, 2

    ; Store type

    mov al, [currentType]
    mov [di], al
    inc di

    ; Store priority

    mov al, [currentPriority]
    mov [di], al
    inc di

    ; Reset entry time to actual parking time

    mov ax, [currentTime]
    mov [currentEntry], ax
    mov [di], ax

    ; Mark slot occupied

    mov bx, [targetSlot]
    mov byte [slotStatus+bx], 1

PQ_exit:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret


HIST_MAX equ 30
HIST_REC equ 10

%define WHT 01h,0Fh
%define GRY 01h,07h
%define GRN 01h,0Ah
%define RED 01h,0Ch
%define YEL 01h,0Eh
%define CYN 01h,0Bh
%define MAG 01h,0Dh

%macro BTOP 1
    db 01h,0Eh,0C9h
    times %1 db 0CDh
    db 0BBh,13,10
%endmacro

%macro BMID 1
    db 01h,0Eh,0CCh
    times %1 db 0CDh
    db 0B9h,13,10
%endmacro

%macro BBOT 1
    db 01h,0Eh,0C8h
    times %1 db 0CDh
    db 0BCh,13,10
%endmacro

%macro BLINE 3
%strlen %%n %1
    db 01h,0Eh,0BAh,01h,%3,%1
    times %2-%%n db ' '
    db 01h,0Eh,0BAh,13,10
%endmacro

%macro BAR 3
%strlen %%n %1
    db 01h,%3,%1
    times %2-%%n db ' '
    db 01h,07h,13,10
%endmacro


start:

MainMenu:
    mov ax, 0003h
    int 10h
    mov dx, strMenu
    call PrintStr
    mov dx, strClock
    mov ax, [currentTime]
    call PrintLine
    mov dx, strChoice
    mov bx, 0
    mov cx, 7
    call Ask
    cmp byte [inputOK], 0
    je MM_pause
    cmp ax, 0
    je MM_quit
    mov bx, ax
    mov ax, 0003h
    int 10h
    shl bx, 1
    call word [menuTab+bx]
MM_pause:
    mov dx, strPause
    call PrintStr
    mov ah, 08h
    int 21h
    jmp MainMenu
MM_quit:
    mov ax, 0003h
    int 10h
    mov dx, strBye
    call PrintStr
    mov ax, 4C00h
    int 21h


PrintChar:
    push ax
    push bx
    push cx
    push dx
    mov al, dl
    cmp al, 13
    je PC_ctl
    cmp al, 10
    je PC_ctl
    mov ah, 09h
    mov bh, 0
    mov bl, [curAttr]
    mov cx, 1
    int 10h
    mov ah, 03h
    int 10h
    inc dl
    mov ah, 02h
    int 10h
    jmp PC_done
PC_ctl:
    mov ah, 0Eh
    mov bh, 0
    int 10h
PC_done:
    pop dx
    pop cx
    pop bx
    pop ax
    ret

PrintStr:
    push ax
    push dx
    push si
    mov si, dx
PS_loop:
    mov dl, [si]
    inc si
    cmp dl, '$'
    je PS_done
    cmp dl, 1
    jne PS_char
    mov al, [si]
    mov [curAttr], al
    inc si
    jmp PS_loop
PS_char:
    call PrintChar
    jmp PS_loop
PS_done:
    pop si
    pop dx
    pop ax
    ret

NewLine:
    push dx
    mov dl, 13
    call PrintChar
    mov dl, 10
    call PrintChar
    pop dx
    ret

PrintNum:
    push ax
    push bx
    push cx
    push dx
    mov bx, 10
    xor cx, cx
PN_div:
    xor dx, dx
    div bx
    push dx
    inc cx
    cmp ax, 0
    jne PN_div
PN_out:
    pop dx
    add dl, '0'
    call PrintChar
    loop PN_out
    pop dx
    pop cx
    pop bx
    pop ax
    ret

PrintNum4:
    push dx
    mov dl, ' '
    cmp ax, 10
    jae PN4_a
    call PrintChar
PN4_a:
    cmp ax, 100
    jae PN4_b
    call PrintChar
PN4_b:
    cmp ax, 1000
    jae PN4_c
    call PrintChar
PN4_c:
    pop dx
    call PrintNum
    ret

GapNum4:
    push dx
    mov dx, strGap
    call PrintStr
    pop dx
    call PrintNum4
    ret

PrintLabel:
    call PrintStr
    call PrintNum
    ret

PrintLine:
    call PrintLabel
    call NewLine
    ret

DrawBar:
    push bx
    push dx
    xor bx, bx
DB_loop:
    mov byte [curAttr], 0Ah
    cmp bx, cx
    jae DB_put
    mov byte [curAttr], 0Ch
DB_put:
    mov dl, 0DBh
    call PrintChar
    inc bx
    cmp bx, SLOT_COUNT
    jb DB_loop
    call NewLine
    pop dx
    pop bx
    ret

ReadNum:
    push bx
    push cx
    push dx
    push si
    push di
    xor cx, cx
    xor si, si
    xor di, di
RN_next:
    mov ah, 01h
    int 21h
    cmp al, 13
    je RN_done
    sub al, '0'
    cmp al, 9
    ja RN_bad
    xor ah, ah
    push ax
    mov ax, cx
    mov bx, 10
    mul bx
    pop bx
    jc RN_bad
    add ax, bx
    jc RN_bad
    mov cx, ax
    inc si
    jmp RN_next
RN_bad:
    mov di, 1
    jmp RN_next
RN_done:
    call NewLine
    mov ax, cx
    mov byte [inputOK], 0
    cmp si, 0
    je RN_exit
    cmp di, 0
    jne RN_exit
    mov byte [inputOK], 1
RN_exit:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    ret

ReadRange:
    call ReadNum
    cmp byte [inputOK], 0
    je RR_done
    cmp ax, bx
    jb RR_bad
    cmp ax, cx
    jbe RR_done
RR_bad:
    mov byte [inputOK], 0
RR_done:
    ret

Ask:
    call PrintStr
    call ReadRange
    cmp byte [inputOK], 0
    jne Ask_ok
    mov dx, strBad
    call PrintStr
Ask_ok:
    ret

PrintTypeName:
    push ax
    push dx
    dec al
    xor ah, ah
    shl ax, 3
    add ax, typeNames
    mov dx, ax
    call PrintStr
    pop dx
    pop ax
    ret

PrintYesNo:
    push ax
    push dx
    xor ah, ah
    mov dl, 6
    mul dl
    add ax, yesNo
    mov dx, ax
    call PrintStr
    pop dx
    pop ax
    ret

RecAddr:
    push ax
    push dx
    mul cx
    add si, ax
    pop dx
    pop ax
    ret

PrintRec:
    push ax
    push dx
    mov dx, strID
    call PrintStr
    mov ax, [si]
    call PrintNum4
    mov dx, strGap
    call PrintStr
    mov al, [si+2]
    call PrintTypeName
    mov dx, strPri
    call PrintStr
    mov al, [si+3]
    call PrintYesNo
    mov dx, strTime
    call PrintStr
    mov ax, [si+4]
    call PrintNum4
    pop dx
    pop ax
    ret


DoEntry:
    mov dx, strAskID
    mov bx, 1
    mov cx, 9999
    call Ask
    cmp byte [inputOK], 0
    je DE_ret
    mov [currentID], ax
    mov dx, strAskType
    mov bx, 1
    mov cx, 3
    call Ask
    cmp byte [inputOK], 0
    je DE_ret
    mov [currentType], al
    mov dx, strAskPri
    mov bx, 0
    mov cx, 1
    call Ask
    cmp byte [inputOK], 0
    je DE_ret
    mov [currentPriority], al

    call ParkVehicle

    xor bx, bx
    mov bl, [result]
    dec bx
    shl bx, 1
    mov dx, [msgTab+bx]
    call PrintStr
    cmp byte [result], 2
    ja DE_ret
    xor ax, ax
    mov al, [queueCount]
    cmp byte [result], 1
    jne DE_num
    mov si, currentID
    call FindPlate
    mov ax, bx
DE_num:
    call PrintNum
    call NewLine
DE_ret:
    ret

DoExit:
    mov dx, strAskID
    mov bx, 1
    mov cx, 9999
    call Ask
    cmp byte [inputOK], 0
    je XT_ret
    mov [exitID], ax
    mov al, [queueCount]
    mov [queueBefore], al

    mov si, exitID
    call UnparkVehicle
    cmp ax, 0FFFFh
    jne XT_found

    mov dx, strNotFound
    mov si, exitID
    call FindPlate
    cmp bx, 0FFFEh
    jne XT_msg
    mov dx, strStillQ
XT_msg:
    call PrintStr
    ret

XT_found:
    mov al, [currentType]
    mov [exitType], al
    call CalcFee
    call ShowReceipt
    call LogExit

    mov al, [queueCount]
    cmp al, [queueBefore]
    jae XT_ret
    mov dx, strPromo1
    mov ax, [currentID]
    call PrintLabel
    mov dx, strPromo2
    mov ax, [targetSlot]
    call PrintLine
XT_ret:
    ret

AdvanceClock:
    mov dx, strAskMin
    mov bx, 0
    mov cx, 1440
    call Ask
    cmp byte [inputOK], 0
    je AC_ret
    add ax, [currentTime]
    jc AC_max
    mov [currentTime], ax
    mov dx, strClockNow
    call PrintLine
    ret
AC_max:
    mov dx, strClockMax
    call PrintStr
AC_ret:
    ret


CalcFee:
    mov ax, [lastDuration]
    xor dx, dx
    mov bx, 60
    div bx
    cmp dx, 0
    je CF_a
    inc ax
CF_a:
    cmp ax, 0
    jne CF_b
    mov ax, 1
CF_b:
    mov [billHours], ax
    xor bx, bx
    mov bl, [exitType]
    dec bx
    shl bx, 1
    mov bx, [rateTab+bx]
    mov [billRate], bx
    mul bx
    mov [calcFee], ax
    ret

LogExit:
    mov ax, [calcFee]
    add [totalRevenue], ax
    jnc LE_a
    mov word [totalRevenue], 0FFFFh
LE_a:
    inc word [servedCount]
    xor bx, bx
    mov bl, [exitType]
    dec bx
    shl bx, 1
    add [revTab+bx], ax

    cmp word [histCount], HIST_MAX
    jae LE_ret
    mov si, histTable
    mov ax, [histCount]
    mov cx, HIST_REC
    call RecAddr
    mov ax, [exitID]
    mov [si], ax
    xor ax, ax
    mov al, [exitType]
    mov [si+2], ax
    mov ax, [currentTime]
    mov [si+6], ax
    sub ax, [lastDuration]
    mov [si+4], ax
    mov ax, [calcFee]
    mov [si+8], ax
    inc word [histCount]
LE_ret:
    ret

ShowReceipt:
    mov dx, strRcTitle
    call PrintStr
    mov dx, strRcID
    mov ax, [exitID]
    call PrintLine
    mov dx, strRcType
    call PrintStr
    mov al, [exitType]
    call PrintTypeName
    call NewLine
    mov dx, strRcSlot
    mov ax, [targetSlot]
    call PrintLine
    mov dx, strRcTime
    mov ax, [lastDuration]
    call PrintLine
    mov dx, strRcHours
    mov ax, [billHours]
    call PrintLine
    mov dx, strRcRate
    mov ax, [billRate]
    call PrintLine
    mov dx, strRcTotal
    mov ax, [calcFee]
    call PrintLine
    mov dx, strRcEnd
    call PrintStr
    ret


ShowZone:
    push ax
    push bx
    push cx
    push di
    mov [zCount], cx
    xor di, di
    call PrintStr
SZ_loop:
    mov byte [curAttr], 4Fh
    cmp byte [slotStatus+bx], 0
    jne SZ_show
    inc di
    mov byte [curAttr], 2Fh
SZ_show:
    mov ax, bx
    call PrintNum4
    mov dx, strCellGap
    call PrintStr
    inc bx
    loop SZ_loop
    mov dx, strFreeLbl
    mov ax, di
    call PrintLabel
    mov dl, '/'
    call PrintChar
    mov ax, [zCount]
    call PrintNum
    call NewLine
    pop di
    pop cx
    pop bx
    pop ax
    ret

DisplayLot:
    mov dx, strLotTitle
    call PrintStr
    mov dx, strZoneCar
    mov bx, 0
    mov cx, 10
    call ShowZone
    mov dx, strZoneBike
    mov bx, 10
    mov cx, 10
    call ShowZone
    mov dx, strZoneLarge
    mov bx, 20
    mov cx, 5
    call ShowZone

    mov dx, strOccTitle
    call PrintStr
    xor di, di
    xor bp, bp
DL_loop:
    cmp byte [slotStatus+di], 0
    je DL_next
    inc bp
    mov dx, strSlot
    call PrintStr
    mov ax, di
    call PrintNum4
    mov si, slotRecords
    mov cx, RECORD_SIZE
    call RecAddr
    call PrintRec
    call NewLine
DL_next:
    inc di
    cmp di, SLOT_COUNT
    jb DL_loop
    cmp bp, 0
    jne DL_ret
    mov dx, strNoneParked
    call PrintStr
DL_ret:
    ret

ShowQueue:
    mov dx, strQTitle
    call PrintStr
    xor di, di
SQ_loop:
    xor ax, ax
    mov al, [queueCount]
    cmp di, ax
    jae SQ_end
    xor ax, ax
    mov al, [queueFront]
    add ax, di
    cmp ax, QUEUE_SIZE
    jb SQ_pos
    sub ax, QUEUE_SIZE
SQ_pos:
    mov si, queueRecords
    mov cx, RECORD_SIZE
    call RecAddr
    mov byte [curAttr], 0Fh
    mov ax, di
    inc ax
    call PrintNum4
    call PrintRec
    call NewLine
    inc di
    jmp SQ_loop
SQ_end:
    cmp di, 0
    jne SQ_ret
    mov dx, strQEmpty
    call PrintStr
SQ_ret:
    ret

ShowRevenue:
    mov dx, strRevTitle
    call PrintStr
    mov dx, strRevCar
    mov ax, [revTab]
    call PrintLine
    mov dx, strRevBike
    mov ax, [revTab+2]
    call PrintLine
    mov dx, strRevLarge
    mov ax, [revTab+4]
    call PrintLine
    mov dx, strRevTotal
    mov ax, [totalRevenue]
    call PrintLine
    mov dx, strServed
    mov ax, [servedCount]
    call PrintLine

    xor bx, bx
    xor cx, cx
SR_loop:
    add cl, [slotStatus+bx]
    inc bx
    cmp bx, SLOT_COUNT
    jb SR_loop
    mov dx, strOccNow
    mov ax, cx
    call PrintLine
    mov dx, strFreeNow
    mov ax, SLOT_COUNT
    sub ax, cx
    call PrintLine
    mov dx, strWaitNow
    xor ax, ax
    mov al, [queueCount]
    call PrintLine
    mov dx, strBarLbl
    call PrintStr
    call DrawBar
    ret

ShowHistory:
    mov dx, strHTitle
    call PrintStr
    xor di, di
SH_loop:
    cmp di, [histCount]
    jae SH_end
    mov si, histTable
    mov ax, di
    mov cx, HIST_REC
    call RecAddr
    mov byte [curAttr], 0Fh
    mov ax, di
    inc ax
    call PrintNum4
    mov ax, [si]
    call GapNum4
    mov dx, strGap
    call PrintStr
    mov al, [si+2]
    call PrintTypeName
    mov dx, strGap
    call PrintStr
    mov ax, [si+4]
    call PrintNum4
    mov ax, [si+6]
    call GapNum4
    mov ax, [si+8]
    call GapNum4
    call NewLine
    inc di
    jmp SH_loop
SH_end:
    cmp di, 0
    jne SH_ret
    mov dx, strHEmpty
    call PrintStr
SH_ret:
    ret


inputOK:      db 1
curAttr:      db 07h
exitID:       dw 0
exitType:     db 0
queueBefore:  db 0
zCount:       dw 0
billHours:    dw 0
billRate:     dw 0
calcFee:      dw 0
totalRevenue: dw 0
servedCount:  dw 0
histCount:    dw 0
revTab:       dw 0, 0, 0
rateTab:      dw CAR_RATE, BIKE_RATE, LARGE_RATE
histTable:    times HIST_MAX*HIST_REC db 0

menuTab:      dw 0, DoEntry, DoExit, DisplayLot, ShowQueue, ShowRevenue, ShowHistory, AdvanceClock
msgTab:       dw strParked, strQueued, strDup, strQFull, strInvalidVeh

typeNames:    db CYN,'Car  $'
              db YEL,'Bike $'
              db MAG,'Large$'
yesNo:        db GRY,'No $'
              db YEL,'Yes$'

strMenu:      db 13,10
              BTOP 41
              BLINE '        SMART PARKING LOT MANAGER', 41, 1Fh
              BMID 41
              BLINE '  1. Vehicle entry (park)', 41, 0Bh
              BLINE '  2. Vehicle exit (pay)', 41, 0Bh
              BLINE '  3. Show parking lot', 41, 0Bh
              BLINE '  4. Show waiting queue', 41, 0Bh
              BLINE '  5. Show revenue and availability', 41, 0Bh
              BLINE '  6. Show history of exited vehicles', 41, 0Bh
              BLINE '  7. Advance clock', 41, 0Bh
              BLINE '  0. Quit', 41, 0Ch
              BBOT 41
              db '$'
strClock:     db CYN,' Clock (min) : ',YEL,'$'
strChoice:    db CYN,' Enter choice (0-7): ',WHT,'$'
strBad:       db RED,' Invalid input! Please try again.',13,10,'$'
strPause:     db GRY,13,10,' Press any key to continue...$'
strBye:       db GRN,13,10,' Goodbye! Thank you for using Smart Parking.',13,10,'$'

strAskID:     db CYN,' Vehicle ID (1-9999): ',WHT,'$'
strAskType:   db CYN,' Type (1=Car, 2=Bike, 3=Large): ',WHT,'$'
strAskPri:    db CYN,' Priority vehicle? (0=No, 1=Yes): ',WHT,'$'
strAskMin:    db CYN,' Minutes to advance (0-1440): ',WHT,'$'
strParked:    db GRN,' -> Vehicle parked in slot ',WHT,'$'
strQueued:    db YEL,' -> No free slot. Added to waiting queue, position ',WHT,'$'
strDup:       db RED,' -> This vehicle ID is already in the system!',13,10,'$'
strQFull:     db RED,' -> Waiting queue is FULL. Vehicle rejected.',13,10,'$'
strInvalidVeh:db RED,' -> Invalid vehicle data.',13,10,'$'
strNotFound:  db RED,' -> No such vehicle in the parking lot.',13,10,'$'
strStillQ:    db YEL,' -> That vehicle is still waiting in the queue.',13,10,'$'
strPromo1:    db GRN,' -> Waiting vehicle ',WHT,'$'
strPromo2:    db GRN,' moved from the queue into slot ',WHT,'$'
strClockNow:  db GRN,' Clock is now (min): ',WHT,'$'
strClockMax:  db RED,' Clock limit reached. Not changed.',13,10,'$'

strRcTitle:   db 13,10
              BAR '           * RECEIPT *', 33, 2Fh
              db '$'
strRcID:      db CYN,' Vehicle ID      : ',WHT,'$'
strRcType:    db CYN,' Vehicle type    : ',WHT,'$'
strRcSlot:    db CYN,' Slot freed      : ',WHT,'$'
strRcTime:    db CYN,' Time parked(min): ',WHT,'$'
strRcHours:   db CYN,' Billed hours    : ',WHT,'$'
strRcRate:    db CYN,' Rate per hour Rs: ',WHT,'$'
strRcTotal:   db YEL,' TOTAL FEE Rs    : ',GRN,'$'
strRcEnd:     db YEL
              times 33 db 0CDh
              db 13,10,'$'

strLotTitle:  db 13,10
              BAR '            PARKING LOT', 50, 1Fh
              db WHT,' Legend: ',01h,2Fh,' free ',01h,07h,' ',01h,4Fh,' occupied ',01h,07h,13,10,13,10,'$'
strZoneCar:   db CYN,' Cars  0-9   : $'
strZoneBike:  db YEL,' Bike 10-19  : $'
strZoneLarge: db MAG,' Large 20-24 : $'
strCellGap:   db GRY,' $'
strFreeLbl:   db GRY,'  free ',WHT,'$'
strOccTitle:  db 13,10
              BAR ' Parked vehicles', 50, 1Fh
              db '$'
strNoneParked:db GRY,'   (no vehicles are parked)',13,10,'$'
strSlot:      db CYN,'   Slot ',WHT,'$'
strID:        db CYN,'  ID ',WHT,'$'
strGap:       db WHT,'  $'
strPri:       db CYN,'  Priority: ',WHT,'$'
strTime:      db CYN,'  Time: ',WHT,'$'

strQTitle:    db 13,10
              BAR '        WAITING QUEUE (front first)', 50, 1Fh
              db '$'
strQEmpty:    db GRY,'   (queue is empty)',13,10,'$'

strRevTitle:  db 13,10
              BAR '        REVENUE AND AVAILABILITY', 40, 1Fh
              db '$'
strRevCar:    db CYN,' Cars revenue Rs  : ',GRN,'$'
strRevBike:   db YEL,' Bikes revenue Rs : ',GRN,'$'
strRevLarge:  db MAG,' Large revenue Rs : ',GRN,'$'
strRevTotal:  db WHT,' TOTAL REVENUE Rs : ',GRN,'$'
strServed:    db CYN,' Vehicles served  : ',WHT,'$'
strOccNow:    db CYN,' Occupied slots   : ',RED,'$'
strFreeNow:   db CYN,' Free slots       : ',GRN,'$'
strWaitNow:   db CYN,' Waiting vehicles : ',YEL,'$'
strBarLbl:    db CYN,' Occupancy        : $'

strHTitle:    db 13,10
              BAR '  No    ID  Type     In   Out  Fee(Rs)', 40, 1Fh
              db '$'
strHEmpty:    db GRY,'   (no vehicle has exited yet)',13,10,'$'