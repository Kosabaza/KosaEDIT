# KosaEdit 0.10.0 (33) / 2026-10-18

## 0.10.0 w porównaniu z 0.9.10 (32)

Nowe centrum opisywania ujęć przyspiesza przygotowanie timeline: łączy wyszukiwanie opisów przy bloku, pracę po kolei, zbiorcze zmiany, kreator instrukcji, ulubione i kolejkę brakujących opisów. Edycja metadanych zachowuje odtwarzanie i sterowanie mikserem.

| Obszar | W 0.9.10 (32) | W 0.10.0 (33) |
| --- | --- | --- |
| Wstawianie opisu | Menu list przypisanych do kamery i ręczny tekst. | Wyszukiwanie list, ulubionych i ostatnich wyborów; paleta przy bloku z klawiaturą. |
| Praca nad utworem | Oddzielne otwieranie kolejnych ujęć. | Tryb Sequential: zapis i następne ujęcie, fokus w opisie, bez seek. |
| Wiele ujęć | Wklejanie opisu dotyczyło jednego bloku. | Batch zmienia nazwę i/lub opis grupy atomowo z jednym Undo. |
| Biblioteka instrukcji | Pełne gotowe opisy na listach. | Kreator Subject, Shot size, Movement, Notes z własnymi bankami projektu. |
| Skróty | Nawigacja i dotychczasowa edycja timeline. | Konfigurowalne modyfikatory D/E/P i slotów ulubionych 1-9. |
| Powtarzalne kadry | Kopiowanie tekstu przez schowek. | Jedno polecenie kopiuje wcześniejszy opis tej kamery w utworze. |
| Kontrola przygotowania | Ręczne wyszukiwanie braków. | Kolejka braku opisu, roboczych nazw i flag kontroli z postępem i filtrami. |
| Companion | Moduł 0.3.0 / API 0.6. | Moduł 0.4.0 / API 0.7: ulubione, wcześniejszy opis, flagi i kolejka z feedbackiem. |

Domyślnie Cmd+Shift+D otwiera paletę, Cmd+Shift+E centrum opisów, Cmd+Shift+P kopiuje wcześniejszy opis, a Cmd+Control+1-9 stosuje slot ulubionego. Skróty działają z fokusem na timeline; pola tekstowe zachowują zwykłe pisanie. Zaznacz wszystkie ujęcia kamery w utworze z menu ujęcia, aby szybko nadać wspólną instrukcję.

Ulubione z przypisaniem do kamer, ostatnie wybory, banki zwrotów i flagi kontroli zapisują się w `.kosaedit`, odzyskiwaniu i historii. Starsze projekty pozostają zgodne. Zmiany list/ulubionych nie zmieniają zapisanych opisów ujęć. Blokada projektu i zasady edycji przy ARM obowiązują także nowe narzędzia i akcje zdalne. Zmienione cele/sesje są odrzucane bez częściowego zapisu.

Nowe widoki przeliczają katalogi/kolejkę przy zmianie danych lub filtrów. Aktualizacje zegara i cięcia miksera nie przebudowują indeksu opisów. Zbiorcze opisy i Undo/Redo nie wysyłają nowego planu do Conductor, nie przewijają ani nie przeładowują mediów. Raport testów rozdziela regresje programowe i odbiór fizyczny; nie deklarujemy nowych pomiarów FPS ani opóźnienia sprzętu.

## 0.10.0 compared with 0.9.10 (32)

The new shot description workspace speeds timeline preparation with an anchored search palette, consecutive-shot editing, atomic batch changes, an instruction composer, favorites and a review queue. Metadata editing preserves playback and switcher control.

| Area | In 0.9.10 (32) | In 0.10.0 (33) |
| --- | --- | --- |
| Description entry | Camera-assigned list menus and manual text. | Search assigned lists, favorites and recents in a keyboard palette beside the block. |
| Song workflow | Open each shot separately. | Sequential mode saves/advances with editor focus and no seek. |
| Multiple shots | Context text paste affects one block. | Batch replaces names and/or descriptions atomically with one Undo. |
| Instruction library | Complete descriptions in lists. | Subject, Shot size, Movement, Notes composer with project phrase banks. |
| Shortcuts | Existing timeline navigation and editing. | Configurable modifier groups for D/E/P and favorite slots 1-9. |
| Repeated framing | Copy text via the clipboard. | One command copies the previous described shot of the same camera/song. |
| Preparation review | Find incomplete instructions manually. | Missing descriptions, working names and manual review flags with filters/progress. |
| Companion | Module 0.3.0 / API 0.6. | Module 0.4.0 / API 0.7: favorites, previous text, review flags and queue feedback. |

Defaults are Cmd+Shift+D for the palette, Cmd+Shift+E for the workspace, Cmd+Shift+P for previous camera text, and Cmd+Control+1-9 for favorite slots. Commands require timeline focus; text fields keep native input. Select this camera's shots in song from a block's menu to apply a shared instruction quickly.

Camera assignments, favorites, recents, phrase banks and review flags persist in `.kosaedit`, recovery and history. Older files remain compatible. Later library edits do not rewrite existing shot text. Password and armed-editing rules also govern the new tools and remote actions; stale sessions/targets are rejected without partial edits.

Description indexes and queues refresh for data/filter changes, not clock ticks or switcher cuts. Batch text editing and Undo/Redo do not submit a new schedule, seek or reload media. The test report distinguishes software regressions from physical acceptance and makes no new FPS or hardware-latency claim.
