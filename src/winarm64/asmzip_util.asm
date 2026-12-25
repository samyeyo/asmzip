; asmzip
; Copyright (c) 2027 Tine Samir
; MIT License

        INCLUDE macros.inc

        AREA |.text|, CODE, READONLY, ALIGN=2

        ALIGN 4
; -----| return 1 for valid UTF-8 and 0 otherwise
asmzip_utf8_valid
        EXPORT asmzip_utf8_valid
        mov x2, #0
Luv_loop
        cmp x2, x1
        bhs Luv_ok
        ldrb w3, [x0, x2]
        cmp w3, #0x80
        blo Luv_ascii
        cmp w3, #0xc2
        blo Luv_bad
        cmp w3, #0xdf
        bls Luv_two
        cmp w3, #0xef
        bls Luv_three
        cmp w3, #0xf4
        bls Luv_four
        b Luv_bad
Luv_ascii
        add x2, x2, #1
        b Luv_loop
Luv_two
        add x4, x2, #1
        cmp x4, x1
        bhs Luv_bad
        ldrb w4, [x0, x4]
        and w4, w4, #0xc0
        cmp w4, #0x80
        bne Luv_bad
        add x2, x2, #2
        b Luv_loop
Luv_three
        add x4, x2, #2
        cmp x4, x1
        bhs Luv_bad
        add x5, x2, #1
        ldrb w6, [x0, x5]
        ldrb w7, [x0, x4]
        and w7, w7, #0xc0
        cmp w7, #0x80
        bne Luv_bad
        cmp w3, #0xe0
        beq Luv_e0
        cmp w3, #0xed
        beq Luv_ed
        and w8, w6, #0xc0
        cmp w8, #0x80
        bne Luv_bad
        b Luv_three_ok
Luv_e0
        cmp w6, #0xa0
        blo Luv_bad
        cmp w6, #0xbf
        bhi Luv_bad
        b Luv_three_ok
Luv_ed
        cmp w6, #0x80
        blo Luv_bad
        cmp w6, #0x9f
        bhi Luv_bad
Luv_three_ok
        add x2, x2, #3
        b Luv_loop
Luv_four
        add x4, x2, #3
        cmp x4, x1
        bhs Luv_bad
        add x5, x2, #1
        add x8, x2, #2
        ldrb w6, [x0, x5]
        ldrb w7, [x0, x8]
        ldrb w9, [x0, x4]
        and w7, w7, #0xc0
        cmp w7, #0x80
        bne Luv_bad
        and w9, w9, #0xc0
        cmp w9, #0x80
        bne Luv_bad
        cmp w3, #0xf0
        beq Luv_f0
        cmp w3, #0xf4
        beq Luv_f4
        and w8, w6, #0xc0
        cmp w8, #0x80
        bne Luv_bad
        b Luv_four_ok
Luv_f0
        cmp w6, #0x90
        blo Luv_bad
        cmp w6, #0xbf
        bhi Luv_bad
        b Luv_four_ok
Luv_f4
        cmp w6, #0x80
        blo Luv_bad
        cmp w6, #0x8f
        bhi Luv_bad
Luv_four_ok
        add x2, x2, #4
        b Luv_loop
Luv_ok
        mov w0, #1
        ret
Luv_bad
        mov w0, #0
        ret

        ALIGN 4
; -----| return 1 when the entry name is a safe relative path, 0 otherwise
; Rejects: empty, leading '/', backslash, control bytes, drive letters,
; empty path parts, "." and ".." parts. A trailing '/' is allowed.
asmzip_path_ok
        EXPORT asmzip_path_ok
        cbz x1, Lpo_bad
        ldrb w2, [x0]
        cmp w2, #0x2f
        beq Lpo_bad
        cmp w2, #0x5c
        beq Lpo_bad
        cmp x1, #2
        blo Lpo_scan_start
        ldrb w3, [x0, #1]
        cmp w3, #0x3a
        bne Lpo_scan_start
        orr w2, w2, #0x20
        cmp w2, #0x61
        blo Lpo_scan_start
        cmp w2, #0x7a
        bls Lpo_bad
Lpo_scan_start
;   # index and part start
        mov x2, #0
        mov x3, #0
Lpo_byte
        cmp x2, x1
        beq Lpo_end_part
        ldrb w4, [x0, x2]
        cbz w4, Lpo_bad
        cmp w4, #0x20
        blo Lpo_bad
        cmp w4, #0x7f
        beq Lpo_bad
        cmp w4, #0x5c
        beq Lpo_bad
        cmp w4, #0x2f
        beq Lpo_slash
        add x2, x2, #1
        b Lpo_byte
Lpo_slash
;   # part is s[start..index)
        sub x5, x2, x3
        cbz x5, Lpo_bad
        cmp x5, #1
        bne Lpo_chk2
        ldrb w6, [x0, x3]
        cmp w6, #0x2e
        beq Lpo_bad
        b Lpo_part_ok
Lpo_chk2
        cmp x5, #2
        bne Lpo_part_ok
        ldrb w6, [x0, x3]
        cmp w6, #0x2e
        bne Lpo_part_ok
        add x7, x3, #1
        ldrb w6, [x0, x7]
        cmp w6, #0x2e
        beq Lpo_bad
Lpo_part_ok
        add x3, x2, #1
        add x2, x2, #1
        cmp x3, x1
        blo Lpo_byte
        b Lpo_ok
Lpo_end_part
;   # last part (no trailing slash)
        sub x5, x2, x3
        cbz x5, Lpo_bad
        cmp x5, #1
        bne Lpo_end_chk2
        ldrb w6, [x0, x3]
        cmp w6, #0x2e
        beq Lpo_bad
        b Lpo_ok
Lpo_end_chk2
        cmp x5, #2
        bne Lpo_ok
        ldrb w6, [x0, x3]
        cmp w6, #0x2e
        bne Lpo_ok
        add x7, x3, #1
        ldrb w6, [x0, x7]
        cmp w6, #0x2e
        beq Lpo_bad
Lpo_ok
        mov w0, #1
        ret
Lpo_bad
        mov w0, #0
        ret

        END
