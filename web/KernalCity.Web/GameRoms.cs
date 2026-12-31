using Tedd.Commodore.Emulator.C64;

namespace KernalCity.Web;

/// <summary>
/// The ROM set of the page. It has no Commodore code: BASIC and the character ROM are empty (the game has its
/// own font), and the KERNAL is a reset stub that starts the cartridge through its cold start vector at $8000.
/// </summary>
public static class GameRoms
{
    public static RomSet Create()
    {
        var kernal = new byte[RomSet.KernalSize];
        byte[] reset =
        {
            0x78,               // SEI
            0xD8,               // CLD
            0xA2, 0xFF,         // LDX #$FF
            0x9A,               // TXS
            0xA9, 0x2F,         // LDA #$2F
            0x85, 0x00,         // STA $00
            0xA9, 0x37,         // LDA #$37
            0x85, 0x01,         // STA $01
            0x6C, 0x00, 0x80,   // JMP ($8000)
        };
        reset.CopyTo(kernal, 0);        // $E000
        kernal[0x20] = 0x40;            // $E020: RTI

        void Vector(int address, ushort target)
        {
            kernal[address - 0xE000] = (byte)target;
            kernal[address - 0xE000 + 1] = (byte)(target >> 8);
        }
        Vector(0xFFFA, 0xE020);         // NMI
        Vector(0xFFFC, 0xE000);         // RESET
        Vector(0xFFFE, 0xE020);         // IRQ
        return new RomSet(new byte[RomSet.BasicSize], kernal, new byte[RomSet.CharSize], null, "", "Kernal City reset stub");
    }
}
