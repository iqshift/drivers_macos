DefinitionBlock ("", "SSDT", 2, "LOQ", "TPAD", 0x00000000)
{
    External (\OSYS, FieldUnitObj)
    External (_SB_.PC00.I2C0.TPAD, DeviceObj)

    Scope (\_SB.PC00.I2C0.TPAD)
    {
        Method (_INI, 0, NotSerialized)
        {
            If (_OSI ("Darwin"))
            {
                \OSYS = 0x07E4
            }
        }
    }
}
