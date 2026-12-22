# KosaEdit 0.7.0 (9)

13 października 2026 / 13 October 2026

## Polski

Wersja rozszerza przygotowanie setlisty i ręczne prowadzenie realizacji, zachowując oddzielny zegar LTC i kontrolę wyjść miksera.

- **Setlist manager** edytuje nazwę, początek, długość/koniec i BPM. Domyślnie przenosi ujęcia, markery i pozycję wideo razem z utworem; tryb granic pozostawia ich absolutne czasy. Dodawanie, kopia z nowymi ID, potwierdzane usuwanie, DnD kolejności i jawne Arrange mają Undo. Samej kolejności nie towarzyszy retiming.
- **Preferencje użytkownika** przechowują język, domyślne ujęcia, start, korektę szybkości, Cue list i nakładki wideo. Oddzielny, wersjonowany eksport JSON nie zawiera projektów, recent paths, tokenów ani uprawnień miksera.
- **Ostatni projekt** może otworzyć się ponownie z utworem i głowicą. Start pozostaje zatrzymany, rozbrojony, bez Follow LTC i przy 1x. Lista recent oraz bookmark macOS pomagają odnaleźć plik; recovery niezapisanych edycji pozostaje osobną funkcją.
- **Cue list** podświetla cały aktywny wiersz, rozróżniając go od zaznaczenia. Dodano wyszukiwanie, filtr tras, podążanie, rozmiary tekstu i wierszy oraz trwałą kolejność/szerokości kolumn.
- **Ręczny zegar** obsługuje siedem szybkości 0,25-2x. Hold +/- daje chwilową korektę, domyślnie 5%, ustawianą w zakresie 1-50%. Zmiana nie traci ułamka klatki. Native timeline i timecode współdzielą interpolację; AVPlayer używa efektywnej szybkości. LTC follow/holdover i REC przełączeń zachowują 1x. Długość przejść miksera oraz próbek live capture nie jest przeskalowana.
- **Duży podgląd wideo** ma własne skalowalne okno, Fit/Fill, pełny ekran i opcjonalne TC/Program/NEXT. Współdzieli odtwarzacz z małym podglądem.
- **Osobne panele** można przenosić za uchwyt, odłączać, skalować i zwijać, a następnie zadokować. Rozmiary, pozycje i gęstość nagłówków są lokalnie zapisywane. Przenośny eksport Workspace resetuje współrzędne ekranów, zachowując rozmiary. Focus timeline i minimalizacja chowają dodatkowe panele bez zatrzymywania realizacji.
- **Ochrona wydajności** ogranicza siatkę BPM do budżetu pikseli widoku. Bardzo duże tempo nie tworzy nieograniczonej pętli; snap poniżej jednej klatki używa klatek. Zwykły snap i magnes zachowują dotychczasowe zachowanie.

Moduł Companion pozostaje 0.1.0, API 0.4 i Feedback 1. Nowe funkcje przygotowania i preferencji ustawia się lokalnie; nie dodano poleceń sieciowych do retimingu, szybkości ani konfiguracji okien. Po reorder sprawdź przyciski wybierające numer pozycji utworu albo użyj jego trwałego ID.

Podręczniki PL/EN i instrukcje Companion są uaktualnione w czterech PDF-ach. Wyniki kompilacji i regresji są publikowane osobno w raporcie testów wydania. [ACCEPTANCE.md](ACCEPTANCE.md) rozszerzono o A36-A48; to plan prób, bez deklaracji zaliczenia fizycznego ATEM/LTC/Stream Decka.

Wybór przyszłego wiersza Cue list do edycji podczas odtwarzania zachowuje aktywny utwór zegara; nazwy utworów w Settings są zatwierdzane po zakończeniu edycji pola, co pozwala swobodnie zastępować tekst i wpisywać spacje.

## English

This release expands setlist preparation and manual operation while retaining the independent LTC clock and switcher output permissions.

- **Setlist manager** edits name, start, duration/end and BPM. By default it moves shots, markers and video placement with the song; boundary-only mode preserves their absolute times. Add, copy with new IDs, confirmed deletion, order drag/drop and explicit Arrange participate in Undo. Reordering alone does not retime content.
- **User preferences** retains language, editing defaults, startup, speed correction, Cue list and video overlays. Separate versioned JSON excludes projects, recent paths, tokens and switcher permissions.
- **Last project** can reopen with song/playhead restored. Startup remains stopped, disarmed, without LTC following and at 1x. Recents and macOS bookmarks help locate the file; recovery of unsaved edits remains separate.
- **Cue list** highlights the entire active row separately from editing selection. Search, route filtering, following, row/font sizes and persistent column order/widths are available.
- **Manual clock** provides seven speeds from 0.25-2x. Hold +/- temporarily corrects speed, default 5%, configurable from 1-50%. Changes retain fractional frame phase. Native timeline and timecode share interpolation; AVPlayer uses effective speed. LTC follow/holdover and rehearsal switch REC remain at 1x. Physical transition duration and live capture sample timing are not scaled.
- **Large video preview** offers a separate resizable window, Fit/Fill, full screen and optional TC/Program/NEXT. It shares the small preview's player.
- **Separate panels** can be dragged by their grip, floated, resized, collapsed and redocked. Geometry and header density are stored locally. Portable Workspace export resets screen coordinates while retaining sizes. Focus timeline and main-window minimization hide extra panels without stopping the show.
- **Performance protection** limits BPM grid drawing to the viewport's pixel budget. Extreme tempo cannot create an unbounded render loop; subframe snapping uses actual frames. Ordinary snap and magnets retain their behavior.

Selecting a future Cue list row for editing during playback preserves the clock's active song; song names in Settings commit when field editing ends, allowing text replacement and spaces.

Companion remains module 0.1.0, API 0.4 and Feedback 1. New preparation/preferences functions are configured locally; no network actions were added for retiming, speed or window configuration. After reordering, check buttons that select a numeric song position or use its persistent ID.

Both manuals and Companion guides are updated in four PDFs. Build/regression results are published separately in the release test report. [ACCEPTANCE.md](ACCEPTANCE.md) adds A36-A48 as planned trials, without claiming physical ATEM/LTC/Stream Deck acceptance.
