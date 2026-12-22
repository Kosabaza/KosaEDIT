# KosaEdit 0.8.1 (14)

14 października 2026 / 14 October 2026

## Polski

**Zoom i cały timeline:** po kliknięciu Camera lanes lub Edit track klawisze + albo = przybliżają, a - oddala. Działają również klawiatura numeryczna i układ polski; pola tekstowe i dialogi zachowują swoją klawiaturę. Zmiana skali pozostaje dostępna podczas ARM, Follow LTC i REC oraz zachowuje pozycję, tempo zegara i wyjścia.

**Fit timeline / Dopasuj timeline** obejmuje cały Selected song albo Whole setlist w dostępnej szerokości ścieżek. Suwak logarytmiczny pozwala objąć szczegóły ujęcia i bardzo długą setlistę, także pełną dobę. Linijka zachowuje czytelne odstępy. Główne okno i Director mają własny zapisywany zoom; dopasowanie zachowuje absolutne TC i zawartość projektu. Po zmianie rozmiaru okna użyj Fit ponownie.

Przy małej skali ujęcia mają oszczędny kolorowy przegląd i podświetlenie aktywnego/zaznaczonego bloku. Klik wybiera rzeczywiste ujęcie na tej trasie, dwuklik otwiera edycję albo dodawanie. Markery stają się cienkimi kreskami z dostępem do edycji. Czytanie opisów i przeciąganie krawędzi wymaga przybliżenia.

**Dłuższe ujęcia:** domyślna długość New shot duration może wynosić do 86400 sekund (24 h). Edytor pokazuje klatki i sekundy oraz ma Set duration to song end, który wypełnia pozostały zakres utworu. Granice utworu i kolizje nadal obowiązują; Quick add ogranicza domyślne ujęcie do końca doby TC. Limit 120 s dla wyprzedzenia pytania o alternatywną kamerę pozostaje bez zmiany.

**Odsłuch bez cyklicznego resetu:** drift podczas ciągłego odtwarzania nie uruchamia powtarzanego hard seek co dwie sekundy. Korekta tempa odtwarzacza jest filtrowana, skokowa i zmieniana rzadziej; ścieżki audio są przygotowywane raz po ready. Buforowanie wraca naturalnie do pracy. Reference offset i jawny Resync reference pozwalają wyrównać trwałe opóźnienie samego podglądu, bez zmian zegara lub wyjść miksera. Ręczny seek, skoki TC i pauza nadal działają od razu. Reverse oraz szybki podgląd bez wsparcia kodeka pozostają wyciszone.

Companion pozostaje w wersji 0.2.0, API 0.5 / Feedback 1. Zapis ustawień projektu zachowuje bardzo małe wartości zoomu; starsze projekty pozostają zgodne. [Raport 0.8.1 PL/EN](TEST_REPORT_0.8.1.md) opisuje końcową weryfikację; odbiór fizycznego ATEM/LTC/audio pozostaje osobnym etapem.

## English

**Zoom and the whole timeline:** after clicking Camera lanes or Edit track, + or = zooms in and - zooms out. Numeric-pad keys and the Polish layout are supported; text fields and dialogs retain their keys. Zoom remains available during ARM, Follow LTC and REC while preserving position, clock speed and outputs.

**Fit timeline** fits the entire Selected song or Whole setlist into the available track width. The logarithmic slider supports shot detail and very long setlists, including a full day, with readable ruler spacing. The main window and Director save independent zoom. Fitting preserves absolute timecodes and project contents; press Fit again after resizing a window.

Low zoom uses a compact colored shot overview with separate active/selected highlighting. Clicking selects the actual shot on that output; double-click opens editing or adding. Markers become thin lines with access to editing. Zoom in to read instructions or drag shot edges.

**Longer shots:** the New shot duration default now accepts up to 86400 seconds (24 h). The editor shows frames and seconds and provides Set duration to song end for the remaining song range. Song bounds and collision checks remain; Quick add limits the default shot to the TC day end. The 120 s advance-notice limit for an alternative-camera question remains unchanged.

**Audio without periodic resets:** drift during continuous playback no longer triggers recurring hard seeks every two seconds. Player-rate correction is filtered, quantized and changed less often; audio tracks are prepared once after readiness. Playback resumes naturally after buffering. Reference offset and explicit Resync reference align a persistent preview delay without changing the show clock or switcher outputs. Manual seeks, TC jumps and pause remain immediate. Reverse and unsupported native fast preview stay muted.

Companion remains at 0.2.0, API 0.5 / Feedback 1. Project settings preserve very small zoom values, and older projects remain compatible. The [0.8.1 PL/EN report](TEST_REPORT_0.8.1.md) records final verification; physical ATEM/LTC/audio acceptance remains separate.
