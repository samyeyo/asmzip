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
        ; Rejects: empty, leading '/', backslash, control bytes, drive letters,
        ; empty path parts, "." and ".." parts. A trailing '/' is allowed.
i_asmzip_path_ok:
    test rsi, rsi
    jz Lpo_bad
    cmp byte ptr [rdi], 2Fh
    je Lpo_bad
    cmp byte ptr [rdi], 5Ch
    je Lpo_bad
        ; drive letter: s[0] alpha and s[1] == ':'
    cmp rsi, 2
    jb Lpo_scan_start
    cmp byte ptr [rdi + 1], 3Ah
    jne Lpo_scan_start
    movzx eax, byte ptr [rdi]
    or eax, 20h
    cmp eax, 61h
    jb Lpo_scan_start
    cmp eax, 7Ah
    jbe Lpo_bad
Lpo_scan_start:
        ; index
    xor ecx, ecx
        ; part start
    xor edx, edx
Lpo_byte:
    cmp rcx, rsi
    je Lpo_end_part
    movzx eax, byte ptr [rdi + rcx]
    test eax, eax
    jz Lpo_bad
    cmp eax, 20h
    jb Lpo_bad
    cmp eax, 7fh
    je Lpo_bad
    cmp eax, 5Ch
    je Lpo_bad
    cmp eax, 2Fh
    je Lpo_slash
    inc rcx
    jmp Lpo_byte
Lpo_slash:
        ; part is s[rdx..rcx)
    mov r8, rcx
    sub r8, rdx
        ; empty part
    jz Lpo_bad
    cmp r8, 1
    jne Lpo_chk2
    cmp byte ptr [rdi + rdx], 2Eh
    je Lpo_bad
    jmp Lpo_part_ok
Lpo_chk2:
    cmp r8, 2
    jne Lpo_part_ok
    cmp byte ptr [rdi + rdx], 2Eh
    jne Lpo_part_ok
    cmp byte ptr [rdi + rdx + 1], 2Eh
    je Lpo_bad
Lpo_part_ok:
    lea rdx, [rcx + 1]
    inc rcx
    cmp rdx, rsi
    jb Lpo_byte
        ; trailing slash at end
    jmp Lpo_ok
Lpo_end_part:
        ; last part (no trailing slash)
    mov r8, rcx
    sub r8, rdx
    jz Lpo_bad
    cmp r8, 1
    jne Lpo_end_chk2
    cmp byte ptr [rdi + rdx], 2Eh
    je Lpo_bad
    jmp Lpo_ok
Lpo_end_chk2:
    cmp r8, 2
    jne Lpo_ok
    cmp byte ptr [rdi + rdx], 2Eh
    jne Lpo_ok
    cmp byte ptr [rdi + rdx + 1], 2Eh
    je Lpo_bad
Lpo_ok:
    mov eax, 1
    ret
Lpo_bad:
    xor eax, eax
    ret

        END
