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

.equ CHUNK,          16384

# -----| old i386 struct stat offsets (syscall 108)
.equ STAT_MODE_OFF,  8
.equ STAT_MTIME_OFF, 40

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
    # year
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
.equ EF_BUF,      16464


# -----| fwrite locals
.equ FW_FD,     0
.equ FW_STATUS, 4
.equ FW_EO,     31
.equ FW_STAT,   95
.equ FW_BUF,    16480

GLBL asmzip_entry_fwrite
# -----| add a regular file as an entry with Linux i386 syscalls
DEF asmzip_entry_fwrite
    ENTER 16480
    mov esi, dword ptr [ebp + 8]
    test esi, esi
    jz .Lfw_arg
    mov edi, dword ptr [ebp + 12]
    test edi, edi
    jz .Lfw_arg
    cmp dword ptr [ebp + 16], 0
    je .Lfw_arg
    # open the source file
    mov eax, SYS_OPEN
    mov ebx, edi
    xor ecx, ecx
    xor edx, edx
    int 0x80
    test eax, eax
    js .Lfw_io_fail_nofd
    mov dword ptr [ebp - 16 - FW_FD], eax
    # fstat
    mov eax, SYS_FSTAT
    mov ebx, dword ptr [ebp - 16 - FW_FD]
    lea ecx, [ebp - 16 - FW_STAT]
    int 0x80
    test eax, eax
    js .Lfw_io_fail
    movzx eax, word ptr [ebp - 16 - FW_STAT + STAT_MODE_OFF]
    and eax, 0xF000
    cmp eax, 0x8000
    jne .Lfw_notreg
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
    push dword ptr [ebp - 16 - FW_STAT + STAT_MTIME_OFF]
    XCALL unix_to_dos
    add esp, 4
    mov dword ptr [ebp - 16 - FW_EO + 8], eax
    mov dword ptr [ebp - 16 - FW_EO + 12], edx
    movzx eax, word ptr [ebp - 16 - FW_STAT + STAT_MODE_OFF]
    shl eax, 16
    mov dword ptr [ebp - 16 - FW_EO + 16], eax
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
    mov eax, SYS_READ
    mov ebx, dword ptr [ebp - 16 - FW_FD]
    lea ecx, [ebp - 16 - FW_BUF]
    mov edx, CHUNK
    int 0x80
    test eax, eax
    js .Lfw_io_fail_entry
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
    mov ebx, dword ptr [ebp - 16 - FW_FD]
    mov eax, SYS_CLOSE
    int 0x80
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
    mov ebx, dword ptr [ebp - 16 - FW_FD]
    mov eax, SYS_CLOSE
    int 0x80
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
