; asmzip
; Copyright (c) 2027 Tine Samir
; MIT License

        INCLUDE macros.inc

        IMPORT CreateFileA
        IMPORT WriteFile
        IMPORT ReadFile
        IMPORT CloseHandle
        IMPORT DeleteFileA
        IMPORT GetFileAttributesA
        IMPORT GetFileTime
        IMPORT asmzip_reader_entry
        IMPORT asmzip_entry_open
        IMPORT asmzip_entry_read
        IMPORT asmzip_entry_close
        IMPORT asmzip_entry_begin
        IMPORT asmzip_entry_write
        IMPORT asmzip_entry_end
        IMPORT asmzip_writer_fail

        AREA |.text|, CODE, READONLY, ALIGN=2

INFO_ISDIR EQU 56
EO_STRUCT EQU 0

GENERIC_READ EQU 0x80000000
GENERIC_WRITE EQU 0x40000000
FILE_SHARE_ALL EQU 7
CREATE_ALWAYS EQU 2
OPEN_EXISTING EQU 3
FILE_ATTRIBUTE_NORMAL EQU 0x80
INVALID_FILE_ATTRIBUTES EQU -1
FILE_ATTRIBUTE_DIRECTORY EQU 0x10
FILE_ATTRIBUTE_REPARSE_POINT EQU 0x400
CHUNK EQU 16384

FR_INFO EQU 64
FR_PRODUCED EQU 128
FR_STATUS EQU 136
FR_OFF EQU 140
FR_HANDLE EQU 144
FR_WRITTEN EQU 152
FR_BUF EQU 160

FW_EO EQU 80
FW_FT EQU 104
FW_STATUS EQU 112
FW_READ EQU 116
FW_HANDLE EQU 120
FW_BUF EQU 128


        ALIGN 4
; -----| convert a unix time to MS-DOS time and date
; x0 = seconds; returns w0 = dos time, w1 = dos date (clamped to 1980..2107)
unix_to_dos
        cmp x0, #0
        bge Lud_pos
        mov x0, #0
Lud_pos
        MOV64 x9, 4354819198
        cmp x0, x9
        bls Lud_in_range
        mov x0, x9
Lud_in_range
        MOV64 x10, 86400
        udiv x11, x0, x10
        msub x12, x11, x10, x0
        cmp x11, #3652
        blo Lud_1980
        sub x11, x11, #3652
        MOV64 x13, 3600
        udiv x14, x12, x13
        msub x15, x14, x13, x12
        mov x16, #60
        udiv x17, x15, x16
        msub x8, x17, x16, x15
        mov x9, #1980
Lud_year
        mov x10, #0
        tst x9, #3
        bne Lud_no_leap
        cmp x9, #2100
        beq Lud_no_leap
        mov x10, #1
Lud_no_leap
        add x12, x10, #365
        cmp x11, x12
        blo Lud_year_ok
        sub x11, x11, x12
        add x9, x9, #1
        b Lud_year
Lud_year_ok
        LOAD_ADDR x15, asmzip_month_len
        mov x13, #0
Lud_month
        add x0, x15, x13
        ldrb w16, [x0]
        cmp x13, #1
        bne Lud_not_feb
        add w16, w16, w10
Lud_not_feb
        cmp x11, x16
        blo Lud_month_ok
        sub x11, x11, x16
        add x13, x13, #1
        b Lud_month
Lud_month_ok
        add x13, x13, #1
        sub w9, w9, #1980
        lsl w9, w9, #9
        lsl w0, w13, #5
        orr w9, w9, w0
        add w0, w11, #1
        orr w9, w9, w0
        mov w1, w9
        lsl w0, w14, #11
        lsl w13, w17, #5
        orr w0, w0, w13
        lsr w8, w8, #1
        orr w0, w0, w8
        ret
Lud_1980
        mov w0, #0
        mov w1, #0x21
        ret

        ALIGN 4
; -----| add a regular file as a new entry with Windows file API
asmzip_entry_fwrite
        EXPORT asmzip_entry_fwrite
        cbz x0, Lfw_arg_nopop
        cbz x1, Lfw_arg_nopop
        cbz x2, Lfw_arg_nopop
        ; probe stack pages before allocating the large frame (Windows guard pages)
        mov x9, sp
        MOV64 x10, 0x4080
        sub x10, x9, x10
Lfw_probe
        sub x9, x9, #1, lsl #12
        str wzr, [x9]
        cmp x9, x10
        b.hi Lfw_probe
        sub sp, sp, #4, lsl #12
        sub sp, sp, #128
        stp x29, x30, [sp]
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        stp x25, x26, [sp, #64]
        mov x19, x0
        mov x20, x1
        mov x21, x2
        mov x22, x3
        mov x23, x4
        mov x0, x20
        bl GetFileAttributesA
        mov w9, #-1
        cmp w0, w9
        beq Lfw_io_fail_nofd
        tst w0, #FILE_ATTRIBUTE_DIRECTORY
        bne Lfw_notreg
        mov x0, x20
        MOV64 x1, GENERIC_READ
        mov x2, #FILE_SHARE_ALL
        mov x3, #0
        mov x4, #OPEN_EXISTING
        mov x5, #FILE_ATTRIBUTE_NORMAL
        mov x6, #0
        bl CreateFileA
        MOV64 x9, 0xFFFFFFFFFFFFFFFF
        cmp x0, x9
        beq Lfw_io_fail_nofd
        str x0, [sp, #FW_HANDLE]
        mov x1, #0
        mov x2, #0
        add x3, sp, #FW_FT
        bl GetFileTime
        cbz w0, Lfw_io_fail
        cbz x23, Lfw_default_opts
        ldr w9, [x23, #EO_STRUCT]
        cmp w9, #24
        bne Lfw_badarg
        ldr x9, [x23]
        ldr x10, [x23, #8]
        ldr x11, [x23, #16]
        str x9, [sp, #FW_EO]
        str x10, [sp, #(FW_EO + 8)]
        str x11, [sp, #(FW_EO + 16)]
        b Lfw_opts_done
Lfw_default_opts
        mov w9, #24
        str w9, [sp, #FW_EO]
        str wzr, [sp, #(FW_EO + 4)]
        ldr x9, [sp, #FW_FT]
        MOV64 x10, 116444736000000000
        subs x9, x9, x10
        blo Lfw_time_zero
        MOV64 x10, 10000000
        udiv x9, x9, x10
        MOV64 x10, 0xFFFFFFFF
        cmp x9, x10
        bls Lfw_time_ready
        mov x9, x10
        b Lfw_time_ready
Lfw_time_zero
        mov x9, #0
Lfw_time_ready
        mov x0, x9
        bl unix_to_dos
        str w0, [sp, #(FW_EO + 8)]
        str w1, [sp, #(FW_EO + 12)]
        MOV64 x9, 0x81A40000
        str w9, [sp, #(FW_EO + 16)]
        str wzr, [sp, #(FW_EO + 20)]
Lfw_opts_done
        mov x0, x19
        mov x1, x21
        mov x2, x22
        add x3, sp, #FW_EO
        bl asmzip_entry_begin
        cbnz w0, Lfw_err
Lfw_loop
        ldr x0, [sp, #FW_HANDLE]
        add x1, sp, #FW_BUF
        mov x2, #CHUNK
        add x3, sp, #FW_READ
        mov x4, #0
        bl ReadFile
        cbz w0, Lfw_io_fail_entry
        ldr w9, [sp, #FW_READ]
        cbz w9, Lfw_eof
        mov x0, x19
        add x1, sp, #FW_BUF
        mov w2, w9
        bl asmzip_entry_write
        cbnz w0, Lfw_err_entry
        b Lfw_loop
Lfw_eof
        mov x0, x19
        bl asmzip_entry_end
        cbnz w0, Lfw_err
        ldr x0, [sp, #FW_HANDLE]
        bl CloseHandle
        mov w0, #0
        b Lfw_ret
Lfw_io_fail_entry
        mov w9, #-2
        str w9, [sp, #FW_STATUS]
        b Lfw_err_entry_saved
Lfw_err_entry
        str w0, [sp, #FW_STATUS]
Lfw_err_entry_saved
        mov x0, x19
        ldr w1, [sp, #FW_STATUS]
        bl asmzip_writer_fail
        ldr w0, [sp, #FW_STATUS]
        b Lfw_err
Lfw_notreg
        mov w0, #-1
        b Lfw_ret
Lfw_badarg
        mov w0, #-1
        b Lfw_err
Lfw_io_fail
        mov w0, #-2
Lfw_err
        str w0, [sp, #FW_STATUS]
        ldr x0, [sp, #FW_HANDLE]
        bl CloseHandle
        ldr w0, [sp, #FW_STATUS]
        b Lfw_ret
Lfw_io_fail_nofd
        mov w0, #-2
        b Lfw_ret
Lfw_arg
        mov w0, #-1
Lfw_ret
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp]
        add sp, sp, #128
        add sp, sp, #4, lsl #12
        ret
Lfw_arg_nopop
        mov w0, #-1
        ret

        AREA |.rdata|, DATA, READONLY, ALIGN=4
        ALIGN 2
asmzip_month_len
        DCB 31,28,31,30,31,30,31,31,30,31,30,31

        END
