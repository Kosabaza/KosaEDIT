# KosaEdit 0.7.2 (11)

13 października 2026 / 13 October 2026

## Polski

J/K/L zachowuje stan uzbrojenia i steruje mikserem także podczas odtwarzania wstecz. Zmniejszono zbędną pracę interfejsu, publikowania stanu sieciowego i podglądu wideo.

### Transport i wyjścia miksera

- **J** uruchamia wstecz bez rozbrajania. Przy ARM zmiana aktywnego ujęcia wybiera zaplanowaną kamerę na przypisanych i dozwolonych Program, Preview, dodatkowych M/E i AUX przez **CUT**, bez makr. Przejścia zapisane w projekcie nie są odtwarzane w odwrotną stronę.
- **K** pauzuje dokładną pozycję zegara i zachowuje ARM. Przy uzbrojeniu wyjścia są uzgadniane z pozycją pauzy także wtedy, gdy granica ujęcia minęła od ostatniego ticku.
- **L** uruchamia naprzód. Zmiana kierunku anuluje zaległe komendy i wyrównuje wyjścia przez jednorazowy CUT bez makra; dalsze odtwarzanie naprzód wykonuje zwykłe przejścia i makra na kolejnych granicach.
- J i L nie uzbrajają automatyki rozbrojonej ani nie wznawiają stanu wstrzymania przez operatora. ARM i Resume pozostają jawnymi działaniami. Polityka wznowienia na następnym ujęciu działa wstecz na wejściu w poprzednie ujęcie, osobno dla każdej przejętej trasy. Podczas oczekiwania nie wymusza BLACK w luce na przejętej trasie.
- Luki zachowują ustawienie **Hold/BLACK**; BLACK wykonuje pojedynczy CUT przy wejściu w lukę. Wstecz przy 00:00:00:00 następuje pauza z pozostawionym ARM.

Drabinka szybkości pozostaje **1x → 1,25x → 1,5x → 2x** w obu kierunkach. Start po K albo zmiana kierunku zaczyna przy 1x. Przytrzymanie J/L nie przechodzi kolejnych kroków przez powtarzanie klawiszy. Fokus wymaga kliknięcia ścieżki lub linijki Camera lanes albo Edit track. Pola tekstowe, Cue list i dialogi zachowują klawiaturę. Follow LTC, holdover i REC przełączeń nadal blokują J/K/L; sam monitor LTC ich nie blokuje.

### Ograniczenie pracy podczas odtwarzania

- Timecode formatuje tekst przy zmianie widocznej klatki, zamiast powtarzać formatowanie na każde odświeżenie wyświetlacza. Zegar zachowuje dokładną fazę niezależnie od aktualizacji tekstu.
- Cue list pomija nadmiarowe przeładowania wierszy. Etykiety timeline pozostają stabilne podczas podążania wskaźnika, ograniczając przebudowę statycznej zawartości.
- Pełny stan sieciowy, w tym JSON, timecode i markery, jest przygotowywany poza głównym wątkiem. Jedna operacja trwa, a najwyżej najnowszy kolejny stan czeka; nie powstaje nieograniczona kolejka starych stanów.
- Podgląd wideo korzysta z dokładnej pozycji wraz z ułamkiem klatki. Seek jest łączony: najwyżej jedno żądanie trwa i jedno najnowsze czeka. Po opóźnionym zakończeniu odtwarzacz wyrównuje się do aktualnego zegara; jawny seek operatora zachowuje swoje pierwszeństwo.
- Sprawdzanie synchronizacji odtwarzacza podczas postoju jest ograniczone do **10 Hz**. Wstecz audio podglądu pozostaje wyciszone; naprzód przywraca ustawienie operatora. Kodeki bez ciągłego reverse nadal używają seek do pozycji zegara.

Zmiany ograniczają zbędną pracę, ale nie stanowią potwierdzenia konkretnego klatkażu podglądu ani opóźnienia fizycznego ATEM-a. Wyniki lokalnych regresji i pomiarów są oddzielane od odbioru sprzętowego. Przed realizacją sprawdź ARM podczas J/K/L, wszystkie przypisane trasy, luki Hold/BLACK, przejęcie operatora oraz przejście wstecz/naprzód na docelowym mikserze.

Moduł Companion pozostaje **0.1.0**, API **0.4 / Feedback 1**. J/K/L jest sterowaniem lokalnym, bez nowych poleceń sieciowych lub feedbacku kierunku/szybkości. Companion pokazuje odebrany ARM i running. Uaktualniono cztery PDF-y PL/EN.

## English

J/K/L preserves the armed state and controls the switcher during reverse playback. The release reduces redundant work in the interface, network state publication and video preview.

### Transport and switcher outputs

- **J** starts reverse without disarming. While armed, each active-shot change selects the scheduled camera on assigned and permitted Program, Preview, additional M/E and AUX outputs through **CUT**, without macros. Project transitions are not played backwards.
- **K** pauses the exact clock position and preserves ARM. While armed, outputs align to the pause position even if a shot boundary passed after the last tick.
- **L** starts forward. A direction change cancels queued commands and aligns outputs through one CUT without a macro; subsequent forward playback uses ordinary transitions and macros at the next boundaries.
- J and L do not arm disarmed automation or resume an operator pause. ARM and Resume remain explicit actions. Resume-at-next-cue takeover works in reverse on entering the previous shot, independently for each overridden route. Waiting does not force BLACK in a gap on that route.
- Gaps retain **Hold/BLACK** behavior; BLACK performs one CUT on entering a gap. Reverse automatically pauses at 00:00:00:00 while retaining ARM.

The speed ladder remains **1x → 1.25x → 1.5x → 2x** in both directions. Starting after K or changing direction begins at 1x. Holding J/L does not advance steps through key repeat. Click a track or ruler in Camera lanes or Edit track for keyboard focus. Text fields, Cue list and dialogs retain their keyboard handling. Follow LTC, holdover and rehearsal switch REC still block J/K/L; input monitoring alone does not.

### Less work during playback

- Timecode text is formatted when the visible frame changes rather than at every display refresh. Exact clock phase remains independent of text updates.
- Cue list avoids redundant row reloads. Timeline labels remain stable while following the playhead, reducing static-content rebuilds.
- Complete network state, including JSON, timecode and markers, is prepared off the main thread. One operation is active and at most the latest following state waits, preventing an unbounded backlog of stale states.
- Video preview uses the exact position including fractional frames. Seeks are coalesced: at most one is active and one latest request waits. After a delayed completion the player aligns to the current clock; an explicit operator seek retains precedence.
- Player synchronization checks while stopped are limited to **10 Hz**. Reverse preview audio stays muted; forward restores the operator's setting. Codecs without continuous reverse still use seeks to the clock position.

These changes reduce redundant work without certifying a particular preview frame rate or physical ATEM latency. Local regression and measurement results are kept separate from hardware acceptance. Before production, verify ARM through J/K/L, every assigned route, Hold/BLACK gaps, operator takeover and direction changes on the intended switcher.

Companion remains module **0.1.0**, API **0.4 / Feedback 1**. J/K/L is local control, without new network actions or direction/speed feedback. Companion displays observed ARM and running state. Four PL/EN PDFs have been updated.
