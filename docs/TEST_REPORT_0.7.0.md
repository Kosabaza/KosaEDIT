# KosaEdit 0.7.0 (9) - raport testów / test report

2026-10-13. Apple Silicon / macOS 14+. Wyniki i pakiet dotyczą końcowego kodu, z poprawką wyboru przyszłych ujęć i edycji nazw utworów.

## Wynik

**1020 kontroli oprogramowania zaliczonych, 0 błędów**: 960 kontroli modułów i interfejsu, 43 HTTP API, 16 modułu Companion i 1 IPC jego pakietu. Nie sumowano ponownych przebiegów tych samych przypadków.

Pełny `Scripts/test.sh` zakończył się kodem 0. Po końcowych poprawkach powtórzono testy AppStore, natywnego UI, hosta paneli, render cache, klawiatury, układu paneli, wyboru kamer i HTTP. Końcowe wyniki zastępują wcześniejsze liczby tych grup. [Podsumowanie JSON](qa/2026-10-13-v0.7.0/test-summary.json) zapisuje metodę i liczby; logi są w tym samym katalogu.

| Grupa | Zaliczone |
|---|---:|
| Swift Testing | 166 |
| Conductor | 64 |
| AppStore | 82 |
| Playback | 14 |
| Remote parser | 19 |
| Media metadata | 10 |
| Capture recording | 7 |
| Timeline cache | 42 |
| Native timeline | 22 |
| Waveform | 8 |
| Capture preview | 9 |
| Workspace model | 95 |
| Panel layout | 145 |
| Workspace native host | 153 |
| Timeline keyboard | 41 |
| Camera prompt | 31 |
| User interface | 52 |

## Sprawdzone zachowania

- Zmiana początku utworu przesuwa domyślnie ujęcia, markery i umiejscowienie wideo, zachowując odstępy i zakres źródła. Tryb zmiany samych granic jest dostępny. Duplikaty mają nowe ID; Arrange jest jedną operacją Undo. Niepoprawny zakres czasu odrzuca całą zmianę.
- Zapisane projekty wracają zatrzymane, rozbrojone i przy 1x. Testy obejmują usunięty utwór, brakujący plik, zmianę nazwy pliku i bookmark, wyłączenie przywracania pozycji, jawne Open/New oraz oddzielenie recovery.
- Cue list podświetla całe aktywne wiersze Program, Preview i AUX. Wybór przyszłego cue nie zmienia utworu zegara, przeżywa aktualizacje TC i kieruje Inspector/duplikowanie do właściwego utworu. Go to cue respektuje LTC/REC. Kolumny, rozmiary i kolejność są trwałe.
- Nazwę utworu w Settings można wyczyścić i wpisać ze spacjami jako szkic. Zatwierdzenie po utracie fokusu zapisuje pełną nazwę w jednym Undo. Test używa rzeczywistego macOS field editor.
- Wszystkie siedem szybkości 0,25-2x zachowuje fazę zegara i interpolację timeline. Testy obejmują granice dnia, nudge/release, stary token i projekt oraz reset przy LTC/REC. Rzeczywisty AVPlayer zmienia 0,5x na 2x natychmiast, także wewnątrz ograniczenia synchronizacji do 100 ms.
- Mały i duży podgląd współdzielą dokładnie jeden AVPlayer. Fit/Fill nie wymienia odtwarzacza; oddzielny podgląd daje większość miejsca wideo oraz duże TC.
- Natywne panele można odłączać, zwijać, skalować i zadokować. Geometria respektuje drugi ekran i przywraca okna po jego odłączeniu. Minimalizacja i Focus timeline chowają panele; zamknięcie zapisuje ich ukrycie. Preferencje i układy mają osobne wersjonowane importy i eksporty.
- Widoki Preferences i Setlist mieszczą się odpowiednio w 620x520 oraz 780x520 w obu językach. Przewijanie udostępnia końcowe akcje. Zachowano 11 [zrzutów natywnego UI](qa/2026-10-13-v0.7.0/screenshots/).

## Wydajność i granice pomiarów

Natywna tabela 40 tys. cue wykonała 1000 aktualizacji zegara w 0,012 s, bez pełnego odświeżania wierszy. Jest to pomiar koordynatora tabeli, nie deklaracja FPS całej aplikacji. Siatka BPM ma limit gęstości pikseli i najwyżej 2048 linii na widok; tempo poniżej jednej klatki nie powoduje nieograniczonego rysowania ani przepełnienia snap.

W syntetycznej próbie silnik 25 tys. ujęć kontynuował zegar 5 ms przy zajętym wątku Main. P95 spóźnienia wyniosło 0,840 ms, maksimum 7,895 ms. Każdy z pięciu formatów LTC odczytał 300 kolejnych słów przy 96 kHz / 512 próbek. Pomiary zapisano w [clock-performance.log](qa/2026-10-13-v0.7.0/clock-performance.log); dotyczą tego przebiegu na tym Macu.

Testy natywne używają nigdy niewyświetlanych okien, własnych preferencji i obojętnych adapterów. HTTP korzysta z odrębnego serwera testowego; konfiguracja Companion użytkownika pozostaje bez zmian. Nie wykonywano fizycznych przełączeń ATEM ani prób sprzętowego generatora LTC/karty audio lub Stream Decka. Scenariusze A36-A48 w [ACCEPTANCE.md](ACCEPTANCE.md) są planem odbioru tych nowych funkcji.

## Pakiet i dokumentacja

Release **0.7.0 (9), arm64, macOS 14.0** skompilował się poprawnie. Weryfikacja podpisu ad hoc `codesign --verify --deep --strict` przeszła. [final-package.json](qa/2026-10-13-v0.7.0/final-package.json) zawiera rozmiary, hashe i zgodność zasobów.

SHA256 programu: `24104db27d12cdbbab5ad653054b791d00779e22b695772b4549949371763df8`. Kopie czterech PDF-ów oraz modułu Companion w aplikacji są identyczne z plikami wyjściowymi. Oba języki mają 759 zgodnych kluczy; pliki JSON i Localizable.strings pakietu odpowiadają źródłom.

Podręczniki PL/EN mają po 20 stron, instrukcje Companion po 8. Wszystkie 56 stron wyrenderowano w 120 dpi, sprawdzono wizualnie i skontrolowano granice tekstu: 0 przekroczeń. [Wyniki PDF](qa/2026-10-13-v0.7.0/pdf-qa-summary.json) i [opis funkcji PL/EN](CHANGES_0.7.0.md) uzupełniają raport.

## English

The final release passes **1020 software checks with zero failures**. The complete main suite passed, followed by affected-suite reruns after the final cue-selection and song-name fixes. Repeated checks are not double-counted. JSON records the final per-suite totals and methodology.

Covered behaviors include atomic setlist retiming and Undo, safe last-project restoration, persistent preferences/layouts, active Program/Preview/AUX cue rows, independent future-cue editing, native song-name drafts, all manual clock speeds and nudge cleanup, immediate reference-player speed changes, shared large video preview and multi-display floating panels. Never-visible native windows use private preferences and inert hardware.

The 40k-row table processed 1000 clock updates in 0.012 seconds with no full reload; this is coordinator performance, not whole-app FPS. The synthetic 25k-shot clock remained active while Main was busy, with 0.840 ms P95 lateness. All five LTC formats decoded 300 successive words. Physical ATEM/audio-interface/LTC-generator/Stream Deck acceptance remains unperformed.

The arm64/macOS 14 release builds and passes deep strict signature validation. Bundled PDFs/module match outputs byte for byte; 759 translation keys match in both languages. All 56 PDF pages were rendered and visually inspected, with zero text-bounds violations. Running user applications were not restarted.
