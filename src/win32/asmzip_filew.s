# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.include "src/win32/macros.inc"

.equ GENERIC_READ,        0x80000000
.equ GENERIC_WRITE,       0x40000000
.equ FILE_SHARE_ALL,      7
.equ OPEN_EXISTING,       3
.equ CREATE_ALWAYS,       2
.equ FILE_ATTRIBUTE_NORMAL, 0x80
.equ INVALID_FILE_ATTRIBUTES, 0xFFFFFFFF
.equ FILE_ATTRIBUTE_DIRECTORY, 0x10
.equ FILE_ATTRIBUTE_REPARSE_POINT, 0x400

.equ CHUNK,               16384

# -----| FILETIME epoch in 100 ns units
.equ FT_EPOCH_LO,         0xD53E8000
.equ FT_EPOCH_HI,         0x019DB1DE

.text

# -----| convert a unix time to MS-DOS time and date
# args: seconds (32-bit); returns eax = dos time, edx = dos date (clamped to 1980..2107)
DEF unix_to_dos
    ENTER 32
    mov eax, dword ptr [ebp + 8]
    test eax, eax
    jns .Lud_pos
    xor eax, eax
.Lud_pos:
    mov ecx, 86400
    xor edx, edx
    div ecx
    cmp eax, 3652
    jb .Lud_1980
    sub eax, 3652
    mov esi, eax
    mov eax, edx
    xor edx, edx
    mov ecx, 3600
    div ecx
    mov dword ptr [ebp - 16], eax
    mov eax, edx
    xor edx, edx
    mov ecx, 60
    div ecx
    mov dword ptr [ebp - 20], eax
    mov dword ptr [ebp - 24], edx
    mov edi, 1980
.Lud_year:
    xor ecx, ecx
    test edi, 3
    jnz .Lud_no_leap
    cmp edi, 2100
    je .Lud_no_leap
    mov ecx, 1
.Lud_no_leap:
    lea eax, [ecx + 365]
    cmp esi, eax
    jb .Lud_year_ok
    sub esi, eax
    inc edi
    jmp .Lud_year
.Lud_year_ok:
    LOAD_ADDR ebx, .Lmonth_len
    xor edx, edx
.Lud_month:
    movzx eax, byte ptr [ebx + edx]
    cmp edx, 1
    jne .Lud_not_feb
    add eax, ecx
.Lud_not_feb:
    cmp esi, eax
    jb .Lud_month_ok
    sub esi, eax
    inc edx
    jmp .Lud_month
.Lud_month_ok:
    inc edx
    mov ebx, edi
    sub ebx, 1980
    shl ebx, 9
    mov eax, edx
    shl eax, 5
    or ebx, eax
    lea eax, [esi + 1]
    or ebx, eax
    mov eax, dword ptr [ebp - 16]
    shl eax, 11
    mov ecx, dword ptr [ebp - 20]
    shl ecx, 5
    or eax, ecx
    mov ecx, dword ptr [ebp - 24]
    shr ecx, 1
    or eax, ecx
    mov edx, ebx
    LEAVE
.Lud_1980:
    xor eax, eax
    mov edx, 0x21
    LEAVE
FSIZE unix_to_dos

# -----| fread locals
.equ FR_PRODUCED, 0
.equ FR_STATUS,   4
.equ FR_OFF,      8
.equ FR_FD,       12
.equ FR_WRITTEN,  16
.equ FR_INFO,     95
.equ FR_BUF,      16480


# -----| fwrite locals
.equ FW_READ,   0
.equ FW_STATUS, 4
.equ FW_HANDLE, 8
.equ FW_EO,     51
.equ FW_FT,     59
.equ FW_BUF,    16448

GLBL asmzip_entry_fwrite
# -----| add a regular file as an entry with Windows file API
DEF asmzip_entry_fwrite
    push ebp
    mov ebp, esp
    and esp, -16
    # probe stack pages before allocating the large frame (Windows guard pages)
    mov eax, esp
    mov ecx, esp
    sub ecx, 16448 + 16
.Lfw_probe:
    sub eax, 4096
    mov byte ptr [eax], 0
    cmp eax, ecx
    ja .Lfw_probe
    sub esp, 16448 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov esi, dword ptr [ebp + 8]
    test esi, esi
    jz .Lfw_arg
    mov edi, dword ptr [ebp + 12]
    test edi, edi
    jz .Lfw_arg
    cmp dword ptr [ebp + 16], 0
    je .Lfw_arg
    push edi
    call dword ptr [__imp__GetFileAttributesA@4]
    cmp eax, INVALID_FILE_ATTRIBUTES
    je .Lfw_io_fail_nofd
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jnz .Lfw_notreg
    push 0
    push FILE_ATTRIBUTE_NORMAL
    push OPEN_EXISTING
    push 0
    push FILE_SHARE_ALL
    push GENERIC_READ
    push edi
    call dword ptr [__imp__CreateFileA@28]
    cmp eax, -1
    je .Lfw_io_fail_nofd
    mov dword ptr [ebp - 16 - FW_HANDLE], eax
    lea eax, [ebp - 16 - FW_FT]
    push eax
    push 0
    push 0
    push dword ptr [ebp - 16 - FW_HANDLE]
    call dword ptr [__imp__GetFileTime@16]
    test eax, eax
    jz .Lfw_io_fail
    mov edx, dword ptr [ebp + 24]
    test edx, edx
    jz .Lfw_default_opts
    cmp dword ptr [edx + EO_STRUCT], 24
    jne .Lfw_badarg
    mov eax, dword ptr [edx]
    mov dword ptr [ebp - 16 - FW_EO], eax
    mov eax, dword ptr [edx + 4]
    mov dword ptr [ebp - 16 - FW_EO + 4], eax
    mov eax, dword ptr [edx + 8]
    mov dword ptr [ebp - 16 - FW_EO + 8], eax
    mov eax, dword ptr [edx + 12]
    mov dword ptr [ebp - 16 - FW_EO + 12], eax
    mov eax, dword ptr [edx + 16]
    mov dword ptr [ebp - 16 - FW_EO + 16], eax
    mov eax, dword ptr [edx + 20]
    mov dword ptr [ebp - 16 - FW_EO + 20], eax
    jmp .Lfw_opts_done
.Lfw_default_opts:
    mov dword ptr [ebp - 16 - FW_EO], 24
    mov dword ptr [ebp - 16 - FW_EO + 4], 0
    mov eax, dword ptr [ebp - 16 - FW_FT]
    mov edx, dword ptr [ebp - 16 - FW_FT + 4]
    sub eax, FT_EPOCH_LO
    sbb edx, FT_EPOCH_HI
    jc .Lfw_time_zero
    mov ecx, 10000000
    cmp edx, ecx
    jae .Lfw_time_max
    div ecx
    jmp .Lfw_time_ready
.Lfw_time_max:
    mov eax, 0xFFFFFFFF
    jmp .Lfw_time_ready
.Lfw_time_zero:
    xor eax, eax
.Lfw_time_ready:
    push eax
    XCALL unix_to_dos
    add esp, 4
    mov dword ptr [ebp - 16 - FW_EO + 8], eax
    mov dword ptr [ebp - 16 - FW_EO + 12], edx
    mov dword ptr [ebp - 16 - FW_EO + 16], 0x81A40000
    mov dword ptr [ebp - 16 - FW_EO + 20], 0
.Lfw_opts_done:
    lea eax, [ebp - 16 - FW_EO]
    push eax
    push dword ptr [ebp + 20]
    push dword ptr [ebp + 16]
    push esi
    XCALL asmzip_entry_begin
    add esp, 16
    test eax, eax
    jnz .Lfw_err
.Lfw_loop:
    push 0
    lea eax, [ebp - 16 - FW_READ]
    push eax
    push CHUNK
    lea eax, [ebp - 16 - FW_BUF]
    push eax
    push dword ptr [ebp - 16 - FW_HANDLE]
    call dword ptr [__imp__ReadFile@20]
    test eax, eax
    jz .Lfw_io_fail_entry
    mov eax, dword ptr [ebp - 16 - FW_READ]
    test eax, eax
    jz .Lfw_eof
    push eax
    lea eax, [ebp - 16 - FW_BUF]
    push eax
    push esi
    XCALL asmzip_entry_write
    add esp, 12
    test eax, eax
    jnz .Lfw_err_entry
    jmp .Lfw_loop
.Lfw_eof:
    push esi
    XCALL asmzip_entry_end
    add esp, 4
    test eax, eax
    jnz .Lfw_err
    push dword ptr [ebp - 16 - FW_HANDLE]
    call dword ptr [__imp__CloseHandle@4]
    xor eax, eax
    jmp .Lfw_ret
.Lfw_io_fail_entry:
    mov dword ptr [ebp - 16 - FW_STATUS], -2
    jmp .Lfw_err_entry_saved
.Lfw_err_entry:
    mov dword ptr [ebp - 16 - FW_STATUS], eax
.Lfw_err_entry_saved:
    push dword ptr [ebp - 16 - FW_STATUS]
    push esi
    XCALL asmzip_writer_fail
    add esp, 8
    mov eax, dword ptr [ebp - 16 - FW_STATUS]
    jmp .Lfw_err
.Lfw_notreg:
    mov eax, -1
    jmp .Lfw_err
.Lfw_badarg:
    mov eax, -1
    jmp .Lfw_err
.Lfw_io_fail:
    mov eax, -2
.Lfw_err:
    mov dword ptr [ebp - 16 - FW_STATUS], eax
    push dword ptr [ebp - 16 - FW_HANDLE]
    call dword ptr [__imp__CloseHandle@4]
    mov eax, dword ptr [ebp - 16 - FW_STATUS]
    jmp .Lfw_ret
.Lfw_io_fail_nofd:
    mov eax, -2
    jmp .Lfw_ret
.Lfw_arg:
    mov eax, -1
.Lfw_ret:
    LEAVE
FSIZE asmzip_entry_fwrite

.section .rodata
.Lmonth_len:
    .byte 31,28,31,30,31,30,31,31,30,31,30,31

GNU_STACK
