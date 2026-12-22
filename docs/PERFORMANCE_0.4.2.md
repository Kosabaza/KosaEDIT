# KosaEdit 0.4.2 (6): timecode i timeline / timecode and timeline

## Polski

Najważniejsza zmiana dotyczy odtwarzania na małych projektach: klatka zegara nie publikuje już zmiany całego `AppStore`. Osobny `PlaybackState` dostarcza spójną próbkę zegara bez przebudowy edytora, paneli, inspektora i menu. Natywne pola timecodu i odliczania rysują własny tekst. Zegar sterujący oraz komendy do miksera nadal pracują na niezależnej kolejce.

Wskaźnik i Follow używają tego samego monotonicznego początku klatki, pochodzącego z zegara realizacji. Dostarczenie próbki do UI nie zeruje jej fazy. Usunięto opóźnienie wcześniejszego wygładzania przewijania; predykcja jest ograniczona przy zatrzymaniu producenta. Obsłużone są przerwy, powtarzający się TC utworów oraz przejście przez północ. Animacja widocznego timeline korzysta z częstotliwości ekranu, 60–120 Hz; ukryte i zminimalizowane okna wyłączają timery animacji, a zegar realizacji pracuje dalej.

Timeline ma wirtualizację obu osi: tworzy tylko elementy w okolicy widocznego obszaru, z zapasem podczas przewijania. Linijki, beat grid, waveform i wideo mają ograniczony obszar rysowania. Etykiety kamer przewijają się razem z wierszami. Gest przeciągania przygotowuje plan kolizji raz, a kolejne pozycje wyszukuje binarnie; commit zachowuje blokadę overlap i Undo.

Indeksy prezentacji są leniwe dla wybranego utworu. Operator korzysta z binarnych zapytań ujęć i markerów; aktualne ujęcia wynikają z surowej pozycji zegara, również przy dispatch offset. Oddzielny obserwator odświeża NEXT przy zmianie ujęcia i seek przez puste przerwy. Próbki LTC z poprzedniej sesji wejścia lub poprzedniego FPS są odrzucane. Stop monitora i zmiana FPS usuwają także oczekujący relock, aby Resume nie użył starego adresu.

Silnik zachowuje posortowane ścieżki niezmienionych scen. Zmiana opisów, mapowania źródeł i zawężenie wcześniej zwalidowanego zakresu mogą zachować dowód poprawności; nowe ID, rozszerzenia, zmiany wyjścia, enabled lub FPS ponownie przechodzą pełną walidację. Nagrywanie 4K usuwa pośrednią kopię całego rastra i używa puli buforów. Metadane MXF są cache'owane według tożsamości i zmian pliku, odczyty tego samego pliku są scalane, najwyżej dwa zadania wykonują się równocześnie. FFmpeg ma ograniczoną liczbę wątków. JSON sieciowy serializuje kolejka tła z jedną najnowszą oczekującą próbką.

### Wyniki na tym Macu

| Pomiar | Wynik |
|---|---:|
| 2000 zmian klatki | 0 powiadomień edytora, 2000 powiadomień izolowanego zegara |
| 1800 próbek zegara w rzeczywistym hostingu AppKit | 0 zastąpień hostingu ujęć i etykiet |
| 3600 ręcznie wykonanych natywnych kroków Follow | 13 zastąpień `NSHostingView.rootView` |
| Viewport projektu z 40 000 ujęć | 5 ujęć, 14 wierszy, 1 segment utworu |
| Wyszukanie viewportu z 40 000 ujęć | 3,862 µs / zapytanie |
| Natywne pole zegara: próbka + rysowanie tekstu do bitmapy | mediana 0,031 ms; p95 0,042 ms |
| Zegar 5 ms, projekt 25 000 ujęć, Main zajęty przez 750 ms | p95 dodatkowego opóźnienia 0,736 ms; max 1,192 ms |
| Dekoder LTC, 96 kHz / 512 próbek, wszystkie formaty | p95 około 0,006 ms / blok; po 300 poprawnych kolejnych słów |
| Przygotowanie wybranej sceny, projekt 40 000 ujęć | mediana 0,770 ms |
| Dwie aktualizacje opisów ujęcia, projekt 40 000 ujęć | 42,837 → 0,800 ms |
| Dwie aktualizacje przypisania kamery / skrócenia ujęcia | 42,617 → 2,745 ms / 42,784 → 2,700 ms |
| Propozycja przesunięcia, 14 000 sąsiadów, plan przygotowany | 0,176 µs / pozycja |
| Syntetyczna kopia nagrania 4K, pełna rozdzielczość zachowana | 2,509 → 0,696 ms; usunięta pośrednia kopia 33,18 MB |
| Sony FX6 `961_0004.MXF`: ponowny odczyt metadanych | średnio 0,022 ms / zapytanie |

Odczyt rzeczywistego MXF zachował TC `01:09:07:00`, 50 fps i 2637,720 s. Oryginalny plik nie był modyfikowany. Kontrola wizualna w odizolowanej kopii obejmowała Play/Stop, Follow, układ wyjściowy, przeciąganie linijki i okno operatora. Znalezione przycinanie odliczania poprawiono przez usunięcie minimalnej szerokości timecodu z tego pola.

Przeszło **336 testów software**, oraz dodatkowy przypadek z rzeczywistym MXF. Podział: Core 109, Conductor 44, AppStore 43, Playback 12, OSC 12, Media 10, Capture REC 7, Timeline 35, Native host 12, Waveform 8, Capture preview 9, Companion/API 35. Cache silnika porównano z zamrożoną poprzednią implementacją, także dla błędów walidacji, gap/takeover, seek, granic i `emitted`. Końcowy pakiet release 0.4.2 (6) ma zweryfikowany podpis ad hoc.

Pomiary CPU i liczby zastąpień hostingu **nie są pomiarem FPS ekranu** ani gwarancją czasu rzeczywistego macOS. Harness zegara używa atrap sprzętu i krótkiego przebiegu około 2,25 s. Duże zmiany struktury nadal mogą wymagać pełnej walidacji (~15 ms dla badanego projektu 40 000 ujęć). Skalowanie podglądu DeckLink 4K oraz odpytywanie fizycznego SDK pozostają istotnymi punktami do profilowania ze sprzętem. Nie wykonywano w tym przebiegu próby z fizycznym ATEM, sygnałem LTC z generatora ani równoczesnym fizycznym capture i nagrywaniem.

## English

Clock frames now publish to a separate `PlaybackState`, rather than invalidating the complete editor, panels, inspector and menus. Native timecode and countdown cells redraw their own text. The show clock and switcher commands continue on their independent queue.

The playhead and Follow share the monotonic frame origin from the show clock. Main-queue delivery does not reset its fractional phase. The previous scrolling easing delay has been removed, and prediction is bounded when samples stop. Source gaps, repeated song timecodes and midnight rollover are covered. Visible timeline animation uses the screen refresh rate, 60–120 Hz; occluded and minimized windows stop animation timers while the show clock continues.

Both timeline axes are virtualized. Only nearby shots, markers, song segments and rows are hosted, with prefetched margins. Rulers, beat grids, waveforms and reference video draw bounded regions. Camera labels track vertical scrolling. Drag collision plans are prepared once and queried with binary searches; commit retains overlap prevention and Undo.

Presentation indexes are created lazily per song. Operator queries and markers use binary lookups, including raw-frame current shots when a dispatch offset is configured. NEXT has its own observation boundary and updates after seeking across empty gaps. Queued audio callbacks from an old session, and display samples from an old frame rate, are rejected. Stopping the LTC monitor or changing FPS also clears pending relock state.

The engine reuses unchanged scene schedules. Error-free validation proofs can survive descriptive edits, valid source assignments and interval subsets; new IDs, extensions, output changes, enabled changes and FPS changes still require full validation. Recording retains full video/audio samples while eliminating the intermediate SDK raster copy. Metadata inspection coalesces duplicate requests, limits concurrent work to two tasks and invalidates its bounded cache when file/tool identity changes. FFmpeg thread counts are capped. Remote JSON serialization uses a background queue with one latest pending snapshot.

The table above reports CPU measurements and workload counts, not display FPS. Key results: 2000 frame changes generated zero editor notifications; 1800 clock samples did not replace native hosting roots; 3600 synthetic Follow ticks caused 13 actual root replacements. The 25 000-shot clock harness had 0.736 ms p95 additional tick lateness while Main was busy. Hardware was simulated, and the clock run lasted approximately 2.25 seconds. All **336 software checks** passed, plus one additional real Sony FX6 MXF case. The release bundle is 0.4.2 (6), with verified ad hoc signing.

Large structural edits can still require full validation (approximately 15 ms for the measured 40 000-shot fixture). Physical DeckLink preview conversion and SDK polling need profiling with the real devices. This run did not validate a physical ATEM, hardware-generated LTC or simultaneous physical capture/recording. Existing production sessions and original project/media files were preserved.

## Reproducibility

Run `zsh Scripts/test.sh`, `zsh Scripts/test-api.sh`, `zsh Scripts/test-clock-performance.sh`, `zsh Scripts/benchmark-performance.sh`, and optionally `zsh Scripts/test-media.sh /path/to/camera.MXF`. Offscreen AppKit tests create no onscreen windows; hardware/network fixtures are isolated. Swift tests may require compiler cache access outside the workspace sandbox.

Raw logs and build hash: [performance/2026-10-12-v0.4.2](performance/2026-10-12-v0.4.2/summary.json). The engine benchmark compares two updates against the frozen previous engine; divide pair timings by two for the average cost of one update. MXF's first metadata cache miss measured 72 ms in this run, with OS file caches already warm; repeated calls measured 0.022 ms. Preview scaling and native text drawing benchmarks do not include actual display presentation.
