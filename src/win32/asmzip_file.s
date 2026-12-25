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

.equ CHUNK,               65536

# -----| FILETIME epoch in 100 ns units
.equ FT_EPOCH_LO,         0xD53E8000
.equ FT_EPOCH_HI,         0x019DB1DE

.text


# -----| fread locals
.equ FR_PRODUCED, 0
.equ FR_STATUS,   4
.equ FR_OFF,      8
.equ FR_FD,       12
.equ FR_WRITTEN,  16
.equ FR_INFO,     95
.equ FR_BUF,      65632

GLBL asmzip_entry_fread
# -----| extract one entry to a file with Windows file API
DEF asmzip_entry_fread
    ENTER 65632
    mov esi, dword ptr [ebp + 8]
    test esi, esi
    jz .Lfr_arg
    mov edi, dword ptr [ebp + 20]
    test edi, edi
    jz .Lfr_arg
    lea eax, [ebp - 16 - FR_INFO]
    push eax
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push esi
    XCALL asmzip_reader_entry
    add esp, 16
    test eax, eax
    jnz .Lfr_ret
    cmp byte ptr [ebp - 16 - FR_INFO + INFO_ISDIR], 0
    jne .Lfr_arg
    # reject existing symlink/reparse point and directory
    push edi
    call dword ptr [__imp__GetFileAttributesA@4]
    cmp eax, INVALID_FILE_ATTRIBUTES
    je .Lfr_attrs_ok
    test eax, FILE_ATTRIBUTE_REPARSE_POINT
    jnz .Lfr_symlink
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jnz .Lfr_io_fail_nofd
.Lfr_attrs_ok:
    push 0
    push FILE_ATTRIBUTE_NORMAL
    push CREATE_ALWAYS
    push 0
    push 0
    push GENERIC_WRITE
    push edi
    call dword ptr [__imp__CreateFileA@28]
    cmp eax, -1
    je .Lfr_io_fail_nofd
    mov dword ptr [ebp - 16 - FR_FD], eax
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push esi
    XCALL asmzip_entry_open
    add esp, 12
    test eax, eax
    jnz .Lfr_cleanup
.Lfr_loop:
    lea eax, [ebp - 16 - FR_PRODUCED]
    push eax
    push CHUNK
    lea eax, [ebp - 16 - FR_BUF]
    push eax
    push esi
    XCALL asmzip_entry_read
    add esp, 16
    mov dword ptr [ebp - 16 - FR_STATUS], eax
    cmp dword ptr [ebp - 16 - FR_PRODUCED], 0
    je .Lfr_no_write
    mov dword ptr [ebp - 16 - FR_OFF], 0
.Lfr_write_loop:
    push 0
    lea eax, [ebp - 16 - FR_WRITTEN]
    push eax
    mov edx, dword ptr [ebp - 16 - FR_PRODUCED]
    sub edx, dword ptr [ebp - 16 - FR_OFF]
    push edx
    lea eax, [ebp - 16 - FR_BUF]
    add eax, dword ptr [ebp - 16 - FR_OFF]
    push eax
    push dword ptr [ebp - 16 - FR_FD]
    call dword ptr [__imp__WriteFile@20]
    test eax, eax
    jz .Lfr_io_fail
    mov eax, dword ptr [ebp - 16 - FR_WRITTEN]
    test eax, eax
    jz .Lfr_io_fail
    add dword ptr [ebp - 16 - FR_OFF], eax
    mov eax, dword ptr [ebp - 16 - FR_OFF]
    cmp eax, dword ptr [ebp - 16 - FR_PRODUCED]
    jb .Lfr_write_loop
.Lfr_no_write:
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    test eax, eax
    js .Lfr_err
    cmp eax, 1
    je .Lfr_done
    cmp dword ptr [ebp - 16 - FR_PRODUCED], 0
    je .Lfr_io_fail
    jmp .Lfr_loop
.Lfr_done:
    push dword ptr [ebp - 16 - FR_FD]
    call dword ptr [__imp__CloseHandle@4]
    push esi
    XCALL asmzip_entry_close
    add esp, 4
    test eax, eax
    jnz .Lfr_ret
    xor eax, eax
    jmp .Lfr_ret
.Lfr_io_fail:
    mov dword ptr [ebp - 16 - FR_STATUS], -2
.Lfr_err:
    push dword ptr [ebp - 16 - FR_FD]
    call dword ptr [__imp__CloseHandle@4]
    push edi
    call dword ptr [__imp__DeleteFileA@4]
    push esi
    XCALL asmzip_entry_close
    add esp, 4
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    jmp .Lfr_ret
.Lfr_cleanup:
    mov dword ptr [ebp - 16 - FR_STATUS], eax
    push dword ptr [ebp - 16 - FR_FD]
    call dword ptr [__imp__CloseHandle@4]
    push edi
    call dword ptr [__imp__DeleteFileA@4]
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    jmp .Lfr_ret
.Lfr_io_fail_nofd:
    mov eax, -2
    jmp .Lfr_ret
.Lfr_symlink:
    mov eax, -9
    jmp .Lfr_ret
.Lfr_arg:
    mov eax, -1
.Lfr_ret:
    LEAVE
FSIZE asmzip_entry_fread

# -----| fwrite locals
.equ FW_READ,   0
.equ FW_STATUS, 4
.equ FW_HANDLE, 8
.equ FW_EO,     51
.equ FW_FT,     59
.equ FW_BUF,    16448



GNU_STACK
