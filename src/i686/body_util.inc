# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.text

GLBL asmzip_utf8_valid
HIDE asmzip_utf8_valid
# -----| return 1 for valid UTF-8 and 0 otherwise
DEF asmzip_utf8_valid
    push ebx
    push esi
    push edi
    mov esi, dword ptr [esp + 16]
    mov edi, dword ptr [esp + 20]
    xor ecx, ecx
.Luv_loop:
    cmp ecx, edi
    jae .Luv_ok
    movzx eax, byte ptr [esi + ecx]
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
    inc ecx
    jmp .Luv_loop
.Luv_two:
    lea edx, [ecx + 1]
    cmp edx, edi
    jae .Luv_bad
    movzx edx, byte ptr [esi + ecx + 1]
    and edx, 0xc0
    cmp edx, 0x80
    jne .Luv_bad
    add ecx, 2
    jmp .Luv_loop
.Luv_three:
    lea edx, [ecx + 2]
    cmp edx, edi
    jae .Luv_bad
    movzx edx, byte ptr [esi + ecx + 1]
    movzx ebx, byte ptr [esi + ecx + 2]
    and ebx, 0xc0
    cmp ebx, 0x80
    jne .Luv_bad
    cmp eax, 0xe0
    je .Luv_e0
    cmp eax, 0xed
    je .Luv_ed
    mov ebx, edx
    and ebx, 0xc0
    cmp ebx, 0x80
    jne .Luv_bad
    jmp .Luv_three_ok
.Luv_e0:
    cmp edx, 0xa0
    jb .Luv_bad
    cmp edx, 0xbf
    ja .Luv_bad
    jmp .Luv_three_ok
.Luv_ed:
    cmp edx, 0x80
    jb .Luv_bad
    cmp edx, 0x9f
    ja .Luv_bad
.Luv_three_ok:
    add ecx, 3
    jmp .Luv_loop
.Luv_four:
    lea edx, [ecx + 3]
    cmp edx, edi
    jae .Luv_bad
    movzx ebx, byte ptr [esi + ecx + 1]
    movzx edx, byte ptr [esi + ecx + 2]
    and edx, 0xc0
    cmp edx, 0x80
    jne .Luv_bad
    movzx edx, byte ptr [esi + ecx + 3]
    and edx, 0xc0
    cmp edx, 0x80
    jne .Luv_bad
    cmp eax, 0xf0
    je .Luv_f0
    cmp eax, 0xf4
    je .Luv_f4
    mov edx, ebx
    and edx, 0xc0
    cmp edx, 0x80
    jne .Luv_bad
    jmp .Luv_four_ok
.Luv_f0:
    cmp ebx, 0x90
    jb .Luv_bad
    cmp ebx, 0xbf
    ja .Luv_bad
    jmp .Luv_four_ok
.Luv_f4:
    cmp ebx, 0x80
    jb .Luv_bad
    cmp ebx, 0x8f
    ja .Luv_bad
.Luv_four_ok:
    add ecx, 4
    jmp .Luv_loop
.Luv_ok:
    mov eax, 1
    pop edi
    pop esi
    pop ebx
    ret
.Luv_bad:
    xor eax, eax
    pop edi
    pop esi
    pop ebx
    ret
FSIZE asmzip_utf8_valid

GLBL asmzip_path_ok
HIDE asmzip_path_ok
# -----| return 1 when the entry name is a safe relative path, 0 otherwise
# Rejects: empty, leading '/', backslash, control bytes, colons, Windows
# invalid characters, reserved device names, empty parts, "." and ".." parts,
# and parts ending in a dot or space. A trailing '/' is allowed.
DEF asmzip_path_ok
    push ebx
    push esi
    push edi
    push ebp
    mov ebx, dword ptr [esp + 20]
    mov esi, dword ptr [esp + 24]
    test esi, esi
    jz .Lpo_bad
    xor edi, edi
    xor ebp, ebp
.Lpo_byte:
    cmp edi, esi
    je .Lpo_end_part
    movzx eax, byte ptr [ebx + edi]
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
    inc edi
    jmp .Lpo_byte
.Lpo_slash:
    mov ecx, edi
    sub ecx, ebp
    jz .Lpo_bad
    lea eax, [ebx + ebp]
    push ecx
    push eax
    XCALL po_part_ok
    add esp, 8
    test eax, eax
    jz .Lpo_bad
    lea ebp, [edi + 1]
    mov edi, ebp
    cmp edi, esi
    jb .Lpo_byte
    jmp .Lpo_ok
.Lpo_end_part:
    mov ecx, edi
    sub ecx, ebp
    jz .Lpo_ok
    lea eax, [ebx + ebp]
    push ecx
    push eax
    XCALL po_part_ok
    add esp, 8
    test eax, eax
    jz .Lpo_bad
.Lpo_ok:
    mov eax, 1
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
.Lpo_bad:
    xor eax, eax
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
FSIZE asmzip_path_ok

# -----| check one path part for Windows-unsafe names
# args: ptr, len; returns 1 ok, 0 bad
DEF po_part_ok
    push esi
    push edi
    mov esi, dword ptr [esp + 12]
    mov edi, dword ptr [esp + 16]
    test edi, edi
    jz .Lpp_bad
    cmp edi, 1
    jne .Lpp_dot2
    cmp byte ptr [esi], '.'
    je .Lpp_bad
    jmp .Lpp_last
.Lpp_dot2:
    cmp edi, 2
    jne .Lpp_last
    cmp byte ptr [esi], '.'
    jne .Lpp_last
    cmp byte ptr [esi + 1], '.'
    je .Lpp_bad
.Lpp_last:
    movzx eax, byte ptr [esi + edi - 1]
    cmp al, '.'
    je .Lpp_bad
    cmp al, ' '
    je .Lpp_bad
    xor ecx, ecx
.Lpp_find_dot:
    cmp ecx, edi
    jae .Lpp_base_done
    cmp byte ptr [esi + ecx], '.'
    je .Lpp_base_done
    inc ecx
    jmp .Lpp_find_dot
.Lpp_base_done:
.Lpp_trim:
    test ecx, ecx
    jz .Lpp_good
    cmp byte ptr [esi + ecx - 1], ' '
    jne .Lpp_base_check
    dec ecx
    jmp .Lpp_trim
.Lpp_base_check:
    cmp ecx, 3
    jne .Lpp_chk4
    movzx eax, byte ptr [esi]
    or eax, 0x20
    movzx edx, byte ptr [esi + 1]
    or edx, 0x20
    movzx ecx, byte ptr [esi + 2]
    or ecx, 0x20
    cmp eax, 'c'
    jne .Lpp_try_prn
    cmp edx, 'o'
    jne .Lpp_try_prn
    cmp ecx, 'n'
    je .Lpp_bad
.Lpp_try_prn:
    cmp eax, 'p'
    jne .Lpp_try_aux
    cmp edx, 'r'
    jne .Lpp_try_aux
    cmp ecx, 'n'
    je .Lpp_bad
.Lpp_try_aux:
    cmp eax, 'a'
    jne .Lpp_try_nul
    cmp edx, 'u'
    jne .Lpp_try_nul
    cmp ecx, 'x'
    je .Lpp_bad
.Lpp_try_nul:
    cmp eax, 'n'
    jne .Lpp_good
    cmp edx, 'u'
    jne .Lpp_good
    cmp ecx, 'l'
    je .Lpp_bad
    jmp .Lpp_good
.Lpp_chk4:
    cmp ecx, 4
    jne .Lpp_chk6
    movzx eax, byte ptr [esi + 3]
    cmp al, '1'
    jb .Lpp_good
    cmp al, '9'
    ja .Lpp_good
    movzx eax, byte ptr [esi]
    or eax, 0x20
    movzx edx, byte ptr [esi + 1]
    or edx, 0x20
    movzx ecx, byte ptr [esi + 2]
    or ecx, 0x20
    cmp eax, 'c'
    jne .Lpp_try_lpt
    cmp edx, 'o'
    jne .Lpp_try_lpt
    cmp ecx, 'm'
    je .Lpp_bad
.Lpp_try_lpt:
    cmp eax, 'l'
    jne .Lpp_good
    cmp edx, 'p'
    jne .Lpp_good
    cmp ecx, 't'
    je .Lpp_bad
    jmp .Lpp_good
.Lpp_chk6:
    cmp ecx, 6
    jne .Lpp_chk7
    movzx eax, byte ptr [esi]
    or eax, 0x20
    cmp al, 'c'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 1]
    or eax, 0x20
    cmp al, 'l'
    je .Lpp_clock
    cmp al, 'o'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 2]
    or eax, 0x20
    cmp al, 'n'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 3]
    or eax, 0x20
    cmp al, 'i'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 4]
    or eax, 0x20
    cmp al, 'n'
    jne .Lpp_good
    cmp byte ptr [esi + 5], '$'
    je .Lpp_bad
    jmp .Lpp_good
.Lpp_clock:
    movzx eax, byte ptr [esi + 2]
    or eax, 0x20
    cmp al, 'o'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 3]
    or eax, 0x20
    cmp al, 'c'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 4]
    or eax, 0x20
    cmp al, 'k'
    jne .Lpp_good
    cmp byte ptr [esi + 5], '$'
    je .Lpp_bad
    jmp .Lpp_good
.Lpp_chk7:
    cmp ecx, 7
    jne .Lpp_good
    movzx eax, byte ptr [esi]
    or eax, 0x20
    cmp al, 'c'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 1]
    or eax, 0x20
    cmp al, 'o'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 2]
    or eax, 0x20
    cmp al, 'n'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 3]
    or eax, 0x20
    cmp al, 'o'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 4]
    or eax, 0x20
    cmp al, 'u'
    jne .Lpp_good
    movzx eax, byte ptr [esi + 5]
    or eax, 0x20
    cmp al, 't'
    jne .Lpp_good
    cmp byte ptr [esi + 6], '$'
    je .Lpp_bad
.Lpp_good:
    mov eax, 1
    pop edi
    pop esi
    ret
.Lpp_bad:
    xor eax, eax
    pop edi
    pop esi
    ret
FSIZE po_part_ok
