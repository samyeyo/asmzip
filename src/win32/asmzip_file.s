# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.include "src/win32/macros.inc"

.equ INFO_ISDIR,     56
.equ GENERIC_READ,   0x80000000
.equ GENERIC_WRITE,  0x40000000
.equ FILE_SHARE_ALL, 7
.equ CREATE_NEW,     1
.equ CREATE_ALWAYS,  2
.equ OPEN_EXISTING,  3
.equ FILE_ATTRIBUTE_NORMAL, 0x80
.equ INVALID_FILE_ATTRIBUTES, 0xFFFFFFFF
.equ FILE_ATTRIBUTE_DIRECTORY, 0x10
.equ FILE_ATTRIBUTE_REPARSE_POINT, 0x400

.equ CHUNK,          65536

# -----| fread locals (address = ebp - 16 - offset)
.equ FR_PRODUCED, 0
.equ FR_STATUS,   4
.equ FR_OFF,      8
.equ FR_HANDLE,   12
.equ FR_WRITTEN,  16
.equ FR_TMPCNT,   20
.equ FR_LASTSEP,  24
.equ FR_INFO,     128
.equ FR_PATH,     4224
.equ FR_TMP,      8320
.equ FR_BUF,      73856

.text

GLBL asmzip_entry_fread
# -----| extract one entry to a file with Windows file API
DEF asmzip_entry_fread
    push ebp
    mov ebp, esp
    and esp, -16
    # probe stack pages before allocating the large frame (Windows guard pages)
    mov eax, esp
    mov ecx, esp
    sub ecx, 73856 + 16
.Lfr_probe:
    sub eax, 4096
    mov byte ptr [eax], 0
    cmp eax, ecx
    ja .Lfr_probe
    sub esp, 73856 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov esi, dword ptr [ebp + 8]
    test esi, esi
    jz .Lfr_arg
    cmp dword ptr [ebp + 20], 0
    je .Lfr_arg
    mov edi, dword ptr [ebp + 20]
    # reject directory entries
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
    # validate the entry before any file-system change
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push esi
    XCALL asmzip_entry_open
    add esp, 12
    test eax, eax
    jnz .Lfr_ret
    # copy fs_path to the stack buffer and normalise separators
    xor ecx, ecx
.Lfr_copy:
    movzx eax, byte ptr [edi + ecx]
    test eax, eax
    jz .Lfr_copied
    cmp ecx, 4095
    jae .Lfr_path_err
    cmp eax, 0x5c
    jne .Lfr_norm
    mov eax, 0x2f
.Lfr_norm:
    mov byte ptr [ebp - 16 - FR_PATH + ecx], al
    inc ecx
    jmp .Lfr_copy
.Lfr_copied:
    mov byte ptr [ebp - 16 - FR_PATH + ecx], 0
    test ecx, ecx
    jz .Lfr_path_err
    cmp byte ptr [ebp - 16 - FR_PATH + ecx - 1], 0x2f
    je .Lfr_path_err
    lea eax, [ebp - 16 - FR_PATH]
    push ecx
    push eax
    XCALL asmzip_path_ok
    add esp, 8
    test eax, eax
    jz .Lfr_path_err
    # walk every parent component: no reparse points, must be a directory
    mov dword ptr [ebp - 16 - FR_LASTSEP], -1
    xor ebx, ebx
.Lfr_scan:
    movzx eax, byte ptr [ebp - 16 - FR_PATH + ebx]
    test eax, eax
    jz .Lfr_scan_done
    cmp eax, 0x2f
    jne .Lfr_scan_next
    mov dword ptr [ebp - 16 - FR_LASTSEP], ebx
    test ebx, ebx
    jz .Lfr_scan_next
    xor ecx, ecx
.Lfr_pcopy_loop:
    cmp ecx, ebx
    jae .Lfr_pcopy_done
    mov dl, byte ptr [ebp - 16 - FR_PATH + ecx]
    mov byte ptr [ebp - 16 - FR_TMP + ecx], dl
    inc ecx
    jmp .Lfr_pcopy_loop
.Lfr_pcopy_done:
    mov byte ptr [ebp - 16 - FR_TMP + ecx], 0
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call dword ptr [__imp__GetFileAttributesA@4]
    cmp eax, INVALID_FILE_ATTRIBUTES
    jne .Lfr_parent_ok
    push 0
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call dword ptr [__imp__CreateDirectoryA@8]
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call dword ptr [__imp__GetFileAttributesA@4]
    cmp eax, INVALID_FILE_ATTRIBUTES
    je .Lfr_io_err_nofd
.Lfr_parent_ok:
    test eax, FILE_ATTRIBUTE_REPARSE_POINT
    jnz .Lfr_symlink
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jz .Lfr_io_err_nofd
.Lfr_scan_next:
    inc ebx
    jmp .Lfr_scan
.Lfr_scan_done:
    lea eax, [ebp - 16 - FR_PATH]
    push eax
    call dword ptr [__imp__GetFileAttributesA@4]
    cmp eax, INVALID_FILE_ATTRIBUTES
    je .Lfr_final_ok
    test eax, FILE_ATTRIBUTE_REPARSE_POINT
    jnz .Lfr_symlink
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jnz .Lfr_io_err_nofd
.Lfr_final_ok:
    # build a temporary file name in the same directory
    mov ebx, dword ptr [ebp - 16 - FR_LASTSEP]
    inc ebx
    xor ecx, ecx
.Lfr_tcopy:
    cmp ecx, ebx
    jae .Lfr_tcopy_done
    mov dl, byte ptr [ebp - 16 - FR_PATH + ecx]
    mov byte ptr [ebp - 16 - FR_TMP + ecx], dl
    inc ecx
    jmp .Lfr_tcopy
.Lfr_tcopy_done:
    lea eax, [ebp - 16 - FR_TMP]
    add eax, ebx
    mov dword ptr [eax], 0x6d73612e
    mov dword ptr [eax + 4], 0x5f70697a
    mov dword ptr [eax + 8], 0x5f706d74
    mov dword ptr [ebp - 16 - FR_TMPCNT], 0x30
.Lfr_tmp_try:
    lea eax, [ebp - 16 - FR_TMP]
    add eax, ebx
    mov edx, dword ptr [ebp - 16 - FR_TMPCNT]
    mov byte ptr [eax + 12], dl
    mov byte ptr [eax + 13], 0
    push 0
    push FILE_ATTRIBUTE_NORMAL
    push CREATE_NEW
    push 0
    push 0
    push GENERIC_WRITE
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call dword ptr [__imp__CreateFileA@28]
    cmp eax, -1
    jne .Lfr_tmp_ok
    inc dword ptr [ebp - 16 - FR_TMPCNT]
    cmp dword ptr [ebp - 16 - FR_TMPCNT], 0x39
    jbe .Lfr_tmp_try
    mov dword ptr [ebp - 16 - FR_STATUS], -2
    jmp .Lfr_close_no_tmp
.Lfr_tmp_ok:
    mov dword ptr [ebp - 16 - FR_HANDLE], eax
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
    push dword ptr [ebp - 16 - FR_HANDLE]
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
    push dword ptr [ebp - 16 - FR_HANDLE]
    call dword ptr [__imp__CloseHandle@4]
    push esi
    XCALL asmzip_entry_close
    add esp, 4
    test eax, eax
    jnz .Lfr_close_fail
    push 9
    lea eax, [ebp - 16 - FR_PATH]
    push eax
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call dword ptr [__imp__MoveFileExA@12]
    test eax, eax
    jz .Lfr_move_fail
    xor eax, eax
    jmp .Lfr_ret
.Lfr_close_fail:
    mov ebx, eax
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call dword ptr [__imp__DeleteFileA@4]
    mov eax, ebx
    jmp .Lfr_ret
.Lfr_move_fail:
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call dword ptr [__imp__DeleteFileA@4]
    mov eax, -2
    jmp .Lfr_ret
.Lfr_io_fail:
    mov dword ptr [ebp - 16 - FR_STATUS], -2
.Lfr_err:
    push dword ptr [ebp - 16 - FR_HANDLE]
    call dword ptr [__imp__CloseHandle@4]
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call dword ptr [__imp__DeleteFileA@4]
    push esi
    XCALL asmzip_entry_close
    add esp, 4
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    jmp .Lfr_ret
.Lfr_path_err:
    mov dword ptr [ebp - 16 - FR_STATUS], -8
    jmp .Lfr_close_no_tmp
.Lfr_symlink:
    mov dword ptr [ebp - 16 - FR_STATUS], -9
    jmp .Lfr_close_no_tmp
.Lfr_io_err_nofd:
    mov dword ptr [ebp - 16 - FR_STATUS], -2
.Lfr_close_no_tmp:
    push esi
    XCALL asmzip_entry_close
    add esp, 4
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    jmp .Lfr_ret
.Lfr_arg:
    mov eax, -1
.Lfr_ret:
    LEAVE
FSIZE asmzip_entry_fread

GNU_STACK
