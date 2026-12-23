# Bildesluse

Import-app for iPad og Mac. Den sorterer filene fra et Fujifilm-kort og retter datoen på skannede filmruller.

| Fil | Går til |
|---|---|
| JPEG og HEIF | Bilder |
| RAF (RAW) | Lagringsmappen |
| Vanlig video og HLG | Bilder |
| F-Log og F-Log2 | Lagringsmappen |
| Video uten Fujifilms merking | Lagringsmappen, eller Bilder hvis du velger det |

- Appen endrer eller sletter aldri noe på kortet.
- Hver kopi leses tilbake og sammenlignes med originalen.
- Filer som er importert før, hoppes over.
- F-Log kjennes igjen på feltet `VideoRecordingMode` i Fujifilms egne metadata.

## Installere på iPad

1. Åpne `Bildesluse.xcodeproj` i Xcode.
2. Velg prosjektet, målet **Bildesluse** og fanen **Signing & Capabilities**. Velg Apple-kontoen din som Team.
3. Koble til iPaden, velg den øverst og trykk Kjør.
4. Første gang må du slå på Utviklermodus på iPaden (Innstillinger → Personvern og sikkerhet) og godkjenne kontoen under Generelt → VPN og enhetsadministrering.

Med gratis Apple-konto må appen installeres på nytt hver sjuende dag.

## Mapper

- `Core`: sortering, kopiering og import til Bilder
- `Fujifilm` og `Analog`: de to skjermbildene
- `BildesluseTests`: tester, kjøres på GitHub ved hver endring
