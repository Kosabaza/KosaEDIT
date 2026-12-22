# KosaEdit 0.8.5 (18)

14 października 2026 / 14 October 2026. Porównanie z 0.8.4 (17).

## Polski

Najważniejsza poprawka usuwa brak reakcji ujęć na mysz przy małym powiększeniu timeline. Próg 4 px/s w pełnym widoku zastępował wszystkie bloki rysowanym podglądem bez gestów, niezależnie od ich szerokości. Ujęcie mogło zajmować kilkaset pikseli i nadal nie dało się go przesunąć ani rozciągnąć. Poprzednie testy samych uchwytów nie sprawdzały tej ścieżki.

- Rzadki timeline zachowuje edytowalne bloki przy każdej skali, także dopasowaniu całego utworu. Gęsta realizacja używa rysowanego podglądu oraz wspólnego budżetu 256 natywnych bloków, dzielonego między widoczne i buforowane ścieżki oraz utwory. Zaznaczenie może dodać jeden dokładny blok do edycji. Budżet obowiązuje także przy dużym powiększeniu.
- Obie krawędzie i środek bloku obsługują natywne przechwytywanie myszy. Środek ma próg ruchu 3 punkty, aby drobny ruch przy klikaniu nie zmieniał ujęcia. Prawa krawędź zachowuje początek, lewa zachowuje koniec. Escape anuluje gest. Zatwierdzenie tworzy jeden Undo, z ponowną kontrolą projektu, ujęcia, granic, sąsiadów i blokady ARM.
- Zachowano magnes, beat snap, minimum jednej klatki i zapobieganie kolizjom między różnymi kamerami tego samego wyjścia. Program, Preview i każdy AUX są niezależne. Myszą edytuje się wewnątrz utworu; jawna liczba klatek w Inspector/Add/Edit może nadal przedłużyć własny utwór zgodnie z wcześniejszymi zasadami.
- Poprawiono współrzędne natywnego hit-testu dla fokusu timeline. Kliknięcie ścieżki/ujęcia prawidłowo kieruje J/K/L i strzałki. Pola tekstowe i inne okna zachowują własną klawiaturę. Pasywne obserwatory głównego oraz wydzielonych okien przepuszczają kliknięcia do zawartości.
- Obliczanie waveform korzysta z Accelerate zamiast arytmetyki Double dla każdej próbki. Pomiar rzeczywistego pliku testowego 180 s, 4 kanały, 48 kHz, 1200 binów, 5 powtórzeń: średnio **89,72 → 24,39 ms**, czyli **3,68x szybciej**. Wszystkie szczyty i długość są identyczne. Zachowano bufory 16384 klatek, anulowanie, skończone wartości i cache. To optymalizacja analizy w tle, nie pomiar płynności odsłuchu.
- Spóźniona inspekcja mediów sprawdza identyfikator projektu i bieżącego ładowania przed publikacją statusu, metadanych lub wywołaniem completion. Ponowne otwarcie tego samego pliku z takim samym UUID utworu nie przyjmuje starego wyniku. Zmiana trimu bieżącego materiału nie unieważnia prawidłowej inspekcji.
- Potwierdzenie usunięcia kamery nie zmienia projektu otwartego podczas okna potwierdzenia, nawet jeśli zawiera te same numery kamer.
- Opisy w otwartym i przyszłym oknie alternatywnej kamery aktualizują się po edycji nazwy ujęcia. Zachowano nonce pytania, zaakceptowany wybór, ARM i geometrię okien decyzji.
- Sieciowy widok operatora ma timeout 1800 ms obejmujący pobranie JSON. Zatrzymanie publikacji przez 2000 ms usuwa potwierdzone tally i pokazuje utratę danych. Zmiana kamery/języka nie przywraca starych wskazań; nowa publikacja przywraca widok.

Nowe regresje myszy przechodzą przez pełny CameraTimelineView, SmoothTimelineScrollView i kolejkę NSApplication, zamiast bezpośrednio wywoływać uchwyty. Dodano również scenariusz 54000 ujęć, wielu wyjść i utworów, sprawdzający wspólny limit natywnych kontrolek oraz brak ich przebudowy przy samych aktualizacjach zegara.

Pakiet zachowuje zaakceptowaną ikonę 3D, format projektu, Companion 0.2.0 / API 0.5 / Feedback 1 i mechanizm ciągłego audio 0.8.3. Dzienniki PDF PL/EN zawierają nowe porównanie i historię, po 4 strony. Cztery istniejące podręczniki/instrukcje pozostają dołączone. Wyniki: [raport testów](TEST_REPORT_0.8.5.md).

## English

Fixed mouse input being disabled on zoomed-out timelines. Below 4 px/s the complete view replaced every shot with a non-editable Canvas overview even when a block was hundreds of pixels wide. Earlier tests of individual grips missed this route.

Sparse timelines now keep editable blocks at every scale, including Fit. Dense views use Canvas plus an aggregate budget of 256 native blocks shared across prefetched lanes and visible song segments, with one extra selected shot. The budget applies at high zoom as well. Native mouse tracking handles both edges and the body, with a 3-point body drag threshold. Start/end anchoring, Escape, one Undo, current-project validation, snapping, route-specific collision prevention and ARM rules remain intact. Native focus hit-testing and passive window observers were corrected.

Waveform analysis uses Accelerate. Five measurements of a real disposable 180-second, four-channel, 48 kHz file averaged **89.72 → 24.39 ms**, a **3.68x** speedup, with identical peaks and duration. Bounded buffers, cancellation, finite-value handling and caches remain. This measures background waveform computation, not audible hardware playback.

Late media inspection checks project and load identity before any publication. Camera deletion confirmations cannot act on a different project. Alternative-camera prompts refresh titles while preserving request identity, timing and accepted decisions. Operator pages include the JSON body in their 1800 ms response deadline and clear stale tally after 2000 ms without a new state publication; camera/language changes cannot revive stale data.

New mouse regressions exercise the complete native view hierarchy and NSApplication event queue. A 54000-shot multi-route, multi-song fixture checks the aggregate native control budget and stable controls across clock updates. Project schema, the approved 3D icon, Companion 0.2.0 / API 0.5 / Feedback 1 and continuous reference-audio behavior from 0.8.3 are retained. Bilingual changelogs are four pages each; existing manuals remain bundled. See the [test report](TEST_REPORT_0.8.5.md) for evidence and verification limits.
