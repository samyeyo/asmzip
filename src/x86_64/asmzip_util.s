# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

.text

.globl asmzip_utf8_valid
.hidden asmzip_utf8_valid
# -----| return 1 for valid UTF-8 and 0 otherwise
.type asmzip_utf8_valid, @function
asmzip_utf8_valid:
    xor ecx, ecx
.Luv_loop:
    cmp rcx, rsi
    jae .Luv_ok
    movzx eax, byte ptr [rdi + rcx]
    cmp eax, 0x80
    jb .Luv_ascii
    cmp eax, 0xc2
    jb .Luv_bad
    cmp eax, 0xdf
    jbe .Luv_two
    cmp eax, 0xef
    jbe .Luv_three
    cmp eax, 0xf4
    jbe .Luv_four
    jmp .Luv_bad
.Luv_ascii:
    inc rcx
    jmp .Luv_loop
.Luv_two:
    lea rdx, [rcx + 1]
    cmp rdx, rsi
    jae .Luv_bad
    movzx edx, byte ptr [rdi + rcx + 1]
    and edx, 0xc0
    cmp edx, 0x80
    jne .Luv_bad
    add rcx, 2
    jmp .Luv_loop
.Luv_three:
    lea rdx, [rcx + 2]
    cmp rdx, rsi
    jae .Luv_bad
    movzx r8d, byte ptr [rdi + rcx + 1]
    movzx r9d, byte ptr [rdi + rcx + 2]
    and r9d, 0xc0
    cmp r9d, 0x80
    jne .Luv_bad
    cmp eax, 0xe0
    je .Luv_e0
    cmp eax, 0xed
    je .Luv_ed
    mov r10d, r8d
    and r10d, 0xc0
    cmp r10d, 0x80
    jne .Luv_bad
    jmp .Luv_three_ok
.Luv_e0:
    cmp r8d, 0xa0
    jb .Luv_bad
    cmp r8d, 0xbf
    ja .Luv_bad
    jmp .Luv_three_ok
.Luv_ed:
    cmp r8d, 0x80
    jb .Luv_bad
    cmp r8d, 0x9f
    ja .Luv_bad
.Luv_three_ok:
    add rcx, 3
    jmp .Luv_loop
.Luv_four:
    lea rdx, [rcx + 3]
    cmp rdx, rsi
    jae .Luv_bad
    movzx r8d, byte ptr [rdi + rcx + 1]
    movzx r9d, byte ptr [rdi + rcx + 2]
    movzx r10d, byte ptr [rdi + rcx + 3]
    and r9d, 0xc0
    cmp r9d, 0x80
    jne .Luv_bad
    and r10d, 0xc0
    cmp r10d, 0x80
    jne .Luv_bad
    cmp eax, 0xf0
    je .Luv_f0
    cmp eax, 0xf4
    je .Luv_f4
    mov r10d, r8d
    and r10d, 0xc0
    cmp r10d, 0x80
    jne .Luv_bad
    jmp .Luv_four_ok
.Luv_f0:
    cmp r8d, 0x90
    jb .Luv_bad
    cmp r8d, 0xbf
    ja .Luv_bad
    jmp .Luv_four_ok
.Luv_f4:
    cmp r8d, 0x80
    jb .Luv_bad
    cmp r8d, 0x8f
    ja .Luv_bad
.Luv_four_ok:
    add rcx, 4
    jmp .Luv_loop
.Luv_ok:
    mov eax, 1
    ret
.Luv_bad:
    xor eax, eax
    ret
.size asmzip_utf8_valid, .-asmzip_utf8_valid

.globl asmzip_path_ok
.hidden asmzip_path_ok
# -----| return 1 when the entry name is a safe relative path, 0 otherwise
# Rejects: empty, leading '/', backslash, control bytes, colons, Windows
# invalid characters, reserved device names, empty parts, "." and ".." parts,
# and parts ending in a dot or space. A trailing '/' is allowed.
.type asmzip_path_ok, @function
asmzip_path_ok:
    test rsi, rsi
    jz .Lpo_bad_nopop
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    mov rbx, rdi
    mov r12, rsi
    xor r13d, r13d
    xor r14d, r14d
.Lpo_byte:
    cmp r13, r12
    je .Lpo_end_part
    movzx eax, byte ptr [rbx + r13]
    test eax, eax
    jz .Lpo_bad
    cmp eax, 0x20
    jb .Lpo_bad
    cmp eax, 0x7f
    je .Lpo_bad
    cmp eax, 0x5c
    je .Lpo_bad
    cmp eax, 0x3a
    je .Lpo_bad
    cmp eax, 0x22
    je .Lpo_bad
    cmp eax, 0x3c
    je .Lpo_bad
    cmp eax, 0x3e
    je .Lpo_bad
    cmp eax, 0x7c
    je .Lpo_bad
    cmp eax, 0x3f
    je .Lpo_bad
    cmp eax, 0x2a
    je .Lpo_bad
    cmp eax, 0x2f
    je .Lpo_slash
    inc r13
    jmp .Lpo_byte
.Lpo_slash:
    mov r8, r13
    sub r8, r14
    jz .Lpo_bad
    lea rdi, [rbx + r14]
    mov rsi, r8
    call po_part_ok
    test eax, eax
    jz .Lpo_bad
    lea r14, [r13 + 1]
    mov r13, r14
    cmp r13, r12
    jb .Lpo_byte
    jmp .Lpo_ok
.Lpo_end_part:
    mov r8, r13
    sub r8, r14
    jz .Lpo_ok
    lea rdi, [rbx + r14]
    mov rsi, r8
    call po_part_ok
    test eax, eax
    jz .Lpo_bad
.Lpo_ok:
    mov eax, 1
    jmp .Lpo_ret
.Lpo_bad:
    xor eax, eax
.Lpo_ret:
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.Lpo_bad_nopop:
    xor eax, eax
    ret
.size asmzip_path_ok, .-asmzip_path_ok

# -----| check one path part for Windows-unsafe names
# rdi = part pointer, rsi = part length; returns 1 ok, 0 bad
.type po_part_ok, @function
po_part_ok:
    test rsi, rsi
    jz .Lpp_bad
    cmp rsi, 1
    jne .Lpp_dot2
    cmp byte ptr [rdi], '.'
    je .Lpp_bad
    jmp .Lpp_last
.Lpp_dot2:
    cmp rsi, 2
    jne .Lpp_last
    cmp byte ptr [rdi], '.'
    jne .Lpp_last
    cmp byte ptr [rdi + 1], '.'
    je .Lpp_bad
.Lpp_last:
    movzx eax, byte ptr [rdi + rsi - 1]
    cmp al, '.'
    je .Lpp_bad
    cmp al, ' '
    je .Lpp_bad
    xor ecx, ecx
.Lpp_find_dot:
    cmp rcx, rsi
    jae .Lpp_base_done
    cmp byte ptr [rdi + rcx], '.'
    je .Lpp_base_done
    inc rcx
    jmp .Lpp_find_dot
.Lpp_base_done:
.Lpp_trim:
    test rcx, rcx
    jz .Lpp_good
    cmp byte ptr [rdi + rcx - 1], ' '
    jne .Lpp_base_check
    dec rcx
    jmp .Lpp_trim
.Lpp_base_check:
    cmp rcx, 3
    jne .Lpp_chk4
    movzx eax, byte ptr [rdi]
    or eax, 0x20
    movzx edx, byte ptr [rdi + 1]
    or edx, 0x20
    movzx r8d, byte ptr [rdi + 2]
    or r8d, 0x20
    cmp eax, 'c'
    jne .Lpp_try_prn
    cmp edx, 'o'
    jne .Lpp_try_prn
    cmp r8d, 'n'
    je .Lpp_bad
.Lpp_try_prn:
    cmp eax, 'p'
    jne .Lpp_try_aux
    cmp edx, 'r'
    jne .Lpp_try_aux
    cmp r8d, 'n'
    je .Lpp_bad
.Lpp_try_aux:
    cmp eax, 'a'
    jne .Lpp_try_nul
    cmp edx, 'u'
    jne .Lpp_try_nul
    cmp r8d, 'x'
    je .Lpp_bad
.Lpp_try_nul:
    cmp eax, 'n'
    jne .Lpp_good
    cmp edx, 'u'
    jne .Lpp_good
    cmp r8d, 'l'
    je .Lpp_bad
    jmp .Lpp_good
.Lpp_chk4:
    cmp rcx, 4
    jne .Lpp_chk6
    movzx eax, byte ptr [rdi + 3]
    cmp al, '1'
    jb .Lpp_good
    cmp al, '9'
    ja .Lpp_good
    movzx eax, byte ptr [rdi]
    or eax, 0x20
    movzx edx, byte ptr [rdi + 1]
    or edx, 0x20
    movzx r8d, byte ptr [rdi + 2]
    or r8d, 0x20
    cmp eax, 'c'
    jne .Lpp_try_lpt
    cmp edx, 'o'
    jne .Lpp_try_lpt
    cmp r8d, 'm'
    je .Lpp_bad
.Lpp_try_lpt:
    cmp eax, 'l'
    jne .Lpp_good
    cmp edx, 'p'
    jne .Lpp_good
    cmp r8d, 't'
    je .Lpp_bad
    jmp .Lpp_good
.Lpp_chk6:
    cmp rcx, 6
    jne .Lpp_chk7
    movzx eax, byte ptr [rdi]
    or eax, 0x20
    cmp al, 'c'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 1]
    or eax, 0x20
    cmp al, 'l'
    je .Lpp_clock
    cmp al, 'o'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 2]
    or eax, 0x20
    cmp al, 'n'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 3]
    or eax, 0x20
    cmp al, 'i'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 4]
    or eax, 0x20
    cmp al, 'n'
    jne .Lpp_good
    cmp byte ptr [rdi + 5], '$'
    je .Lpp_bad
    jmp .Lpp_good
.Lpp_clock:
    movzx eax, byte ptr [rdi + 2]
    or eax, 0x20
    cmp al, 'o'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 3]
    or eax, 0x20
    cmp al, 'c'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 4]
    or eax, 0x20
    cmp al, 'k'
    jne .Lpp_good
    cmp byte ptr [rdi + 5], '$'
    je .Lpp_bad
    jmp .Lpp_good
.Lpp_chk7:
    cmp rcx, 7
    jne .Lpp_good
    movzx eax, byte ptr [rdi]
    or eax, 0x20
    cmp al, 'c'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 1]
    or eax, 0x20
    cmp al, 'o'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 2]
    or eax, 0x20
    cmp al, 'n'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 3]
    or eax, 0x20
    cmp al, 'o'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 4]
    or eax, 0x20
    cmp al, 'u'
    jne .Lpp_good
    movzx eax, byte ptr [rdi + 5]
    or eax, 0x20
    cmp al, 't'
    jne .Lpp_good
    cmp byte ptr [rdi + 6], '$'
    je .Lpp_bad
.Lpp_good:
    mov eax, 1
    ret
.Lpp_bad:
    xor eax, eax
    ret
.size po_part_ok, .-po_part_ok

.section .note.GNU-stack,"",@progbits
