# KosaEdit 0.9.9 (31) / 2026-10-18

## PL - 0.9.9 w porównaniu z 0.9.8 (30)

Edycja timeline zyskuje schowek pojedynczych pól oraz zaznaczanie i usuwanie wielu ujęć. Companion 0.3.0/API 0.6 dodaje edycję tekstu z kontrolą poprzedniej treści, domyślne tytuły REC kamer, kroki klatka/cięcie oraz feedback zgody na edycję i zaznaczenia. Nadal obowiązują ustawione czasy, J/K/L i uprawnienia wyjść.

| Obszar | W 0.9.8 (30) | W 0.9.9 (31) |
| --- | --- | --- |
| Schowek tekstu | Kopia całego głównego ujęcia i edytory tekstu. | Menu prawego przycisku: nazwa, opis lub oba pola; tylko ujęcie docelowe i dokładna treść. |
| Zaznaczanie timeline | Jedno główne ujęcie. | Prostokąt od pustego pasa, Shift+przeciągnięcie dodaje, Shift+klik przełącza; obwódki także w gęstym podglądzie/setliście. |
| Usuwanie | Pojedyncze ujęcie. | Delete/Backspace przy fokusie timeline, Cmd+Delete albo menu zaznaczonego bloku; jedno Undo dla grupy. |
| Edycja Companion | Import etykiet kamer i sterowanie realizacją. | Nazwa/opis ujęcia z tekstu lub zmiennej; osobna akcja domyślnego tytułu przyszłych bloków REC. |
| Nawigacja Companion | Zegar, J/K/L, pozycje ujęć/markerów. | Poprzednia/następna klatka i cięcie, opcjonalnie przez całą setlistę. |
| Feedback Companion | ARM, wyjścia, ujęcia i dotychczasowe stany. | Zgoda na edycję, hasło, liczba/UUID zaznaczenia, opisy ujęć i domyślne nazwy kamer. |

### Kopiowanie tekstu bez tworzenia bloku
Kliknij źródłowe ujęcie prawym przyciskiem: Copy shot name, Copy shot description albo Copy name and description. Wklej odpowiednie pole do klikniętego ujęcia. Pojedyncze pola obsługują zwykły tekst z innych aplikacji; para używa danych KosaEdit. Unicode, akapity i pusty tekst zachowują dokładną postać. Wklejenie ma jedno Undo i zachowuje czas, wyjście, kamerę i pozostałe parametry. Zaznaczenie grupy nie rozsyła tekstu na wiele bloków. Cmd+C/V nadal kopiują całe główne ujęcie; nie dodano schowka grupy.

### Zaznaczanie i usuwanie grupy
Przeciągnij od pustego pasa ujęć w Camera lanes lub Edit track; Shift+przeciągnięcie dodaje, Shift+klik przełącza jedno ujęcie. Escape anuluje trwający prostokąt. Nagłówki, markery, reference video i gesty przesuwania/rozciągania zachowują działanie. Delete/Backspace przy fokusie timeline i Cmd+Delete usuwają zaznaczenie; menu zaznaczonego bloku oferuje Delete selected shots. Jedno Undo przywraca całą zmianę bez zmiany długości utworów i mediów. Sam wybór nie przewija. Zmiany podlegają hasłu i zgodzie na edycję przy ARM; przeciąganie bloku nadal przesuwa jedno ujęcie.


### Companion 0.3.0 i API 0.6
Zaimportuj companion-module-kosaedit-control-0.3.0.tgz; identyfikatory dotychczasowych akcji i feedbacku pozostają. Nowe akcje modułu: navigate, edit_cue i camera_default_title. Edycja tekstu rozwija zmienne Companion, pobiera aktualną tożsamość projektu/sesji dokumentu i dokładny poprzedni tekst oraz atomowo odrzuca nieaktualną zmianę. Pusty tekst świadomie czyści pole. Akcja domyślnego tytułu zmienia przyszłe nazwy REC, zachowując istniejące bloki. Edycja zachowuje zegar/media i ma jedno Undo; Save na Macu zachowuje ją w pliku. Obowiązują hasło i polityka ARM; otwieranie/zapis blokują zdalną zmianę. Nawigacja działa jak strzałki i jest blokowana przez Follow LTC/holdover oraz REC przełączeń.

Feedback dodaje editing_allowed, project_locked i cues_selected; zmienne: current_cue_notes, next_cue_notes, project_id, document_session_id, selected_cue_id, selected_cue_count i camera_N_default_shot_name. Presety obejmują kroki klatka/cięcie, bieżący/następny opis i status edycji/zaznaczenia. Nieaktualne/offline dane czyszczą wskaźniki, odrzucone polecenia nie są odtwarzane. Całe żądanie HTTP mieści teraz 2 MiB (2 097 152 bajty), przy osobnym limicie nagłówków 64 KiB. Mieści to pełne pary starej/nowej nazwy i opisu wraz ze znakami escapowanymi JSON; zbyt duże żądanie/nagłówki zwracają 413. Domyślny tytuł kamery zachowuje jeden wiersz i limit 4096 bajtów UTF-8. Nie dodano zdalnego odblokowania hasła, schowka Maca, wyboru plików, managera katalogów ani startu WAV.

### Dokumentacja i zakres kontroli
Oba podręczniki i instrukcje Companion opisują nowe gesty/skróty, dokładne ID akcji, przykłady JSON z kontrolą kontekstu, feedback i limity. Katalogi opisów 0.9.8 i wcześniejsze możliwości pozostają opisane poniżej. Wyniki regresji programowych zawiera TEST_REPORT; wydanie nie deklaruje nowych pomiarów FPS, odsłuchu ani fizycznego opóźnienia miksera. Odbiór sprzętowy pozostaje osobną próbą.




---

## EN - 0.9.9 compared with 0.9.8 (30)

Timeline editing gains field-only clipboard commands and multi-shot selection/deletion. Companion 0.3.0/API 0.6 adds guarded text editing, camera default recorder titles, frame/cut navigation and feedback for editing permission and the current selection. Existing show timing, J/K/L and output permissions remain in force.

| Area | In 0.9.8 (30) | In 0.9.9 (31) |
| --- | --- | --- |
| Text clipboard | Complete primary-shot copy/paste and text editors. | Right-click copy/paste of name, description or both; destination shot only, exact text preserved. |
| Timeline selection | One primary shot. | Empty-lane marquee, Shift+drag to add, Shift+click to toggle; visible outlines in dense and whole-setlist views. |
| Delete | Single shot. | Delete/Backspace with timeline focus, Cmd+Delete or selected-shot context menu; one Undo for the batch. |
| Companion editing | Display-name imports and operational controls. | Cue name/description edits from text or variables; separate camera-default-title edit for future REC blocks. |
| Companion navigation | Clock, J/K/L and absolute cue/marker seeking. | Previous/next frame and previous/next cut, optionally across the setlist. |
| Companion feedback | ARM, outputs, cues and established status. | Edit permission, password lock, selection count/primary UUID, cue descriptions and camera default titles. |

### Copy text without creating a shot
Right-click a source shot: Copy shot name, Copy shot description or Copy name and description. Paste the matching field into the clicked destination. Individual fields accept plain text from other applications; both fields together use KosaEdit's typed pair. Unicode, line breaks and empty text stay exact. One accepted paste creates one Undo and leaves timing, route, camera and unrelated parameters unchanged. Multiple selection does not fan the paste out. Cmd+C/V continue to copy/paste the complete primary shot; group clipboard operations are not added.

### Select and remove a group
Drag from empty shot-lane space in Camera lanes or Edit track; Shift+drag adds, Shift+click toggles one shot. Escape cancels an in-progress marquee. Headers, markers, reference video and shot move/trim surfaces keep their existing interactions. Delete/Backspace with timeline focus and Cmd+Delete remove the selection; a selected block's menu offers Delete selected shots. One Undo restores the complete edit without changing song duration or media timing. Selection alone does not seek. Password protection and armed-editing permission govern changes; body dragging continues to move one shot.


### Companion 0.3.0 and API 0.6
Import companion-module-kosaedit-control-0.3.0.tgz; existing action and feedback IDs remain stable. New module actions are navigate, edit_cue and camera_default_title. Text actions expand Companion variables, obtain fresh project/document-session identity and exact previous text, and reject stale edits atomically. Empty text deliberately clears a field. The camera-default action changes future REC titles while retaining already created blocks. Edits preserve clock/media state and create one Undo; Save on the Mac retains them. Project password/armed-editing rules apply; opening/saving prevents the remote edit. Navigation uses arrow rules and is blocked by Follow LTC/holdover and switch-change REC.

Feedback adds editing_allowed, project_locked and cues_selected; variables add current_cue_notes, next_cue_notes, project_id, document_session_id, selected_cue_id, selected_cue_count and camera_N_default_shot_name. Presets provide frame/cut steps, current/next notes and edit/selection status. Stale/offline state clears indicators; rejected commands are not replayed. The complete HTTP request now permits 2 MiB (2,097,152 bytes), with a separate 64 KiB header limit. This accommodates full-size old/new name and description pairs, including JSON escaping; oversized requests/headers return 413. Camera defaults remain one line with a 4096-byte UTF-8 limit. No remote password unlock, desktop clipboard, file selection, catalog manager or WAV start is added.

### Documentation and validation scope
Both manuals and Companion guides include the new mouse/keyboard workflows, exact action IDs, guarded JSON examples, feedback and limits. The 0.9.8 description catalogs and all earlier workflows remain documented below. Software regression results are recorded in TEST_REPORT; this release does not claim new FPS figures, listening results or physical switcher latency measurements. Hardware acceptance remains a separate rehearsal.


