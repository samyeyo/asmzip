; asmzip
; Copyright (c) 2027 Tine Samir
; MIT License

        OPTION CASEMAP:NONE

        EXTERN asmgz_crc32_update:PROC
        EXTERN asmgz_deflate:PROC
        EXTERN asmgz_deflate_init_format:PROC
        EXTERN asmgz_inflate:PROC
        EXTERN asmgz_inflate_init_format:PROC
        EXTERN CreateFileA:PROC
        EXTERN ReadFile:PROC
        EXTERN WriteFile:PROC
        EXTERN GetFileTime:PROC
        EXTERN GetFileAttributesA:PROC
        EXTERN CloseHandle:PROC
        EXTERN DeleteFileA:PROC

        ; asmzip
        ; Copyright (c) 2027 Tine Samir
        ; MIT License


.code

        PUBLIC i_asmzip_utf8_valid
        ; -----| return 1 for valid UTF-8 and 0 otherwise
i_asmzip_utf8_valid:
    xor ecx, ecx
Luv_loop:
    cmp rcx, rsi
    jae Luv_ok
    movzx eax, byte ptr [rdi + rcx]
    cmp eax, 80h
    jb Luv_ascii
    cmp eax, 0c2h
    jb Luv_bad
    cmp eax, 0dfh
    jbe Luv_two
    cmp eax, 0efh
    jbe Luv_three
    cmp eax, 0f4h
    jbe Luv_four
    jmp Luv_bad
Luv_ascii:
    inc rcx
    jmp Luv_loop
Luv_two:
    lea rdx, [rcx + 1]
    cmp rdx, rsi
    jae Luv_bad
    movzx edx, byte ptr [rdi + rcx + 1]
    and edx, 0c0h
    cmp edx, 80h
    jne Luv_bad
    add rcx, 2
    jmp Luv_loop
Luv_three:
    lea rdx, [rcx + 2]
    cmp rdx, rsi
    jae Luv_bad
    movzx r8d, byte ptr [rdi + rcx + 1]
    movzx r9d, byte ptr [rdi + rcx + 2]
    and r9d, 0c0h
    cmp r9d, 80h
    jne Luv_bad
    cmp eax, 0e0h
    je Luv_e0
    cmp eax, 0edh
    je Luv_ed
    mov r10d, r8d
    and r10d, 0c0h
    cmp r10d, 80h
    jne Luv_bad
    jmp Luv_three_ok
Luv_e0:
    cmp r8d, 0a0h
    jb Luv_bad
    cmp r8d, 0bfh
    ja Luv_bad
    jmp Luv_three_ok
Luv_ed:
    cmp r8d, 80h
    jb Luv_bad
    cmp r8d, 9fh
    ja Luv_bad
Luv_three_ok:
    add rcx, 3
    jmp Luv_loop
Luv_four:
    lea rdx, [rcx + 3]
    cmp rdx, rsi
    jae Luv_bad
    movzx r8d, byte ptr [rdi + rcx + 1]
    movzx r9d, byte ptr [rdi + rcx + 2]
    movzx r10d, byte ptr [rdi + rcx + 3]
    and r9d, 0c0h
    cmp r9d, 80h
    jne Luv_bad
    and r10d, 0c0h
    cmp r10d, 80h
    jne Luv_bad
    cmp eax, 0f0h
    je Luv_f0
    cmp eax, 0f4h
    je Luv_f4
    mov r10d, r8d
    and r10d, 0c0h
    cmp r10d, 80h
    jne Luv_bad
    jmp Luv_four_ok
Luv_f0:
    cmp r8d, 90h
    jb Luv_bad
    cmp r8d, 0bfh
    ja Luv_bad
    jmp Luv_four_ok
Luv_f4:
    cmp r8d, 80h
    jb Luv_bad
    cmp r8d, 8fh
    ja Luv_bad
Luv_four_ok:
    add rcx, 4
    jmp Luv_loop
Luv_ok:
    mov eax, 1
    ret
Luv_bad:
    xor eax, eax
    ret

        PUBLIC i_asmzip_path_ok
        ; -----| return 1 when the entry name is a safe relative path, 0 otherwise
        ; Rejects: empty, leading '/', backslash, control bytes, colons, Windows
        ; invalid characters, reserved device names, empty parts, "." and ".." parts,
        ; and parts ending in a dot or space. A trailing '/' is allowed.
i_asmzip_path_ok:
    test rsi, rsi
    jz Lpo_bad_nopop
    push rbx
    push r12
    push r13
    push r14
    push rsi
    push rdi
    sub rsp, 40
    mov rbx, rdi
    mov r12, rsi
    xor r13d, r13d
    xor r14d, r14d
Lpo_byte:
    cmp r13, r12
    je Lpo_end_part
    movzx eax, byte ptr [rbx + r13]
    test eax, eax
    jz Lpo_bad
    cmp eax, 20h
    jb Lpo_bad
    cmp eax, 7fh
    je Lpo_bad
    cmp eax, 5ch
    je Lpo_bad
    cmp eax, 3ah
    je Lpo_bad
    cmp eax, 22h
    je Lpo_bad
    cmp eax, 3ch
    je Lpo_bad
    cmp eax, 3eh
    je Lpo_bad
    cmp eax, 7ch
    je Lpo_bad
    cmp eax, 3fh
    je Lpo_bad
    cmp eax, 2ah
    je Lpo_bad
    cmp eax, 2fh
    je Lpo_slash
    inc r13
    jmp Lpo_byte
Lpo_slash:
    mov r8, r13
    sub r8, r14
    jz Lpo_bad
    lea rdi, [rbx + r14]
    mov rsi, r8
    call i_po_part_ok
    test eax, eax
    jz Lpo_bad
    lea r14, [r13 + 1]
    mov r13, r14
    cmp r13, r12
    jb Lpo_byte
    jmp Lpo_ok
Lpo_end_part:
    mov r8, r13
    sub r8, r14
    jz Lpo_ok
    lea rdi, [rbx + r14]
    mov rsi, r8
    call i_po_part_ok
    test eax, eax
    jz Lpo_bad
Lpo_ok:
    mov eax, 1
    jmp Lpo_ret
Lpo_bad:
    xor eax, eax
Lpo_ret:
    add rsp, 40
    pop rdi
    pop rsi
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
Lpo_bad_nopop:
    xor eax, eax
    ret

        ; -----| check one path part for Windows-unsafe names
        ; rdi = part pointer, rsi = part length; returns 1 ok, 0 bad
i_po_part_ok:
    test rsi, rsi
    jz Lpp_bad
    cmp rsi, 1
    jne Lpp_dot2
    cmp byte ptr [rdi], 2Eh
    je Lpp_bad
    jmp Lpp_last
Lpp_dot2:
    cmp rsi, 2
    jne Lpp_last
    cmp byte ptr [rdi], 2Eh
    jne Lpp_last
    cmp byte ptr [rdi + 1], 2Eh
    je Lpp_bad
Lpp_last:
    movzx eax, byte ptr [rdi + rsi - 1]
    cmp al, 2Eh
    je Lpp_bad
    cmp al, 20h
    je Lpp_bad
    xor ecx, ecx
Lpp_find_dot:
    cmp rcx, rsi
    jae Lpp_base_done
    cmp byte ptr [rdi + rcx], 2Eh
    je Lpp_base_done
    inc rcx
    jmp Lpp_find_dot
Lpp_base_done:
Lpp_trim:
    test rcx, rcx
    jz Lpp_good
    cmp byte ptr [rdi + rcx - 1], ' '
    jne Lpp_base_check
    dec rcx
    jmp Lpp_trim
Lpp_base_check:
    cmp rcx, 3
    jne Lpp_chk4
    movzx eax, byte ptr [rdi]
    or eax, 20h
    movzx edx, byte ptr [rdi + 1]
    or edx, 20h
    movzx r8d, byte ptr [rdi + 2]
    or r8d, 20h
    cmp eax, 'c'
    jne Lpp_try_prn
    cmp edx, 'o'
    jne Lpp_try_prn
    cmp r8d, 'n'
    je Lpp_bad
Lpp_try_prn:
    cmp eax, 'p'
    jne Lpp_try_aux
    cmp edx, 'r'
    jne Lpp_try_aux
    cmp r8d, 'n'
    je Lpp_bad
Lpp_try_aux:
    cmp eax, 'a'
    jne Lpp_try_nul
    cmp edx, 'u'
    jne Lpp_try_nul
    cmp r8d, 'x'
    je Lpp_bad
Lpp_try_nul:
    cmp eax, 'n'
    jne Lpp_good
    cmp edx, 'u'
    jne Lpp_good
    cmp r8d, 'l'
    je Lpp_bad
    jmp Lpp_good
Lpp_chk4:
    cmp rcx, 4
    jne Lpp_chk6
    movzx eax, byte ptr [rdi + 3]
    cmp al, '1'
    jb Lpp_good
    cmp al, '9'
    ja Lpp_good
    movzx eax, byte ptr [rdi]
    or eax, 20h
    movzx edx, byte ptr [rdi + 1]
    or edx, 20h
    movzx r8d, byte ptr [rdi + 2]
    or r8d, 20h
    cmp eax, 'c'
    jne Lpp_try_lpt
    cmp edx, 'o'
    jne Lpp_try_lpt
    cmp r8d, 'm'
    je Lpp_bad
Lpp_try_lpt:
    cmp eax, 'l'
    jne Lpp_good
    cmp edx, 'p'
    jne Lpp_good
    cmp r8d, 't'
    je Lpp_bad
    jmp Lpp_good
Lpp_chk6:
    cmp rcx, 6
    jne Lpp_chk7
    movzx eax, byte ptr [rdi]
    or eax, 20h
    cmp al, 'c'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 1]
    or eax, 20h
    cmp al, 'l'
    je Lpp_clock
    cmp al, 'o'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 2]
    or eax, 20h
    cmp al, 'n'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 3]
    or eax, 20h
    cmp al, 'i'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 4]
    or eax, 20h
    cmp al, 'n'
    jne Lpp_good
    cmp byte ptr [rdi + 5], '$'
    je Lpp_bad
    jmp Lpp_good
Lpp_clock:
    movzx eax, byte ptr [rdi + 2]
    or eax, 20h
    cmp al, 'o'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 3]
    or eax, 20h
    cmp al, 'c'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 4]
    or eax, 20h
    cmp al, 'k'
    jne Lpp_good
    cmp byte ptr [rdi + 5], '$'
    je Lpp_bad
    jmp Lpp_good
Lpp_chk7:
    cmp rcx, 7
    jne Lpp_good
    movzx eax, byte ptr [rdi]
    or eax, 20h
    cmp al, 'c'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 1]
    or eax, 20h
    cmp al, 'o'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 2]
    or eax, 20h
    cmp al, 'n'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 3]
    or eax, 20h
    cmp al, 'o'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 4]
    or eax, 20h
    cmp al, 'u'
    jne Lpp_good
    movzx eax, byte ptr [rdi + 5]
    or eax, 20h
    cmp al, 't'
    jne Lpp_good
    cmp byte ptr [rdi + 6], '$'
    je Lpp_bad
Lpp_good:
    mov eax, 1
    ret
Lpp_bad:
    xor eax, eax
    ret

        END
