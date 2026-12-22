# KosaEdit 0.9.8 (30)

16 października 2026. Poprzednia kompilacja: 0.9.7 (29).

## Polski

- Listy opisów ujęć zapisują się w projekcie obok list nazw. Każda lista może być wspólna dla wszystkich kamer, przypisana jednej lub kilku kamerom albo pozostawiona bez przypisania.
- Menedżer pozwala dodawać, nazywać, duplikować, usuwać i porządkować listy oraz dodawać, edytować, usuwać i porządkować opisy. Jeden wpis może zawierać wiele wierszy i akapitów. Puste i powtarzające się wpisy są usuwane przy zapisie.
- Szybki wybór opisu i ręczna edycja są dostępne w pełnym edytorze ujęcia, małym edytorze przy timeline, Inspectorze i Cue view. Zmiana kamery odświeża dostępne dla niej listy.
- W Cue view użyj menu **Assign description / Przypisz opis** albo **Edit description… / Edytuj opis…**. Dwuklik kolumny Notes zachowuje edycję inline; menu pola pozwala wybrać tekst do szkicu. Enter zapisuje, Escape anuluje.
- Wybranie wpisu kopiuje cały opis do ujęcia. Zmiana lub usunięcie listy zachowuje wcześniej zapisane opisy. Ujęcie nadal przekazuje swój opis operatorom i do istniejącego feedbacku/eksportu.
- **Timeline → Manage shot description lists… / Zarządzaj listami opisów ujęć…** oraz **Preferences → Project / Cameras** otwierają zarządzanie listami. Zmiany list są zatwierdzane jednym zapisem i obsługują Undo/Redo. Sprawdzane są uprawnienia edycji, blokada projektu i aktualność dokumentu.
- Projekt obsługuje do 128 list, po 512 opisów; nazwa listy ma do 80 znaków, opis do 4096 znaków i 65 536 bajtów UTF-8. Starsze projekty otwierają się z pustą biblioteką opisów; schemat pliku pozostaje 1.
- Poprawiono eksport CSV opisów zawierających pojedynczy znak LF/CR. Historia metadanych po zmianie ochrony hasłem zachowuje odtwarzanie i aktualne hasło, bez zbędnej rekonfiguracji schedulera i mediów.
- Uzupełniono podręczniki i dzienniki zmian PL/EN w PDF. Companion 0.2.0 / API 0.5 pozostają bez zmian; nie dodano zdalnego zarządzania biblioteką opisów.

## English

- Project-specific shot description lists accompany the existing name lists. Assign each list to one camera, several cameras, all cameras, or leave it unassigned.
- The manager supports creating, naming, duplicating, deleting and reordering lists, plus creating, editing, deleting and reordering descriptions. An entry may contain multiple lines and paragraphs; empty and duplicate entries are removed on save.
- Full shot editing, the small timeline editor, Inspector and Cue view offer both camera-specific description selection and manual text entry. Changing the camera refreshes the available lists.
- In Cue view, use **Assign description** or **Edit description…**. Double-click Notes for inline editing and use the field menu to fill its draft from a list. Enter saves; Escape cancels.
- Choosing an entry copies its complete text into the shot. Later list edits or deletion preserve existing shot notes. The shot's notes remain available to operators and existing feedback/export paths.
- Open **Timeline → Manage shot description lists…** or **Preferences → Project / Cameras**. List edits are local drafts until a single Save and support Undo/Redo, edit permissions, project protection and document-context checks.
- Limits: 128 lists, 512 descriptions per list, 80-character list names, 4096 characters and 65,536 UTF-8 bytes per description. Older projects open with an empty description catalog; project schema remains 1.
- Fixed CSV quoting of notes with an individual LF/CR. Metadata Undo/Redo after password protection changes preserves playback and the current protection record without unnecessary scheduler/media reconfiguration.
- Updated the PL/EN manuals and changelog PDFs. Companion 0.2.0 / API 0.5 remain unchanged; this release does not add remote catalog management.

[Weryfikacja / Verification](TEST_REPORT_0.9.8.md).
