<div align="center">

<img src="img/icon.png" width="128" alt="Icona di Tsuzuki: un gatto bianco su sfondo viola con una barra di avanzamento">

# Tsuzuki 🇮🇹

**Guarda anime in un'app nativa per Mac senza nessuna pubblicità.**

Cerca, segui le uscite della stagione e riprendi dall'episodio giusto, tutto in un'app minimale che ha solo quello che ti serve.
Tsuzuki (続き) significa "il seguito".

[![macOS 26+](https://img.shields.io/badge/macOS-26%2B-000000?logo=apple&logoColor=white)](#compilare)
[![Swift SwiftUI](https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white)](#sviluppo)
[![Release](https://img.shields.io/github/v/release/luigiaceto/tsuzuki?label=release&color=9D6BFF)](https://github.com/luigiaceto/tsuzuki/releases)
[![Licenza GPL-3.0](https://img.shields.io/github/license/luigiaceto/tsuzuki?label=licenza&color=2B2247)](LICENSE)

</div>

![Home di Tsuzuki con l'anime da riprendere e la fila Continua a guardare](img/home.png)

![Pagina Stagionali con gli anime della stagione da AniList](img/seasonal.png)

## Funzioni

- **Home**: "Continua a guardare" (watchlist con badge *Nuovo episodio*) e ultime uscite.
- **Cerca** anime, sub e doppiaggio come schede separate.
- **Scheda anime**: info, trama, episodi, watchlist e preferiti, "Riprendi ep. N".
- **Player integrato** (AVPlayer) in una finestra separata, con episodio precedente/successivo.
- **Download** degli episodi in *Filmati › Tsuzuki*.
- **Stagionali, Popolari, Top 100** da AniList, abbinati in automatico alla scheda dell'anime.
- La watchlist controlla i nuovi episodi al massimo ogni 6 ore per anime.

## Dati

Tsuzuki è indipendente e ha un database tutto suo:

```text
~/Library/Application Support/Tsuzuki/tsuzuki.sqlite3
```

Lo schema ha una versione (`PRAGMA user_version`): i cambi futuri si migrano all'avvio, senza resettare il database.

L'indirizzo della sorgente video si cambia in **Tsuzuki → Impostazioni** (⌘,).

## Compilare

Serve Xcode (o i Command Line Tools) con Swift 6.2, macOS 26 (Tahoe) o successivo: l'interfaccia usa Liquid Glass.

```bash
./scripts/bundle.sh          # crea build/Tsuzuki.app
open build/Tsuzuki.app
```

## Distribuire

```bash
./scripts/dmg.sh             # crea build/Tsuzuki.dmg
```

Per pubblicare una nuova release su GitHub (serve la [GitHub CLI](https://cli.github.com), `gh`):

```bash
./scripts/release.sh 0.3.0   # test, note, tag v0.3.0, DMG e release
```

Lo script si ferma se ci sono modifiche senza commit o non pushate, e apre l'editor per scrivere le note partendo dai commit dall'ultima release. Da VS Code: *Terminal → Run Task → Tsuzuki: nuova release*.

Chi lo riceve apre il `.dmg` e trascina Tsuzuki su *Applicazioni*. Serve un Mac con Apple Silicon e macOS 26 o successivo.

L'app non è firmata con un account sviluppatore, quindi al primo avvio macOS la blocca. Per aprirla: **Impostazioni di Sistema → Privacy e sicurezza**, in fondo alla pagina premi **Apri comunque** accanto a Tsuzuki. Serve solo la prima volta.

## Sviluppo

```bash
swift build
swift test                               # test offline
TSUZUKI_LIVE=1 swift test --filter Live  # test contro i siti veri
TSUZUKI_DB=/tmp/dev.sqlite3 swift run    # avvia l'app con un database di prova
```

Il progetto si apre anche in Xcode: `open Package.swift`.

- `Sources/TsuzukiCore/`: modello (`Anime.swift`), sorgente video, AniList e abbinamento, database (`Store.swift`).
- `Sources/Tsuzuki/`: interfaccia SwiftUI e player.
- `Tests/TsuzukiCoreTests/`: test (Swift Testing).
