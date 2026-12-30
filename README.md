# Bildesluse

Import-app for iPad og Mac. Den sorterer filene fra et Fujifilm-kort og retter datoen på skannede filmruller.

| Fil | Går til |
|---|---|
| JPEG og HEIF | Bilder, i albumet «X-T5» |
| Vanlig video | Bilder, i albumet «X-T5» |
| RAF (RAW) | `RAF/<dato>` i lagringsmappen |
| F-Log, F-Log2 og HLG | `ColorLab/Footage/<dato>` i lagringsmappen |
| Video uten Fujifilms merking | Som F-Log, eller Bilder hvis du velger det |

- Appen endrer eller sletter aldri noe på kortet.
- Hver kopi leses tilbake og sammenlignes med originalen.
- Filer som er importert før, hoppes over.
- Til slutt sier appen fra om alt på kortet er importert, så du vet om det kan formateres.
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
