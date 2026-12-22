# KosaEdit 0.11.1 (36) - 2026-10-18

## Polski

Wydanie poprawia pracę w Shot description workspace: nawigacja śledzi wybrane ujęcie, a widoczne menu udostępniają nazwy i pełne opisy z list projektu. Zachowuje dotychczasowe usprawnienia płynności, historii projektu i montażu.

| Obszar | W 0.11.0 (35) | W 0.11.1 (36) |
| --- | --- | --- |
| Queue / Sequential | Wybór i Previous/Next zmieniały samo zaznaczenie. | Wybór, Previous/Next i przejście po Apply and next ustawiają playhead na początku ujęcia we właściwym utworze. |
| Biblioteki tekstów | Szkic centrum opisów wymagał ręcznego wpisywania lub innych narzędzi. | Choose a shot name i Choose a shot description przy polach szkicu korzystają z przypisań do kamery. |
| Wielowierszowy opis | Wybór z biblioteki nie był bezpośrednio dostępny w tym widoku. | Pełny tekst z akapitami trafia do szkicu; Save / Enter zatwierdza. |
| Batch | Ręczne zastępowanie tekstów grupy. | Menu proponują wyłącznie listy wspólne dla wszystkich zaznaczonych kamer. |
| Ochrona pracy na żywo | Zwykłe zasady seek i uprawnień. | Te same zabezpieczenia chronią nową nawigację; Follow pozostaje w wybranym stanie. |

### Szybki przebieg pracy
Otwórz Timeline > Shot description workspace. W Queue lub Sequential wybierz ujęcie: dozwolona nawigacja ustawi wskaźnik na jego początku, także przy zmianie utworu. Wybierz Choose a shot name i Choose a shot description albo wpisz tekst ręcznie. Sam wybór w menu uzupełnia szkic i nie przewija. Save / Enter zapisuje tekst; Apply and next zapisuje i przechodzi dalej. Previous/Next jest nawigacją, więc niezapisany szkic zapisz wcześniej.

W Batch zaznacz pola do zmiany i wybierz tekst z list dostępnych każdej kamerze grupy. Wpisy są kopiowane jako zwykły tekst: późniejsza zmiana biblioteki nie przepisuje ujęć. Biblioteki otwiera Timeline > Manage shot name lists… lub Manage shot description lists…; Description lists… w centrum opisów otwiera bibliotekę opisów. Brak wspólnej listy nie usuwa projektu ani ręcznej edycji.

### Zabezpieczenia i zgodność
Follow LTC / holdover, zapis przełączeń REC, blokada projektu, blokady torów oraz zasady edycji pod ARM nadal obowiązują. Nawigacja nie zatrzymuje LTC/REC, nie nadaje zgody na edycję ani nie wymusza Follow. Pod ARM działa zwykła polityka seek: dozwolone przestawienie może wpłynąć na sterowane wyjścia. Sam zapis tekstu, Batch, Favorites, Composer i kopiowanie poprzedniego opisu nie żądają seek.

Schemat projektu 1, moduł Companion 0.4.0, API 0.7 i Feedback 1 pozostają bez zmian. Listy nadal zapisują się z projektem. Sześć podręczników/dzienników PDF PL/EN ma oznaczenie 0.11.1 (36); przewodnik Companion zachowuje zgodne funkcje. Wyniki testów oprogramowania opisuje osobny raport wydania, a walidacja sprzętowa wymaga docelowego zestawu. Wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia miksera.

## English

This release improves Shot description workspace: navigation follows the selected shot, and visible menus expose titles and complete descriptions from project lists. Existing timeline performance, project-history and editing improvements remain.

| Area | In 0.11.0 (35) | In 0.11.1 (36) |
| --- | --- | --- |
| Queue / Sequential | Selection and Previous/Next changed editing selection only. | Selection, Previous/Next and advancing after Apply and next place the playhead at the shot start in its owning song. |
| Text libraries | The workspace draft required typing or other tools. | Choose a shot name and Choose a shot description beside the draft fields use camera assignments. |
| Multiline descriptions | Direct library selection was unavailable in this view. | The complete text with paragraph breaks fills the draft; Save / Enter accepts it. |
| Batch | Manual replacement of the group's text. | Menus offer only lists shared by every camera represented in the selection. |
| Live-work protection | Ordinary seek and editing permissions. | The same safeguards protect navigation; Follow retains its chosen state. |

### Quick workflow
Open Timeline > Shot description workspace. In Queue or Sequential, select a shot: permitted navigation moves to its start, including a change of song. Use Choose a shot name and Choose a shot description, or enter text manually. A menu selection only fills the draft and does not seek. Save / Enter accepts the text; Apply and next saves and advances. Previous/Next is navigation, so save an unfinished draft first.

In Batch, enable the fields to replace and select text from lists available to every camera in the group. Entries are copied as ordinary text: later library changes do not rewrite shots. Use Timeline > Manage shot name lists… or Manage shot description lists… to manage the libraries; Description lists… in the workspace opens the description library. The absence of a shared list does not remove project data or manual editing.

### Safeguards and compatibility
Follow LTC / holdover, switch-change REC, project protection, lane locks and armed editing rules remain. Navigation does not stop LTC/REC, grant editing permission or force Follow on. Under ARM, normal seek policy applies: an allowed seek can affect controlled outputs. Saving text alone, Batch, Favorites, Composer and copying the previous description do not request a seek.

Project schema 1, Companion module 0.4.0, API 0.7 and Feedback 1 remain unchanged. Lists are still saved with the project. Six bilingual PDF manuals/guides/changelogs carry 0.11.1 (36); the Companion guide retains its compatible functions. Software test results belong to the separate release report; physical acceptance needs the target hardware. This release does not claim new FPS or physical-switcher latency measurements.
