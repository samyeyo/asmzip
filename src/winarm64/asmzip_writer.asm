; asmzip
; Copyright (c) 2027 Tine Samir
; MIT License

        INCLUDE macros.inc

        IMPORT asmgz_crc32_update
        IMPORT asmgz_deflate
        IMPORT asmgz_deflate_init_format
        IMPORT asmzip_path_ok
        IMPORT asmzip_utf8_valid

        AREA |.text|, CODE, READONLY, ALIGN=2

IO_CTX EQU 0
IO_READ_AT EQU 8
IO_WRITE EQU 16
IO_SEEK_WRITE EQU 24
IO_SIZE EQU 32

WO_DEFMETHOD EQU 4
WO_LEVEL EQU 5
WO_ZIP64 EQU 6
EO_STRUCT EQU 0
EO_METHOD EQU 4
EO_LEVEL EQU 5
EO_DOS_TIME EQU 8
EO_DOS_DATE EQU 12
EO_EXTATTR EQU 16
EO_FLAGS EQU 20

REC_COMP EQU 0
REC_UNCOMP EQU 8
REC_LOCAL EQU 16
REC_CRC EQU 24
REC_TIME EQU 28
REC_DATE EQU 32
REC_ATTR EQU 36
REC_NAME_OFF EQU 40
REC_NAME_LEN EQU 44
REC_METHOD EQU 46
REC_FLAGS EQU 48
REC_ISZIP64 EQU 50
REC_SIZE EQU 56

W_DEF EQU 0
W_IO EQU 207240
W_OUT_POS EQU 207248
W_LOCAL_OFFSET EQU 207256
W_DATA_OFFSET EQU 207264
W_COMP_SIZE EQU 207272
W_UNCOMP_SIZE EQU 207280
W_CD_OFFSET EQU 207288
W_ENTRY_COUNT EQU 207296
W_NAME_USED EQU 207304
W_CRC EQU 207312
W_STATE EQU 207316
W_METHOD EQU 207320
W_DOS_TIME EQU 207324
W_DOS_DATE EQU 207328
W_EXTERNAL_ATTR EQU 207332
W_ZIP64_MODE EQU 207336
W_OUTBUF_LEN EQU 207340
W_ENTRY_FLAGS EQU 207344
W_NAME_LEN EQU 207346
W_LEVEL EQU 207348
W_DEFAULT_METHOD EQU 207349
W_CUR_ZIP64 EQU 207350
W_PATCH EQU 207351
W_DESCRIPTOR EQU 207352
W_IS_DIR EQU 207353
W_DEF_STARTED EQU 207354
W_ZIP64_ANY EQU 207355
W_OUTBUF EQU 207356
W_RECS EQU 211456
W_NAMES EQU 3881416
W_SIZE EQU 4143560

IO_CHUNK EQU 4096


        ALIGN 4
; -----| write bytes and advance out_pos
; x0 = writer, x1 = buf, x2 = len; returns 0 or ASMZIP_ERR_IO
w_write
        cbz x2, Lww_ok
        stp x29, x30, [sp, #-32]!
        stp x19, x20, [sp, #16]
        mov x19, x0
        mov x20, x2
        LDR64 x9, x19, W_IO
        LDR64 x10, x9, IO_WRITE
        LDR64 x0, x9, IO_CTX
        mov x2, x20
        blr x10
        cmp x0, x20
        bne Lww_fail
        LDR64 x9, x19, W_OUT_POS
        add x9, x9, x20
        STR64 x9, x19, W_OUT_POS
        mov w0, #0
        b Lww_ret
Lww_fail
        mov w9, #-2
        STR32 w9, x19, W_STATE
        mov w0, #-2
Lww_ret
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #32
        ret
Lww_ok
        mov w0, #0
        ret

        ALIGN 4
; -----| move output position (needs io->seek_write)
; x0 = writer, x1 = offset; returns 0 or ASMZIP_ERR_IO
w_seek
        stp x29, x30, [sp, #-32]!
        str x19, [sp, #16]
        mov x19, x0
        LDR64 x9, x19, W_IO
        LDR64 x10, x9, IO_SEEK_WRITE
        cbz x10, Lws_fail
        LDR64 x0, x9, IO_CTX
        blr x10
        cbnz w0, Lws_fail
        mov w0, #0
        b Lws_ret
Lws_fail
        mov w9, #-2
        STR32 w9, x19, W_STATE
        mov w0, #-2
Lws_ret
        ldr x19, [sp, #16]
        ldp x29, x30, [sp], #32
        ret

        ALIGN 4
; -----| mark writer failed; keep the first error
; x0 = writer, w1 = status; returns status or ASMZIP_ERR_ARG
asmzip_writer_fail
        EXPORT asmzip_writer_fail
        cbz x0, Lwf_arg
        cmp w1, #0
        blt Lwf_neg
        mov w1, #-1
Lwf_neg
        LDR32 w9, x0, W_STATE
        cmp w9, #0
        blt Lwf_ret
        STR32 w1, x0, W_STATE
Lwf_ret
        mov w0, w1
        ret
Lwf_arg
        mov w0, #-1
        ret

        ALIGN 4
; -----| get writer state size in bytes
asmzip_writer_size
        EXPORT asmzip_writer_size
        MOV64 x0, W_SIZE
        ret

        ALIGN 4
; -----| initialise writer state
asmzip_writer_init
        EXPORT asmzip_writer_init
        cbz x0, Lwi_arg_nopop
        cbz x1, Lwi_arg_nopop
        LDR64 x9, x1, IO_WRITE
        cbz x9, Lwi_arg_nopop
        stp x29, x30, [sp, #-64]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        mov x19, x0
        mov x20, x1
        mov x21, x2
        mov x22, #8
        mov x23, #9
        mov x24, #0
        cbz x21, Lwi_defaults
        LDR32 w9, x21, EO_STRUCT
        cmp w9, #8
        bne Lwi_arg
        ldrb w9, [x21, #WO_DEFMETHOD]
        cmp w9, #8
        beq Lwi_m_ok
        cbnz w9, Lwi_arg
Lwi_m_ok
        mov x22, x9
        ldrb w9, [x21, #WO_LEVEL]
        cbz w9, Lwi_l_ok
        cmp w9, #9
        bhi Lwi_arg
        mov x23, x9
Lwi_l_ok
        ldrb w9, [x21, #WO_ZIP64]
        cmp w9, #2
        bhi Lwi_arg
        mov x24, x9
Lwi_defaults
;   # zero the writer state
        mov x9, x19
        MOV64 x10, (W_SIZE / 8)
        mov x11, #0
Lwi_zero
        str x11, [x9], #8
        subs x10, x10, #1
        bne Lwi_zero
        STR64 x20, x19, W_IO
        STR8 w23, x19, W_LEVEL
        STR8 w22, x19, W_DEFAULT_METHOD
        STR32 w24, x19, W_ZIP64_MODE
        LDR64 x9, x20, IO_SEEK_WRITE
        cmp x9, #0
        cset w10, ne
        STR8 w10, x19, W_PATCH
        eor w11, w10, #1
        STR8 w11, x19, W_DESCRIPTOR
        cmp w24, #1
        cset w10, eq
        STR8 w10, x19, W_ZIP64_ANY
        mov w0, #0
        b Lwi_ret
Lwi_arg
        mov w0, #-1
Lwi_ret
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #64
        ret
Lwi_arg_nopop
        mov w0, #-1
        ret

LB_METHOD EQU 96
LB_LEVEL EQU 100
LB_TIME EQU 104
LB_DATE EQU 108
LB_ATTR EQU 112
LB_FLAGS EQU 116
LB_LOCAL EQU 120
LB_HDR EQU 128

        ALIGN 4
; -----| start a new entry
asmzip_entry_begin
        EXPORT asmzip_entry_begin
        cbz x0, Leb_arg_nopop
        stp x29, x30, [sp, #-208]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        stp x25, x26, [sp, #64]
        stp x27, x28, [sp, #80]
        mov x19, x0
        mov x20, x1
        mov x21, x2
        mov x22, x3
        LDR32 w9, x19, W_STATE
        cbz w9, Leb_ready
        cmp w9, #0
        bgt Leb_state
        mov w0, w9
        b Leb_ret
Leb_ready
        cbz x20, Leb_arg
        cbz x21, Leb_arg
        MOV64 x10, 4096
        cmp x21, x10
        bhi Leb_arg
        mov x0, x20
        mov x1, x21
        bl asmzip_utf8_valid
        cbz w0, Leb_path
        mov x0, x20
        mov x1, x21
        bl asmzip_path_ok
        cbz w0, Leb_path
        LDR64 x9, x19, W_ENTRY_COUNT
        MOV64 x10, 65535
        cmp x9, x10
        bhs Leb_limit
;   # parsed options
        LDR8 w9, x19, W_DEFAULT_METHOD
        str w9, [sp, #LB_METHOD]
        LDR8 w9, x19, W_LEVEL
        str w9, [sp, #LB_LEVEL]
        str wzr, [sp, #LB_TIME]
        mov w9, #0x21
        str w9, [sp, #LB_DATE]
        str wzr, [sp, #LB_ATTR]
        str wzr, [sp, #LB_FLAGS]
        cbz x22, Leb_opts_done
        ldr w9, [x22, #EO_STRUCT]
        cmp w9, #24
        bne Leb_arg
        ldrb w9, [x22, #EO_METHOD]
        cbz w9, Leb_om_ok
        cmp w9, #8
        bne Leb_arg
        str w9, [sp, #LB_METHOD]
Leb_om_ok
        ldrb w9, [x22, #EO_LEVEL]
        cbz w9, Leb_ol_ok
        cmp w9, #9
        bhi Leb_arg
        str w9, [sp, #LB_LEVEL]
Leb_ol_ok
        ldr w9, [x22, #EO_DOS_TIME]
        str w9, [sp, #LB_TIME]
        ldr w9, [x22, #EO_DOS_DATE]
        str w9, [sp, #LB_DATE]
        ldr w9, [x22, #EO_EXTATTR]
        str w9, [sp, #LB_ATTR]
        ldr w9, [x22, #EO_FLAGS]
        mov w10, #3
        cmp w9, w10
        bhi Leb_arg
        str w9, [sp, #LB_FLAGS]
Leb_opts_done
        ldr w9, [sp, #LB_DATE]
        cbnz w9, Leb_date_ok
        mov w9, #0x21
        str w9, [sp, #LB_DATE]
Leb_date_ok
;   # directory detection
        mov x23, #0
        add x9, x20, x21
        ldrb w10, [x9, #-1]
        cmp w10, #0x2f
        bne Leb_not_slash
        mov x23, #1
        b Leb_dir_done
Leb_not_slash
        ldr w9, [sp, #LB_FLAGS]
        tst w9, #1
        bne Leb_arg
Leb_dir_done
        cbz x23, Leb_not_dir
        str wzr, [sp, #LB_METHOD]
Leb_not_dir
        ldr w9, [sp, #LB_FLAGS]
        tst w9, #2
        beq Leb_method_done
        str wzr, [sp, #LB_METHOD]
Leb_method_done
;   # external attributes
        ldr w9, [sp, #LB_ATTR]
        cbnz w9, Leb_attr_check
        MOV64 x9, 0x81A40000
        cbz x23, Leb_attr_set
        MOV64 x9, 0x41ED0010
Leb_attr_set
        str w9, [sp, #LB_ATTR]
        b Leb_attr_ok
Leb_attr_check
        lsr w10, w9, #16
        and w10, w10, #0xF000
        MOV64 x9, 0xA000
        cmp x10, x9
        beq Leb_symlink
Leb_attr_ok
;   # zip64 decision
        mov x24, #0
        LDR32 w9, x19, W_ZIP64_MODE
        cmp w9, #1
        cset w9, eq
        mov x24, x9
        LDR64 x25, x19, W_OUT_POS
        str x25, [sp, #LB_LOCAL]
        cbnz x24, Leb_local_ok
        MOV64 x9, 0xFFFFFFFF
        cmp x25, x9
        bhi Leb_limit
Leb_local_ok
        LDR64 x9, x19, W_NAME_USED
        add x10, x9, x21
        MOV64 x11, 262144
        cmp x10, x11
        bhi Leb_limit
;   # record pointer
        LDR64 x9, x19, W_ENTRY_COUNT
        mov x10, #REC_SIZE
        mul x9, x9, x10
        ADD_OFF x26, x19, W_RECS
        add x26, x26, x9
;   # current entry fields
        ldr x9, [sp, #LB_LOCAL]
        STR64 x9, x19, W_LOCAL_OFFSET
        ldr w9, [sp, #LB_METHOD]
        STR32 w9, x19, W_METHOD
        STR16 w21, x19, W_NAME_LEN
        STR64 xzr, x19, W_COMP_SIZE
        STR64 xzr, x19, W_UNCOMP_SIZE
        STR32 wzr, x19, W_CRC
        STR8 w23, x19, W_IS_DIR
        STR8 w24, x19, W_CUR_ZIP64
;   # flags: UTF-8 plus data descriptor when patching is not possible
        mov w9, #0x0800
        LDR8 w10, x19, W_DESCRIPTOR
        cbz w10, Leb_no_desc
        orr w9, w9, #8
Leb_no_desc
        LDR16 w10, x19, W_ENTRY_FLAGS
        mov w10, w9
        STR16 w10, x19, W_ENTRY_FLAGS
;   # fill record
        ldr x9, [sp, #LB_LOCAL]
        str x9, [x26, #REC_LOCAL]
        str wzr, [x26, #REC_CRC]
        ldr w9, [sp, #LB_TIME]
        str w9, [x26, #REC_TIME]
        ldr w9, [sp, #LB_DATE]
        str w9, [x26, #REC_DATE]
        ldr w9, [sp, #LB_ATTR]
        str w9, [x26, #REC_ATTR]
        LDR64 x9, x19, W_NAME_USED
        str w9, [x26, #REC_NAME_OFF]
        strh w21, [x26, #REC_NAME_LEN]
        ldr w9, [sp, #LB_METHOD]
        strh w9, [x26, #REC_METHOD]
        LDR16 w9, x19, W_ENTRY_FLAGS
        strh w9, [x26, #REC_FLAGS]
        strh w24, [x26, #REC_ISZIP64]
;   # copy name into the arena
        LDR64 x9, x19, W_NAME_USED
        ADD_OFF x10, x19, W_NAMES
        add x10, x10, x9
        mov x11, #0
Leb_copy
        cmp x11, x21
        bhs Leb_copy_done
        ldrb w12, [x20, x11]
        strb w12, [x10, x11]
        add x11, x11, #1
        b Leb_copy
Leb_copy_done
        add x9, x9, x21
        STR64 x9, x19, W_NAME_USED
;   # build local file header
        add x26, sp, #LB_HDR
        MOV64 x9, 0x04034b50
        str w9, [x26]
        mov w9, #20
        cbz x24, Leb_ver_done
        mov w9, #45
Leb_ver_done
        LDR16 w10, x19, W_ENTRY_FLAGS
        lsl w10, w10, #16
        orr w9, w9, w10
        str w9, [x26, #4]
        ldr w9, [sp, #LB_METHOD]
        ldr w10, [sp, #LB_TIME]
        lsl w10, w10, #16
        orr w9, w9, w10
        str w9, [x26, #8]
        ldr w9, [sp, #LB_DATE]
        strh w9, [x26, #12]
        str wzr, [x26, #14]
        mov x9, #0
        cbz x24, Leb_sz32
        MOV64 x9, 0xFFFFFFFFFFFFFFFF
Leb_sz32
        str x9, [x26, #18]
        mov w9, #0
        cbz x24, Leb_ex_done
        mov w9, #20
Leb_ex_done
        lsl w9, w9, #16
        orr w9, w9, w21
        str w9, [x26, #26]
        cbz x24, Leb_no_extra
        add x27, x26, #30
        MOV64 x9, 0x00100001
        str w9, [x27]
        str wzr, [x27, #4]
        str xzr, [x27, #8]
        str xzr, [x27, #16]
Leb_no_extra
        mov x0, x19
        mov x1, x26
        mov x2, #30
        bl w_write
        cbnz w0, Leb_ret
        mov x0, x19
        mov x1, x20
        mov x2, x21
        bl w_write
        cbnz w0, Leb_ret
        cbz x24, Leb_no_extra_write
        mov x0, x19
        add x1, x26, #30
        mov x2, #20
        bl w_write
        cbnz w0, Leb_ret
Leb_no_extra_write
        ldr w9, [sp, #LB_METHOD]
        cmp w9, #8
        bne Leb_no_deflate
        ADD_OFF x0, x19, W_DEF
        ldr w1, [sp, #LB_LEVEL]
        mov w2, #2
        bl asmgz_deflate_init_format
        cbnz w0, Leb_def_err
Leb_no_deflate
        mov w9, #1
        STR32 w9, x19, W_STATE
        mov w0, #0
        b Leb_ret
Leb_def_err
        mov w9, #-13
        STR32 w9, x19, W_STATE
        mov w0, #-13
        b Leb_ret
Leb_state
        mov w0, #-12
        b Leb_ret
Leb_arg
        mov w0, #-1
        b Leb_ret
Leb_path
        mov w0, #-8
        b Leb_ret
Leb_symlink
        mov w0, #-9
        b Leb_ret
Leb_limit
        mov w0, #-7
Leb_ret
        ldp x27, x28, [sp, #80]
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #208
        ret
Leb_arg_nopop
        mov w0, #-1
        ret

EW_INP EQU 96
EW_INLEFT EQU 104
EW_OUTP EQU 112
EW_OUTLEFT EQU 120
EW_DATA EQU 128
EW_LEN EQU 136

        ALIGN 4
; -----| write data to the current entry
asmzip_entry_write
        EXPORT asmzip_entry_write
        cbz x0, Lew_arg_nopop
        stp x29, x30, [sp, #-160]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        stp x25, x26, [sp, #64]
        mov x19, x0
        mov x20, x1
        mov x21, x2
        LDR32 w9, x19, W_STATE
        cmp w9, #1
        beq Lew_ready
        cmp w9, #0
        bge Lew_state
        mov w0, w9
        b Lew_ret
Lew_ready
        cbz x21, Lew_ok
        cbz x20, Lew_arg
        LDR8 w9, x19, W_IS_DIR
        cbnz w9, Lew_arg
        str x20, [sp, #EW_DATA]
        str x21, [sp, #EW_LEN]
        LDR32 w9, x19, W_METHOD
        cbnz w9, Lew_deflate
;   # stored
        LDR64 x9, x19, W_UNCOMP_SIZE
        adds x9, x9, x21
        bcs Lew_limit
        LDR8 w10, x19, W_CUR_ZIP64
        cbnz w10, Lew_store_sz_ok
        MOV64 x11, 0xFFFFFFFF
        cmp x9, x11
        bhi Lew_limit
Lew_store_sz_ok
        mov x0, x19
        ldr x1, [sp, #EW_DATA]
        ldr x2, [sp, #EW_LEN]
        bl w_write
        cbnz w0, Lew_ret
        LDR32 w0, x19, W_CRC
        ldr x1, [sp, #EW_DATA]
        ldr x2, [sp, #EW_LEN]
        bl asmgz_crc32_update
        STR32 w0, x19, W_CRC
        ldr x9, [sp, #EW_LEN]
        LDR64 x10, x19, W_COMP_SIZE
        add x10, x10, x9
        STR64 x10, x19, W_COMP_SIZE
        LDR64 x10, x19, W_UNCOMP_SIZE
        add x10, x10, x9
        STR64 x10, x19, W_UNCOMP_SIZE
        b Lew_ok
Lew_deflate
        ldr x9, [sp, #EW_DATA]
        str x9, [sp, #EW_INP]
        ldr x9, [sp, #EW_LEN]
        str x9, [sp, #EW_INLEFT]
        mov x25, #3
Lew_dloop
        cmp x25, #3
        beq Lew_dcall
        ldr x9, [sp, #EW_INLEFT]
        cbz x9, Lew_dloop_done
Lew_dcall
        ADD_OFF x9, x19, W_OUTBUF
        str x9, [sp, #EW_OUTP]
        mov x9, #IO_CHUNK
        str x9, [sp, #EW_OUTLEFT]
        ADD_OFF x0, x19, W_DEF
        add x1, sp, #EW_INP
        add x2, sp, #EW_INLEFT
        add x3, sp, #EW_OUTP
        add x4, sp, #EW_OUTLEFT
        mov w5, #0
        bl asmgz_deflate
        mov x25, x0
        cmp w0, #0
        blt Lew_def_err
        mov x9, #IO_CHUNK
        ldr x10, [sp, #EW_OUTLEFT]
        sub x9, x9, x10
        cbz x9, Lew_dloop
        LDR64 x10, x19, W_COMP_SIZE
        add x10, x10, x9
        STR64 x10, x19, W_COMP_SIZE
        LDR8 w11, x19, W_CUR_ZIP64
        cbnz w11, Lew_comp_ok
        MOV64 x12, 0xFFFFFFFF
        cmp x10, x12
        bhi Lew_limit
Lew_comp_ok
        mov x0, x19
        ADD_OFF x1, x19, W_OUTBUF
        mov x2, x9
        bl w_write
        cbnz w0, Lew_ret
        b Lew_dloop
Lew_def_err
        mov w9, #-13
        STR32 w9, x19, W_STATE
        mov w0, #-13
        b Lew_ret
Lew_dloop_done
        LDR32 w0, x19, W_CRC
        ldr x1, [sp, #EW_DATA]
        ldr x2, [sp, #EW_LEN]
        bl asmgz_crc32_update
        STR32 w0, x19, W_CRC
        ldr x9, [sp, #EW_LEN]
        LDR64 x10, x19, W_UNCOMP_SIZE
        adds x10, x10, x9
        STR64 x10, x19, W_UNCOMP_SIZE
        bcs Lew_limit
        LDR8 w11, x19, W_CUR_ZIP64
        cbnz w11, Lew_ok
        MOV64 x12, 0xFFFFFFFF
        cmp x10, x12
        bhi Lew_limit
Lew_ok
        mov w0, #0
        b Lew_ret
Lew_state
        mov w0, #-12
        b Lew_ret
Lew_arg
        mov w0, #-1
        b Lew_ret
Lew_limit
        mov w9, #-7
        STR32 w9, x19, W_STATE
        mov w0, #-7
Lew_ret
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #160
        ret
Lew_arg_nopop
        mov w0, #-1
        ret

EE_INP EQU 96
EE_INLEFT EQU 104
EE_OUTP EQU 112
EE_OUTLEFT EQU 120
EE_SAVED EQU 128
EE_BUF EQU 136

        ALIGN 4
; -----| end the current entry
asmzip_entry_end
        EXPORT asmzip_entry_end
        cbz x0, Lee_arg_nopop
        stp x29, x30, [sp, #-160]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        stp x25, x26, [sp, #64]
        mov x19, x0
        LDR32 w9, x19, W_STATE
        cmp w9, #1
        beq Lee_ready
        cmp w9, #0
        bge Lee_state
        mov w0, w9
        b Lee_ret
Lee_ready
        LDR32 w9, x19, W_METHOD
        cmp w9, #8
        bne Lee_after_deflate
        str xzr, [sp, #EE_INP]
        str xzr, [sp, #EE_INLEFT]
Lee_floop
        ADD_OFF x9, x19, W_OUTBUF
        str x9, [sp, #EE_OUTP]
        mov x9, #IO_CHUNK
        str x9, [sp, #EE_OUTLEFT]
        ADD_OFF x0, x19, W_DEF
        add x1, sp, #EE_INP
        add x2, sp, #EE_INLEFT
        add x3, sp, #EE_OUTP
        add x4, sp, #EE_OUTLEFT
        mov w5, #1
        bl asmgz_deflate
        mov x25, x0
        cmp w0, #0
        blt Lee_deferr
        mov x9, #IO_CHUNK
        ldr x10, [sp, #EE_OUTLEFT]
        sub x9, x9, x10
        cbz x9, Lee_fno_out
        LDR64 x10, x19, W_COMP_SIZE
        add x10, x10, x9
        STR64 x10, x19, W_COMP_SIZE
        LDR8 w11, x19, W_CUR_ZIP64
        cbnz w11, Lee_comp_ok
        MOV64 x12, 0xFFFFFFFF
        cmp x10, x12
        bhi Lee_limit
Lee_comp_ok
        mov x0, x19
        ADD_OFF x1, x19, W_OUTBUF
        mov x2, x9
        bl w_write
        cbnz w0, Lee_ret
Lee_fno_out
        cmp x25, #1
        beq Lee_after_deflate
        cmp x25, #2
        beq Lee_deferr
        b Lee_floop
Lee_deferr
        mov w9, #-13
        STR32 w9, x19, W_STATE
        mov w0, #-13
        b Lee_ret
Lee_after_deflate
        LDR8 w9, x19, W_PATCH
        cbz w9, Lee_descriptor
        LDR64 x9, x19, W_OUT_POS
        str x9, [sp, #EE_SAVED]
;   # patch the local header
        mov x0, x19
        LDR64 x1, x19, W_LOCAL_OFFSET
        add x1, x1, #14
        bl w_seek
        cbnz w0, Lee_ret
        add x26, sp, #EE_BUF
        LDR32 w9, x19, W_CRC
        str w9, [x26]
        LDR8 w10, x19, W_CUR_ZIP64
        cbnz w10, Lee_patch_z64
        LDR64 x9, x19, W_COMP_SIZE
        str w9, [x26, #4]
        LDR64 x9, x19, W_UNCOMP_SIZE
        str w9, [x26, #8]
        mov x0, x19
        mov x1, x26
        mov x2, #12
        bl w_write
        cbnz w0, Lee_ret
        b Lee_patch_restore
Lee_patch_z64
        mov w9, #-1
        str w9, [x26, #4]
        str w9, [x26, #8]
        mov x0, x19
        mov x1, x26
        mov x2, #12
        bl w_write
        cbnz w0, Lee_ret
        mov x0, x19
        LDR64 x1, x19, W_LOCAL_OFFSET
        add x1, x1, #30
        LDR16 w9, x19, W_NAME_LEN
        add x1, x1, x9
        add x1, x1, #4
        bl w_seek
        cbnz w0, Lee_ret
        add x26, sp, #EE_BUF
        LDR64 x9, x19, W_UNCOMP_SIZE
        str x9, [x26, #16]
        LDR64 x9, x19, W_COMP_SIZE
        str x9, [x26, #24]
        mov x0, x19
        add x1, x26, #16
        mov x2, #16
        bl w_write
        cbnz w0, Lee_ret
Lee_patch_restore
        mov x0, x19
        ldr x1, [sp, #EE_SAVED]
        bl w_seek
        cbnz w0, Lee_ret
        ldr x9, [sp, #EE_SAVED]
        STR64 x9, x19, W_OUT_POS
        b Lee_trailer_done
Lee_descriptor
        add x26, sp, #EE_BUF
        MOV64 x9, 0x08074b50
        str w9, [x26]
        LDR32 w9, x19, W_CRC
        str w9, [x26, #4]
        LDR8 w10, x19, W_CUR_ZIP64
        cbnz w10, Lee_desc_z64
        LDR64 x9, x19, W_COMP_SIZE
        str w9, [x26, #8]
        LDR64 x9, x19, W_UNCOMP_SIZE
        str w9, [x26, #12]
        mov x0, x19
        mov x1, x26
        mov x2, #16
        bl w_write
        cbnz w0, Lee_ret
        b Lee_trailer_done
Lee_desc_z64
        LDR64 x9, x19, W_COMP_SIZE
        str x9, [x26, #8]
        LDR64 x9, x19, W_UNCOMP_SIZE
        str x9, [x26, #16]
        mov x0, x19
        mov x1, x26
        mov x2, #24
        bl w_write
        cbnz w0, Lee_ret
Lee_trailer_done
        LDR64 x9, x19, W_ENTRY_COUNT
        mov x10, #REC_SIZE
        mul x9, x9, x10
        ADD_OFF x26, x19, W_RECS
        add x26, x26, x9
        LDR64 x10, x19, W_COMP_SIZE
        str x10, [x26, #REC_COMP]
        LDR64 x10, x19, W_UNCOMP_SIZE
        str x10, [x26, #REC_UNCOMP]
        LDR32 w10, x19, W_CRC
        str w10, [x26, #REC_CRC]
        LDR64 x9, x19, W_ENTRY_COUNT
        add x9, x9, #1
        STR64 x9, x19, W_ENTRY_COUNT
        STR32 wzr, x19, W_STATE
        mov w0, #0
        b Lee_ret
Lee_state
        mov w0, #-12
        b Lee_ret
Lee_limit
        mov w9, #-7
        STR32 w9, x19, W_STATE
        mov w0, #-7
Lee_ret
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #160
        ret
Lee_arg_nopop
        mov w0, #-1
        ret

WD_CD EQU 112
WD_EXTRA EQU 160
WD_Z64 EQU 192
WD_LOC EQU 248
WD_EOCD EQU 272

        ALIGN 4
; -----| finish the archive and write the central directory
asmzip_writer_done
        EXPORT asmzip_writer_done
        cbz x0, Lwd_arg_nopop
        stp x29, x30, [sp, #-320]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        stp x25, x26, [sp, #64]
        stp x27, x28, [sp, #80]
        mov x19, x0
        LDR32 w9, x19, W_STATE
        cbz w9, Lwd_ready
        cmp w9, #0
        bgt Lwd_state
        mov w0, w9
        b Lwd_ret
Lwd_ready
;   # NEVER: reject before writing the central directory
        LDR32 w9, x19, W_ZIP64_MODE
        cmp w9, #2
        bne Lwd_cd_start
        LDR64 x9, x19, W_ENTRY_COUNT
        MOV64 x10, 65535
        cmp x9, x10
        bhs Lwd_limit
        LDR64 x9, x19, W_OUT_POS
        MOV64 x10, 0xFFFFFFFF
        cmp x9, x10
        bhi Lwd_limit
Lwd_cd_start
        LDR64 x9, x19, W_OUT_POS
        STR64 x9, x19, W_CD_OFFSET
        mov x20, #0
Lwd_cd_loop
        LDR64 x9, x19, W_ENTRY_COUNT
        cmp x20, x9
        bhs Lwd_cd_done
        mov x9, #REC_SIZE
        mul x9, x20, x9
        ADD_OFF x21, x19, W_RECS
        add x21, x21, x9
        ldr w9, [x21, #REC_NAME_OFF]
        ADD_OFF x22, x19, W_NAMES
        add x22, x22, x9
        ldrh w23, [x21, #REC_NAME_LEN]
        ldrh w24, [x21, #REC_ISZIP64]
;   # central directory header
        add x26, sp, #WD_CD
        MOV64 x9, 0x02014b50
        str w9, [x26]
        MOV64 x9, 0x031E
        mov x10, #20
        cbz w24, Lwd_made_ok
        MOV64 x9, 0x032D
        mov x10, #45
Lwd_made_ok
        lsl w10, w10, #16
        orr w9, w9, w10
        str w9, [x26, #4]
        ldrh w9, [x21, #REC_METHOD]
        ldrh w10, [x21, #REC_FLAGS]
        lsl w9, w9, #16
        orr w9, w9, w10
        str w9, [x26, #8]
        ldr w9, [x21, #REC_DATE]
        lsl w9, w9, #16
        ldrh w10, [x21, #REC_TIME]
        orr w9, w9, w10
        str w9, [x26, #12]
        ldr w9, [x21, #REC_CRC]
        str w9, [x26, #16]
        cbnz w24, Lwd_cd_z64
        ldr x9, [x21, #REC_COMP]
        str w9, [x26, #20]
        ldr x9, [x21, #REC_UNCOMP]
        str w9, [x26, #24]
        ldr x9, [x21, #REC_LOCAL]
        MOV64 x10, 0xFFFFFFFF
        cmp x9, x10
        bhi Lwd_cd_offset_bad
        add x27, x26, #42
        str w9, [x27]
        mov w9, #0
        b Lwd_cd_sizes_done
Lwd_cd_z64
        mov w9, #-1
        str w9, [x26, #20]
        str w9, [x26, #24]
        add x27, x26, #42
        str w9, [x27]
        mov w9, #28
        b Lwd_cd_sizes_done
Lwd_cd_offset_bad
        mov w9, #-7
        STR32 w9, x19, W_STATE
        mov w0, #-7
        b Lwd_ret
Lwd_cd_sizes_done
        add x27, x26, #28
        strh w23, [x27]
        strh w9, [x27, #2]
        strh wzr, [x26, #32]
        strh wzr, [x26, #34]
        strh wzr, [x26, #36]
        add x27, x26, #38
        ldr w9, [x21, #REC_ATTR]
        str w9, [x27]
        mov x0, x19
        mov x1, x26
        mov x2, #46
        bl w_write
        cbnz w0, Lwd_ret
        mov x0, x19
        mov x1, x22
        mov x2, x23
        bl w_write
        cbnz w0, Lwd_ret
        cbz w24, Lwd_cd_next
        add x26, sp, #WD_EXTRA
        MOV64 x9, 0x00180001
        str w9, [x26]
        ldr x9, [x21, #REC_UNCOMP]
        str x9, [x26, #4]
        ldr x9, [x21, #REC_COMP]
        str x9, [x26, #12]
        ldr x9, [x21, #REC_LOCAL]
        str x9, [x26, #20]
        mov x0, x19
        mov x1, x26
        mov x2, #28
        bl w_write
        cbnz w0, Lwd_ret
Lwd_cd_next
        add x20, x20, #1
        b Lwd_cd_loop
Lwd_cd_done
;   # decide on ZIP64 end records
        mov x24, #0
        LDR32 w9, x19, W_ZIP64_MODE
        cmp w9, #1
        beq Lwd_use_z64
        LDR8 w9, x19, W_ZIP64_ANY
        cbnz w9, Lwd_use_z64
        LDR64 x20, x19, W_ENTRY_COUNT
        MOV64 x10, 65535
        cmp x20, x10
        bhs Lwd_use_z64
        LDR64 x21, x19, W_CD_OFFSET
        MOV64 x10, 0xFFFFFFFF
        cmp x21, x10
        bhi Lwd_use_z64
        LDR64 x22, x19, W_OUT_POS
        sub x22, x22, x21
        cmp x22, x10
        bhi Lwd_use_z64
        b Lwd_eocd_classic
Lwd_use_z64
        LDR32 w9, x19, W_ZIP64_MODE
        cmp w9, #2
        beq Lwd_limit
        LDR64 x22, x19, W_OUT_POS
        LDR64 x23, x19, W_OUT_POS
        LDR64 x21, x19, W_CD_OFFSET
        sub x23, x23, x21
;   # ZIP64 end of central directory record
        add x26, sp, #WD_Z64
        MOV64 x9, 0x06064b50
        str w9, [x26]
        mov x9, #44
        str x9, [x26, #4]
        MOV64 x9, 0x002D032D
        str w9, [x26, #12]
        str xzr, [x26, #16]
        LDR64 x9, x19, W_ENTRY_COUNT
        str x9, [x26, #24]
        str x9, [x26, #32]
        str x23, [x26, #40]
        str x21, [x26, #48]
        mov x0, x19
        mov x1, x26
        mov x2, #56
        bl w_write
        cbnz w0, Lwd_ret
;   # ZIP64 end of central directory locator
        add x26, sp, #WD_LOC
        MOV64 x9, 0x07064b50
        str w9, [x26]
        str wzr, [x26, #4]
        str x22, [x26, #8]
        mov w9, #1
        str w9, [x26, #16]
        mov x0, x19
        mov x1, x26
        mov x2, #20
        bl w_write
        cbnz w0, Lwd_ret
;   # classic EOCD with ZIP64 markers
        add x26, sp, #WD_EOCD
        MOV64 x9, 0x06054b50
        str w9, [x26]
        str wzr, [x26, #4]
        mov w9, #-1
        str w9, [x26, #8]
        str w9, [x26, #12]
        str w9, [x26, #16]
        strh wzr, [x26, #20]
        mov x0, x19
        mov x1, x26
        mov x2, #22
        bl w_write
        cbnz w0, Lwd_ret
        b Lwd_finish
Lwd_eocd_classic
        add x26, sp, #WD_EOCD
        MOV64 x9, 0x06054b50
        str w9, [x26]
        str wzr, [x26, #4]
        LDR64 x9, x19, W_ENTRY_COUNT
        strh w9, [x26, #8]
        strh w9, [x26, #10]
        LDR64 x9, x19, W_OUT_POS
        LDR64 x10, x19, W_CD_OFFSET
        sub x9, x9, x10
        str w9, [x26, #12]
        str w10, [x26, #16]
        strh wzr, [x26, #20]
        mov x0, x19
        mov x1, x26
        mov x2, #22
        bl w_write
        cbnz w0, Lwd_ret
Lwd_finish
        mov w9, #2
        STR32 w9, x19, W_STATE
        mov w0, #0
        b Lwd_ret
Lwd_state
        mov w0, #-12
        b Lwd_ret
Lwd_limit
        mov w9, #-7
        STR32 w9, x19, W_STATE
        mov w0, #-7
Lwd_ret
        ldp x27, x28, [sp, #80]
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #320
        ret
Lwd_arg_nopop
        mov w0, #-1
        ret

        END
