# Costed bill of materials: v2 wristband (estimates)

**All prices are estimates.** They are taken from the repository's own parts list, [../../hardware/wristband/v2-xiao-nrf52840/BOM_v2.csv](../../hardware/wristband/v2-xiao-nrf52840/BOM_v2.csv), which gives approximate UK prices in pounds as of May 2026. Prices change. Check current prices with suppliers before budgeting. The software is free.

The v2 wristband is in development. This list is for planning, not a quote.

## Parts for one v2 wristband, no-solder build

| Part | Qty | Estimated unit price (GBP, May 2026) | Estimated line total (GBP) |
|---|---|---|---|
| Seeed Studio XIAO nRF52840 (Sense) | 1 | 10 to 18 | 10.00 to 18.00 |
| DRV2605L haptic driver breakout | 1 | 7 to 9 | 7.00 to 9.00 |
| Pre-wired LRA coin motor | 2 to 4 | 2.50 to 4.50 | 5.00 to 18.00 |
| Protected LiPo battery, 3.7 V, 300 to 500 mAh | 1 | 5 to 10 | 5.00 to 10.00 |
| Magnetic pogo charging pair | 1 | 3 to 6 | 3.00 to 6.00 |
| XIAO expansion board (for no-solder build) | 1 | 5 to 9 | 5.00 to 9.00 |
| Grove to STEMMA QT cable | 1 | 1.50 to 3 | 1.50 to 3.00 |
| Acoustic membrane dot (only if the onboard mic is used) | 0 to 1 | 0.40 to 0.80 | 0.00 to 0.80 |
| Strap | 1 | 0 to 12 | 0.00 to 12.00 |
| Spring bars | 2 | 1 to 3 per pair (assumed) | 1.00 to 3.00 |
| PETG or PA12-CF filament for case and lid | about 80 g | 2 to 5 per build | 2.00 to 5.00 |
| TPU filament for strap or liner | about 30 g | 1 to 3 per build | 1.00 to 3.00 |
| Optional gasket strip | 0 to 1 | 1 to 3 | 0.00 to 3.00 |
| **Estimated total per wristband** | | | **about 41 to 100** |

The low end assumes two motors, a printed strap and no optional parts. The high end assumes four motors, a bought strap and the optional parts. Optional items in the source list that are not included above: an I2C multiplexer (only for more than two drivers) and optional screws.

## Not included

- A phone, laptop or other companion device to run sound recognition.
- A 3D printer, if the adopter does not already have one, or the cost of a print service.
- Staff time for assembly, checking, setup and support.
- Postage, VAT where it applies, and any testing or certification costs.
- Any costs of meeting regulatory or clinical safety requirements, which depend on the intended purpose of the deployed product.

## Notes for services

- The source list says to use protected battery cells only.
- Build and print files are in the v2 folder, including a print pack for 3D-print services.
- Buying in small batches may change unit prices in either direction.
