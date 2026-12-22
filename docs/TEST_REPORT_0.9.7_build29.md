# KosaEdit 0.9.7 (29) — audyt płynności i weryfikacja

16 października 2026. Wersja porównawcza: **0.9.7 (28)**.

## Wynik i zakres

Największy potwierdzony koszt stanowiło ponowne budowanie rozbudowanych widoków po zmianie aktywnego ujęcia/tally. Ograniczono pracę struktury timeline, setlisty, etykiet kamer i kolejek operatora. Oddzielono częsty odczyt dynamicznych wyjść ATEM od pobierania jego metadanych. Publikacja aktywnych ujęć korzysta z indeksu pokrycia utworów.

Zmieniono 11 istniejących plików produkcyjnych i dodano `SceneShotCoverageIndex.swift`. `TimelineEngine`, zasady komend, format projektu, synchronizacja audio i transport JKL pozostają bez zmian. Kopie porównywanych źródeł odpowiadają sumom SHA-256 wydanej kompilacji 28: [proweniencja](qa/2026-10-16-performance/baseline-provenance.json), [zakres zmian](qa/2026-10-16-performance/production-change-scope.json).

Użytkownik potwierdził wcześniejsze udane próby z fizycznym mikserem. **W tej sesji nie podłączano ani nie sterowano mikserem, HyperDeckiem, wejściem audio ani capture.** Nie uruchamiano, nie aktywowano i nie zamykano jego działającej aplikacji. Testy UI wykorzystywały prywatne okna, które nigdy nie były pokazywane, oraz inertne modele/adaptory. Test API korzystał z osobnego procesu i lokalnego serwera testowego.

## Pomiary przed / po

| Przypadek | Przed | Po | Co zmierzono |
|---|---:|---:|---|
| Timeline, 20 000 ujęć / 120 cięć | 310,0 ms CPU | 135,0 ms CPU | Mediana trzech przebiegów całej serii cięć, nie czas jednej klatki |
| Timeline, 40 000 ujęć / 120 cięć | 351,3 ms CPU | 169,9 ms CPU | Ten sam test z dostarczeniem ConductorUpdate do AppStore |
| Setlista, 200 utworów | 19,02 ms | 1,37 ms | Mediana aktualizacji widoku po publikacji statusu |
| Setlista, 25 utworów | 2,35 ms | 1,30 ms | Ten sam prywatny test |
| Edytory nazw, 40 kamer | 3,36 ms | 1,34 ms | Ten sam prywatny test |
| Operator, 100 ujęć | 22,06 ms | 6,74 ms | Mediana aktualizacji po cięciu, rzeczywisty widok SwiftUI |
| Operator, 1000 markerów | 28,22 ms | 4,00 ms | Ten sam test listy markerów |
| Swift ATEMClient, 128 wejść / 4 M/E / 24 AUX / 100 makr | 1,158 ms | 0,014 ms | Koszt pojedynczego odczytu przy inertnym C ABI |
| C++ bridge, 152 deskryptory / 4 M/E / 24 AUX / 100 makr | 0,368 ms | 0,00177 ms | Gettery inertnego SDK i serializacja wewnętrzna |
| Publikacja Conductor, 1000 utworów / 40 000 ujęć | 0,0787 ms | 0,000750 ms | Syntetyczny koszt publikacji stanu |

Pomiary widoków obejmują 1 ms pompowania RunLoop i layout; **nie są FPS ani czasem odpowiedzi miksera**. Kompilacje działające równolegle wpływają na czasy ścienne; stałe liczniki wykonanej pracy są mocniejszym dowodem niż różnice poniżej milisekundy. Mały wariant operatorski z 25 ujęciami w kolejnych próbach różnił się o 1–2 ms; nie przypisujemy mu potwierdzonego przyspieszenia. Nie sumujemy wyników osobnych fixture jako jednego czasu klatki.

Przy 40 publikacjach statusu setlista z 200 utworami zmniejszyła formatowanie statycznych TC z **8000 do 0**. Dla 25 utworów: **1000 do 25**; edytory 40 nazw kamer wykonały **1600 → 1** przebudów. Pozostałe pojedyncze wykonania są odroczoną pracą początkową widoku. Dla operatora podczas 20 cięć formatowanie TC spadło z **1710 do 40** (100 ujęć) i **20 040 do 47** (1000 markerów).

Duży timeline badano w trzech naprzemiennych parach „przed/po” z jednym zamrożonym zestawem wspólnych źródeł i oddzielnymi domenami preferencji/recovery. Podczas 120 cięć wykonania struktury powierzchni i mostu NSView spadły **120 → 0** we wszystkich powtórzeniach; wymiany hostowanego korzenia ścieżek pozostały **0 → 0**, zachowując wcześniejszą optymalizację. Przy 24 rzeczywistych zmianach zoomu nadal wystąpiły 24 wymagane wymiany korzenia i 384 rysowania Canvas; generowanie kluczy pasm przez poszczególne ujęcia zmalało **5726 → 0**. Spadek CPU serii cięć wyniósł około 56,5% / 51,6% w tych fixture. Nie jest to pomiar FPS ani opóźnienia fizycznego cięcia.

Duży JSON odczytu ATEM jest danymi **wewnętrznymi między C++ i Swiftem**, nie pakietami protokołu ATEM na sieci. Nie przypisujemy spadku jego rozmiaru poprawie przepustowości fizycznej sieci. Pełny odczyt metadanych nadal dzieli kolejkę z komendami; regularne odczyty są znacznie krótsze, ale nie jest to gwarancja twardego czasu rzeczywistego.

Źródła pomiarów: [interfejs](qa/2026-10-16-performance/interface/comparison.json), [operator/audio](qa/2026-10-16-performance/modules/README.md), [Conductor/ATEM](qa/2026-10-16-performance/conductor/audit.md). Szczegóły dużego timeline i jego granic odświeżania znajdują się w [katalogu timeline](qa/2026-10-16-performance/timeline/).

## Sprawdzone moduły

| Obszar | Ustalenie i działanie |
|---|---|
| Zegar, engine, przełączanie i nagrywanie przełączeń | Zegar i hardware mają oddzielne kolejki. Dodano indeks publikacji oraz regresje wolnego SDK, przejęcia manualnego, REC i aktualnych generacji poleceń. |
| SDK ATEM | Lekki routing; cache z callbackami nazw/portów, makr i dostępności M/E. Odświeżenie kontrolne 5 s / 1 s bez callbacków; reconnect czyści cache. Dostępność i stan przejścia są nadal sprawdzane przy wykonaniu. |
| Timeline, Follow, overview i edycja | Granica prezentacji odcina niezmienione statusy; mapy wierszy są cache'owane, natywna geometria przeliczana po jej zmianie. Lokalne subskrypcje zegara i aktywnych ujęć pozostają. |
| Setlista, źródła, układ paneli | Setlista i lokalne edytory nazw nie odtwarzają struktury na tally. Testy obejmują uprawnienia, język, wybór utworu, sesję dokumentu i geometrię paneli. Ponowne otwarcie tego samego projektu anuluje stary szkic nazwy. |
| Operator, Cue view i Director | Operator używa leniwych i porównywanych wierszy; zachowano wszystkie kamery i przewijanie do ostatniego elementu. Cue table miała już cache rewizji i selektywne przeładowanie. Director nie wykazał podobnego kosztu poza timeline. |
| LTC i mierniki | Dekoder działa poza UI. Utrzymano istniejące ograniczenie publikacji i rozdzielone zegary; identyczny poziom miernika nie publikuje dodatkowej zmiany. Zasady Follow/holdover/relock niezmienione. |
| Reference audio/video | Odtwarzacze i ich diagnostyka są oddzielone od zegara. Nie znaleziono powodu do ponownej przebudowy stabilnego systemu audio przy zwykłym cięciu. Bez zmian semantyki. |
| Waveform i dopasowanie mediów | Dekodowanie i analiza pracują w tle z cache i anulowaniem. Zachowano poprawkę AVPlayerLayer z build 28; test obejmuje rzeczywiste Apply i wielokrotne zamykanie/otwieranie podglądu. |
| Capture / Recording | Przetwarzanie i zapis mają kolejki robocze i ograniczenie bufora; podgląd i miernik mają oddzielną obserwację. Przegląd kodu, bez nowego pomiaru obciążenia urządzenia. |
| HTTP / OSC / MIDI / Companion | HTTP i kodowanie stanu mają kolejki poza UI; kolejka encodera zachowuje najnowszy stan. Testy API, encodera i strony operatora bez zmiany protokołu. Nie wykonano nowego pomiaru opóźnienia produkcyjnego LAN. |
| HyperDeck | Klient i transport pozostają oddzielne od rysowania; istniejące testy protokołu/chase w Core przechodzą. Bez nowych funkcji i fizycznego połączenia. |
| Projekty i preferencje | Zapis/recovery pracują w tle i korzystają z generacji dokumentu. Testy AppStore oraz natywnych preferencji sprawdzają przywracanie danych i stan edycji. |

## Kontrole końcowe

| Zestaw | Wynik | Log |
|---|---:|---|
| Core | 382 / 0 błędów | `core-clt-final.log` |
| AppStore | 329 / 0 | `appstore.log` |
| Natywny workspace / preferencje / panele | 975 / 0 | `workspace-host.log` |
| Natywna edycja nazw kamer | 42 / 0 | `interface/source-name-editor-final.log` |
| Granice prezentacji setlisty i nazw | 23 / 0 | `interface/after-final-guard.log` |
| Natywny podgląd i Apply dopasowania | 256 / 0 | `audio-match-preview.log` |
| Conductor | 117 / 0 | `conductor/conductor-regression.log` |
| ATEM adapter / C++ bridge / callbacki | 15 / 16 / 17, wszystkie bez błędów | `conductor/` |
| Operator native, w tym ostatni wiersz i tłumaczenia | 17 / 0 | `modules/after.json` |
| Cache renderowania / natywny host timeline | 69 / 58, bez błędów | `timeline/render-cache.log`, `timeline/host.log` |
| Duży timeline: 20k/40k, uprawnienia i klucze odświeżania | 35 / 0 w każdym z 3 powtórzeń każdego wariantu | `timeline/` |
| Companion API / encoder / operator WWW | 65 / 12 / 25, bez błędów | `api.log`, `remote-state-encoder.log`, `operator-web.log` |

Wszystkie ścieżki logów odnoszą się do `docs/qa/2026-10-16-performance/`. Zestawy sprawdzają częściowo te same funkcje na różnych warstwach, dlatego nie prezentujemy ich sumy jako liczby niezależnych testów. Cztery nowe testy pokrycia są zawarte w 382 Core. Archiwum zachowuje też wcześniejsze, niekońcowe przebiegi, w których poprawiono brakujący klucz blokady i błędy przygotowania fixture.

Niezależny przegląd zmian nie znalazł regresji wymagających dalszej poprawki. Końcowa kompilacja używała `DEVELOPER_DIR=/Library/Developer/CommandLineTools`: w trakcie sesji aktywny Xcode zmienił się na nowo instalowaną wersję z niezaakceptowaną licencją. Nie zmieniano globalnego wyboru ani nie akceptowano licencji w imieniu użytkownika.

## Gotowy pakiet

`build/KosaEdit.app`: **0.9.7 (29), arm64, macOS 14+**. Kompilacja Release zakończona, lokalny podpis ad hoc przechodzi `codesign --verify --deep --strict`. Wszystkie sekcje kodu i danych odpowiadają zbudowanemu plikowi wykonywalnemu. Sprawdzono 1379 kluczy EN/PL w JSON i zasobach systemowych, zachowaną ikonę i sześć dotychczasowych PDF 0.9.7 (217 stron). Instrukcje pozostają niezmienione; aktualny dziennik build 29 jest osobnym plikiem PL/EN Markdown. Zamrożenie obejmuje 386 plików źródeł, testów, skryptów, integracji i bieżących dokumentów.

SHA-256 podpisanego executable: `e68e830caa95d5427b20dc38348f759a034f74eec4101f2a9199aae0bc080930`. [Weryfikacja pakietu](qa/2026-10-16-performance/package-content.json). Wersja została spakowana bez uruchamiania lub restartowania działającego programu użytkownika.

## Powtórzenie pomiarów i odbiór sprzętowy

Fixture i polecenia są opisane w audytach podmodułów; nowe testy nie wymagają uruchamiania aplikacji użytkowej. Podstawowe polecenia to `Scripts/test-interface-isolation-performance.sh`, `Scripts/test-operator-module-performance.sh`, `Scripts/test-conductor-publish-performance.sh`, `Scripts/test-atem-snapshot-performance.sh` oraz `Scripts/test-atem-bridge-poll.sh`. Wyniki „przed” używają zapisanych źródeł i tego samego przygotowania danych.

Kolejna próba na zestawie realizacyjnym powinna porównać zwykłe odtwarzanie i Follow LTC, gęste CUT/AUTO na Program, równoczesne Preview/AUX, nagrywanie przełączeń, ręczne przejęcie i reconnect. Należy obserwować ciągłość wskaźnika oraz potwierdzony stan wyjść. Czas odpowiedzi sprzętu, GPU/WindowServer, underruny audio i praca Wi-Fi wielu operatorów nie zostały zmierzone tymi fixture.

## English summary

Build 29 reduces repeated timeline/shell construction on tally changes, separates frequent ATEM routing reads from metadata, indexes active-song publication and virtualizes operator lists. Native UI and command-path measurements use private inert fixtures; they are not physical switcher latency or display FPS. Earlier successful real-mixer tests were reported by the user. The production build preserves transport, recording permissions and LTC policy, and needs a new rehearsal on the actual rig. Detailed logs, source provenance and package verification are retained under `docs/qa/2026-10-16-performance/`.
