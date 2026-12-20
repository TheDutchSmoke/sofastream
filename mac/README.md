# SofaStream voor de Mac

Een venster en een icoon in de menubalk (het bankje) voor SofaStream: zien wie er live is, klikken, en het
kanaal speelt op je Apple TV. De app drukt op de knoppen van het bestaande `tv`-commando; dat moet dus
geïnstalleerd zijn (`brew install TheDutchSmoke/sofastream/sofastream`).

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
| `Sources/SofaStreamKit` | Kanalen, volgorde, zoeken en de status van Twitch | Ja |
| `Sources/SofaStreamMac` | `tv` starten, de kanalenlijst lezen, de lopende stream volgen | Nee |
| `Sources/SofaStream` | De schermen (SwiftUI) | Grotendeels |

- `AppModel` bewaart wat de schermen tonen. Verandert daar iets, dan tekent SwiftUI het scherm opnieuw.
- De status bovenin komt elke 2 seconden van de relay op deze Mac. De app benadert de Apple TV nooit zelf;
  alleen `tv` doet dat, na een klik op een kanaal of op Stop.
- Koppelen, instellingen en importeren staan nog in het terminalmenu (knop **Meer** in de app).

## Uitproberen zonder Apple TV

`SOFASTREAM_TV` wijst naar een ander commando dan `tv`; `TV_CONFIG_DIR` en `TV_CACHE_DIR` werken zoals bij `tv`:

```sh
open -n --env SOFASTREAM_TV=/pad/naar/nep-tv --env TV_CONFIG_DIR=/tmp/config mac/dist/SofaStream.app
```
