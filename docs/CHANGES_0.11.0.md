# KosaEdit 0.11.0 (35) - 2026-10-18

## Polski

Wydanie wdraża zaakceptowane usprawnienia płynności, montażu i niezawodności. Zachowuje poprawkę awarii scrub z 0.10.1 oraz centrum opisów ujęć. Diagnostyka oddziela oczekiwanie komend, odczyt miksera i dostępność interfejsu; wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia miksera.

| Obszar | W 0.10.1 (34) | W 0.11.0 (35) |
| --- | --- | --- |
| Rewizje timeline | Sama edycja etykiety mogła unieważnić geometrię ujęć. | Oddzielne rewizje geometrii, metadanych i mediów ograniczają przebudowy oraz ponawianie waveformów. |
| Diagnostyka | Krótka lista zdarzeń w pamięci. | Trwały ograniczony dziennik, ślad sterowania i eksport session.json, logów, performance.json oraz interface.json. |
| Komendy ATEM | Sterowanie czekało za oczekującymi odczytami stanu. | Priorytet oczekujących komend; trwające SDK kończy się sekwencyjnie. Bez ponawiania i łączenia makr/AUTO. |
| Odzyskiwanie | Jedna kopia; błąd zapisu mógł nie być widoczny. | Status ostatniego zapisu/błędu, do 30 wersji na projekt, podgląd i przywrócenie jako niezapisana zmiana z Undo. |
| Grupy ujęć | Wielokrotny wybór/usuwanie i teksty grupowe; schowek jednego ujęcia. | Przesuwanie wspólnego czasu i Cmd+C/V całej grupy z kamerami, trasami i odstępami; walidacja atomowa i jeden Undo. |
| Precyzyjny montaż | Niezależny trim oraz Q/W. | Rolling z Option, podział Cmd+B i korekta cięcia Option+strzałki o klatkę, z Shift o pięć. |
| Konfiguracja torów | Globalna zgoda edycji i własność wyjść. | Projektowe ukrywanie/blokowanie torów kamera/wyjście; ukryte tory nadal wykonują automatykę i REC. |
| REC miksera | Próbkowanie stanu podczas zapisu. | Callbacki Program/Preview/AUX z czasem odbioru na Macu, ograniczoną kolejką i historią zegara; odczyt jako zabezpieczenie. |
| Media | Linki plików przy utworze. | Menedżer mediów, zatwierdzane relinkowanie wspólnych źródeł, wyszukiwanie unikalnych nazw i przenośny folder Project.kosaedit + Media. |
| Dostęp sieciowy | Jeden token podglądu/sterowania. | Osobne dostępy operatora jednej kamery, reżysera wszystkich kamer i Companion; uprawnienia na serwerze, unieważnianie linków. |
| HyperDeck | Kolejka FIFO transportu. | Priorytet STOP po bieżącej odpowiedzi, usuwanie niewysłanego transportu/REC, poprawny stan przyjęcia i łączenie nieaktualnych absolutnych seek/speed. |
| Opóźnione operacje | Część dropów sprawdzała tylko UUID realizacji. | Setlista i praca z mediami sprawdzają sesję dokumentu, chroniąc ponownie otwarte kopie. |

### Nowe narzędzia montażowe
Przy fokusie timeline zaznacz ujęcia prostokątem albo Shift+klik. Przeciągnij już zaznaczony blok, aby przesunąć wspólny czas grupy; kamery i wyjścia grupy pozostają stałe. Cmd+C kopiuje całość, Cmd+V ustawia najwcześniejszy początek przy wskaźniku. Tryb ręczny wymaga miejsca w wybranym utworze, a Auto scene jednoznacznego utworu dla każdego ujęcia. Kolizja albo blokada odrzuca całą operację.

Option+przeciągnięcie wspólnej krawędzi stykających się ujęć jednej trasy/utworu wykonuje rolling bez przesuwania dalszych czasów. Zaznacz lewe ujęcie i użyj Option+Left/Right o klatkę, z Shift o pięć. Cmd+B dzieli główne ujęcie przy wskaźniku; prawa część używa CUT i usuwa makro/alternatywę początku. Zwykłe strzałki, J/K/L, Q/W i kopiowanie pól z menu zachowują znaczenie. Widoczność/blokady są w Timeline Options i Preferences > Timeline and playback.

### Odzyskiwanie, media i dostęp operatorów
Preferences > Project pokazuje status autozapisu i podgląd wersji po dacie. Przywrócenie zachowuje bieżący plik/konfigurację połączeń i wymaga zgody na edycję. Historia ma do 30 wersji, zwykle nie częściej niż co 30 sekund edycji, z dodatkowym oczekującym flush.

Preferences > Project media manager pokazuje wspólne ścieżki Video/Audio/Proxy/LTC. Relink wymaga oceny propozycji: unikalna nazwa nie potwierdza zgodności nagrania. Collect portable project tworzy nowy folder, kopiuje wspólne źródła raz i zapisuje względne ścieżki; oryginał pozostaje. Przenoś cały folder i otwieraj jego Project.kosaedit.

W Preferences > Network control utwórz link operatora do kamery lub wszystkich nadchodzących ujęć. Link reżysera jest tylko do podglądu wszystkich kamer. W Companion użyj dedykowanego tokenu sterowania; wcześniejszy działa tylko, gdy zgodność jest włączona. Parametry camera/view/control nie rozszerzają dostępu. Sterowanie/feedback tokenem podglądu zwraca HTTP 403, a GET /api/session raportuje rolę. Unieważnienie dotyczy kolejnych żądań i nie cofa już autoryzowanych/wysłanych operacji. Projekt i historia przechowują tokeny bez szyfrowania.

### Dowody wydajności i ograniczenia
Ślad zachowuje 8192 zdarzeń; kolejka routingu ATEM do 4096. p95/p99 kolejki i p95 potwierdzenia używają czasu odbioru na Macu, z licznikami przepełnienia/nadpisania. Interfejs próbkuje dostępność pętli co 100 ms, zamiast deklarować FPS. Po 250 ms bez potwierdzenia powstaje wpis opóźnienia, bez automatycznego ponawiania komendy. Eksportuj krótko po problemie: Preferences > Event log > Export diagnostic report.

Przyspieszone odtworzenie dwóch godzin wirtualnej realizacji obejmuje 1 440 000 impulsów i 21 600 odcinków Program/Preview/AUX, z dokładną kontrolą sum na wyjściach. To przyspieszony test logiki, nie dwugodzinny odbiór fizycznego sprzętu. ATEM/LTC/audio/capture sprawdź na docelowym zestawie. Wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia.

Schemat projektu 1, moduł Companion 0.4.0, API 0.7 i Feedback 1 pozostają zgodne. Nowe pola mają wartości domyślne dla starszych plików. Wspólna bramka wydania obejmuje nowsze regresje opisów, zaznaczeń, uprawnień sieciowych i timeline; pakiet powstaje w świeżym katalogu z kontrolą wymaganych zasobów. Sześć PDF PL/EN opisuje obsługę i zawiera diagramy rolling oraz ról dostępu. Wyniki oprogramowania i odbiór sprzętu są dokumentowane oddzielnie.

## English

This release implements the accepted performance, editing and reliability improvements. The native scrub-crash fix from 0.10.1 and the shot-description workspace remain. Software diagnostics distinguish command queueing, switcher readback and interface availability; they do not claim new FPS or physical-switcher latency measurements.

| Area | In 0.10.1 (34) | In 0.11.0 (35) |
| --- | --- | --- |
| Timeline revisions | Label-only edits could invalidate prepared shot geometry. | Geometry, metadata and media revisions avoid rebuilding unchanged shot positions and waveform work. |
| Diagnostics | Short in-memory event list. | Persistent bounded journal, show trace and diagnostic folder with session.json, logs, performance.json and interface.json. |
| ATEM commands | Control work waited behind queued background reads. | Pending control has priority; active SDK calls still complete sequentially. No command replay or macro/AUTO merging. |
| Recovery | One recovery snapshot; write errors could remain invisible. | Visible last-success/error and up to 30 per-project history versions; preview and restore as unsaved changes with one Undo. |
| Group editing | Multiple-shot selection/deletion and batch text, primary-shot clipboard. | Common-offset body drag and Cmd+C/V for complete groups, preserving cameras/routes/spacing; atomic validation and one Undo. |
| Precise cuts | Independent trim and Q/W. | Option-drag rolling, Cmd+B split and Option+arrows one-frame cut adjustment, with Shift five frames. |
| Lane configuration | Global editing permission and output ownership. | Project-owned output/camera lane visibility and editing locks; hidden lanes still run automation and REC. |
| Switch recording | Snapshot sampling during REC. | Program/Preview/AUX SDK events with host receipt timestamps, bounded queue and clock-history mapping; polling fallback. |
| Media | Per-song linked files. | Project media manager, reviewed shared-path relinks, unique-filename folder search and portable Project.kosaedit + Media folder. |
| Network access | Shared read/control credential. | Separate camera-scoped operator, all-camera director and Companion control credentials; server-enforced permissions and revocable links. |
| HyperDeck | FIFO transport queue. | STOP priority after the outstanding response, cancellation of unsent transport/record commands, accurate admission state and coalesced obsolete absolute seek/speed. |
| Stale operations | Some asynchronous drops guarded only the show UUID. | Setlist and media work validate the active document session, preserving reopened copies. |

### Use the new editing tools
With timeline focus, select several shots by marquee or Shift+click. Drag an already selected body to move their common time offset; group camera/output assignments remain fixed. Cmd+C copies the complete selection; Cmd+V places its earliest start at the playhead. Manual mode requires the selected song to contain the group; Auto scene requires an unambiguous song for every shot. Any collision or locked destination rejects the whole operation.

Option-drag the shared edge of adjoining same-output/song shots to roll a cut without moving later timing. Select the left shot and use Option+Left/Right for one frame, with Shift for five. Cmd+B splits the primary shot at the playhead; the right continuation uses CUT and clears macro/alternative start effects. Ordinary arrows, J/K/L, Q/W and field-only context copy/paste keep their established meanings. Lane visibility/locks are in Timeline Options and Preferences > Timeline and playback.

### Recovery, media and operator setup
Preferences > Project shows recovery status and timestamped version previews. Restore retains the current file/connection configuration and requires editing permission. History is bounded to 30 versions, normally at least 30 seconds apart during editing, plus pending flushes.

Preferences > Project media manager lists shared Video/Audio/Proxy/LTC paths. Relink proposals must be reviewed: matching a unique filename does not certify identical content. Collect portable project creates a new folder, deduplicates physical sources and stores relative media links; the original remains in place. Move the complete folder and open its Project.kosaedit.

In Preferences > Network control, create operator links scoped to one camera or all upcoming cameras. The director link is read-only for all cameras. Use the separate Companion control token in Companion; the existing token remains compatible only while enabled. URL camera/view/control parameters cannot widen a monitor grant. Monitor control/feedback calls return HTTP 403; GET /api/session reports its role. Revocation affects subsequent requests and cannot undo already authorized/dispatched operations. Project and history files contain credentials without encryption.

### Performance evidence and limits
The show trace retains 8192 events; ATEM routing retains up to 4096 events. Queue p95/p99 and observed p95 use host timestamps, with overflow/overwritten counts. Interface reports sample main-loop availability every 100 ms rather than FPS. A delayed command is recorded after 250 ms without confirmation; it is not automatically retried. Export shortly after a problem from Preferences > Event log > Export diagnostic report.

An accelerated two-hour virtual replay exercises 1,440,000 clock pulses and 21,600 Program/Preview/AUX recording intervals with exact per-output totals. This is accelerated logic validation, not a two-hour physical endurance result. Real ATEM/LTC/audio/capture behavior must be rehearsed on the production setup. The release does not claim new FPS or physical latency benchmarks.

Project schema 1, Companion module 0.4.0, API 0.7 and Feedback 1 remain compatible. New project fields have defaults for older files. The consolidated release gate includes newer description, selection, network-permission and timeline regression suites; package creation uses a fresh staged bundle and verifies required resources. Six updated PL/EN PDFs explain the controls and include rolling/access-role diagrams. Detailed validation is recorded separately from hardware acceptance.
