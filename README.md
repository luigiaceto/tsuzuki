# Tsuzuki

App nativa macOS (SwiftUI) per guardare anime da AnimeUnity e tenere il segno di dove sei arrivato.
Tsuzuki (続き) significa "il seguito".

## Funzioni

- **Home**: "Continua a guardare" (watchlist con badge *Nuovo episodio*) e ultime uscite.
- **Cerca** su AnimeUnity, sub e doppiaggio come schede separate.
- **Scheda anime**: info, trama, episodi, watchlist e preferiti, "Riprendi ep. N".
- **Player integrato** (AVPlayer) in una finestra separata, con episodio precedente/successivo.
- **Stagionali, Popolari, Top 100** da AniList, abbinati in automatico alla scheda AnimeUnity.
- La watchlist controlla i nuovi episodi al massimo ogni 6 ore per anime.

## Dati

Tsuzuki è indipendente e ha un database tutto suo:

```text
~/Library/Application Support/Tsuzuki/tsuzuki.sqlite3
```

Lo schema ha una versione (`PRAGMA user_version`): i cambi futuri si migrano all'avvio, senza resettare il database.

AnimeUnity cambia dominio spesso: l'indirizzo si cambia in **Tsuzuki → Impostazioni** (⌘,).

## Compilare

Serve Xcode (o i Command Line Tools) con Swift 6.2, macOS 26 (Tahoe) o successivo: l'interfaccia usa Liquid Glass.

```bash
./scripts/bundle.sh          # crea build/Tsuzuki.app
open build/Tsuzuki.app
```

L'app non è firmata con un account sviluppatore: per copiarla su un altro Mac, aprila la prima volta con tasto destro → Apri.

## Sviluppo

```bash
swift build
swift test                               # test offline
TSUZUKI_LIVE=1 swift test --filter Live  # test contro AnimeUnity e AniList veri
TSUZUKI_DB=/tmp/dev.sqlite3 swift run    # avvia l'app con un database di prova
```

Il progetto si apre anche in Xcode: `open Package.swift`.

- `Sources/TsuzukiCore/`: modello (`Anime.swift`), AnimeUnity, AniList e abbinamento, database (`Store.swift`).
- `Sources/Tsuzuki/`: interfaccia SwiftUI e player.
- `Tests/TsuzukiCoreTests/`: test (Swift Testing).
