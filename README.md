# Photo Importer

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

## Lys i skjermkanten (iPad)

Lyset starter der USB-C-porten er, og følger med når du snur iPaden. Under import fylles kanten i fargen til filene som kopieres: oransje for foto, lilla for RAW, blå for vanlig video og rosa for video til grading. Grønt betyr ferdig, rødt betyr at kortet ble borte eller at noe gikk galt. Med Reduser bevegelse på står lyset stille.

Appen husker kortet du valgte sist og prøver å åpne det av seg selv. iPadOS lar ikke alltid apper finne et kort igjen. **Test tilkobling** på startskjermen viser hva iPaden melder når du kobler til en kortleser eller et kamera.

## Innboks: fra iPad til disken på Mac-en

På iPaden velger du en mappe i iCloud Drive som lagringsmappe. På Mac-en velger du den samme mappen under **Innboks**. Så lenge Photo Importer ligger i menylinjen, flytter den filene til disken hvert kvarter, og med en gang disken kobles til.

- Den flytter bare RAF- og videofiler i `RAF` og `ColorLab/Footage` i innboksen. Alt annet får ligge.
- En fil slettes fra innboksen først når kopien på disken er lest tilbake og er lik.
- Er disken frakoblet, venter filene i iCloud.

## Installere på iPad

1. Åpne `PhotoImporter.xcodeproj` i Xcode.
2. Velg prosjektet, målet **PhotoImporter** og fanen **Signing & Capabilities**. Velg Apple-kontoen din som Team.
3. Koble til iPaden, velg den øverst og trykk Kjør.
4. Første gang må du slå på Utviklermodus på iPaden (Innstillinger → Personvern og sikkerhet) og godkjenne kontoen under Generelt → VPN og enhetsadministrering.

Med gratis Apple-konto må appen installeres på nytt hver sjuende dag.

## Mapper

- `Core`: sortering, kopiering og import til Bilder
- `Fujifilm`, `Analog` og `Inbox`: skjermbildene, og tømming av innboksen
- `Edge`: lyset rundt skjermen
- `Connection`: test av kortleser og kamera med kabel
- `PhotoImporterTests`: tester, kjøres på GitHub ved hver endring
