/*
 * aero-mux: EC'nin eDP MUX bitini (PECM 0x23 bit 4 = EDPW, EC RAM 0xF423) acpi_call'a okutur.
 * Yazma kasıtlı yok: canlı çevirmek paneli karartıyor, NVIDIA sürücüsü paneli devralamıyor (mux.py).
 */
DefinitionBlock ("", "SSDT", 2, "ZIXAR", "AEROMUX", 0x00000001)
{
    External (\_SB.PCI0.SBRG.EC0.EDPW, FieldUnitObj)

    Scope (\)
    {
        /* Oku: 1 = panel dGPU'da, 0 = iGPU'da (BIOS'un açılışta yazdığı değer). */
        Method (ZMXG, 0, Serialized)
        {
            Return (\_SB.PCI0.SBRG.EC0.EDPW)
        }
    }
}
