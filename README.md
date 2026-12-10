# StitchDraw

Een app om patronen te tekenen voor breien, haken, kruissteek en (strijk)kralen – vergelijkbaar met Stitch Fiddle.
Eén SwiftUI-codebase voor **Mac**, **iPad** en **iPhone**. Ontwerpen worden als bestanden (`.stitchdraw`) bewaard en kunnen in **iCloud Drive** staan, zodat ze automatisch tussen je apparaten synchroniseren en een back-up hebben.

## Functies

- **Raster-editor** met in- en uitzoomen (knijpen op iPad/iPhone, trackpad op de Mac)
- **Gereedschap:** selecteren, potlood, gum, vullen, lijn, rechthoek, gevulde rechthoek, pipet, steeksymbolen, verschuiven (iPad/iPhone)
- **Spiegelen tijdens tekenen** (symmetrisch tekenen rond het midden)
- **Selecteren, kopiëren en plakken:** selecteer een deel van het patroon, knip/kopieer het (⌘X/⌘C) en plak het (⌘V) als los stuk dat je kunt verslepen, horizontaal/verticaal spiegelen of draaien voordat je het plaatst. Sleep binnen een selectie om hem te verplaatsen. Werkt ook tussen verschillende patronen. Bij horizontaal spiegelen wisselen kabels en minderingen van richting.
- **Technieken:** breien, haken, kruissteek, kralen, pixel/overig
  - Breien: bredere steken (instelbare verhouding), nummering van rechtsonder
  - Haken & breien: steeksymbolen (recht, averecht, omslag, minderingen, kabels, losse, vaste, stokjes …)
  - Kruissteek: symboolweergave per kleur
  - Kralen: ronde cellen
- **Garenkleuren:** voeg kleuren uit **Scheepjes Catona** (150 kleuren, met nummer en naam) aan je palet toe, of laat een foto omzetten met alleen Catona-kleuren. De kleuren zijn geschat aan de hand van de officiële kleurenkaart en kunnen iets afwijken van het echte garen. Nieuwe garens toevoegen: zie `StitchDraw/Model/Yarn.swift`.
- **Kleurenpalet:** kleuren toevoegen, hernoemen, symbool kiezen, verwijderen; overzicht met aantal steken per kleur
- **Foto omzetten naar patroon** (Patroon-menu, Archief › Afbeelding importeren… ⇧⌘I, of sleep een afbeelding op het venster): kies breedte in steken en aantal kleuren (median cut + k-means) of gebruik alleen de kleuren uit je eigen palet; achtergrond automatisch verwijderen, helderheid/contrast/verzadiging, losse steken opruimen
- **Rijen en kolommen invoegen of verwijderen:** klik op een rij- of kolomnummer in de rand (sleep over de nummers of Shift-klik voor meerdere), en voeg lege rijen boven/onder of kolommen links/rechts in, of verwijder de geselecteerde rijen/kolommen
- **Afmetingen wijzigen**, horizontaal/verticaal spiegelen, draaien, ongebruikte kleuren opruimen
- **Volgmodus:** rij voor rij werken, met per rij hoeveel steken van welke kleur (in leesrichting). De huidige rij wordt in het bestand bewaard en synchroniseert dus mee.
- **Export** als PNG of PDF met titel, rijnummers en kleurenlegenda
- **Ongedaan maken / opnieuw** (één stap per penseelstreek)

## Vereisten

- Xcode 16 of nieuwer (het project gebruikt "synchronized folders": nieuwe bestanden in `StitchDraw/` worden automatisch meegenomen)
- macOS 14 Sonoma of nieuwer, iOS/iPadOS 17 of nieuwer

## Starten (gratis Apple-account)

1. Open `StitchDraw.xcodeproj` in Xcode en log in via **Xcode › Settings › Accounts** met je Apple-account.
2. Kies bij het target **StitchDraw → Signing & Capabilities** als *Team* je **Personal Team**.
3. Verander de **Bundle Identifier** in iets unieks, bijv. `com.<jouwnaam>.stitchdraw`. Een gratis account kan `nl.hoogwater.stitchdraw` alleen gebruiken als niemand anders die al heeft geclaimd.
4. Kies als bestemming *My Mac*, of sluit je iPhone/iPad aan en kies die. Druk op ▶︎.
5. Op iPhone/iPad de eerste keer: zet **Instellingen › Privacy en beveiliging › Ontwikkelaarsmodus** aan en vertrouw je ontwikkelaarsprofiel onder **Instellingen › Algemeen › VPN en apparaatbeheer**.

Beperkingen van een gratis account (Personal Team):

- Op iPhone/iPad werkt de app **7 dagen**; daarna opnieuw installeren vanuit Xcode (je patronen blijven bewaard). Maximaal 3 eigen apps per apparaat.
- **Geen iCloud-capability**: de app heeft dan geen eigen map in iCloud Drive. Je kunt patronen wel gewoon in een map in iCloud Drive bewaren via de documentbrowser (iPhone/iPad) of het bewaarvenster (Mac); ze synchroniseren dan ook tussen je apparaten.
- **Geen notarisatie**: de macOS-download in de releases blijft ad-hoc ondertekend.

### iCloud-container aanzetten (betaald Apple Developer Program)

Standaard staan de iCloud-entitlements uit, zodat het project met een gratis account bouwt. Met een betaald account:

1. Zet in de build settings `CODE_SIGN_ENTITLEMENTS` op `Config/StitchDraw.entitlements` (of voeg in *Signing & Capabilities* de capability *iCloud* › *iCloud Documents* toe).
2. Container is `iCloud.nl.hoogwater.stitchdraw`. Bij een andere bundle identifier pas je die aan in `Config/StitchDraw.entitlements` en `Config/Info.plist` (sleutel `NSUbiquitousContainers`).
3. Klik bij de iCloud-capability op het ververs-icoon zodat de container in je account wordt aangemaakt.

Daarna verschijnt in iCloud Drive een eigen map **StitchDraw**, die op iPhone en iPad direct in de documentbrowser staat.

## Downloaden voor macOS (releases)

Bij elke versie-tag bouwt GitHub Actions (`.github/workflows/release.yml`) een **universal** macOS-app: één binary die native draait op zowel **Apple Silicon** als **Intel**. De app komt als `.dmg` en `.zip` (plus `SHA256SUMS.txt`) bij de release.

Nieuwe release maken:

```sh
git tag v0.2.0
git push origin v0.2.0
```

Of handmatig via **Actions › Release macOS › Run workflow**. Zonder het vinkje *publish* wordt alleen een test-build gemaakt, die je onder de run als artifact kunt downloaden.

Deze builds zijn ad-hoc ondertekend en niet genotariseerd. De eerste keer openen gaat via *Systeeminstellingen › Privacy en beveiliging › Open toch* (macOS 15) of rechtsklik › Open (macOS 14). De app-eigen iCloud-container zit niet in deze builds; bewaren in iCloud Drive via het bewaarvenster werkt wel. Voor een volledig ondertekende en genotariseerde versie met iCloud-container is een betaald Apple Developer Program-lidmaatschap (Developer ID-certificaat) nodig; een gratis account is daarvoor niet genoeg.

## Bediening

| | Mac | iPad | iPhone |
|---|---|---|---|
| Tekenen | klikken/slepen | één vinger / Apple Pencil | één vinger |
| Scrollen | trackpad / scrollwiel | gereedschap *Verschuiven* (hand) | gereedschap *Verschuiven* (hand) |
| Zoomen | knijpen op trackpad, ⌘+ / ⌘− | knijpen met twee vingers | knijpen met twee vingers |
| Kleur bewerken | nogmaals op de geselecteerde kleur klikken of rechtsklik | nogmaals tikken of lang indrukken | idem |

In de volgmodus (vlag-knop) tik je op een rij om daar verder te gaan.

## Projectstructuur

```
StitchDraw.xcodeproj
Config/                    Info.plist (documenttype, iCloud-map) en entitlements
StitchDraw/
  StitchDrawApp.swift      DocumentGroup – opent/bewaart .stitchdraw-bestanden
  Model/                   Pattern, palet, technieken, steeksymbolen, document
  Editing/                 Gereedschap, tekenlogica, foto → patroon
  Rendering/               Rastertekening (Canvas) en PNG/PDF-export
  Views/                   Editor, zijpaneel, iPhone-bediening, instellingen, import, volgmodus
  Assets.xcassets          App-icoon en accentkleur
```

## Bestandsformaat

Een `.stitchdraw`-bestand is JSON met o.a. `width`, `height`, `craft`, `palette` en per cel een kleurindex (`colors`, `-1` = leeg) en een steeksymbool (`stitches`). Oudere of beschadigde bestanden worden zo goed mogelijk ingelezen.

## Ideeën voor later

- Meer garenlijnen en DMC-kleuren (Scheepjes Catona zit er al in)
- Herhalingen (repeats) en patroonrapporten
- Rondbreien / haken in de rondte
- Geschreven instructies per rij exporteren

## Disclaimer

Deze codebase is volledig gegenereerd met [Claude](https://claude.com/claude-code) (Anthropic), op basis van wensen en feedback van de gebruiker. De code is niet regel voor regel door een mens geschreven of gecontroleerd; gebruik de app op eigen risico en bewaar een kopie van belangrijke patronen.
