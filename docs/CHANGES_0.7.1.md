# KosaEdit 0.7.1 (10)

13 października 2026 / 13 October 2026

## Polski

Dodano ręczny transport timeline przy użyciu J, K i L. Kliknij ścieżkę lub linijkę w widoku Camera lanes albo Edit track, aby nadać mu fokus klawiatury.

- **L** odtwarza naprzód. Osobne kolejne naciśnięcia wybierają 1x, 1,25x, 1,5x i 2x; dalsze pozostają przy 2x.
- **J** odtwarza wstecz i przyspiesza według tej samej drabinki. Znak minus przy szybkości oznacza kierunek wstecz.
- **K** pauzuje na bieżącej pozycji, zachowując ułamek klatki. Nie wykonuje seek ani nie zmienia ARM lub bieżącego wyjścia miksera.
- Pierwsze J/L po pauzie lub przy zmianie kierunku rozpoczyna przy 1x. Przytrzymanie klawisza nie zwiększa szybkości przez systemowe powtarzanie.

Wstecz przy 00:00:00:00 następuje automatyczna pauza. J rozbraja automatykę i anuluje oczekujące polecenia, więc cofanie nie powtarza cięć ani makr. L po J nie uzbraja automatyki ponownie; operator wybiera ARM po przygotowaniu pozycji. L bez poprzedniego J zachowuje dotychczasowy stan ARM.

JKL korzysta z tego samego zegara co timecode i podążanie timeline. Zmiana kierunku/szybkości nie zaokrągla subframe ani nie skacze do ujęcia. Szybkie naciśnięcia zachowują wszystkie kroki również przed potwierdzeniem komendy przez zegar; starsze potwierdzenie nie cofa wybranej szybkości. Chwilowe korekty +/- zachowują kierunek wstecz.

Podgląd wideo współdzieli odtwarzacz i tempo. Wstecz audio jest wyciszone; naprzód wraca ustawienie operatora. Kodek bez ciągłego reverse korzysta z seek do pozycji zegara. Ten wariant może być mniej płynny niż natywne reverse i zależy od materiału/komputera.

Pola tekstowe, Cue list, dialogi i okna operatora zachowują własną obsługę klawiatury. Follow LTC, holdover i REC przełączeń blokują JKL; sam monitor LTC ich nie blokuje. Moduł Companion pozostaje 0.1.0, API 0.4 / Feedback 1, bez nowych poleceń sieciowych JKL ani feedbacku kierunku/szybkości. Pokazuje odebrany stan ARM i running.

Podręczniki i instrukcje Companion PL/EN uaktualniono w czterech PDF-ach. Regresje oprogramowania są oddzielne od prób fizycznego ATEM-a, generatora LTC i karty przechwytującej. Przed użyciem live sprawdź na docelowym zestawie zatrzymanie przy zerze, kierunek wideo, J → L → ARM oraz pauzę K podczas uzbrojenia.

## English

The timeline now supports manual transport with J, K and L. Click a track or ruler in Camera lanes or Edit track to give it keyboard focus.

- **L** plays forward. Separate presses select 1x, 1.25x, 1.5x and 2x; further presses remain at 2x.
- **J** plays in reverse and accelerates through the same ladder. A minus sign on the speed indicates reverse direction.
- **K** pauses at the current position, retaining fractional frame phase. It does not seek or change ARM or the current switcher output.
- The first J/L after pause or a direction change starts at 1x. Holding the key does not accelerate through system key repeat.

Reverse automatically pauses at 00:00:00:00. J disarms automation and cancels queued commands, so reviewing earlier material does not replay cuts or macros. L after J does not rearm; the operator explicitly chooses ARM after preparing position. L without a preceding J preserves the current armed state.

JKL shares the timecode and timeline-follow clock. Direction/speed changes preserve fractional frame phase without seeking to a shot. Rapid presses retain each step before the clock acknowledges a command; an older acknowledgement cannot undo the latest speed. Temporary +/- adjustments preserve reverse direction.

Reference video shares the player and speed. Reverse audio is muted; forward restores the operator's preference. Codecs without continuous reverse use seeks to the clock position. This mode can be less smooth than native reverse and depends on material/computer capabilities.

Text fields, Cue list, dialogs and operator windows retain their own keyboard handling. Follow LTC, holdover and rehearsal switch REC block JKL; input monitoring alone does not. Companion remains module 0.1.0, API 0.4 / Feedback 1, with no added JKL network actions or direction/speed feedback. It displays observed ARM and running state.

Both manuals and Companion guides are updated in four PDFs. Software regressions are separate from physical ATEM, generator LTC and capture-device trials. Before live use, verify zero-boundary pause, video direction, J → L → ARM and K while armed on the intended setup.
