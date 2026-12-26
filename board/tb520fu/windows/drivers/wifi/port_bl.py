"""Ports TB710FU-WOA's tb710bl (MIT) to the TB520FU backlight: two KTZ8866 at address 0x11 instead of two SY7758.
Buses from the TB520FU devicetree and sm8650.dtsi: i2c6 = GPIO56/57, i2c7 = GPIO60/61. Registers as in Linux ktz8866.c:
0x04 brightness bits 0..2, 0x05 bits 3..10, 0x08 enable. Only the two brightness registers are written.
usage: port_bl.py SOURCE.c OUT.c"""
import re, sys

src = open(sys.argv[1], encoding='utf-8').read().replace('\r\n', '\n')

def sub(old, new, count=1):
    global src
    assert src.count(old) == count, (old, src.count(old))
    src = src.replace(old, new)

def function(name, body):
    """Replaces a whole function, from its signature line to the closing brace in column 0."""
    global src
    src, n = re.subn(r'(?m)^static BOOLEAN ' + name + r'\([^)]*\) \{\n.*?^\}\n', lambda m: body, src, flags=re.S)
    assert n == 1, name

sub('#define TLMM_GPIO40_PHYS        0x0F128000ULL', '#define TLMM_GPIO60_PHYS        0x0F13C000ULL')
sub('#define TLMM_GPIO41_PHYS        0x0F129000ULL', '#define TLMM_GPIO61_PHYS        0x0F13D000ULL')
sub('TLMM_GPIO40_PHYS, "GPIO40(I2C2_SDA)"', 'TLMM_GPIO60_PHYS, "GPIO60(I2C7_SDA)"')
sub('TLMM_GPIO41_PHYS, "GPIO41(I2C2_SCL)"', 'TLMM_GPIO61_PHYS, "GPIO61(I2C7_SCL)"')
sub('"FOLLOWER(I2C2)"', '"FOLLOWER(I2C7)"')
sub('#define SY7758_I2C_ADDR         0x2Eu', '#define SY7758_I2C_ADDR         0x11u  /* KTZ8866 */')
sub('#define SY7758_REG_BRT_L        0x10u', '#define SY7758_REG_BRT_L        0x04u')
sub('#define SY7758_REG_BRT_H        0x11u', '#define SY7758_REG_BRT_H        0x05u')
sub('#define SY7758_MIN_ACTIVE_HW    40u', '#define SY7758_MIN_ACTIVE_HW    20u')
sub('#define SY7758_MAX_HW           4080u', '#define SY7758_MAX_HW           2047u')

function('Sy7758ProbeOne', '''static BOOLEAN Sy7758ProbeOne(PTB_BL_EXT E, PGPIO_I2C_BUS bus, PCSTR tag, PULONG outHwBrt) {
    UCHAR en = 0, brtL = 0, brtH = 0;

    GpioI2cRecoverBus(bus);
    if (!GpioI2cReadReg(bus, SY7758_I2C_ADDR, 0x08u, &en) ||
        !GpioI2cReadReg(bus, SY7758_I2C_ADDR, SY7758_REG_BRT_L, &brtL) ||
        !GpioI2cReadReg(bus, SY7758_I2C_ADDR, SY7758_REG_BRT_H, &brtH)) {
        LogAppendStr(E, tag); LogAppendStr(E, " KTZ8866 does not answer\\r\\n");
        return FALSE;
    }
    ULONG hwBrt = ((ULONG)brtH << 3) | ((ULONG)brtL & 7u);
    if (outHwBrt) *outHwBrt = hwBrt;
    LogAppendStr(E, tag); LogAppendStr(E, " KTZ8866: enable="); LogAppendHex8(E, en);
    LogAppendStr(E, " brt="); LogAppendU32(E, hwBrt); LogAppendStr(E, "\\r\\n");
    /* 0x00 or 0xFF in the enable register is a stuck line, not a chip with the backlight on. */
    return en != 0x00u && en != 0xFFu;
}
''')

sub('''    UCHAR lo = (UCHAR)(hwBrt & 0xFFu);
    UCHAR hi = (UCHAR)((hwBrt >> 8) & 0x0Fu);''', '''    UCHAR lo = (UCHAR)(hwBrt & 7u);
    UCHAR hi = (UCHAR)((hwBrt >> 3) & 0xFFu);''')
sub('(((ULONG)(rbHiM & 0x0Fu)) << 8) | (ULONG)rbLoM', '((ULONG)rbHiM << 3) | ((ULONG)rbLoM & 7u)')
sub('(((ULONG)(rbHiF & 0x0Fu)) << 8) | (ULONG)rbLoF', '((ULONG)rbHiF << 3) | ((ULONG)rbLoF & 7u)')
sub('TB710BL v1.0.0.3 starting (dual SY7758', 'TB520BL starting (dual KTZ8866')
open(sys.argv[2], 'w', encoding='utf-8').write(src)
