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
# Rejects: empty, leading '/', backslash, control bytes, drive letters,
# empty path parts, "." and ".." parts. A trailing '/' is allowed.
DEF asmzip_path_ok
    push ebx
    push esi
    push edi
    push ebp
    mov esi, dword ptr [esp + 20]
    mov edi, dword ptr [esp + 24]
    test edi, edi
    jz .Lpo_bad
    cmp byte ptr [esi], '/'
    je .Lpo_bad
    cmp byte ptr [esi], '\\'
    je .Lpo_bad
    # drive letter: s[0] alpha and s[1] == ':'
    cmp edi, 2
    jb .Lpo_scan_start
    cmp byte ptr [esi + 1], ':'
    jne .Lpo_scan_start
    movzx eax, byte ptr [esi]
    or eax, 0x20
    cmp eax, 'a'
    jb .Lpo_scan_start
    cmp eax, 'z'
    jbe .Lpo_bad
.Lpo_scan_start:
    xor ecx, ecx
    xor ebp, ebp
.Lpo_byte:
    cmp ecx, edi
    je .Lpo_end_part
    movzx eax, byte ptr [esi + ecx]
    test eax, eax
    jz .Lpo_bad
    cmp eax, 0x20
    jb .Lpo_bad
    cmp eax, 0x7f
    je .Lpo_bad
    cmp eax, '\\'
    je .Lpo_bad
    cmp eax, '/'
    je .Lpo_slash
    inc ecx
    jmp .Lpo_byte
.Lpo_slash:
    mov edx, ecx
    sub edx, ebp
    jz .Lpo_bad
    cmp edx, 1
    jne .Lpo_chk2
    cmp byte ptr [esi + ebp], '.'
    je .Lpo_bad
    jmp .Lpo_part_ok
.Lpo_chk2:
    cmp edx, 2
    jne .Lpo_part_ok
    cmp byte ptr [esi + ebp], '.'
    jne .Lpo_part_ok
    cmp byte ptr [esi + ebp + 1], '.'
    je .Lpo_bad
.Lpo_part_ok:
    lea ebp, [ecx + 1]
    inc ecx
    cmp ebp, edi
    jb .Lpo_byte
    jmp .Lpo_ok
.Lpo_end_part:
    mov edx, ecx
    sub edx, ebp
    jz .Lpo_bad
    cmp edx, 1
    jne .Lpo_end_chk2
    cmp byte ptr [esi + ebp], '.'
    je .Lpo_bad
    jmp .Lpo_ok
.Lpo_end_chk2:
    cmp edx, 2
    jne .Lpo_ok
    cmp byte ptr [esi + ebp], '.'
    jne .Lpo_ok
    cmp byte ptr [esi + ebp + 1], '.'
    je .Lpo_bad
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
