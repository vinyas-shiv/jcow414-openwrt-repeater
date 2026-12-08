# Device Tree Notes (`en7528-sercomm-jcow414.dts`)

Ensure these three DTS settings are active when compiling `airoha/en7528` for dedicated wireless repeater operation:

1. **`reservearea` `nvmem-cells` RF Calibration**: Verify SPI-NAND `reservearea` (`0x0ddc0000`) exposes board-unique EEPROM cells to both PCIe Wi-Fi nodes (`MT7603E` and `MT7613BEN/MT7663`) so TSSI PA power feedback remains accurate.
2. **Disable Optical xPON & BOSA**: Set `status = "disabled";` on `&xpon` (`1fb60000.xmac`) and omit `kmod-airoha-xpon` to save ~1.5-2 W of idle heat.
3. **Lock USB Host to USB 2.0**: Set `maximum-speed = "high-speed";` on the xHCI controller (matching physical PCB traces) to eliminate USB 3.0 PHY heat and 2.4 GHz noise.
