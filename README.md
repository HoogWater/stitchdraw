# StitchDraw

Een app om patronen te tekenen voor breien, haken, kruissteek en (strijk)kralen – vergelijkbaar met Stitch Fiddle.
Eén SwiftUI-codebase voor **Mac**, **iPad** en **iPhone**. Ontwerpen worden als bestanden (`.stitchdraw`) bewaard en kunnen in **iCloud Drive** staan, zodat ze automatisch tussen je apparaten synchroniseren en een back-up hebben.

## Functies

- **Raster-editor** met in- en uitzoomen (knijpen op iPad/iPhone, trackpad op de Mac)
- **Gereedschap:** potlood, gum, vullen, lijn, rechthoek, gevulde rechthoek, pipet, steeksymbolen, verschuiven (iPad/iPhone)
- **Spiegelen tijdens tekenen** (symmetrisch tekenen rond het midden)
- **Technieken:** breien, haken, kruissteek, kralen, pixel/overig
  - Breien: bredere steken (instelbare verhouding), nummering van rechtsonder
  - Haken & breien: steeksymbolen (recht, averecht, omslag, minderingen, kabels, losse, vaste, stokjes …)
  - Kruissteek: symboolweergave per kleur
  - Kralen: ronde cellen
- **Kleurenpalet:** kleuren toevoegen, hernoemen, symbool kiezen, verwijderen; overzicht met aantal steken per kleur
- **Foto omzetten naar patroon:** kies breedte in steken en aantal kleuren (kleurreductie met median cut + k-means)
- **Afmetingen wijzigen**, horizontaal/verticaal spiegelen, draaien, ongebruikte kleuren opruimen
- **Volgmodus:** rij voor rij werken, met per rij hoeveel steken van welke kleur (in leesrichting). De huidige rij wordt in het bestand bewaard en synchroniseert dus mee.
- **Export** als PNG of PDF met titel, rijnummers en kleurenlegenda
- **Ongedaan maken / opnieuw** (één stap per penseelstreek)

## Vereisten

- Xcode 16 of nieuwer (het project gebruikt "synchronized folders": nieuwe bestanden in `StitchDraw/` worden automatisch meegenomen)
- macOS 14 Sonoma of nieuwer, iOS/iPadOS 17 of nieuwer

## Starten

1. Open `StitchDraw.xcodeproj` in Xcode.
2. Kies bij het target **StitchDraw → Signing & Capabilities** je eigen *Team*.
3. Pas zo nodig de **Bundle Identifier** aan (nu `nl.hoogwater.stitchdraw`).
4. Kies als bestemming *My Mac*, een iPad, een iPhone of een simulator en druk op ▶︎.

### iCloud instellen

De app gebruikt **iCloud Documents** (iCloud Drive). Daarvoor is een betaald Apple Developer-account nodig.

1. In **Signing & Capabilities** staat de capability *iCloud* met *iCloud Documents* aangevinkt en container `iCloud.nl.hoogwater.stitchdraw`.
2. Als je de bundle identifier wijzigt, pas dan de container aan in:
   - `Config/StitchDraw.entitlements`
   - `Config/Info.plist` (sleutel `NSUbiquitousContainers`)
3. Klik in Xcode bij de iCloud-capability op het ververs-icoon zodat de container in je developer-account wordt aangemaakt.

Daarna verschijnt in iCloud Drive een map **StitchDraw**. Op iPhone en iPad opent de app direct de documentbrowser waar je die map ziet; op de Mac kies je bij *Bewaar* de map iCloud Drive › StitchDraw. Alles wat daar staat wordt automatisch geback-upt en gesynchroniseerd.

**Zonder betaald account?** Verwijder dan in *Signing & Capabilities* de iCloud-capability (of maak `CODE_SIGN_ENTITLEMENTS` leeg). De app werkt dan gewoon met lokale bestanden; je kunt ze nog steeds handmatig in iCloud Drive bewaren via de bestandskiezer.

## Downloaden voor macOS (releases)

Bij elke versie-tag bouwt GitHub Actions (`.github/workflows/release.yml`) een **universal** macOS-app: één binary die native draait op zowel **Apple Silicon** als **Intel**. De app komt als `.dmg` en `.zip` (plus `SHA256SUMS.txt`) bij de release.

Nieuwe release maken:

```sh
git tag v0.2.0
git push origin v0.2.0
```

Of handmatig via **Actions › Release macOS › Run workflow**. Zonder het vinkje *publish* wordt alleen een test-build gemaakt, die je onder de run als artifact kunt downloaden.

Deze builds zijn ad-hoc ondertekend en niet genotariseerd. De eerste keer openen gaat via *Systeeminstellingen › Privacy en beveiliging › Open toch* (macOS 15) of rechtsklik › Open (macOS 14). De app-eigen iCloud-container zit niet in deze builds; bewaren in iCloud Drive via het bewaarvenster werkt wel. Voor een volledig ondertekende en genotariseerde versie met iCloud-container is een Apple Developer-account (Developer ID-certificaat) nodig.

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

- Kleuren matchen met DMC-/garenkleuren
- Selecteren, kopiëren en plakken van gebieden
- Herhalingen (repeats) en patroonrapporten
- Rondbreien / haken in de rondte
- Geschreven instructies per rij exporteren
