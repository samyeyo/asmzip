# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.include "src/i686/macros.inc"

# O_RDONLY | O_CLOEXEC
.equ O_RDONLY,       0x80000
# O_WRONLY|O_CREAT|O_TRUNC|O_NOFOLLOW|O_CLOEXEC
.equ O_OUT_FLAGS,    0xA0241

.equ SYS_READ,       3
.equ SYS_WRITE,      4
.equ SYS_OPEN,       5
.equ SYS_CLOSE,      6
.equ SYS_UNLINK,     10
.equ SYS_FSTAT,      108

.equ CHUNK,          65536

# -----| old i386 struct stat offsets (syscall 108)
.equ STAT_MODE_OFF,  8
.equ STAT_MTIME_OFF, 40

.text


# -----| close a file descriptor
# args: fd
DEF close_fd
    push ebx
    mov ebx, dword ptr [esp + 8]
    mov eax, SYS_CLOSE
    int 0x80
    pop ebx
    ret
FSIZE close_fd

# -----| fread locals
.equ EF_PRODUCED, 0
.equ EF_FD,       4
.equ EF_STATUS,   8
.equ EF_OFF,      12
.equ EF_INFO,     79
.equ EF_BUF,      65616

GLBL asmzip_entry_fread
# -----| extract one entry to a file with Linux i386 syscalls
DEF asmzip_entry_fread
    ENTER 65616
    mov esi, dword ptr [ebp + 8]
    test esi, esi
    jz .Lfr_arg
    mov edi, dword ptr [ebp + 20]
    test edi, edi
    jz .Lfr_arg
    # reject directory entries
    lea eax, [ebp - 16 - EF_INFO]
    push eax
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push esi
    XCALL asmzip_reader_entry
    add esp, 16
    test eax, eax
    jnz .Lfr_ret
    cmp byte ptr [ebp - 16 - EF_INFO + INFO_ISDIR], 0
    jne .Lfr_arg
    # open the output file without following symlinks
    mov eax, SYS_OPEN
    mov ebx, edi
    mov ecx, O_OUT_FLAGS
    mov edx, 0x1A4
    int 0x80
    test eax, eax
    js .Lfr_open_fail
    mov dword ptr [ebp - 16 - EF_FD], eax
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push esi
    XCALL asmzip_entry_open
    add esp, 12
    test eax, eax
    jnz .Lfr_cleanup
.Lfr_loop:
    lea eax, [ebp - 16 - EF_PRODUCED]
    push eax
    push CHUNK
    lea eax, [ebp - 16 - EF_BUF]
    push eax
    push esi
    XCALL asmzip_entry_read
    add esp, 16
    mov dword ptr [ebp - 16 - EF_STATUS], eax
    mov ecx, dword ptr [ebp - 16 - EF_PRODUCED]
    test ecx, ecx
    jz .Lfr_no_write
    mov dword ptr [ebp - 16 - EF_OFF], 0
.Lfr_write_loop:
    mov eax, SYS_WRITE
    mov ebx, dword ptr [ebp - 16 - EF_FD]
    lea ecx, [ebp - 16 - EF_BUF]
    add ecx, dword ptr [ebp - 16 - EF_OFF]
    mov edx, dword ptr [ebp - 16 - EF_PRODUCED]
    sub edx, dword ptr [ebp - 16 - EF_OFF]
    int 0x80
    test eax, eax
    js .Lfr_io_fail
    add dword ptr [ebp - 16 - EF_OFF], eax
    mov ecx, dword ptr [ebp - 16 - EF_OFF]
    cmp ecx, dword ptr [ebp - 16 - EF_PRODUCED]
    jb .Lfr_write_loop
.Lfr_no_write:
    mov eax, dword ptr [ebp - 16 - EF_STATUS]
    test eax, eax
    js .Lfr_err
    cmp eax, 1
    je .Lfr_done
    cmp dword ptr [ebp - 16 - EF_PRODUCED], 0
    je .Lfr_io_fail
    jmp .Lfr_loop
.Lfr_done:
    mov ebx, dword ptr [ebp - 16 - EF_FD]
    mov eax, SYS_CLOSE
    int 0x80
    push esi
    XCALL asmzip_entry_close
    add esp, 4
    test eax, eax
    jnz .Lfr_ret
    xor eax, eax
    jmp .Lfr_ret
.Lfr_io_fail:
    mov dword ptr [ebp - 16 - EF_STATUS], -2
.Lfr_err:
    mov ebx, dword ptr [ebp - 16 - EF_FD]
    mov eax, SYS_CLOSE
    int 0x80
    mov eax, SYS_UNLINK
    mov ebx, edi
    int 0x80
    push esi
    XCALL asmzip_entry_close
    add esp, 4
    mov eax, dword ptr [ebp - 16 - EF_STATUS]
    jmp .Lfr_ret
.Lfr_cleanup:
    mov dword ptr [ebp - 16 - EF_STATUS], eax
    mov ebx, dword ptr [ebp - 16 - EF_FD]
    mov eax, SYS_CLOSE
    int 0x80
    mov eax, SYS_UNLINK
    mov ebx, edi
    int 0x80
    mov eax, dword ptr [ebp - 16 - EF_STATUS]
    jmp .Lfr_ret
.Lfr_open_fail:
    cmp eax, -40
    je .Lfr_symlink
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
.equ FW_FD,     0
.equ FW_STATUS, 4
.equ FW_EO,     31
.equ FW_STAT,   95
.equ FW_BUF,    16480



GNU_STACK
