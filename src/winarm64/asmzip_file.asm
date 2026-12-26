; asmzip
; Copyright (c) 2027 Tine Samir
; MIT License

        INCLUDE macros.inc

        IMPORT CreateFileA
        IMPORT CreateDirectoryA
        IMPORT WriteFile
        IMPORT ReadFile
        IMPORT CloseHandle
        IMPORT DeleteFileA
        IMPORT MoveFileExA
        IMPORT GetFileAttributesA
        IMPORT GetFileTime
        IMPORT asmzip_reader_entry
        IMPORT asmzip_entry_open
        IMPORT asmzip_entry_read
        IMPORT asmzip_entry_close
        IMPORT asmzip_entry_begin
        IMPORT asmzip_entry_write
        IMPORT asmzip_entry_end
        IMPORT asmzip_path_ok

        AREA |.text|, CODE, READONLY, ALIGN=2

INFO_ISDIR EQU 56
EO_STRUCT EQU 0

GENERIC_READ EQU 0x80000000
GENERIC_WRITE EQU 0x40000000
FILE_SHARE_ALL EQU 7
CREATE_NEW EQU 1
CREATE_ALWAYS EQU 2
OPEN_EXISTING EQU 3
FILE_ATTRIBUTE_NORMAL EQU 0x80
INVALID_FILE_ATTRIBUTES EQU -1
FILE_ATTRIBUTE_DIRECTORY EQU 0x10
FILE_ATTRIBUTE_REPARSE_POINT EQU 0x400
CHUNK EQU 65536

FR_PRODUCED EQU 48
FR_STATUS EQU 56
FR_OFF EQU 60
FR_WRITTEN EQU 64
FR_TMPCNT EQU 68
FR_HANDLE EQU 72
FR_INFO EQU 80
FR_PATH EQU 144
FR_TMP EQU 4240
FR_BUF EQU 8336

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
        ; probe stack pages before allocating the large frame (Windows guard pages)
        mov x9, sp
        MOV64 x10, 0x14000
        sub x10, x9, x10
Lfr_probe
        sub x9, x9, #1, lsl #12
        str wzr, [x9]
        cmp x9, x10
        b.hi Lfr_probe
        sub sp, sp, #16, lsl #12
        sub sp, sp, #4, lsl #12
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
        ; validate the entry before any file-system change
        mov x0, x19
        mov x1, x20
        bl asmzip_entry_open
        cbnz w0, Lfr_ret
        ; copy fs_path to the stack buffer and normalise separators
        mov x9, #0
        add x24, sp, #FR_PATH
Lfr_copy
        ldrb w10, [x21, x9]
        cbz w10, Lfr_copied
        cmp x9, #4095
        bhs Lfr_path_err
        cmp w10, #0x5c
        bne Lfr_norm
        mov w10, #0x2f
Lfr_norm
        strb w10, [x24, x9]
        add x9, x9, #1
        b Lfr_copy
Lfr_copied
        strb wzr, [x24, x9]
        cbz x9, Lfr_path_err
        sub x10, x9, #1
        ldrb w11, [x24, x10]
        cmp w11, #0x2f
        beq Lfr_path_err
        mov x0, x24
        mov x1, x9
        bl asmzip_path_ok
        cbz w0, Lfr_path_err
        ; walk every parent component: no reparse points, must be a directory
        mov x22, #0
        mov x23, #-1
Lfr_scan
        ldrb w9, [x24, x22]
        cbz w9, Lfr_scan_done
        cmp w9, #0x2f
        bne Lfr_scan_next
        mov x23, x22
        cbz x22, Lfr_scan_next
        ADD_OFF x10, sp, FR_TMP
        mov x11, #0
Lfr_pcopy
        cmp x11, x22
        bhs Lfr_pcopy_done
        ldrb w12, [x24, x11]
        strb w12, [x10, x11]
        add x11, x11, #1
        b Lfr_pcopy
Lfr_pcopy_done
        strb wzr, [x10, x11]
        mov x0, x10
        bl GetFileAttributesA
        mov w9, #-1
        cmp w0, w9
        bne Lfr_parent_ok
        ADD_OFF x0, sp, FR_TMP
        mov x1, #0
        bl CreateDirectoryA
        ADD_OFF x0, sp, FR_TMP
        bl GetFileAttributesA
        mov w9, #-1
        cmp w0, w9
        beq Lfr_io_err_nofd
Lfr_parent_ok
        tst w0, #FILE_ATTRIBUTE_REPARSE_POINT
        bne Lfr_symlink
        tst w0, #FILE_ATTRIBUTE_DIRECTORY
        beq Lfr_io_err_nofd
Lfr_scan_next
        add x22, x22, #1
        b Lfr_scan
Lfr_scan_done
        ; final path: reject an existing reparse point or directory
        mov x0, x24
        bl GetFileAttributesA
        mov w9, #-1
        cmp w0, w9
        beq Lfr_final_ok
        tst w0, #FILE_ATTRIBUTE_REPARSE_POINT
        bne Lfr_symlink
        tst w0, #FILE_ATTRIBUTE_DIRECTORY
        bne Lfr_io_err_nofd
Lfr_final_ok
        ; build a temporary file name in the same directory
        add x22, x23, #1
        ADD_OFF x10, sp, FR_TMP
        mov x11, #0
Lfr_tcopy
        cmp x11, x22
        bhs Lfr_tcopy_done
        ldrb w12, [x24, x11]
        strb w12, [x10, x11]
        add x11, x11, #1
        b Lfr_tcopy
Lfr_tcopy_done
        add x13, x10, x22
        MOV64 x9, 0x5f70697a6d73612e
        str x9, [x13]
        MOV64 x9, 0x5f706d74
        str w9, [x13, #8]
        mov w9, #0x30
        str w9, [sp, #FR_TMPCNT]
Lfr_tmp_try
        ADD_OFF x10, sp, FR_TMP
        add x13, x10, x22
        ldr w9, [sp, #FR_TMPCNT]
        strb w9, [x13, #12]
        strb wzr, [x13, #13]
        ADD_OFF x0, sp, FR_TMP
        MOV64 x1, GENERIC_WRITE
        mov x2, #0
        mov x3, #0
        mov x4, #CREATE_NEW
        mov x5, #FILE_ATTRIBUTE_NORMAL
        mov x6, #0
        bl CreateFileA
        MOV64 x9, 0xFFFFFFFFFFFFFFFF
        cmp x0, x9
        bne Lfr_tmp_ok
        ldr w9, [sp, #FR_TMPCNT]
        add w9, w9, #1
        str w9, [sp, #FR_TMPCNT]
        cmp w9, #0x3a
        blo Lfr_tmp_try
        mov w9, #-2
        str w9, [sp, #FR_STATUS]
        b Lfr_close_no_tmp
Lfr_tmp_ok
        str x0, [sp, #FR_HANDLE]
Lfr_loop
        mov x0, x19
        ADD_OFF x1, sp, FR_BUF
        mov x2, #CHUNK
        add x3, sp, #FR_PRODUCED
        bl asmzip_entry_read
        str w0, [sp, #FR_STATUS]
        ldr x9, [sp, #FR_PRODUCED]
        cbz x9, Lfr_no_write
        str wzr, [sp, #FR_OFF]
Lfr_write_loop
        ldr x0, [sp, #FR_HANDLE]
        ADD_OFF x1, sp, FR_BUF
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
        cbnz w0, Lfr_close_fail
        ADD_OFF x0, sp, FR_TMP
        mov x1, x24
        mov x2, #9
        bl MoveFileExA
        cbz w0, Lfr_move_fail
        mov w0, #0
        b Lfr_ret
Lfr_close_fail
        str w0, [sp, #FR_STATUS]
        ADD_OFF x0, sp, FR_TMP
        bl DeleteFileA
        ldr w0, [sp, #FR_STATUS]
        b Lfr_ret
Lfr_move_fail
        ADD_OFF x0, sp, FR_TMP
        bl DeleteFileA
        mov w0, #-2
        b Lfr_ret
Lfr_io_fail
        mov w9, #-2
        str w9, [sp, #FR_STATUS]
Lfr_err
        ldr x0, [sp, #FR_HANDLE]
        bl CloseHandle
        ADD_OFF x0, sp, FR_TMP
        bl DeleteFileA
        mov x0, x19
        bl asmzip_entry_close
        ldr w0, [sp, #FR_STATUS]
        b Lfr_ret
Lfr_path_err
        mov w9, #-8
        str w9, [sp, #FR_STATUS]
        b Lfr_close_no_tmp
Lfr_symlink
        mov w9, #-9
        str w9, [sp, #FR_STATUS]
        b Lfr_close_no_tmp
Lfr_io_err_nofd
        mov w9, #-2
        str w9, [sp, #FR_STATUS]
Lfr_close_no_tmp
        mov x0, x19
        bl asmzip_entry_close
        ldr w0, [sp, #FR_STATUS]
        b Lfr_ret
Lfr_arg
        mov w0, #-1
Lfr_ret
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp]
        add sp, sp, #4, lsl #12
        add sp, sp, #16, lsl #12
        ret
Lfr_arg_nopop
        mov w0, #-1
        ret

        END
