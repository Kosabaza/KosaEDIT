# KosaEdit 0.8.2 (15) — listy nazw ujęć / test report

14 października 2026. **867 kontroli programowych zaliczonych, 0 błędów w końcowych przebiegach.** Zakres obejmuje pełny Core oraz zmienione moduły stanu, edycji i interfejsu. Wyniki nie oznaczają próby realizacji na sprzęcie. Trzy interakcje pominięte w niewidocznych oknach nie zwiększają sumy. [Podsumowanie JSON](qa/2026-10-14-v0.8.2/test-summary.json).

## Zachowanie i pokrycie

- **Wiele list na projekt:** tworzenie, zmiana nazw, usuwanie, kolejność list i wpisów. Jedna kamera może korzystać z kilku list, lista z wielu kamer, a zakres globalny obejmuje także przyszłe kamery. Lista bez przypisań pozostaje zapisana i ukryta w menu. Walidacja sprawdza limity, identyfikatory i przypisania; zapis usuwa puste i powtórzone nazwy oraz normalizuje odstępy, zachowując kolejność i wielkość liter.
- **Szybki wybór i ręczne nazwy:** Add/Edit shot oraz Inspector mają wspólne pole z menu dopasowanym do kamery. Cue list oferuje grupowane Assign title i natywny, edytowalny NSComboBox w Edit title…; sprawdzono wybór, Unicode, Save/Cancel, domyślny Enter/Escape oraz nieaktualny projekt, kamerę, tytuł i usunięte ujęcie. Nazwa jest kopiowana; zmiana lub usunięcie listy zachowuje istniejące tytuły.
- **Zapis projektu:** pełny katalog pozostaje w `.kosaedit`, recovery, Undo/Redo i podczas importu CSV. Dwa projekty mają niezależne listy. Starszy plik bez nowego pola, także z wartością null, otwiera pusty katalog bez utraty wcześniejszych pól. Błędny katalog nie zastępuje istniejącego pliku. Usunięcie kamery czyści jej przypisania bez przekazania ich kamerze zastępczej ani zmiany listy na globalną.
- **Płynność i praca live:** zapis list, wybór/ręczna zmiana tytułu oraz ich Undo/Redo zachowują oryginalny AVPlayer i nie wywołują conductor.update ani ponownego ładowania mediów. Blokada ARM nadal obowiązuje dla katalogów i tytułów; dotychczasowy wyjątek historii nazw kamer pozostaje. Zmiana routingu i jej Undo/Redo nadal odświeżają sterowanie. Sprawdzono brak seeków i zmiany wyjść przy operacjach na nazwach. Komunikat wyboru kamery dla Companion pobiera aktualny tytuł z projektu przed kodowaniem w tle; test sprawdza także odrzucenie tytułu ze starego harmonogramu, spójność snapshotu wobec kolejnej edycji i zachowanie nonce oraz routingu.
- **Widoki:** natywne rendery PL/EN managera 720 × 680, wiele list i 40 kamer, przewijanie do końca, stan ARM i zmiana zapisanych list podczas otwartego szkicu. Pole tytułu i Inspector sprawdzono przy szerokości 304 px. Klawiatura pozostawia edytowalnym kontrolkom ich klawisze; J/K/L, strzałki i zoom timeline zachowują dotychczasowe zasady.

## Końcowe przebiegi

| Zestaw | Zaliczono | Dowód |
| --- | ---: | --- |
| Pełny Core, 34 suites | 275 | [Core](qa/2026-10-14-v0.8.2/core-final.log) |
| Stan aplikacji, historia, projekty i media | 148 | [AppStore](qa/2026-10-14-v0.8.2/appstore-final.log) |
| Klawiatura timeline | 144 | [Keyboard](qa/2026-10-14-v0.8.2/timeline-keyboard-final.log) |
| Interfejs i natywne rendery | 267 | [UI](qa/2026-10-14-v0.8.2/shot-name-lists-ui-final.log) |
| Natywne menu i edytor tytułu Cue | 33 | [Cue](qa/2026-10-14-v0.8.2/shot-title-cue-metadata-final.log) |
| **Razem / total** | **867** | |

37 kontroli ukierunkowanych na katalog, usuwanie kamer i konfigurację jest już częścią pełnego Core i nie jest dodawane drugi raz. Logi diagnostyczne wcześniejszych przebiegów nie są końcowymi wynikami.

**SKIP:** SwiftUI nie udostępnia natywnego NSMenu w dwóch niewidocznych renderach pola tytułu (CAM 1 i CAM 2); filtrowanie sprawdzają Core i rzeczywiste menu Cue. Opcjonalne kliknięcie checkboxa automatycznej długości również nie aktualizuje bindingu w takim oknie; model/draft/store pozostają sprawdzone. Te trzy interakcje nie zwiększają 267 wyników UI. Testy używały adapterów inert, prywatnych preferencji i okien niepokazywanych na ekranie.

Wydanie zachowuje wszystkie zmiany 0.8.1: zoom +/=/− i Fit całego utworu/setlisty, przegląd Canvas przy małej skali, długość domyślnego ujęcia do 24 h oraz ograniczenie cyklicznych seeków referencyjnego audio. Bieżący Core/AppStore/UI obejmuje ich regresje. Niezmienione testy natywnego hosta, dekodowania rzeczywistego FX6 i enumeracji wyjść mają [osobny baseline 0.8.1](TEST_REPORT_0.8.1.md) i nie zwiększają 867. Odsłuch fizyczny nie był wykonywany; poprzedni odczyt FX6 był tylko odczytem trzech sekund każdego kanału. Companion 0.2.0 / API 0.5 pozostaje niezmieniony i zachowuje [baseline 0.8.0](TEST_REPORT_0.8.0.md).

## Paczka i dokumentacja

`build/KosaEdit.app`: **0.8.2 (15)**, arm64, minimum macOS 14.0. [Kompilacja release](qa/2026-10-14-v0.8.2/release-compile-final.log) przeszła w 36,62 s bez ostrzeżeń; [pakowanie](qa/2026-10-14-v0.8.2/release-build.log) użyło gotowego builda (0,16 s). Podpis ad hoc przeszedł [deep/strict verification](qa/2026-10-14-v0.8.2/signature.log). SHA-256 binarki: `9739396b71ecefb3ca1caaa40800d915d5480762efc8b014ba74edd1cfdb3dc1`.

Zweryfikowano 914 kluczy w każdej wersji językowej PL/EN, zgodność JSON/Localizable.strings i kopii w paczce, niezmieniony moduł Companion oraz podpisy i architekturę narzędzi mediów. Źródła nie zmieniły się po zamrożeniu. [Manifest paczki](qa/2026-10-14-v0.8.2/final-package.json), [lokalizacja](qa/2026-10-14-v0.8.2/localization.json), [źródła](qa/2026-10-14-v0.8.2/source-freeze.json).

Cztery PDF-y mają **84 strony**: manuale po 30 i Companion po 12. Wszystkie wyrenderowano i przejrzano na kontaktówkach; 16 stron sprawdzono dodatkowo w pełnym rozmiarze. Zero przekroczeń marginesów i usterek układu. Po końcowej korekcie 82 rendery pozostały identyczne; obie zmienione strony katalogów przejrzano ponownie. Kopie w aplikacji zgadzają się z plikami wyjściowymi. [Przegląd PDF](qa/2026-10-14-v0.8.2/pdf-review.md), [QA](qa/2026-10-14-v0.8.2/pdf-qa-summary.json), [hashe](qa/2026-10-14-v0.8.2/pdf-final-files.json).

Fizyczny odsłuch, ATEM, generator LTC, capture i produkcyjny Companion/StreamDeck wymagają osobnej próby operatora. Obecna paczka nie była uruchamiana z tym sprzętem.

## English

**867 software checks passed with zero failures in the final runs.** The table covers complete Core and the affected store, keyboard, native UI and Cue editor harnesses. The 37 focused catalog/source/configuration checks are already included in Core; intermediate runs and unchanged hardware/Companion baselines are excluded.

Projects retain several camera-assigned or global shot-name lists through save/load, recovery, Undo/Redo and CSV import. Old projects without the field retain their existing data and open with an empty catalog. Removing a camera clears only its assignments. Choices copy text rather than linking existing titles to lists. Add/Edit, Inspector and the native Cue editor preserve manual naming alongside camera-filtered quick choices. Stale project/shot/camera/title actions are rejected.

Catalog and title commits/history retain the same AVPlayer and do not refresh the conductor or reload reference media. Their armed edit lock remains; camera-label history keeps its existing exception. Routing edits/history still refresh show control. Companion camera-choice feedback captures the current project title before background encoding, retaining the request nonce and routing. Tests cover an old schedule label and a subsequent edit after capture. The 720 × 680 PL/EN manager and 304 px fields/Inspector were rendered with scrolling, long content, 40 cameras, locked and stale states.

Three unordered-window interactions are skipped and excluded: SwiftUI's native menu is unavailable for two rendered title fields, and the optional automatic-duration checkbox cannot update its binding. Core and actual native Cue menus cover camera filtering; draft/store coverage remains. Physical window clicking and hardware acceptance are separate from these software checks.

The arm64 **0.8.2 (15)** package targets macOS 14.0 and passed deep/strict ad-hoc signature verification. Release compilation took 36.62 s without warnings; packaging reused it with a 0.16 s cached check. All **914 language keys**, bundled documents, unchanged Companion 0.2.0 / API 0.5, media tools and frozen source hashes were verified. All **84 PDF pages** were rendered/reviewed, with 16 detailed page checks and zero layout defects. Physical listening and live ATEM/LTC/capture/StreamDeck operation were not tested.
