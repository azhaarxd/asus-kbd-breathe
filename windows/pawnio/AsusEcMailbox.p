//  AsusEcMailbox - PawnIO module for the ASUS embedded-controller extended-RAM
//  mailbox on recent Vivobook / Raptor Lake boards (e.g. V3607VU).
//
//  Part of asus-kbd-breathe: https://github.com/azhaarxd/asus-kbd-breathe
//
//  On these laptops the EC is NOT reached through the legacy ACPI EC ports
//  (0x62/0x66). The firmware's RRAM/WRAM ACPI methods talk to a memory-mapped
//  mailbox. This module maps ONLY that 128-byte mailbox window and replays the
//  exact same handshake the firmware uses, so it can read or write one EC
//  extended-RAM byte at a time. It never touches any other physical memory.
//
//  Derived from the decompiled DSDT of the ASUS Vivobook 16 V3607VU (BIOS 304,
//  EC 3.19):
//
//      OperationRegion (ECW2, SystemMemory, 0xFE0D0700, 0x80)
//      Field (ECW2, ByteAcc, Lock, Preserve) { ESEM,8, CMD1,8, CDT1,8,
//          CDT2,8, CDT3,8, ... EDA1,8, ... }
//      Method (WRAM, 2) { CDT2=lo; CDT1=hi; CDT3=data; CMD1=0x81; ESEM=0x0F;
//          wait CMD1==0 }
//      Method (RRAM, 1) { CDT2=lo; CDT1=hi; CMD1=0x80; ESEM=0x0F;
//          wait CMD1==0; return EDA1 }
//
//  SPDX-License-Identifier: LGPL-2.1-or-later

#include <pawnio.inc>

#define MAILBOX_PA      0xFE0D0700      // ECW2 SystemMemory base
#define MAILBOX_SIZE    0x80            // mapped window, 128 bytes

// Byte offsets inside the mailbox window (from the DSDT field order).
#define OFF_ESEM        0x00            // doorbell / semaphore
#define OFF_CMD1        0x01            // command; clears to 0 when done
#define OFF_CDT1        0x02            // address, high byte
#define OFF_CDT2        0x03            // address, low byte
#define OFF_CDT3        0x04            // data in (write)
#define OFF_EDA1        0x40            // data out (read result)

#define EC_CMD_READ     0x80
#define EC_CMD_WRITE    0x81
#define EC_DOORBELL     0x0F
#define EC_POLL_MAX     768             // firmware waits 0x300 x ~1 ms

new VA:g_mb = NULL;

NTSTATUS:mb_wr(off, value) {
    return virtual_write_byte(g_mb + off, value & 0xFF);
}

NTSTATUS:mb_rd(off, &value) {
    return virtual_read_byte(g_mb + off, value);
}

// One mailbox transaction, mirroring the firmware's RRAM/WRAM exactly.
// cmd is EC_CMD_READ or EC_CMD_WRITE.
NTSTATUS:ec_transact(cmd, addr, data_in, &data_out) {
    if (g_mb == NULL)
        return STATUS_DEVICE_NOT_READY;

    new NTSTATUS:st;
    st = mb_wr(OFF_CDT2, addr & 0xFF);          if (st != STATUS_SUCCESS) return st;
    st = mb_wr(OFF_CDT1, (addr >> 8) & 0xFF);   if (st != STATUS_SUCCESS) return st;
    if (cmd == EC_CMD_WRITE) {
        st = mb_wr(OFF_CDT3, data_in);          if (st != STATUS_SUCCESS) return st;
    }
    st = mb_wr(OFF_CMD1, cmd);                  if (st != STATUS_SUCCESS) return st;
    st = mb_wr(OFF_ESEM, EC_DOORBELL);          if (st != STATUS_SUCCESS) return st;

    new c = cmd;
    for (new i = 0; i < EC_POLL_MAX; i++) {
        st = mb_rd(OFF_CMD1, c);                if (st != STATUS_SUCCESS) return st;
        if (c == 0)
            break;
        microsleep(1000);
    }
    if (c != 0)
        return STATUS_IO_TIMEOUT;

    data_out = 0;
    if (cmd == EC_CMD_READ)
        return mb_rd(OFF_EDA1, data_out);
    return STATUS_SUCCESS;
}

/// Read one EC extended-RAM byte.
/// @param in [0] = 16-bit EC address
/// @param out [0] = value read (0..255)
/// @return An NTSTATUS
/// @warning Acquire the "\BaseNamedObjects\Access_EC" mutant before calling.
DEFINE_IOCTL_SIZED(ioctl_read_ec, 1, 1) {
    new addr = in[0];
    if (addr < 0 || addr > 0xFFFF)
        return STATUS_INVALID_PARAMETER;
    new value = 0;
    new NTSTATUS:st = ec_transact(EC_CMD_READ, addr, 0, value);
    out[0] = value;
    return st;
}

/// Write one EC extended-RAM byte.
/// @param in [0] = 16-bit EC address, [1] = value (0..255)
/// @param out Unused
/// @return An NTSTATUS
/// @warning Acquire the "\BaseNamedObjects\Access_EC" mutant before calling.
DEFINE_IOCTL_SIZED(ioctl_write_ec, 2, 0) {
    new addr = in[0];
    new value = in[1];
    if (addr < 0 || addr > 0xFFFF)
        return STATUS_INVALID_PARAMETER;
    if (value < 0 || value > 0xFF)
        return STATUS_INVALID_PARAMETER;
    new dummy = 0;
    return ec_transact(EC_CMD_WRITE, addr, value, dummy);
}

NTSTATUS:main() {
    if (get_arch() != ARCH_X64)
        return STATUS_NOT_SUPPORTED;
    g_mb = io_space_map(MAILBOX_PA, MAILBOX_SIZE);
    if (g_mb == NULL)
        return STATUS_INSUFFICIENT_RESOURCES;
    return STATUS_SUCCESS;
}

public NTSTATUS:unload() {
    if (g_mb != NULL) {
        io_space_unmap(g_mb, MAILBOX_SIZE);
        g_mb = NULL;
    }
    return STATUS_SUCCESS;
}
