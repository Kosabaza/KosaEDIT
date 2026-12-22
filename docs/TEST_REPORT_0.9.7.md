# KosaEdit 0.9.7 (26) — raport weryfikacji

Data: 15 października 2026. Weryfikacja źródeł, prywatnych natywnych widoków, plików testowych oraz rzeczywistej pary MOV/WAV wskazanej przez użytkownika. Działającej aplikacji użytkownika nie aktywowano ani nie restartowano; oryginalne media i schowek pozostały bez zmian. Nie otwierano fizycznego miksera, HyperDecka, karty dźwiękowej ani capture.

## Zmiany objęte weryfikacją

- HyperDeck: protokół TCP, potwierdzony REC, status, transport, klipy, TC i jawnie włączane Follow timeline; konfiguracja dostępna przed połączeniem, bez automatycznego Connect/REC/Follow przy otwieraniu projektu.
- Timeline: stale dostępny Follow, alternatywna kamera w małym edytorze, lokalne podświetlenie aktywnego ujęcia, ograniczenie przebudów podczas resize i projektowa wysokość rzędów 36–120 pkt.
- Operator: pasek czasu do ujęcia w widoku natywnym i WWW; kamera lub wszystkie kamery, widoczność i okno przygotowania 1–120 s zapisane w projekcie.
- Dopasowanie dźwięku: analiza w tle, anulowanie, cache, wyniki niepewne, wyciszony podgląd i atomowe Apply/Undo z kontrolą dokumentu oraz tożsamości mediów.
- Preferencje: 18 sekcji z wyszukiwaniem EN/PL, ustawienia timeline, paneli, urządzeń, widoków, HyperDecka i dopasowania audio; niezależny zoom reżysera oraz dostęp do uprawnień wyjść miksera.

## Macierz programowa

**3216 kontroli, 0 błędów.** Liczby dotyczą końcowych kanonicznych przebiegów. Ponownych uruchomień tych samych scenariuszy i diagnostycznego benchmarku bazowego nie dodano drugi raz. [Macierz z hashami logów](qa/2026-10-15-v0.9.7/regression-summary.json).

| Obszar | Kontrole | Log |
| --- | ---: | --- |
| Core, w tym protokół HyperDeck i LTC | 378 | [Core](qa/2026-10-15-v0.9.7/core.log) |
| AppStore i transakcje projektu | 326 | [AppStore](qa/2026-10-15-v0.9.7/appstore.log) |
| Natywny workspace i preferencje PL/EN | 967 | [Workspace](qa/2026-10-15-v0.9.7/workspace-host.log) |
| Dolne/boczne panele, równe kafelki, Capture | 1016 | [Panele](qa/2026-10-15-v0.9.7/status-panels.log) |
| Nagrywanie rzeczywistych testowych MOV | 25 | [Capture](qa/2026-10-15-v0.9.7/capture-recording.log) |
| Konfiguracja projektu | 31 | [Konfiguracja](qa/2026-10-15-v0.9.7/project-configuration.log) |
| Conductor — zegar i wykonanie | 111 | [Conductor](qa/2026-10-15-v0.9.7/conductor.log) |
| Kodowanie stanu sieciowego | 12 | [Encoder](qa/2026-10-15-v0.9.7/remote-state-encoder.log) |
| Widok operatora WWW | 25 | [Operator](qa/2026-10-15-v0.9.7/operator-network.log) |
| Konfiguracja monitorów | 22 | [Monitory](qa/2026-10-15-v0.9.7/monitor-configuration.log) |
| Natywny interfejs HyperDeck | 36 | [HyperDeck](qa/2026-10-15-v0.9.7/hyperdeck/native-interface.log) |
| Analiza dopasowania audio/wideo | 17 | [Matcher](qa/2026-10-15-v0.9.7/audio-match/regression-final.log) |
| Natywny benchmark cięć i HTTP | 31 | [Benchmark](qa/2026-10-15-v0.9.7/timeline/native-final.log) |
| Natywny host timeline | 58 | [Host](qa/2026-10-15-v0.9.7/timeline/host.log) |
| Cache rysowania timeline | 65 | [Cache](qa/2026-10-15-v0.9.7/timeline/render-cache.log) |
| Plan edycji timeline | 31 | [Edycja](qa/2026-10-15-v0.9.7/timeline/edit-plan.log) |
| Rzeczywiste lokalne API Companion | 65 | [API](qa/2026-10-15-v0.9.7/api.log) |

Dodatkowy końcowy przebieg preferencji **63/0** sprawdza ostatnie poprawki wyglądu i zapisuje ich aktualne obrazy; jego scenariusze są już wliczone w workspace. Natywne okna testowe nie są pokazywane. Próby TCP/HTTP korzystają z osobnych testowych serwerów i portów, bez usług działającej aplikacji. Core uruchomiono z właściwymi flagami Swift Testing. [Przegląd obrazu UI](qa/2026-10-15-v0.9.7/native-ui-review.json).

## Płynność i HTTP

W teście **20 000 ujęć i 80 zmian aktywnego ujęcia/stanu miksera** liczba podmian całej natywnej zawartości viewportu spadła z **80 do 0**. Podświetlenia aktualizują się lokalnie; pełna zawartość nie zależy już od zestawu aktywnych UUID. Wysokość rzędów oraz zmiana języka nadal odświeżają właściwy widok. **500** kolejnych unieważnień podczas live resize zostaje połączonych w oczekującą aktualizację i końcowe wyrównanie; głowica może poruszać się w tym czasie.

Końcowy benchmark obsłużył **1347 poprawnych GET-ów**, p95 odpowiedzi **1,862 ms**, maksimum **6,932 ms**. Wiek publikowanego stanu: p95 **199,4 ms**, maksimum **259,5 ms**, przy publikacji **5 Hz**. Bazowy serwer także nie wykazał błędów ani zablokowanego gniazda; poprawka ogranicza koszt pracy UI. Nie przypisujemy jej niezmierzonego przyrostu FPS ani usunięcia nieodtworzonej blokady sieci. Czasy całych resize zależały od WindowServer i nie wykazały wiarygodnego przyspieszenia procentowego. [Dane i warunki pomiaru](qa/2026-10-15-v0.9.7/timeline/timeline-performance-audit.json).

## Dopasowanie rzeczywistego koncertu

Bez modyfikowania plików i bez odsłuchu przeanalizowano testowy plik WAV z utworem i referencyjny plik MOV z koncertem. Wideo trwa **8404,4 s**, audio utworu **247,5 s**. Okno WAV 0–90 s wskazało **240,992 s** w wideo; okno 60–150 s wskazało **300,992 s**, czyli po uwzględnieniu początku okna ponownie **240,992 s**.

W obu przypadkach klasyfikacja to **Tentative**, podobieństwo około **50%**, pokrycie około **57%** dla pierwszego okna. To propozycja do sprawdzenia obrazu, nie prawdopodobieństwo poprawności ani gwarancja synchronizacji. Siatka analizy wynosi **32 ms**; pogłos, opóźnienie mikrofonu i dryft mogą wymagać ręcznej korekty.

Pierwsza pełna analiza trwała **76,41 s**, druga z produkcyjnym cache **0,298 s**. Fingerprint długiego materiału zajmuje **8 494 304 B**; szczytowy RSS procesu pomiarowego wyniósł **116,7 MB**. Nie jest to pomiar całej aplikacji podczas realizacji. Cache jest ograniczony do **48 MiB / 4 wpisów**. Limit materiału to **6 h**, a analizowanego okna **4–90 s**. [Pomiar](qa/2026-10-15-v0.9.7/audio-match/real-pair-final.json), [opis modułu](qa/2026-10-15-v0.9.7/audio-match/README.md).

## Dodatkowy audyt integracji

11 testów w AppStore sprawdza zapis pliku i konfiguracji HyperDeck, ponowne otwarcie tego samego UUID z nową sesją dokumentu, nowy/starszy projekt, nieudany odczyt, zamknięcie, unieważnianie analizy mediów, preferencje operatora oraz brak niejawnego Connect/REC/Follow. Audyt wykrył i potwierdził poprawki dziedziczenia starej konfiguracji HyperDeck i wykrywania podmiany docelowego pliku przez symlink. [Audyt integracji](qa/2026-10-15-v0.9.7/integration-audit.md), [audyt preferencji](qa/2026-10-15-v0.9.7/preferences-audit.md).

## Granice weryfikacji

HyperDeck Extreme, rzeczywisty ATEM/LTC i sieć realizacyjna wymagają prób fizycznych zgodnie z [ACCEPTANCE.md](ACCEPTANCE.md). Nie wykonywano odsłuchu SSL 2+/MacBook ani nowej próby fallback MXF Sony FX6. Wyników programowych nie traktujemy jako potwierdzenia dokładności toru do jednej klatki, płynności wszystkich kodeków czy zachowania wszystkich wersji firmware. Zestaw do tych prób pozostaje do uruchomienia przez użytkownika po zapisaniu bieżącej pracy.


## Końcowy pakiet i dokumentacja

`build/KosaEdit.app` ma wersję **0.9.7 (26)**, architekturę **arm64** i minimum **macOS 14.0**. Release build oraz pakowanie zakończyły się bez błędów i ostrzeżeń. Podpis przeszedł `codesign --verify --deep --strict`; wszystkie sekcje kodu/danych Mach-O odpowiadają końcowemu binarium release. SHA-256 podpisanego pliku wykonywalnego: `50e9640b73d37c7129d22ea50483ca3bdb62bfa6f8e259f55846a52bbe4049d4`.

Zasoby EN/PL mają po **1377** zgodnych kluczy JSON i Localizable.strings. Zachowano zaakceptowaną ikonę 3D. Pakiet zawiera dokładnie końcowe sześć PDF-ów: podręczniki PL/EN **71/70** stron, Companion po **18**, dzienniki zmian po **20**. Łącznie **217 stron**, **336 kontroli dokumentacji, 0 błędów**. Wszystkie strony wyrenderowano; przeprowadzono przegląd wizualny i niezależną kontrolę.

Zamrożono **364 pliki** źródeł, testów, narzędzi i integracji. Manifest dokumentacji obejmuje także finalne źródła, generatory, ilustracje, fonty i publikacje; oba manifesty pozostają zgodne po zbudowaniu pakietu. Działającej kopii aplikacji użytkownika nie uruchamiano ponownie. Przed przejściem do nowej wersji należy zapisać bieżący projekt.

[Kontrola pakietu](qa/2026-10-15-v0.9.7/package-content.json), [pakowanie](qa/2026-10-15-v0.9.7/package-build.log), [manifest źródeł](qa/2026-10-15-v0.9.7/source-freeze.json), [manifest dokumentacji](qa/2026-10-15-v0.9.7/documentation-source-freeze.json), [przegląd PDF](qa/2026-10-15-v0.9.7/documentation-review.md), [kontrole PDF](qa/2026-10-15-v0.9.7/documentation-summary.json).
