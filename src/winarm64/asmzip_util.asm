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
; Rejects: empty, leading '/', backslash, control bytes, colons, Windows
; invalid characters, reserved device names, empty parts, "." and ".." parts,
; and parts ending in a dot or space. A trailing '/' is allowed.
asmzip_path_ok
        EXPORT asmzip_path_ok
        cbz x1, Lpo_bad_nopop
        stp x29, x30, [sp, #-64]!
        stp x19, x20, [sp, #16]
        stp x21, x22, [sp, #32]
        mov x19, x0
        mov x20, x1
        mov x21, #0
        mov x22, #0
Lpo_byte
        cmp x21, x20
        beq Lpo_end_part
        ldrb w4, [x19, x21]
        cbz w4, Lpo_bad
        cmp w4, #0x20
        blo Lpo_bad
        cmp w4, #0x7f
        beq Lpo_bad
        cmp w4, #0x5c
        beq Lpo_bad
        cmp w4, #0x3a
        beq Lpo_bad
        cmp w4, #0x22
        beq Lpo_bad
        cmp w4, #0x3c
        beq Lpo_bad
        cmp w4, #0x3e
        beq Lpo_bad
        cmp w4, #0x7c
        beq Lpo_bad
        cmp w4, #0x3f
        beq Lpo_bad
        cmp w4, #0x2a
        beq Lpo_bad
        cmp w4, #0x2f
        beq Lpo_slash
        add x21, x21, #1
        b Lpo_byte
Lpo_slash
        sub x5, x21, x22
        cbz x5, Lpo_bad
        add x0, x19, x22
        mov x1, x5
        bl po_part_ok
        cbz w0, Lpo_bad
        add x22, x21, #1
        mov x21, x22
        cmp x21, x20
        blo Lpo_byte
        b Lpo_ok
Lpo_end_part
        sub x5, x21, x22
        cbz x5, Lpo_ok
        add x0, x19, x22
        mov x1, x5
        bl po_part_ok
        cbz w0, Lpo_bad
Lpo_ok
        mov w0, #1
        b Lpo_ret
Lpo_bad
        mov w0, #0
Lpo_ret
        ldp x21, x22, [sp, #32]
        ldp x19, x20, [sp, #16]
        ldp x29, x30, [sp], #64
        ret
Lpo_bad_nopop
        mov w0, #0
        ret

        ALIGN 4
; -----| check one path part for Windows-unsafe names
; x0 = part pointer, x1 = part length; returns 1 ok, 0 bad
po_part_ok
        cbz x1, Lpp_bad
        cmp x1, #1
        bne Lpp_dot2
        ldrb w2, [x0]
        cmp w2, #0x2e
        beq Lpp_bad
        b Lpp_last
Lpp_dot2
        cmp x1, #2
        bne Lpp_last
        ldrb w2, [x0]
        cmp w2, #0x2e
        bne Lpp_last
        ldrb w3, [x0, #1]
        cmp w3, #0x2e
        beq Lpp_bad
Lpp_last
        sub x4, x1, #1
        ldrb w2, [x0, x4]
        cmp w2, #0x2e
        beq Lpp_bad
        cmp w2, #0x20
        beq Lpp_bad
        mov x5, #0
Lpp_find_dot
        cmp x5, x1
        bhs Lpp_base_done
        ldrb w2, [x0, x5]
        cmp w2, #0x2e
        beq Lpp_base_done
        add x5, x5, #1
        b Lpp_find_dot
Lpp_base_done
Lpp_trim
        cbz x5, Lpp_good
        sub x4, x5, #1
        ldrb w2, [x0, x4]
        cmp w2, #0x20
        bne Lpp_base_check
        sub x5, x5, #1
        b Lpp_trim
Lpp_base_check
        cmp x5, #3
        bne Lpp_chk4
        ldrb w2, [x0]
        orr w2, w2, #0x20
        ldrb w3, [x0, #1]
        orr w3, w3, #0x20
        ldrb w4, [x0, #2]
        orr w4, w4, #0x20
        cmp w2, #0x63
        bne Lpp_try_prn
        cmp w3, #0x6f
        bne Lpp_try_prn
        cmp w4, #0x6e
        beq Lpp_bad
Lpp_try_prn
        cmp w2, #0x70
        bne Lpp_try_aux
        cmp w3, #0x72
        bne Lpp_try_aux
        cmp w4, #0x6e
        beq Lpp_bad
Lpp_try_aux
        cmp w2, #0x61
        bne Lpp_try_nul
        cmp w3, #0x75
        bne Lpp_try_nul
        cmp w4, #0x78
        beq Lpp_bad
Lpp_try_nul
        cmp w2, #0x6e
        bne Lpp_good
        cmp w3, #0x75
        bne Lpp_good
        cmp w4, #0x6c
        beq Lpp_bad
        b Lpp_good
Lpp_chk4
        cmp x5, #4
        bne Lpp_chk6
        cmp x5, #6
        bne Lpp_chk7
        ldrb w2, [x0]
        orr w2, w2, #0x20
        cmp w2, #0x63
        bne Lpp_good
        ldrb w2, [x0, #1]
        orr w2, w2, #0x20
        cmp w2, #0x6c
        beq Lpp_clock
        cmp w2, #0x6f
        bne Lpp_good
        ldrb w2, [x0, #2]
        orr w2, w2, #0x20
        cmp w2, #0x6e
        bne Lpp_good
        ldrb w2, [x0, #3]
        orr w2, w2, #0x20
        cmp w2, #0x69
        bne Lpp_good
        ldrb w2, [x0, #4]
        orr w2, w2, #0x20
        cmp w2, #0x6e
        bne Lpp_good
        ldrb w2, [x0, #5]
        cmp w2, #0x24
        beq Lpp_bad
        b Lpp_good
Lpp_clock
        ldrb w2, [x0, #2]
        orr w2, w2, #0x20
        cmp w2, #0x6f
        bne Lpp_good
        ldrb w2, [x0, #3]
        orr w2, w2, #0x20
        cmp w2, #0x63
        bne Lpp_good
        ldrb w2, [x0, #4]
        orr w2, w2, #0x20
        cmp w2, #0x6b
        bne Lpp_good
        ldrb w2, [x0, #5]
        cmp w2, #0x24
        beq Lpp_bad
        b Lpp_good
Lpp_chk7
        cmp x5, #7
        bne Lpp_good
        ldrb w2, [x0]
        orr w2, w2, #0x20
        cmp w2, #0x63
        bne Lpp_good
        ldrb w2, [x0, #1]
        orr w2, w2, #0x20
        cmp w2, #0x6f
        bne Lpp_good
        ldrb w2, [x0, #2]
        orr w2, w2, #0x20
        cmp w2, #0x6e
        bne Lpp_good
        ldrb w2, [x0, #3]
        orr w2, w2, #0x20
        cmp w2, #0x6f
        bne Lpp_good
        ldrb w2, [x0, #4]
        orr w2, w2, #0x20
        cmp w2, #0x75
        bne Lpp_good
        ldrb w2, [x0, #5]
        orr w2, w2, #0x20
        cmp w2, #0x74
        bne Lpp_good
        ldrb w2, [x0, #6]
        cmp w2, #0x24
        beq Lpp_bad
Lpp_good
        cmp w6, #0x39
        bhi Lpp_good
        ldrb w2, [x0]
        orr w2, w2, #0x20
        ldrb w3, [x0, #1]
        orr w3, w3, #0x20
        ldrb w4, [x0, #2]
        orr w4, w4, #0x20
        cmp w2, #0x63
        bne Lpp_try_lpt
        cmp w3, #0x6f
        bne Lpp_try_lpt
        cmp w4, #0x6d
        beq Lpp_bad
Lpp_try_lpt
        cmp w2, #0x6c
        bne Lpp_good
        cmp w3, #0x70
        bne Lpp_good
        cmp w4, #0x74
        beq Lpp_bad
        b Lpp_good
Lpp_chk6
        cmp x5, #6
        bne Lpp_good
        ldrb w2, [x0]
        orr w2, w2, #0x20
        cmp w2, #0x63
        bne Lpp_good
        ldrb w2, [x0, #1]
        orr w2, w2, #0x20
        cmp w2, #0x6c
        bne Lpp_good
        ldrb w2, [x0, #2]
        orr w2, w2, #0x20
        cmp w2, #0x6f
        bne Lpp_good
        ldrb w2, [x0, #3]
        orr w2, w2, #0x20
        cmp w2, #0x63
        bne Lpp_good
        ldrb w2, [x0, #4]
        orr w2, w2, #0x20
        cmp w2, #0x6b
        bne Lpp_good
        ldrb w2, [x0, #5]
        cmp w2, #0x24
        beq Lpp_bad
Lpp_good
        mov w0, #1
        ret
Lpp_bad
        mov w0, #0
        ret

        END
