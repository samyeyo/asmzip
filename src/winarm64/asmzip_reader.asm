; asmzip
; Copyright (c) 2027 Tine Samir
; MIT License

        INCLUDE macros.inc

        IMPORT asmgz_crc32_update
        IMPORT asmgz_inflate
        IMPORT asmgz_inflate_init_format
        IMPORT asmzip_path_ok
        IMPORT asmzip_utf8_valid

        AREA |.text|, CODE, READONLY, ALIGN=2

IO_CTX EQU 0
IO_READ_AT EQU 8
IO_WRITE EQU 16
IO_SEEK_WRITE EQU 24
IO_SIZE EQU 32

R_IO EQU 0
R_LIMITS EQU 8
RL_ENTRIES EQU 8
RL_NAME EQU 16
RL_ENTRY_SIZE EQU 24
RL_TOTAL EQU 32
RL_RATIO EQU 40
RL_EXTRA EQU 48
R_FILE_SIZE EQU 56
R_CD_OFFSET EQU 64
R_CD_SIZE EQU 72
R_ENTRY_COUNT EQU 80
R_TOTAL_UNCOMP EQU 88
R_SCAN_POS EQU 96
R_SCAN_INDEX EQU 104
R_CUR_INDEX EQU 112
R_CUR_LOCAL_OFFSET EQU 120
R_CUR_DATA_OFFSET EQU 128
R_CUR_COMP_SIZE EQU 136
R_CUR_UNCOMP_SIZE EQU 144
R_CUR_OUT_TOTAL EQU 152
R_CUR_IN_FETCHED EQU 160
R_CUR_CRC EQU 168
R_CUR_METHOD EQU 172
R_CUR_FLAGS EQU 176
R_CUR_ZIP64 EQU 180
R_STATE EQU 184
R_CUR_DOS_TIME EQU 188
R_CUR_DOS_DATE EQU 192
R_CUR_EXT_ATTR EQU 196
R_CUR_NAME_LEN EQU 200
R_IN_LEN EQU 204
R_IN_POS EQU 208
R_RESERVED EQU 212
R_INF EQU 216
R_INBUF EQU 40272
R_NAMEBUF EQU 106320
R_OVERLAP_DONE EQU 171856
R_OVERLAP_TABLE EQU 171864
R_OVERLAP_FLAGS EQU 25337688
R_SIZE EQU 26386264
OVERLAP_CAP EQU 1048576

INFO_NAME EQU 0
INFO_NAME_LEN EQU 8
INFO_METHOD EQU 12
INFO_FLAGS EQU 14
INFO_CRC EQU 16
INFO_TIME EQU 20
INFO_DATE EQU 24
INFO_ATTR EQU 28
INFO_COMP EQU 32
INFO_UNCOMP EQU 40
INFO_DATAOFF EQU 48
INFO_ISDIR EQU 56
INFO_ISZIP64 EQU 57
INFO_ISSYM EQU 58

INBUF_SIZE EQU 66048

L_MAX_ENTRIES EQU 0
L_MAX_NAME EQU 8
L_MAX_ENTRY_SIZE EQU 16
L_MAX_TOTAL EQU 24
L_MAX_RATIO EQU 32
L_MAX_EXTRA EQU 40


        ALIGN 4
; -----| read exactly n bytes at an absolute offset
; x0 = reader, x1 = offset, x2 = buf, x3 = n; returns 0 or ASMZIP_ERR_IO
r_read_at
        cbz x3, Lra_ok
        stp x29, x30, [sp, #-32]!
        stp x19, x20, [sp, #16]
        mov x19, x3
        LDR64 x9, x0, R_IO
        LDR64 x10, x9, IO_READ_AT
        LDR64 x0, x9, IO_CTX
        blr x10
        cmp x0, x19
        bne Lra_fail
        mov w0, #0
        b Lra_ret
Lra_fail
        mov w0, #-2
Lra_ret
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #32
        ret
Lra_ok
        mov w0, #0
        ret

        ALIGN 4
; -----| find the central directory record of an entry
; x0 = reader, x1 = index; returns position or negative status
r_locate
        stp x29, x30, [sp, #-64]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        str x23, [sp, #48]
        mov x19, x0
        mov x20, x1
        LDR64 x9, x19, R_ENTRY_COUNT
        cmp x20, x9
        bhs Llo_arg
        LDR64 x21, x19, R_SCAN_POS
        LDR64 x22, x19, R_SCAN_INDEX
        cmp x20, x22
        bhs Llo_go
        LDR64 x21, x19, R_CD_OFFSET
        mov x22, #0
Llo_go
        cmp x22, x20
        bhs Llo_found
        mov x0, x19
        mov x1, x21
        ADD_OFF x2, x19, R_INBUF
        mov x3, #46
        bl r_read_at
        cbnz w0, Llo_io
        ADD_OFF x23, x19, R_INBUF
        MOV64 x9, 0x02014b50
        ldr w10, [x23]
        cmp w10, w9
        bne Llo_fmt
        ldrh w9, [x23, #28]
        ldrh w10, [x23, #30]
        add x9, x9, x10
        ldrh w10, [x23, #32]
        add x9, x9, x10
        add x9, x9, #46
        add x21, x21, x9
        LDR64 x10, x19, R_CD_OFFSET
        LDR64 x11, x19, R_CD_SIZE
        add x10, x10, x11
        cmp x21, x10
        bhi Llo_fmt
        add x22, x22, #1
        b Llo_go
Llo_found
        STR64 x21, x19, R_SCAN_POS
        STR64 x22, x19, R_SCAN_INDEX
        mov x0, x21
        b Llo_ret
Llo_arg
        MOV64 x0, 0xFFFFFFFFFFFFFFFF
        b Llo_ret
Llo_io
        MOV64 x0, 0xFFFFFFFFFFFFFFFE
        b Llo_ret
Llo_fmt
        MOV64 x0, 0xFFFFFFFFFFFFFFFD
Llo_ret
        ldr x23, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #64
        ret

        ALIGN 4
; -----| parse the ZIP64 extra field
; x0 = extra bytes, x1 = extra length, x2 = params block
; params block: [0] comp32, [4] uncomp32, [8] off32, [12] disk32,
;               [16] comp64 out, [24] uncomp64 out, [32] off64 out, [40] disk32 out
; returns 0 ok, -3 format, -4 unsupported disk number
r_z64_extra
        ldr w3, [x2, #0]
        cmp w3, #-1
        beq Lzx_need
        ldr w3, [x2, #4]
        cmp w3, #-1
        beq Lzx_need
        ldr w3, [x2, #8]
        cmp w3, #-1
        beq Lzx_need
        ldr w3, [x2, #12]
        mov w4, #0xFFFF
        cmp w3, w4
        beq Lzx_need
        mov w0, #0
        ret
Lzx_need
;   # cursor
        mov x4, #0
Lzx_loop
        add x5, x4, #4
        cmp x5, x1
        bhi Lzx_bad
        add x8, x0, x4
        ldrh w6, [x8]
        ldrh w7, [x8, #2]
        add x9, x5, x7
        cmp x9, x1
        bhi Lzx_bad
        cmp w6, #1
        beq Lzx_found
        mov x4, x9
        b Lzx_loop
Lzx_found
;   # data pointer and remaining bytes
        add x8, x8, #4
        mov x9, x7
;   # uncompressed size
        ldr w3, [x2, #4]
        cmp w3, #-1
        bne Lzx_no_uncomp
        cmp x9, #8
        blo Lzx_bad
        ldr x10, [x8]
        str x10, [x2, #24]
        add x8, x8, #8
        sub x9, x9, #8
Lzx_no_uncomp
;   # compressed size
        ldr w3, [x2, #0]
        cmp w3, #-1
        bne Lzx_no_comp
        cmp x9, #8
        blo Lzx_bad
        ldr x10, [x8]
        str x10, [x2, #16]
        add x8, x8, #8
        sub x9, x9, #8
Lzx_no_comp
;   # local header offset
        ldr w3, [x2, #8]
        cmp w3, #-1
        bne Lzx_no_off
        cmp x9, #8
        blo Lzx_bad
        ldr x10, [x8]
        str x10, [x2, #32]
        add x8, x8, #8
        sub x9, x9, #8
Lzx_no_off
;   # disk number start
        ldr w3, [x2, #12]
        mov w4, #0xFFFF
        cmp w3, w4
        bne Lzx_ok
        cmp x9, #4
        blo Lzx_bad
        ldr w10, [x8]
        cbnz w10, Lzx_disk
        str w10, [x2, #40]
Lzx_ok
        mov w0, #0
        ret
Lzx_bad
        mov w0, #-3
        ret
Lzx_disk
        mov w0, #-4
        ret

PC_FLAGS EQU 64
PC_METHOD EQU 68
PC_NAMELEN EQU 72
PC_EXTRALEN EQU 76
PC_COMMENT EQU 80
PC_TIME EQU 84
PC_DATE EQU 88
PC_CRC EQU 92
PC_ATTR EQU 96
PC_ISZ64 EQU 104
PC_PARAMS EQU 112
PC_CDEND EQU 168

        ALIGN 4
; -----| parse one central directory record, check fields and limits
; x0 = reader, x1 = CD record position
; Returns the CD record length (> 0) in x0, or a negative error.
; Stores the parsed entry fields in the reader state (data offset is set by r_parse).
r_parse_cd
        cbz x0, Lpc_arg_nopop
        stp x29, x30, [sp, #-176]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        mov x19, x0
        mov x20, x1
        LDR64 x9, x19, R_CD_OFFSET
        LDR64 x10, x19, R_CD_SIZE
        add x21, x9, x10
        str x21, [sp, #PC_CDEND]
;   # header must lie inside the central directory
        subs x11, x20, x9
        blo Lpc_fmt
        cmp x11, x10
        bhi Lpc_fmt
        sub x12, x10, x11
        cmp x12, #46
        blo Lpc_fmt
        mov x0, x19
        mov x1, x20
        ADD_OFF x2, x19, R_INBUF
        mov x3, #46
        bl r_read_at
        cbnz w0, Lpc_ret
        ADD_OFF x22, x19, R_INBUF
        MOV64 x9, 0x02014b50
        ldr w10, [x22]
        cmp w10, w9
        bne Lpc_fmt
        ldrh w9, [x22, #8]
        str w9, [sp, #PC_FLAGS]
        ldrh w9, [x22, #10]
        str w9, [sp, #PC_METHOD]
        ldrh w9, [x22, #12]
        str w9, [sp, #PC_TIME]
        ldrh w9, [x22, #14]
        str w9, [sp, #PC_DATE]
        ldr w9, [x22, #16]
        str w9, [sp, #PC_CRC]
        ldr w9, [x22, #20]
        str w9, [sp, #PC_PARAMS]
        ldr w9, [x22, #24]
        str w9, [sp, #(PC_PARAMS + 4)]
        ldrh w9, [x22, #28]
        str w9, [sp, #PC_NAMELEN]
        ldrh w9, [x22, #30]
        str w9, [sp, #PC_EXTRALEN]
        ldrh w9, [x22, #32]
        str w9, [sp, #PC_COMMENT]
        ldrh w9, [x22, #34]
        str w9, [sp, #(PC_PARAMS + 12)]
        ldr w9, [x22, #38]
        str w9, [sp, #PC_ATTR]
        ldr w9, [x22, #42]
        str w9, [sp, #(PC_PARAMS + 8)]
;   # name and extra lengths
        ldr w10, [sp, #PC_NAMELEN]
        cbz w10, Lpc_fmt
        LDR64 x11, x19, RL_NAME
        cmp x10, x11
        bhi Lpc_limit
        ldr w10, [sp, #PC_EXTRALEN]
        LDR64 x11, x19, RL_EXTRA
        cmp x10, x11
        bhi Lpc_limit
;   # record bounds
        ldr w10, [sp, #PC_NAMELEN]
        ldr w11, [sp, #PC_EXTRALEN]
        ldr w12, [sp, #PC_COMMENT]
        add x13, x10, x11
        add x13, x13, x12
        add x13, x13, #46
        adds x13, x13, x20
        bcs Lpc_fmt
        ldr x14, [sp, #PC_CDEND]
        cmp x13, x14
        bhi Lpc_fmt
;   # flags and method
        ldr w9, [sp, #PC_FLAGS]
        mov w10, #0x2061
        tst w9, w10
        bne Lpc_unsup
        ldr w9, [sp, #PC_METHOD]
        cbz w9, Lpc_method_ok
        cmp w9, #8
        bne Lpc_unsup
Lpc_method_ok
        ldr w9, [sp, #(PC_PARAMS + 12)]
        cbz w9, Lpc_disk_ok
        mov w10, #0xFFFF
        cmp w9, w10
        bne Lpc_unsup
Lpc_disk_ok
;   # read the name
        ldr w3, [sp, #PC_NAMELEN]
        mov x0, x19
        add x1, x20, #46
        ADD_OFF x2, x19, R_NAMEBUF
        bl r_read_at
        cbnz w0, Lpc_ret
;   # default 64-bit values from the 32-bit fields
        ldr w9, [sp, #(PC_PARAMS + 0)]
        str x9, [sp, #(PC_PARAMS + 16)]
        ldr w9, [sp, #(PC_PARAMS + 4)]
        str x9, [sp, #(PC_PARAMS + 24)]
        ldr w9, [sp, #(PC_PARAMS + 8)]
        str x9, [sp, #(PC_PARAMS + 32)]
        ldr w9, [sp, #(PC_PARAMS + 12)]
        str w9, [sp, #(PC_PARAMS + 40)]
        str wzr, [sp, #PC_ISZ64]
;   # ZIP64 markers
        ldr w9, [sp, #(PC_PARAMS + 0)]
        cmp w9, #-1
        beq Lpc_need_extra
        ldr w9, [sp, #(PC_PARAMS + 4)]
        cmp w9, #-1
        beq Lpc_need_extra
        ldr w9, [sp, #(PC_PARAMS + 8)]
        cmp w9, #-1
        beq Lpc_need_extra
        ldr w9, [sp, #(PC_PARAMS + 12)]
        mov w10, #0xFFFF
        cmp w9, w10
        beq Lpc_need_extra
        b Lpc_after_extra
Lpc_need_extra
        mov w9, #1
        str w9, [sp, #PC_ISZ64]
        ldr w9, [sp, #PC_EXTRALEN]
        cbz w9, Lpc_fmt
        ldr w3, [sp, #PC_EXTRALEN]
        ldr w10, [sp, #PC_NAMELEN]
        mov x0, x19
        add x1, x20, #46
        add x1, x1, x10
        ADD_OFF x2, x19, R_INBUF
        bl r_read_at
        cbnz w0, Lpc_ret
        ADD_OFF x0, x19, R_INBUF
        ldr w1, [sp, #PC_EXTRALEN]
        add x2, sp, #PC_PARAMS
        bl r_z64_extra
        cbz w0, Lpc_after_extra
        cmp w0, #-4
        beq Lpc_unsup
        b Lpc_fmt
Lpc_after_extra
;   # stored entries need equal sizes
        ldr w9, [sp, #PC_METHOD]
        cbnz w9, Lpc_not_store
        ldr x9, [sp, #(PC_PARAMS + 16)]
        ldr x10, [sp, #(PC_PARAMS + 24)]
        cmp x9, x10
        bne Lpc_size
Lpc_not_store
        ldr x9, [sp, #(PC_PARAMS + 24)]
        LDR64 x10, x19, RL_ENTRY_SIZE
        cmp x9, x10
        bhi Lpc_limit
        MOV64 x11, 1048576
        cmp x9, x11
        bhi Lpc_ratio_check
        b Lpc_ratio_ok
Lpc_ratio_check
        ldr x12, [sp, #(PC_PARAMS + 16)]
        cbz x12, Lpc_limit
        LDR64 x13, x19, RL_RATIO
        umulh x14, x12, x13
        cbnz x14, Lpc_ratio_ok
        mul x14, x12, x13
        cmp x9, x14
        bhi Lpc_limit
Lpc_ratio_ok
;   # local header offset must leave room for the 30-byte header
        ldr x9, [sp, #(PC_PARAMS + 32)]
        LDR64 x10, x19, R_CD_OFFSET
        cmp x9, x10
        bhs Lpc_offset
        sub x11, x10, x9
        cmp x11, #30
        blo Lpc_offset
;   # store the entry fields
        STR64 x9, x19, R_CUR_LOCAL_OFFSET
        ldr x9, [sp, #(PC_PARAMS + 16)]
        STR64 x9, x19, R_CUR_COMP_SIZE
        ldr x9, [sp, #(PC_PARAMS + 24)]
        STR64 x9, x19, R_CUR_UNCOMP_SIZE
        ldr w9, [sp, #PC_CRC]
        STR32 w9, x19, R_CUR_CRC
        ldr w9, [sp, #PC_METHOD]
        STR32 w9, x19, R_CUR_METHOD
        ldr w9, [sp, #PC_FLAGS]
        STR32 w9, x19, R_CUR_FLAGS
        ldr w9, [sp, #PC_ISZ64]
        STR32 w9, x19, R_CUR_ZIP64
        ldr w9, [sp, #PC_TIME]
        STR32 w9, x19, R_CUR_DOS_TIME
        ldr w9, [sp, #PC_DATE]
        STR32 w9, x19, R_CUR_DOS_DATE
        ldr w9, [sp, #PC_ATTR]
        STR32 w9, x19, R_CUR_EXT_ATTR
        ldr w9, [sp, #PC_NAMELEN]
        STR32 w9, x19, R_CUR_NAME_LEN
;   # return the CD record length
        ldr w9, [sp, #PC_NAMELEN]
        ldr w10, [sp, #PC_EXTRALEN]
        ldr w11, [sp, #PC_COMMENT]
        add x0, x9, x10
        add x0, x0, x11
        add x0, x0, #46
        b Lpc_ret
Lpc_fmt
        MOV64 x0, 0xFFFFFFFFFFFFFFFD
        b Lpc_ret
Lpc_unsup
        MOV64 x0, 0xFFFFFFFFFFFFFFFC
        b Lpc_ret
Lpc_size
        MOV64 x0, 0xFFFFFFFFFFFFFFFA
        b Lpc_ret
Lpc_limit
        MOV64 x0, 0xFFFFFFFFFFFFFFF9
        b Lpc_ret
Lpc_offset
        MOV64 x0, 0xFFFFFFFFFFFFFFF5
Lpc_ret
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #176
        ret
Lpc_arg_nopop
        MOV64 x0, 0xFFFFFFFFFFFFFFFF
        ret

RP_DATAOFF EQU 40

        ALIGN 4
; -----| parse one central directory record and validate its local header
; x0 = reader, x1 = CD record position, x2 = info or NULL; returns 0 or error
r_parse
        cbz x0, Lrp_arg_nopop
        stp x29, x30, [sp, #-48]!
        stp x19, x20, [sp, #16]
        str x21, [sp, #32]
        mov x19, x0
        mov x21, x2
        bl r_parse_cd
        cmp x0, #0
        blt Lrp_ret
        LDR64 x20, x19, R_CUR_LOCAL_OFFSET
        mov x0, x19
        mov x1, x20
        ADD_OFF x2, x19, R_INBUF
        mov x3, #30
        bl r_read_at
        cbnz w0, Lrp_ret
        ADD_OFF x9, x19, R_INBUF
        MOV64 x10, 0x04034b50
        ldr w11, [x9]
        cmp w11, w10
        bne Lrp_fmt
        ldrh w10, [x9, #8]
        LDR32 w11, x19, R_CUR_METHOD
        cmp w10, w11
        bne Lrp_fmt
        ldrh w10, [x9, #26]
        LDR32 w11, x19, R_CUR_NAME_LEN
        cmp w10, w11
        bne Lrp_fmt
;   # data offset and bounds
        ldrh w12, [x9, #28]
        add x13, x20, #30
        add x13, x13, x11
        adds x13, x13, x12
        bcs Lrp_offset
        LDR64 x14, x19, R_CD_OFFSET
        cmp x13, x14
        bhi Lrp_offset
        sub x15, x14, x13
        LDR64 x16, x19, R_CUR_COMP_SIZE
        cmp x16, x15
        bhi Lrp_offset
        str x13, [sp, #RP_DATAOFF]
;   # local name must match the central directory name
        LDR32 w3, x19, R_CUR_NAME_LEN
        mov x0, x19
        add x1, x20, #30
        ADD_OFF x2, x19, R_INBUF
        bl r_read_at
        cbnz w0, Lrp_ret
        ADD_OFF x9, x19, R_INBUF
        ADD_OFF x10, x19, R_NAMEBUF
        LDR32 w12, x19, R_CUR_NAME_LEN
        mov x13, #0
Lrp_cmp
        cmp x13, x12
        bhs Lrp_cmp_ok
        ldrb w14, [x9, x13]
        ldrb w15, [x10, x13]
        cmp w14, w15
        bne Lrp_fmt
        add x13, x13, #1
        b Lrp_cmp
Lrp_cmp_ok
        ldr x9, [sp, #RP_DATAOFF]
        STR64 x9, x19, R_CUR_DATA_OFFSET
;   # optional info block
        cbz x21, Lrp_ok
        ADD_OFF x9, x19, R_NAMEBUF
        str x9, [x21, #INFO_NAME]
        LDR32 w9, x19, R_CUR_NAME_LEN
        str w9, [x21, #INFO_NAME_LEN]
        LDR32 w9, x19, R_CUR_METHOD
        strh w9, [x21, #INFO_METHOD]
        LDR32 w9, x19, R_CUR_FLAGS
        strh w9, [x21, #INFO_FLAGS]
        LDR32 w9, x19, R_CUR_CRC
        str w9, [x21, #INFO_CRC]
        LDR32 w9, x19, R_CUR_DOS_TIME
        str w9, [x21, #INFO_TIME]
        LDR32 w9, x19, R_CUR_DOS_DATE
        str w9, [x21, #INFO_DATE]
        LDR32 w9, x19, R_CUR_EXT_ATTR
        str w9, [x21, #INFO_ATTR]
        LDR64 x9, x19, R_CUR_COMP_SIZE
        str x9, [x21, #INFO_COMP]
        LDR64 x9, x19, R_CUR_UNCOMP_SIZE
        str x9, [x21, #INFO_UNCOMP]
        LDR64 x9, x19, R_CUR_DATA_OFFSET
        str x9, [x21, #INFO_DATAOFF]
        LDR32 w9, x19, R_CUR_ZIP64
        strb w9, [x21, #INFO_ISZIP64]
        mov w9, #0
        LDR32 w10, x19, R_CUR_NAME_LEN
        ADD_OFF x11, x19, R_NAMEBUF
        add x11, x11, x10
        ldrb w12, [x11, #-1]
        cmp w12, #0x2f
        beq Lrp_dir_set
        LDR32 w13, x19, R_CUR_EXT_ATTR
        tst w13, #0x10
        beq Lrp_dir_store
Lrp_dir_set
        mov w9, #1
Lrp_dir_store
        strb w9, [x21, #INFO_ISDIR]
        LDR32 w9, x19, R_CUR_EXT_ATTR
        lsr w9, w9, #16
        and w9, w9, #0xF000
        MOV64 x10, 0xA000
        cmp x9, x10
        cset w9, eq
        strb w9, [x21, #INFO_ISSYM]
        strb wzr, [x21, #(INFO_ISSYM + 1)]
Lrp_ok
        mov x0, #0
        b Lrp_ret
Lrp_fmt
        MOV64 x0, 0xFFFFFFFFFFFFFFFD
        b Lrp_ret
Lrp_offset
        MOV64 x0, 0xFFFFFFFFFFFFFFF5
Lrp_ret
        ldr x21, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #48
        ret
Lrp_arg_nopop
        MOV64 x0, 0xFFFFFFFFFFFFFFFF
        ret

        ALIGN 4
; -----| get reader state size in bytes
asmzip_reader_size
        EXPORT asmzip_reader_size
        MOV64 x0, R_SIZE
        ret

RI_TAILOFF EQU 96
RI_EOCOFF EQU 104
RI_ENTRIES EQU 112
RI_CDSIZE EQU 120
RI_CDOFF EQU 128
RI_POS EQU 136
RI_REMAIN EQU 144
RI_TOTAL EQU 152

        ALIGN 4
; -----| initialise reader state and read the central directory
asmzip_reader_init
        EXPORT asmzip_reader_init
        cbz x0, Lri_arg_nopop
        cbz x1, Lri_arg_nopop
        LDR64 x9, x1, IO_READ_AT
        cbz x9, Lri_arg_nopop
        LDR64 x9, x1, IO_SIZE
        cbz x9, Lri_arg_nopop
        stp x29, x30, [sp, #-160]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        stp x25, x26, [sp, #64]
        stp x27, x28, [sp, #80]
        mov x19, x0
        mov x20, x1
        mov x21, x2
;   # zero the reader state
        mov x9, x19
        MOV64 x10, (R_OVERLAP_TABLE / 8)
        mov x11, #0
Lri_zero
        str x11, [x9], #8
        subs x10, x10, #1
        bne Lri_zero
        STR64 x20, x19, R_IO
        MOV64 x9, 1000000
        STR64 x9, x19, RL_ENTRIES
        mov x9, #4096
        STR64 x9, x19, RL_NAME
        MOV64 x9, 1073741824
        STR64 x9, x19, RL_ENTRY_SIZE
        MOV64 x9, 4294967296
        STR64 x9, x19, RL_TOTAL
        mov x9, #1000
        STR64 x9, x19, RL_RATIO
        MOV64 x9, 65535
        STR64 x9, x19, RL_EXTRA
        cbz x21, Lri_limits_done
        ldr x9, [x21, #L_MAX_ENTRIES]
        cbz x9, Lri_lim1
        STR64 x9, x19, RL_ENTRIES
Lri_lim1
        ldr x9, [x21, #L_MAX_NAME]
        cbz x9, Lri_lim2
        STR64 x9, x19, RL_NAME
Lri_lim2
        ldr x9, [x21, #L_MAX_ENTRY_SIZE]
        cbz x9, Lri_lim3
        STR64 x9, x19, RL_ENTRY_SIZE
Lri_lim3
        ldr x9, [x21, #L_MAX_TOTAL]
        cbz x9, Lri_lim4
        STR64 x9, x19, RL_TOTAL
Lri_lim4
        ldr x9, [x21, #L_MAX_RATIO]
        cbz x9, Lri_lim5
        STR64 x9, x19, RL_RATIO
Lri_lim5
        ldr x9, [x21, #L_MAX_EXTRA]
        cbz x9, Lri_limits_done
        STR64 x9, x19, RL_EXTRA
Lri_limits_done
        LDR64 x9, x19, RL_NAME
        MOV64 x10, 65535
        cmp x9, x10
        bls Lri_name_ok
        STR64 x10, x19, RL_NAME
Lri_name_ok
        LDR64 x9, x19, RL_EXTRA
        cmp x9, x10
        bls Lri_extra_ok
        STR64 x10, x19, RL_EXTRA
Lri_extra_ok
;   # input size
        LDR64 x9, x20, IO_SIZE
        LDR64 x0, x20, IO_CTX
        blr x9
        cmp x0, #22
        blo Lri_fmt
        STR64 x0, x19, R_FILE_SIZE
        mov x22, x0
;   # read the tail for the end of central directory record
        MOV64 x9, 65557
        cmp x22, x9
        bhs Lri_tail_size
        mov x9, x22
Lri_tail_size
        mov x23, x9
        sub x24, x22, x23
        str x24, [sp, #RI_TAILOFF]
        mov x0, x19
        mov x1, x24
        ADD_OFF x2, x19, R_INBUF
        mov x3, x23
        bl r_read_at
        cbnz w0, Lri_ret
        mov x25, x23
        sub x25, x25, #22
Lri_scan_loop
        ADD_OFF x9, x19, R_INBUF
        add x10, x9, x25
        MOV64 x11, 0x06054b50
        ldr w12, [x10]
        cmp w12, w11
        bne Lri_scan_next
        ldrh w12, [x10, #20]
        add x13, x25, #22
        add x13, x13, x12
        cmp x13, x23
        beq Lri_scan_found
Lri_scan_next
        cbz x25, Lri_fmt
        sub x25, x25, #1
        b Lri_scan_loop
Lri_scan_found
        ldr x9, [sp, #RI_TAILOFF]
        add x9, x9, x25
        str x9, [sp, #RI_EOCOFF]
        ADD_OFF x26, x19, R_INBUF
        add x26, x26, x25
        ldrh w9, [x26, #4]
        cbnz w9, Lri_unsup
        ldrh w9, [x26, #6]
        cbnz w9, Lri_unsup
        ldrh w9, [x26, #8]
        ldrh w10, [x26, #10]
        cmp w9, w10
        bne Lri_unsup
        mov x27, x10
        ldr w20, [x26, #12]
        ldr w21, [x26, #16]
        mov w9, #0xFFFF
        cmp x27, x9
        beq Lri_eocd_z64
        cmp w20, #-1
        beq Lri_eocd_z64
        cmp w21, #-1
        beq Lri_eocd_z64
        str x27, [sp, #RI_ENTRIES]
        str x20, [sp, #RI_CDSIZE]
        str x21, [sp, #RI_CDOFF]
        b Lri_after_eocd
Lri_eocd_z64
        ldr x9, [sp, #RI_EOCOFF]
        cmp x9, #20
        blo Lri_fmt
        sub x24, x9, #20
        str x24, [sp, #RI_POS]
        mov x0, x19
        mov x1, x24
        ADD_OFF x2, x19, R_INBUF
        mov x3, #20
        bl r_read_at
        cbnz w0, Lri_ret
        ADD_OFF x26, x19, R_INBUF
        MOV64 x9, 0x07064b50
        ldr w10, [x26]
        cmp w10, w9
        bne Lri_fmt
        ldr w9, [x26, #4]
        cbnz w9, Lri_unsup
        ldr x22, [x26, #8]
        ldr w9, [x26, #16]
        cmp w9, #1
        bne Lri_unsup
        cmp x22, x24
        bhs Lri_offset
        sub x9, x24, x22
        cmp x9, #56
        blo Lri_offset
        mov x0, x19
        mov x1, x22
        ADD_OFF x2, x19, R_INBUF
        mov x3, #56
        bl r_read_at
        cbnz w0, Lri_ret
        ADD_OFF x26, x19, R_INBUF
        MOV64 x9, 0x06064b50
        ldr w10, [x26]
        cmp w10, w9
        bne Lri_fmt
        ldr x11, [x26, #4]
        cmp x11, #44
        blo Lri_fmt
        sub x12, x24, x22
        cmp x12, #12
        blo Lri_fmt
        sub x12, x12, #12
        cmp x11, x12
        bhi Lri_fmt
        ldr w9, [x26, #16]
        cbnz w9, Lri_unsup
        ldr w9, [x26, #20]
        cbnz w9, Lri_unsup
        ldr x27, [x26, #24]
        ldr x9, [x26, #32]
        cmp x27, x9
        bne Lri_unsup
        ldr x20, [x26, #40]
        ldr x21, [x26, #48]
        str x27, [sp, #RI_ENTRIES]
        str x20, [sp, #RI_CDSIZE]
        str x21, [sp, #RI_CDOFF]
Lri_after_eocd
        ldr x27, [sp, #RI_ENTRIES]
        LDR64 x9, x19, RL_ENTRIES
        cmp x27, x9
        bhi Lri_limit
        ldr x20, [sp, #RI_CDSIZE]
        ldr x21, [sp, #RI_CDOFF]
        LDR64 x9, x19, R_FILE_SIZE
        cmp x21, x9
        bhi Lri_offset
        sub x10, x9, x21
        cmp x20, x10
        bhi Lri_offset
        adds x11, x21, x20
        bcs Lri_offset
        ldr x12, [sp, #RI_EOCOFF]
        cmp x11, x12
        bhi Lri_offset
        str x21, [sp, #RI_POS]
        str x27, [sp, #RI_REMAIN]
        str xzr, [sp, #RI_TOTAL]
        STR64 x21, x19, R_CD_OFFSET
        STR64 x20, x19, R_CD_SIZE
Lri_cd_loop
        ldr x9, [sp, #RI_REMAIN]
        cbz x9, Lri_cd_done
        mov x0, x19
        ldr x1, [sp, #RI_POS]
        mov x2, #0
        bl r_parse_cd
        cmp x0, #0
        blt Lri_ret
        ldr x9, [sp, #RI_POS]
        add x9, x9, x0
        str x9, [sp, #RI_POS]
        ldr x9, [sp, #RI_TOTAL]
        LDR64 x10, x19, R_CUR_UNCOMP_SIZE
        adds x9, x9, x10
        bcs Lri_limit
        LDR64 x11, x19, RL_TOTAL
        cmp x9, x11
        bhi Lri_limit
        str x9, [sp, #RI_TOTAL]
        ldr x9, [sp, #RI_REMAIN]
        sub x9, x9, #1
        str x9, [sp, #RI_REMAIN]
        b Lri_cd_loop
Lri_cd_done
        ldr x9, [sp, #RI_CDOFF]
        STR64 x9, x19, R_SCAN_POS
        ldr x9, [sp, #RI_ENTRIES]
        STR64 x9, x19, R_ENTRY_COUNT
        ldr x9, [sp, #RI_TOTAL]
        STR64 x9, x19, R_TOTAL_UNCOMP
        STR64 xzr, x19, R_SCAN_INDEX
        STR32 wzr, x19, R_STATE
        mov w0, #0
        b Lri_ret
Lri_fmt
        mov w0, #-3
        b Lri_ret
Lri_unsup
        mov w0, #-4
        b Lri_ret
Lri_size
        mov w0, #-6
        b Lri_ret
Lri_limit
        mov w0, #-7
        b Lri_ret
Lri_offset
        mov w0, #-11
Lri_ret
        ldp x27, x28, [sp, #80]
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #160
        ret
Lri_arg_nopop
        mov w0, #-1
        ret

        ALIGN 4
; -----| get the archive entry count
asmzip_reader_count
        EXPORT asmzip_reader_count
        cbz x0, Lrc_zero
        LDR64 x0, x0, R_ENTRY_COUNT
        ret
Lrc_zero
        mov x0, #0
        ret

        ALIGN 4
; -----| get info for one entry
asmzip_reader_entry
        EXPORT asmzip_reader_entry
        cbz x0, Lre_arg_nopop
        cbz x2, Lre_arg_nopop
        stp x29, x30, [sp, #-48]!
        stp x19, x20, [sp, #16]
        str x21, [sp, #32]
        mov x19, x0
        mov x20, x1
        mov x21, x2
        LDR32 w9, x19, R_STATE
        cbnz w9, Lre_state
        mov x0, x19
        mov x1, x20
        bl r_locate
        cmp x0, #0
        blt Lre_ret
        mov x1, x0
        mov x0, x19
        mov x2, x21
        bl r_parse
        b Lre_ret
Lre_state
        mov w0, #-12
Lre_ret
        ldr x21, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #48
        ret
Lre_arg_nopop
        mov w0, #-1
        ret

        ALIGN 4
; -----| sift down one entry in the overlap max-heap
; x0 = table base, x1 = root, x2 = count
r_ov_sift_down
        stp x29, x30, [sp, #-48]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        mov x19, x0
        mov x20, x1
        mov x21, x2
Lsd_loop
        add x9, x20, x20
        add x9, x9, #1
        cmp x9, x21
        bhs Lsd_done
        add x10, x9, #1
        cmp x10, x21
        bhs Lsd_have_child
        add x11, x9, x9, lsl #1
        lsl x11, x11, #3
        add x11, x19, x11
        ldr x12, [x11]
        ldr x13, [x11, #24]
        cmp x12, x13
        bhs Lsd_have_child
        mov x9, x10
Lsd_have_child
        add x11, x9, x9, lsl #1
        lsl x11, x11, #3
        add x11, x19, x11
        add x14, x20, x20, lsl #1
        lsl x14, x14, #3
        add x14, x19, x14
        ldr x12, [x14]
        ldr x13, [x11]
        cmp x12, x13
        bhs Lsd_done
        ldr x4, [x14]
        ldr x5, [x14, #8]
        ldr x6, [x14, #16]
        ldr x7, [x11]
        ldr x8, [x11, #8]
        ldr x22, [x11, #16]
        str x7, [x14]
        str x8, [x14, #8]
        str x22, [x14, #16]
        str x4, [x11]
        str x5, [x11, #8]
        str x6, [x11, #16]
        mov x20, x9
        b Lsd_loop
Lsd_done
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #48
        ret

        ALIGN 4
; -----| build sorted entry footprints and flag overlapping entries once
; x0 = reader; returns 0 or negative status
r_overlap_build
        stp x29, x30, [sp, #-80]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        stp x25, x26, [sp, #64]
        mov x19, x0
        LDR64 x20, x19, R_ENTRY_COUNT
        MOV64 x9, OVERLAP_CAP
        cmp x20, x9
        bhi Lob_limit
        ADD_OFF x21, x19, R_OVERLAP_TABLE
        mov x22, #0
Lob_fill
        cmp x22, x20
        bhs Lob_filled
        mov x0, x19
        mov x1, x22
        bl r_locate
        cmp x0, #0
        blt Lob_fail
        mov x1, x0
        mov x0, x19
        mov x2, #0
        bl r_parse
        cbnz w0, Lob_fail
        add x9, x22, x22, lsl #1
        lsl x9, x9, #3
        add x9, x21, x9
        LDR64 x10, x19, R_CUR_LOCAL_OFFSET
        LDR64 x11, x19, R_CUR_DATA_OFFSET
        LDR64 x12, x19, R_CUR_COMP_SIZE
        add x11, x11, x12
        str x10, [x9]
        str x11, [x9, #8]
        str x22, [x9, #16]
        add x22, x22, #1
        b Lob_fill
Lob_filled
        lsr x22, x20, #1
Lob_heap
        cbz x22, Lob_heap_done
        sub x22, x22, #1
        mov x0, x21
        mov x1, x22
        mov x2, x20
        bl r_ov_sift_down
        b Lob_heap
Lob_heap_done
        mov x23, x20
Lob_sort
        cmp x23, #1
        bls Lob_sorted
        sub x23, x23, #1
        add x9, x23, x23, lsl #1
        lsl x9, x9, #3
        add x9, x21, x9
        ldr x4, [x21]
        ldr x5, [x21, #8]
        ldr x6, [x21, #16]
        ldr x7, [x9]
        ldr x8, [x9, #8]
        ldr x10, [x9, #16]
        str x7, [x21]
        str x8, [x21, #8]
        str x10, [x21, #16]
        str x4, [x9]
        str x5, [x9, #8]
        str x6, [x9, #16]
        mov x0, x21
        mov x1, #0
        mov x2, x23
        bl r_ov_sift_down
        b Lob_sort
Lob_sorted
        ADD_OFF x23, x19, R_OVERLAP_FLAGS
        mov x22, #0
Lob_zero
        cmp x22, x20
        bhs Lob_sweep
        add x9, x23, x22
        strb wzr, [x9]
        add x22, x22, #1
        b Lob_zero
Lob_sweep
        cbz x20, Lob_mark_done
        ldr x24, [x21, #8]
        ldr x25, [x21, #16]
        mov x22, #1
Lob_sweep_loop
        cmp x22, x20
        bhs Lob_mark_done
        add x9, x22, x22, lsl #1
        lsl x9, x9, #3
        add x9, x21, x9
        ldr x10, [x9]
        ldr x11, [x9, #8]
        ldr x12, [x9, #16]
        cmp x10, x24
        bhs Lob_no_mark
        add x13, x23, x12
        mov w14, #1
        strb w14, [x13]
        add x13, x23, x25
        strb w14, [x13]
Lob_no_mark
        cmp x11, x24
        bls Lob_next
        mov x24, x11
        mov x25, x12
Lob_next
        add x22, x22, #1
        b Lob_sweep_loop
Lob_mark_done
        mov x9, #1
        STR64 x9, x19, R_OVERLAP_DONE
        mov w0, #0
        b Lob_ret
Lob_limit
        mov w0, #-7
Lob_fail
        sxtw x9, w0
        STR64 x9, x19, R_OVERLAP_DONE
Lob_ret
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #80
        ret

        ALIGN 4
; -----| open one entry for extraction
asmzip_entry_open
        EXPORT asmzip_entry_open
        cbz x0, Leo_arg_nopop
        stp x29, x30, [sp, #-48]!
        stp x19, x20, [sp, #16]
        str x21, [sp, #32]
        mov x19, x0
        mov x20, x1
        LDR32 w9, x19, R_STATE
        cbnz w9, Leo_state
        mov x0, x19
        mov x1, x20
        bl r_locate
        cmp x0, #0
        blt Leo_ret
        mov x1, x0
        mov x0, x19
        mov x2, #0
        bl r_parse
        cbnz w0, Leo_ret
;   # path safety
        ADD_OFF x0, x19, R_NAMEBUF
        LDR32 w1, x19, R_CUR_NAME_LEN
        bl asmzip_path_ok
        cbz w0, Leo_path
        LDR32 w9, x19, R_CUR_FLAGS
        tst w9, #0x0800
        beq Leo_utf8_ok
        ADD_OFF x0, x19, R_NAMEBUF
        LDR32 w1, x19, R_CUR_NAME_LEN
        bl asmzip_utf8_valid
        cbz w0, Leo_path
Leo_utf8_ok
;   # symlink check
        LDR32 w9, x19, R_CUR_EXT_ATTR
        lsr w9, w9, #16
        and w9, w9, #0xF000
        MOV64 x10, 0xA000
        cmp x9, x10
        beq Leo_symlink
;   # overlap check: built once per archive
        LDR64 x9, x19, R_OVERLAP_DONE
        cbz x9, Leo_ov_build
        cmp x9, #1
        beq Leo_ov_ready
        mov w0, w9
        b Leo_ret
Leo_ov_build
        mov x0, x19
        bl r_overlap_build
        cbnz w0, Leo_ret
Leo_ov_ready
        ADD_OFF x9, x19, R_OVERLAP_FLAGS
        ldrb w9, [x9, x20]
        cbnz w9, Leo_overlap
;   # reload the chosen entry after the scan
        mov x0, x19
        mov x1, x20
        bl r_locate
        cmp x0, #0
        blt Leo_ret
        mov x1, x0
        mov x0, x19
        mov x2, #0
        bl r_parse
        cbnz w0, Leo_ret
        LDR32 w9, x19, R_CUR_METHOD
        cmp w9, #8
        bne Leo_no_inflate
        ADD_OFF x0, x19, R_INF
        mov w1, #2
        bl asmgz_inflate_init_format
        cbnz w0, Leo_deflate
Leo_no_inflate
        STR64 xzr, x19, R_CUR_OUT_TOTAL
        STR64 xzr, x19, R_CUR_IN_FETCHED
        STR32 wzr, x19, R_IN_LEN
        STR32 wzr, x19, R_IN_POS
        STR32 wzr, x19, R_RESERVED
        mov w9, #1
        STR32 w9, x19, R_STATE
        mov w0, #0
        b Leo_ret
Leo_path
        mov w0, #-8
        b Leo_ret
Leo_overlap
        mov w0, #-10
        b Leo_ret
Leo_symlink
        mov w0, #-9
        b Leo_ret
Leo_state
        mov w0, #-12
        b Leo_ret
Leo_deflate
        mov w0, #-13
Leo_ret
        ldr x21, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #48
        ret
Leo_arg_nopop
        mov w0, #-1
        ret

ER_BUF EQU 96
ER_CAP EQU 104
ER_PROD EQU 112
ER_TOTAL EQU 120
ER_INP EQU 128
ER_INLEFT EQU 136
ER_OUTP EQU 144
ER_OUTLEFT EQU 152

        ALIGN 4
; -----| read uncompressed data from the open entry
asmzip_entry_read
        EXPORT asmzip_entry_read
        cbz x0, Ler_arg_nopop
        cbz x3, Ler_arg_nopop
        stp x29, x30, [sp, #-160]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        stp x23, x24, [sp, #48]
        stp x25, x26, [sp, #64]
        mov x19, x0
        stp x1, x2, [sp, #ER_BUF]
        str x3, [sp, #ER_PROD]
        str xzr, [x3]
        LDR32 w9, x19, R_STATE
        cmp w9, #2
        beq Ler_done_zero
        cmp w9, #1
        bne Ler_state
        cbz x2, Ler_arg
        cbz x1, Ler_arg
        LDR32 w9, x19, R_CUR_METHOD
        cbnz w9, Ler_deflate
;   # stored entry
        LDR64 x21, x19, R_CUR_COMP_SIZE
        LDR64 x9, x19, R_CUR_OUT_TOTAL
        sub x21, x21, x9
        cbnz x21, Ler_store_copy
        LDR32 w9, x19, R_RESERVED
        LDR32 w10, x19, R_CUR_CRC
        cmp w9, w10
        bne Ler_crc
        LDR64 x9, x19, R_CUR_OUT_TOTAL
        LDR64 x10, x19, R_CUR_UNCOMP_SIZE
        cmp x9, x10
        bne Ler_size
        mov w9, #2
        STR32 w9, x19, R_STATE
        b Ler_done_zero
Ler_store_copy
        ldr x22, [sp, #ER_CAP]
        cmp x22, x21
        bls Ler_store_n_ok
        mov x22, x21
Ler_store_n_ok
        mov x0, x19
        LDR64 x1, x19, R_CUR_DATA_OFFSET
        LDR64 x9, x19, R_CUR_OUT_TOTAL
        add x1, x1, x9
        ldr x2, [sp, #ER_BUF]
        mov x3, x22
        bl r_read_at
        cbnz w0, Ler_ret
        LDR32 w0, x19, R_RESERVED
        ldr x1, [sp, #ER_BUF]
        mov x2, x22
        bl asmgz_crc32_update
        STR32 w0, x19, R_RESERVED
        LDR64 x9, x19, R_CUR_OUT_TOTAL
        add x9, x9, x22
        STR64 x9, x19, R_CUR_OUT_TOTAL
        ldr x10, [sp, #ER_PROD]
        str x22, [x10]
        LDR64 x11, x19, R_CUR_COMP_SIZE
        cmp x9, x11
        bne Ler_ok
        LDR32 w9, x19, R_RESERVED
        LDR32 w10, x19, R_CUR_CRC
        cmp w9, w10
        bne Ler_crc
        LDR64 x9, x19, R_CUR_OUT_TOTAL
        LDR64 x10, x19, R_CUR_UNCOMP_SIZE
        cmp x9, x10
        bne Ler_size
        mov w9, #2
        STR32 w9, x19, R_STATE
        mov w0, #1
        b Ler_ret
Ler_deflate
        str xzr, [sp, #ER_TOTAL]
Ler_df_loop
        ldr x9, [sp, #ER_CAP]
        ldr x10, [sp, #ER_TOTAL]
        sub x9, x9, x10
        cbz x9, Ler_df_ok
        str x9, [sp, #ER_OUTLEFT]
        ldr x10, [sp, #ER_BUF]
        ldr x11, [sp, #ER_TOTAL]
        add x10, x10, x11
        str x10, [sp, #ER_OUTP]
        LDR32 w9, x19, R_IN_POS
        LDR32 w10, x19, R_IN_LEN
        sub w23, w10, w9
        cbnz w23, Ler_df_have_in
        LDR64 x12, x19, R_CUR_COMP_SIZE
        LDR64 x13, x19, R_CUR_IN_FETCHED
        sub x12, x12, x13
        cbz x12, Ler_df_have_in
        MOV64 x14, INBUF_SIZE
        cmp x14, x12
        bls Ler_df_fetch_n
        mov x14, x12
Ler_df_fetch_n
        mov x22, x14
        mov x0, x19
        LDR64 x1, x19, R_CUR_DATA_OFFSET
        LDR64 x13, x19, R_CUR_IN_FETCHED
        add x1, x1, x13
        ADD_OFF x2, x19, R_INBUF
        mov x3, x22
        bl r_read_at
        cbnz w0, Ler_df_io_err
        LDR64 x9, x19, R_CUR_IN_FETCHED
        add x9, x9, x22
        STR64 x9, x19, R_CUR_IN_FETCHED
        STR32 w22, x19, R_IN_LEN
        STR32 wzr, x19, R_IN_POS
        mov x23, x22
Ler_df_have_in
        str x23, [sp, #ER_INLEFT]
        LDR32 w9, x19, R_IN_POS
        ADD_OFF x10, x19, R_INBUF
        add x10, x10, x9
        str x10, [sp, #ER_INP]
        ADD_OFF x0, x19, R_INF
        add x1, sp, #ER_INP
        add x2, sp, #ER_INLEFT
        add x3, sp, #ER_OUTP
        add x4, sp, #ER_OUTLEFT
        bl asmgz_inflate
        mov x25, x0
        LDR32 w9, x19, R_IN_LEN
        ldr x10, [sp, #ER_INLEFT]
        sub w9, w9, w10
        STR32 w9, x19, R_IN_POS
        ldr x9, [sp, #ER_CAP]
        ldr x10, [sp, #ER_TOTAL]
        sub x9, x9, x10
        ldr x11, [sp, #ER_OUTLEFT]
        sub x26, x9, x11
        cbz x26, Ler_df_no_out
        LDR32 w0, x19, R_RESERVED
        ldr x1, [sp, #ER_BUF]
        ldr x9, [sp, #ER_TOTAL]
        add x1, x1, x9
        mov x2, x26
        bl asmgz_crc32_update
        STR32 w0, x19, R_RESERVED
        ldr x9, [sp, #ER_TOTAL]
        add x9, x9, x26
        str x9, [sp, #ER_TOTAL]
        LDR64 x10, x19, R_CUR_OUT_TOTAL
        add x10, x10, x26
        STR64 x10, x19, R_CUR_OUT_TOTAL
        LDR64 x11, x19, R_CUR_UNCOMP_SIZE
        cmp x10, x11
        bhi Ler_df_size
        LDR64 x12, x19, RL_ENTRY_SIZE
        cmp x10, x12
        bhi Ler_df_limit
Ler_df_no_out
        cmp w25, #0
        blt Ler_df_deflate_err
        cmp w25, #1
        beq Ler_df_done
        ldr x9, [sp, #ER_TOTAL]
        cbnz x9, Ler_df_ok
        cmp w25, #2
        beq Ler_df_need_input
        cmp w25, #3
        beq Ler_df_need_input
        b Ler_df_loop
Ler_df_need_input
        LDR64 x9, x19, R_CUR_IN_FETCHED
        LDR64 x10, x19, R_CUR_COMP_SIZE
        cmp x9, x10
        bhs Ler_df_format
        b Ler_df_loop
Ler_df_done
        LDR32 w9, x19, R_IN_LEN
        LDR32 w10, x19, R_IN_POS
        sub w9, w9, w10
        LDR64 x11, x19, R_CUR_IN_FETCHED
        sub x11, x11, x9
        LDR64 x12, x19, R_CUR_COMP_SIZE
        cmp x11, x12
        bne Ler_df_size
        LDR64 x10, x19, R_CUR_OUT_TOTAL
        LDR64 x11, x19, R_CUR_UNCOMP_SIZE
        cmp x10, x11
        bne Ler_df_size
        LDR32 w9, x19, R_RESERVED
        LDR32 w10, x19, R_CUR_CRC
        cmp w9, w10
        bne Ler_df_crc
        mov w9, #2
        STR32 w9, x19, R_STATE
        ldr x10, [sp, #ER_PROD]
        ldr x9, [sp, #ER_TOTAL]
        str x9, [x10]
        mov w0, #1
        b Ler_ret
Ler_df_ok
        ldr x10, [sp, #ER_PROD]
        ldr x9, [sp, #ER_TOTAL]
        str x9, [x10]
        mov w0, #0
        b Ler_ret
Ler_df_io_err
        mov w25, w0
        b Ler_df_err_done
Ler_df_deflate_err
        mov w25, #-13
        b Ler_df_err_done
Ler_df_format
        mov w25, #-3
        b Ler_df_err_done
Ler_df_size
        mov w25, #-6
        b Ler_df_err_done
Ler_df_crc
        mov w25, #-5
        b Ler_df_err_done
Ler_df_limit
        mov w25, #-7
Ler_df_err_done
        ldr x10, [sp, #ER_PROD]
        ldr x9, [sp, #ER_TOTAL]
        str x9, [x10]
        mov w0, w25
        b Ler_ret
Ler_done_zero
        mov w0, #1
        b Ler_ret
Ler_ok
        mov w0, #0
        b Ler_ret
Ler_state
        mov w0, #-12
        b Ler_ret
Ler_arg
        mov w0, #-1
        b Ler_ret
Ler_crc
        mov w0, #-5
        b Ler_ret
Ler_size
        mov w0, #-6
Ler_ret
        ldp x25, x26, [sp, #64]
        ldp x23, x24, [sp, #48]
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #160
        ret
Ler_arg_nopop
        mov w0, #-1
        ret

        ALIGN 4
; -----| close the open entry
asmzip_entry_close
        EXPORT asmzip_entry_close
        cbz x0, Lec_arg
        LDR32 w9, x0, R_STATE
        cmp w9, #1
        beq Lec_ok
        cmp w9, #2
        beq Lec_ok
        mov w0, #-12
        ret
Lec_ok
        STR32 wzr, x0, R_STATE
        mov w0, #0
        ret
Lec_arg
        mov w0, #-1
        ret

        END
