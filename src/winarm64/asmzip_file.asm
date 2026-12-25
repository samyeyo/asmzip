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
CHUNK EQU 65536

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
; -----| extract one entry to a file with Windows file API
asmzip_entry_fread
        EXPORT asmzip_entry_fread
        cbz x0, Lfr_arg_nopop
        cbz x2, Lfr_arg_nopop
        sub sp, sp, #16, lsl #12
        sub sp, sp, #160
        stp x29, x30, [sp]
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        mov x19, x0
        mov x20, x1
        mov x21, x2
        ; reject directory entries
        mov x0, x19
        mov x1, x20
        add x2, sp, #FR_INFO
        bl asmzip_reader_entry
        cbnz w0, Lfr_ret
        ldrb w9, [sp, #(FR_INFO + INFO_ISDIR)]
        cbnz w9, Lfr_arg
        ; reject existing symlink/reparse point and directory
        mov x0, x21
        bl GetFileAttributesA
        mov w9, #-1
        cmp w0, w9
        beq Lfr_attrs_ok
        tst w0, #FILE_ATTRIBUTE_REPARSE_POINT
        bne Lfr_symlink
        tst w0, #FILE_ATTRIBUTE_DIRECTORY
        bne Lfr_io_fail_nofd
Lfr_attrs_ok
        mov x0, x21
        MOV64 x1, GENERIC_WRITE
        mov x2, #0
        mov x3, #0
        mov x4, #CREATE_ALWAYS
        mov x5, #FILE_ATTRIBUTE_NORMAL
        mov x6, #0
        bl CreateFileA
        MOV64 x9, 0xFFFFFFFFFFFFFFFF
        cmp x0, x9
        beq Lfr_io_fail_nofd
        str x0, [sp, #FR_HANDLE]
        mov x0, x19
        mov x1, x20
        bl asmzip_entry_open
        cbnz w0, Lfr_cleanup
Lfr_loop
        mov x0, x19
        add x1, sp, #FR_BUF
        mov x2, #CHUNK
        add x3, sp, #FR_PRODUCED
        bl asmzip_entry_read
        str w0, [sp, #FR_STATUS]
        ldr x9, [sp, #FR_PRODUCED]
        cbz x9, Lfr_no_write
        str wzr, [sp, #FR_OFF]
Lfr_write_loop
        ldr x0, [sp, #FR_HANDLE]
        add x1, sp, #FR_BUF
        ldr w10, [sp, #FR_OFF]
        add x1, x1, x10
        ldr w11, [sp, #FR_PRODUCED]
        sub w2, w11, w10
        add x3, sp, #FR_WRITTEN
        mov x4, #0
        bl WriteFile
        cbz w0, Lfr_io_fail
        ldr w10, [sp, #FR_WRITTEN]
        cbz w10, Lfr_io_fail
        ldr w11, [sp, #FR_OFF]
        add w11, w11, w10
        str w11, [sp, #FR_OFF]
        ldr w12, [sp, #FR_PRODUCED]
        cmp w11, w12
        blo Lfr_write_loop
Lfr_no_write
        ldr w9, [sp, #FR_STATUS]
        cmp w9, #0
        blt Lfr_err
        cmp w9, #1
        beq Lfr_done
        ldr x9, [sp, #FR_PRODUCED]
        cbz x9, Lfr_io_fail
        b Lfr_loop
Lfr_done
        ldr x0, [sp, #FR_HANDLE]
        bl CloseHandle
        mov x0, x19
        bl asmzip_entry_close
        cbnz w0, Lfr_ret
        mov w0, #0
        b Lfr_ret
Lfr_io_fail
        mov w9, #-2
        str w9, [sp, #FR_STATUS]
Lfr_err
        ldr x0, [sp, #FR_HANDLE]
        bl CloseHandle
        mov x0, x21
        bl DeleteFileA
        mov x0, x19
        bl asmzip_entry_close
        ldr w0, [sp, #FR_STATUS]
        b Lfr_ret
Lfr_cleanup
        str w0, [sp, #FR_STATUS]
        ldr x0, [sp, #FR_HANDLE]
        bl CloseHandle
        mov x0, x21
        bl DeleteFileA
        ldr w0, [sp, #FR_STATUS]
        b Lfr_ret
Lfr_io_fail_nofd
        mov w0, #-2
        b Lfr_ret
Lfr_symlink
        mov w0, #-9
        b Lfr_ret
Lfr_arg
        mov w0, #-1
Lfr_ret
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp]
        add sp, sp, #160
        add sp, sp, #16, lsl #12
        ret
Lfr_arg_nopop
        mov w0, #-1
        ret

        END
