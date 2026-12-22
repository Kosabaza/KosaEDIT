# KosaEdit 0.9.10 (32) - automatyczne źródła podczas zapisu przełączeń

18 października 2026. Wersja poprzednia: 0.9.9 (31).

## Działanie

Zapis przełączeń Program/Preview/AUX automatycznie tworzy brakujące przypisanie kamery dla wejścia zgłoszonego przez mikser, np. SuperSource, Media Player, Color, Black i wyjścia M/E. Rozpoznanie korzysta z deskryptora SDK i fizycznego input ID; nie ma tabeli identyfikatorów ograniczonej do jednego modelu. Kamera powstaje dopiero z pierwszym ukończonym ujęciem, które przecina zakres utworu, po przełączeniu na inne źródło lub zamknięciu REC. Rejestrowany jest wybór złożonego wyjścia SuperSource, a nie zmiany jego poszczególnych pól i animacji.

Istniejące mapowanie ma pierwszeństwo, wraz z własną nazwą kamery i domyślnym tytułem REC. Kolejne ujęcia i wyjścia wykorzystują to samo przypisanie. Nowa kamera otrzymuje pierwszy wolny dodatni numer, fizyczny input ID i poprawną nazwę długą/krótką z SDK, ewentualnie Input <id>. Nazwa jest ograniczona do 256 znaków i 4096 bajtów UTF-8. Dopełnienie istniejących 40 kamer dodatkowym źródłem REC nie odrzuca ujęcia; ręczny przycisk dodawania kamer zachowuje swój dotychczasowy limit. Walidacja projektu powyżej 40 źródeł nadal może pokazywać ostrzeżenie.

Kamera i wszystkie fragmenty jej pierwszego ujęcia w utworach są jedną mutacją i jednym Undo. Trafiają do zwykłego zapisu i odzyskiwania schema 1. Nie importujemy całej listy nieużywanych wejść. Nieznany input bez deskryptora, błędny przedział, brak pasującego utworu, nieaktualny projekt/sesja lub blokada edycji nie tworzą osieroconej kamery.

## Źródło metadanych i zegar

Conductor zachowuje deskryptor wejścia z początku każdego przedziału, osobno dla trasy. Przekazuje go przez nowy callback z identyfikatorem sesji dokumentu. Dzięki temu opóźniony, scalony albo wyczyszczony snapshot interfejsu nie gubi nazwy ostatniego źródła po STOP i rozłączeniu. Starsze callbacki pozostają kompatybilne i nie dostają zdublowanych zdarzeń. Wyszukiwanie deskryptora odbywa się przy rozpoczęciu przedziału, nie na każdym ticku zegara 5 ms.

AppStore dodaje kamerę i gotowy blok atomowo, zamiast najpierw dodawać nieużywane mapowanie. Aktualizacja nie wysyła polecenia cięcia, seek, Play ani połączenia; utrzymuje normalną aktualizację harmonogramu REC. Test dozwolonej edycji przy ARM/REC/LTC sprawdza niezmieniony ułamkowy playhead, stan zegara, media i liczniki poleceń fizycznych wyjść.

## Wyniki testów

Logi: `docs/qa/2026-10-18-recorded-sources/`.

| Zestaw | Wynik | Log |
|---|---:|---|
| Core, pełny pakiet | 416 testów / 53 zestawy / 0 błędów | core.log |
| AppStore, pełny model aplikacji | 389 / 0 | appstore.log |
| Produkcyjny Conductor z inertnymi adaptorami | 127 / 0 | conductor.log |

Nowe 6 funkcji Core (w tym parametryzacja rodzajów SDK) sprawdza wszystkie typy źródeł bez specjalnego filtrowania, input 0 i UInt64.max, zachowanie własnego mapowania, luki numeracji i ID 41, normalizację/fallback nazw i ponowne użycie tego samego wejścia. 29 scenariuszy AppStore obejmuje trasy, duplikaty, stare snapshoty, deskryptor z eventu, błędy i blokady, jedno Undo, wiele utworów, zapis/ponowne otwarcie i kolejkę callbacków kończących REC. 10 scenariuszy Conductor sprawdza seed, zmianę źródła, zmianę/usunięcie metadanych, STOP/rozłączenie, epoch dokumentu i kompatybilność callbacków.

Niezależny przegląd nie znalazł dodatkowych błędów wymagających poprawy. Nie wykonywano nowego pomiaru FPS ani próby opóźnienia fizycznego ATEM. Testy używały prywatnych projektów i atrap urządzeń; użytkowa aplikacja, jej okna, schowek, mikser, wejścia audio i capture pozostały poza testami. Dotychczasowe optymalizacje timeline, LTC i pobierania stanu ATEM pozostają zachowane.

## Companion i zgodność

Moduł pozostaje 0.3.0 / API 0.6 / Feedback 1. Nowa kamera pojawia się w istniejących polach sources, nazwach, tally i zmiennych; moduł dynamicznie odświeża swoje definicje na podstawie źródeł. Automatyczne presety kamer obejmują pierwsze 40 pozycji; dla dalszego dodatniego ID ustaw ręcznie akcję Route camera. Nie zmieniano formatu projektu, protokołu zdalnego ani archiwum Companion. Nie ma nowego przełącznika: funkcja działa podczas normalnego zapisu wybranych tras REC.

## English summary

Build 32 automatically maps recorded SDK inputs such as SuperSource, Media Player, Color/Black and internal outputs to project cameras. The first completed take and its source share one Undo; subsequent routes/takes reuse the physical input mapping and respect custom camera/default REC titles. Metadata travels with the interval from its start, surviving coalesced UI state, STOP and disconnect. Invalid/stale/locked or out-of-song recordings create no orphan source. The full software gates pass on inert adapters; there is no new hardware timing or FPS claim. Companion remains module 0.3.0 / API 0.6 and the project remains schema 1.


## Dokumentacja

Zaktualizowano sześć PDF PL/EN: podręczniki 76/75 stron, Companion 20/20 i dzienniki zmian 27/27 - łącznie 245 stron. Wszystkie strony wyrenderowano do PNG; 440 kontroli przeszło bez błędu. Nowa sekcja REC i schemat pokazują SDK, zamknięcie ujęcia, przypisanie kamery oraz wspólne Undo. Opisano CAM 41, limit ręcznego Add camera, osobne trasy, zapis i końcowe callbacki oraz różnicę między wyborem SuperSource a parametrami jego kompozycji. Companion pozostaje w tej samej wersji; instrukcje wyjaśniają użycie nowych etykiet przez dotychczasowe funkcje.


## Pakiet

`build/KosaEdit.app`: **0.9.10 (32), arm64, macOS 14+**, Release i lokalny podpis ad hoc. Pakiet zawiera 1429 zgodnych kluczy EN/PL, sześć aktualnych PDF i zachowuje ikonę 3D. Moduł Companion 0.3.0 pozostaje bajtowo niezmieniony (SHA-256 `ada0b26b7f1de809b31e60812722a6976fd63275f79cf62e0cd163908c4531ca`). SHA-256 podpisanego executable: `400d7566a5e77e5dcc9150b7fcd365f1059a4d9a79e717d8acc0e038270bd542`. [Weryfikacja pakietu](qa/2026-10-18-recorded-sources/package-content.json) porównuje wszystkie sekcje kodu/danych z buildem, podpis, zasoby i hashe zamrożonych źródeł oraz PDF. Aplikacji użytkownika nie restartowano; po zapisaniu pracy uruchom nowy pakiet ręcznie i sprawdź normalny REC na swoim mikserze.
