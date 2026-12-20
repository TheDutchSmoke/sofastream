# SofaStream voor de Mac

Een venster en een menu in de menubalk (het bankje) voor SofaStream: zien wie er live is, dubbelklikken, en het
kanaal speelt op je Apple TV. De app drukt op de knoppen van het bestaande `tv`-commando; dat moet dus
geïnstalleerd zijn (`brew install TheDutchSmoke/sofastream/sofastream`).

## Bediening

| Wat | Hoe |
|---|---|
| Kijk op tv | Dubbelklik, Enter, Cmd-Enter of de afspeelknop |
| Stop stream | Cmd-punt, of Stop onderin |
| Zoeken in favorieten, eigen kanalen en Twitch, op naam of game | Cmd-F; Enter start het geselecteerde kanaal |
| Ster geven of weghalen | Klik op het sterretje of Cmd-D; een zoekresultaat komt zo in je lijst |
| Kanaal toevoegen op naam of link | Cmd-N |
| Live, Favorieten, Alle kanalen, Offline | Cmd-1 tot en met Cmd-4 |
| Ververs | Cmd-R |

Klik op een kolomkop om te sorteren; rechtsklik erop om kolommen te verbergen. Een klik in het menu onder het
bankje start een kanaal direct.

## Bouwen

```sh
./mac/scripts/test        # tests, zonder netwerk en zonder Apple TV
./mac/scripts/build-app   # maakt mac/dist/SofaStream.app
open mac/dist/SofaStream.app
```

Xcode is niet nodig; de Command Line Tools met een macOS 26-SDK zijn genoeg. Voor een iPhone-app is Xcode wel nodig.

## Hoe het in elkaar zit

| Map | Wat | Ook voor iPhone? |
|---|---|---|
| `Sources/SofaStreamKit` | Kanalen, volgorde, en de status en zoekfunctie van Twitch | Ja |
| `Sources/SofaStreamMac` | `tv` starten, de kanalenlijst lezen, de lopende stream volgen | Nee |
| `Sources/SofaStream` | De schermen (SwiftUI) | Deels: een iPhone krijgt een eigen indeling |

- `AppModel` bewaart de kanalen en de stream, `Browser` wat je in het venster bekijkt. Verandert daar iets, dan
  tekent SwiftUI het scherm opnieuw.
- De status onderin komt elke 2 seconden van de relay op deze Mac. De app benadert de Apple TV nooit zelf;
  alleen `tv` doet dat, na een klik op een kanaal of op Stop.
- Koppelen, instellingen en importeren staan nog in het terminalmenu (te openen via **Instellingen**).

## Uitproberen zonder Apple TV

`SOFASTREAM_TV` wijst naar een ander commando dan `tv`; `TV_CONFIG_DIR` en `TV_CACHE_DIR` werken zoals bij `tv`:

```sh
open -n --env SOFASTREAM_TV=/pad/naar/nep-tv --env TV_CONFIG_DIR=/tmp/config mac/dist/SofaStream.app
```
