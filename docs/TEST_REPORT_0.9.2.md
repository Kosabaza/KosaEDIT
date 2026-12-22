# KosaEdit 0.9.2 (21) — testy i wydanie

14 października 2026 / 14 October 2026. Zakres: projektowa domyślna nazwa ujęcia każdej kamery i jej użycie przy zapisie przełączeń miksera.

## Wynik

**1019 kontroli programowych zaliczonych, zero błędów w końcowych przebiegach.** Wynik obejmuje sześć zestawów poniżej. Nowe testy Core są częścią 312, a testy metadanych i zapisu REC częścią 213 AppStore; nie doliczono ich ponownie. Natywne UI obejmuje 13 dotychczasowych kontroli nazw kamer i 30 nowego pola, w tym dwa renderowania PL/EN. Pominięto przebiegi diagnostyczne/focused, wcześniejsze wydania i kontrole dokumentów/pakietu.

| Zestaw | Zaliczono | Dowód |
| --- | ---: | --- |
| Core — 38 suite | 312 | [log](qa/2026-10-14-v0.9.2/core.log) |
| AppStore | 213 | [log](qa/2026-10-14-v0.9.2/appstore-final.log) |
| Conductor | 96 | [log](qa/2026-10-14-v0.9.2/conductor.log) |
| Workspace host / ustawienia | 343 | [log](qa/2026-10-14-v0.9.2/workspace-host.log) |
| Natywne nazwy kamer i domyślne nazwy REC | 43 | [log](qa/2026-10-14-v0.9.2/ui/source-name-editor.log) |
| Remote state encoder | 12 | [log](qa/2026-10-14-v0.9.2/remote-state-encoder.log) |

[Raport maszynowy](qa/2026-10-14-v0.9.2/regression-summary.json).

## Dane projektu i nagrywanie

`CameraSource.defaultShotTitle` jest zapisywane w `.kosaedit`. Starszy projekt bez tego pola dekoduje pustą wartość. Nowy nagrany bloczek używa poprawnej własnej nazwy, a przy pustym ustawieniu aktualnej nazwy kamery. Dla niepoprawnej starej nazwy kamery pozostaje bezpieczny awaryjny tytuł Rehearsal take. Schemat projektu 1 pozostaje bez zmian. W 0.9.1 każdy nowy blok REC miał stały tytuł Rehearsal take; nowy fallback do nazwy kamery jest zachowaniem 0.9.2.

Testy sprawdzają migrację, Unicode, atomowy zapis i ponowne wczytanie projektu, usunięcie zewnętrznych białych znaków, pustą nazwę oraz limit dokładnie 4096 bajtów UTF-8. Wielowierszowe/kontrolne znaki i dłuższa wartość są odrzucane. Zmiana domyślnej nazwy nie zmienia ID kamery, fizycznego input ID, koloru, operatora ani dotychczasowych ujęć.

Prawdziwy AppStore obsługuje callback nagrywania przy użyciu adapterów testowych. Kontrole obejmują mapowanie rzeczywistego input ID zamiast numeru kamery, Program/Preview/AUX, odcinek domykany przy zatrzymaniu REC i odrzucanie nieznanego wejścia lub callbacku innego projektu. Tytuł jest kopiowany w chwili tworzenia bloku. Zatwierdzenie nowej nazwy podczas REC może objąć jeszcze otwarty odcinek, gdy powstanie jego klocek; istniejące bloki zachowują swoje tytuły. Dotychczasowe przycinanie/dzielenie przy punch-in pozostaje poprawne.

## Edycja, historia i płynność

Zatwierdzenie domyślnej nazwy jest zmianą metadanych. Działa podczas ARM/REC w odblokowanym projekcie, tworzy jeden Undo i poprawny Redo oraz oznacza projekt do zapisu/odzyskiwania. Nie zmienia wyjść, ARM, LTC, fazy zegara ani wyboru ujęcia. Sprawdzono zachowanie tożsamości reference player, oczekującego seeku, liczby seeków i zmian prędkości przy zapisie oraz historii. Nie wywołuje aktualizacji Conductora lub przeładowania medium.

Blokada projektu, trwające otwieranie/zapisywanie, nieaktualny projekt, usunięta kamera i zmieniona w drugim oknie domyślna wartość uniemożliwiają zapis. Bezpieczny Undo nazw nie omija blokady wcześniejszej zmiany input ID podczas ARM. Import nazw kamer z Companion i zwykła zmiana nazwy kamery zachowują własny domyślny tytuł; pusty tytuł podąża za nową nazwą kamery. API 0.5 / Feedback 1 i moduł Companion 0.2.0 pozostają zgodne.

Pola mają lokalny szkic: pisanie lub wybór palety nie publikuje zmian do projektu/Conductora. Enter lub Save zatwierdza, Escape odrzuca szkic. Utrata fokusu nie zapisuje domyślnego tytułu. Natywne NSTextField/NSTextView potwierdzają JKL jako tekst, wklejanie z prywatnego schowka, walidację, odrzucenie starego szkicu i synchronizację wybranego tekstu palety z aktywnym field editor. Nie używano schowka użytkownika.

Pola są dostępne w Settings → Cameras, po przełączeniu Default shot names w kompaktowym panelu oraz w Output control → Recorded shot names. Sprawdzenia natywnego workspace obejmują wymiary i przewijanie ustawień kamer. Sekcja nazw pozostaje dostępna podczas ARM, gdy wiersze uprawnień wyjść są wyłączone.

Podczas kontroli poprawiono pozostający lokalny szkic po usunięciu kamery. Natywny NSControl respektuje stan disabled, kończy aktywną edycję i nie odtwarza jej tekstu po blokadzie. Poprawiono też tłumaczenie przycisku Save → Zapisz. Wszystkie końcowe przebiegi przechodzą bez błędów.

## Dokumentacja i pakiet

Sześć PDF PL/EN ma **148 stron**: podręczniki po 50, Companion po 16, dzienniki zmian po 8. Wszystkie strony zostały wyrenderowane i sprawdzone; 108/108 kontroli dokumentów zaliczono. Nowe sekcje zawierają rzeczywisty obraz pola w obu językach. Podczas niezależnego przeglądu poprawiono historyczny opis stałego tytułu Rehearsal take w 0.9.1 i usunięto samotny wiersz po zmianie paginacji. [Finalne QA i hashe](qa/2026-10-14-v0.9.2/documentation-qa.json), [przegląd wizualny](qa/2026-10-14-v0.9.2/documentation-visual-review.md).

Pakiet **0.9.2 (21)** przeszedł podpis `codesign --verify --deep --strict`; architektura arm64, minimum macOS 14.0. SHA-256 podpisanej binarki: `e1a2639b788e98ffe81188671d38ca80879cb15fa4b423b0babb0f4a18923969`. Sekcje kodu/danych odpowiadają kompilacji release. Po 1074 klucze PL/EN są zgodne w JSON, strings i pakiecie. Sześć pakietowych PDF odpowiada finalnym plikom output; zaakceptowana ikona i ICNS zachowują hashe. 268 zamrożonych plików wejściowych pozostało bez zmian przy pakowaniu. [Kontrola pakietu](qa/2026-10-14-v0.9.2/package-content.json), [build](qa/2026-10-14-v0.9.2/package-build-final.log).

Testy korzystały z prywatnych preferencji, niewidocznych okien i adapterów bez połączenia ze sprzętem. Aplikacji i niezapisanego projektu użytkownika nie zmieniono ani nie restartowano. Nie wykonano fizycznego testu ATEM/LTC/capture, sesji Companion ani odsłuchu audio. Zapisz obecną pracę przed ponownym uruchomieniem nowego `build/KosaEdit.app`.

## English

**1019 software checks passed, zero final failures.** Core312/38 suites, AppStore213, Conductor96, workspace343, native source/default-title UI43 and remote encoder12. Focused repeats, previous release totals and PDF/package checks are excluded.

Each camera persists an optional default shot title. New REC blocks use that title or its current camera name, including Program/Preview/AUX and the final interval closed at Stop REC. Existing tiles and physical input mapping remain unchanged. Legacy projects decode the missing field as empty; the camera-name fallback is new in 0.9.2, replacing the fixed Rehearsal take used by 0.9.1.

Unlocked metadata editing works during ARM/REC with one Undo/Redo, stable outputs/clock/LTC/reference playback and stale-context guards. Native fields verify draft-only typing, Enter/Escape, focus-loss behavior, Unicode/limits, private paste and focused palette synchronization. Companion camera-name imports retain custom defaults.

Six bilingual PDFs provide 148 rendered/inspected pages and 108 passing document checks. The arm64/macOS14+ release passes strict signing, code-section/resource integrity checks and source freeze. No user project was modified or restarted; physical mixer and audible playback acceptance were outside this software-only run.
