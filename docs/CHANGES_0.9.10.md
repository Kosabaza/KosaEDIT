# KosaEdit 0.9.10 (32) / 2026-10-18

## 0.9.10 w porównaniu z 0.9.9 (31)

Zapis przełączeń zachowuje teraz prawidłowe źródła miksera brakujące w projekcie. Domknięty odcinek Program, Preview lub AUX może automatycznie dodać SuperSource albo inne wejście zgłoszone przez SDK jako kamerę i zapisać ujęcie z rzeczywistym mapowaniem. Wcześniejsze kamery i własne tytuły REC pozostają.

| Obszar | W 0.9.9 (31) | W 0.9.10 (32) |
| --- | --- | --- |
| Niezmapowane wejście REC | Odcinek był pomijany z informacją o braku mapowania. | Znane wejście SDK staje się kamerą wraz z poprawnym domkniętym odcinkiem. |
| SuperSource i źródła wewnętrzne | Wymagały wcześniejszego mapowania projektu. | Automatyczne dodanie zgłoszonych SuperSource 1/2, odtwarzaczy, generatorów, BLACK input 0, M/E/wewnętrznych i fizycznych. |
| Tożsamość i powtórzenia | Nagranie korzystało z istniejącego mapowania. | Pierwszy wolny dodatni ID projektu i zachowane input ID; jedno wejście jest współdzielone przez odcinki/wyjścia. |
| Opóźnione/końcowe aktualizacje | Brak mapowania mógł pominąć odcinek. | Odcinek przenosi opis wejścia, także przy końcowym domknięciu i opóźnionym/wyczyszczonym stanie UI. |
| Historia projektu | Ujęcia REC obsługiwały Undo i zapis. | Nowa kamera z ujęciami tworzy jeden krok, zapisywany/odzyskiwany w schema 1. |
| Companion | Moduł 0.3.0 / API 0.6 / Feedback 1. | Ta sama paczka/akcje/schemat; nowe kamery są widoczne przez dotychczasowe sources i feedback wyjść. |

### Nagranie odcinka SuperSource
Przygotuj utwór obejmujący TC, połącz mikser i sprawdź, czy zgłasza wymagane wejście. W Output control > Record changes wybierz Program, Preview i/lub AUX. Uruchom REC, wybierz SuperSource na obserwowanym wyjściu, następnie przełącz na inne źródło lub Stop REC. Dopiero domknięty odcinek przecinający utwór tworzy blok i brakującą kamerę. Sam start REC jej nie dodaje.

Przykład: przy 40 zmapowanych kamerach fizycznych nagranie SuperSource może utworzyć CAM 41 z rzeczywistym input ID. Kolejne odcinki Program/Preview/AUX korzystają z tej kamery. Automat nie ma limitu liczby 40 kamer; ręczne Add camera zachowuje ograniczenie 40. Wcześniejsze mapowanie utrzymuje nazwę i własny tytuł REC. Nowa nazwa pochodzi z prawidłowej długiej nazwy SDK, do 256 znaków / 4096 bajtów UTF-8, dalej z krótkiej albo Input <input ID>. Po dodaniu można normalnie nazwać kamerę i przypisać katalogi nazw/opisów.

### Jedna zmiana i granice nagrania
Kamera powstaje tylko wraz z poprawnym odcinkiem: puste, ujemne/przepełnione, poza utworem, zablokowane lub nieaktualne zdarzenia dokumentu nie pozostawiają pustych wpisów. Nieznane wejście bez zapisanego opisu SDK/aktualnego połączonego stanu pozostaje diagnostyką. Odcinek może być przycięty do właściwych utworów, z jednym mapowaniem i jednym Undo dla przyjętej operacji. Save/odzyskiwanie i ponowne otwarcie zachowują zwykłe CameraSource bez zmiany schematu projektu.

Opis wejścia jest przenoszony razem z nagranym odcinkiem. Końcowe domknięcie zachowuje źródło mimo opóźnionej publikacji UI lub czyszczenia po rozłączeniu. Automat nie tworzy źródeł z nieznanego stanu rozłączenia, nie importuje hurtowo nieużytych wejść SDK i nie wysyła zmian konfiguracji miksera. SuperSource oznacza wybór złożonego wyjścia; osobne pola obrazu, parametry keyera i animacja nie są rejestrowane.

### Zgodność Companion i zakres kontroli
Moduł 0.3.0, API 0.6 i Feedback 1 pozostają. Dotychczasowe record-start/record-stop obsługują poprawiony lokalny zapis. Nowe kamery pojawiają się w sources i feedbacku nazw wyjść. Automatyczne presety Program nadal obejmują pierwszych 40 źródeł projektu; dla wyższego ID, np. 41, ręcznie skonfiguruj Route camera i odpowiadający feedback wyjścia. Synchronizacja nazw nadal przyjmuje do 40 wpisów na żądanie. Argument kamery oznacza ID projektu, nie fizyczne input ID.

Regresje programowe obejmują rozpoznawanie źródeł, domknięte odcinki, zapis/Undo AppStore, stare dokumenty i niezależne Program/Preview/AUX. Dokładne wyniki zawiera raport wydania. Testy nie sterowały fizycznym mikserem; routing modelu, czas i kompozycja SuperSource wymagają próby realizacyjnej. Wydanie nie podaje nowych pomiarów FPS ani opóźnienia sprzętowego. Schowek pól, Shift/prostokąt, usuwanie grupy, J/K/L i edycja Companion z kontrolą treści pozostają opisane i dostępne.



## 0.9.10 compared with 0.9.9 (31)

Switch-change recording now retains valid switcher sources that were missing from the project. A completed Program, Preview or AUX take can automatically add SuperSource or another SDK-reported input as a camera, then record its cue with the real input mapping. Existing cameras and custom recorder titles are preserved.

| Area | In 0.9.9 (31) | In 0.9.10 (32) |
| --- | --- | --- |
| Unmapped recorded input | The take was skipped and reported as unmapped. | A known SDK input becomes a camera together with an accepted completed take. |
| SuperSource and internal inputs | Required a project mapping prepared beforehand. | Auto-registration covers reported SuperSource 1/2, media players, generators, BLACK input 0, M/E/internal and physical sources. |
| Identity and repeated uses | Recording depended on existing camera/input mapping. | First unused positive project ID, real input ID retained; the same input is reused across takes/routes. |
| Delayed/final recorder updates | A missing mapping could lose its take. | The interval carries its input description, including final closure with a delayed/cleared UI snapshot. |
| Project history | Existing recorded shots were Undoable and saved. | A new camera and its recorded cues form one edit, saved/recovered in schema 1. |
| Companion | Module 0.3.0 / API 0.6 / Feedback 1. | Same package/actions/schema; accepted new cameras appear through existing sources/output feedback. |

### Record a SuperSource take
Prepare a song covering the TC, connect the switcher and confirm that it reports the required input. In Output control > Record changes select the intended Program, Preview and/or AUX routes. Start REC, select SuperSource on an observed output, then switch away or Stop REC. Only the completed interval intersecting a song creates its cue and any missing camera. Starting REC alone does not create that camera.

For example, with 40 physical cameras mapped, a SuperSource take can add CAM 41, mapped to the real SuperSource input. Later Program/Preview/AUX takes reuse it. Auto-registration has no 40-camera count cap; manual Add camera retains its 40-camera guard. An existing input mapping keeps its label and custom default REC title. New labels use a valid SDK long name, bounded to 256 characters / 4096 UTF-8 bytes, otherwise a valid short name or Input <input ID>. Rename and assign title/description catalogs normally after registration.

### Atomic edits and recording boundaries
Source creation happens only with an accepted take: empty, negative/overflowing, out-of-song, protected or stale-document callbacks do not leave unused cameras. Unknown inputs absent from the captured SDK description/current connected snapshot remain diagnostic. An interval can be clipped into its eligible songs, with one source mapping and one Undo for the accepted operation. Save/recovery and reopening retain these ordinary CameraSource entries without a new project schema.

The input description travels with the recorded interval, so final closure can use the correct source despite delayed UI publication or disconnection cleanup. This does not invent a source during unknown disconnected state, bulk import unused SDK inputs or send configuration writes to the mixer. SuperSource recording captures selection of the composed output; individual boxes, keyer settings and animation are not recorded.

### Companion compatibility and verification
Module 0.3.0, API 0.6 and Feedback 1 remain unchanged. Existing record-start/record-stop trigger the improved local recorder. Newly accepted cameras appear in sources and existing output-name feedback. Automatic Program camera presets still cover the first 40 project sources; configure Route camera and its matching output feedback manually for a higher project camera ID, such as 41. Camera-name synchronization still accepts up to 40 entries per request. Physical input IDs are not the camera argument.

Software regression checks cover source resolution, completed recorder intervals, AppStore persistence/Undo, stale documents and independent Program/Preview/AUX. The release test report gives exact results. No physical mixer was controlled for these checks; model routing, timing and SuperSource composition require a production rehearsal. This release makes no new FPS or hardware-latency claim. Existing field clipboard, Shift/marquee selection, batch deletion, J/K/L and guarded Companion text editing remain available and documented.



