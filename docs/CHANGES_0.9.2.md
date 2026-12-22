# KosaEdit 0.9.2 (21)

14 października 2026. Zmiany względem 0.9.1 (20).

- **Domyślna nazwa ujęcia dla każdej kamery:** osobne pole `defaultShotTitle` zapisuje się z projektem. Puste pole oznacza aktualną nazwę kamery; własna nazwa może być wpisana lub skopiowana z listy nazw przypisanej do kamery. Zapis przyjmuje pojedynczy wiersz, zachowuje Unicode, usuwa zewnętrzne białe znaki i dopuszcza do 4096 bajtów UTF-8.
- **Nazwy nowych bloków REC:** Program, Preview i AUX używają ustawionej nazwy przy tworzeniu ujęcia. Dotyczy to również ostatniego otwartego odcinka domkniętego przez Stop REC. Zatwierdzenie nowej domyślnej nazwy podczas nagrywania obejmie jeszcze otwarty odcinek, gdy zostanie utworzony jego klocek. Istniejące ujęcia zachowują swoje nazwy.
- **Konfiguracja w dwóch miejscach:** Settings → Cameras pokazuje pola nazw; kompaktowy panel kamer ma przycisk Default shot names. Output control zawiera rozwijaną sekcję Recorded shot names. Podpis REC title pokazuje aktualnie zatwierdzoną nazwę.
- **Szkic i bezpieczny zapis:** Enter lub Save zapisuje całą nazwę jednym Undo; Escape przywraca zatwierdzoną wartość. Samo pisanie, zmiana palety lub utrata fokusu nie zmienia projektu. Pole jest dostępne podczas ARM/REC, jeśli projekt jest odblokowany. Zapis odrzuca nieaktualny projekt, usuniętą kamerę i konflikt wartości.
- **Zgodność i płynność:** starsze projekty bez nowego pola otwierają się z nazwą kamery jako domyślną. Zmiana metadanych i Undo/Redo nie rekonfigurują Conductora, wyjść ani reference video. Import nazw kamer z Companion zachowuje własne domyślne nazwy ujęć. Schemat projektu 1, Companion 0.2.0 / API 0.5 / Feedback 1 pozostają zgodne.
- **Dokumentacja PL/EN:** podręczniki opisują konfigurację i moment zastosowania nazwy, a przewodniki Companion rozróżniają nazwę kamery i nazwę nagrywanego ujęcia. Dzienniki zmian porównują 0.9.2 z 0.9.1 i zachowują historię.

Ta nazwa dotyczy ujęć timeline nagrywanych z przełączeń miksera. Nazwy plików nagrywanego obrazu/dźwięku pozostają osobną konfiguracją. [Raport testów](TEST_REPORT_0.9.2.md).

## English

Each camera now stores a project-owned default shot title for newly recorded mixer cues. An empty value follows its current camera display name; enter a custom single-line title or choose a camera-assigned preset. Enter/Save accepts one metadata Undo, Escape discards the draft, and typing or focus loss does not commit.

Settings → Cameras and Output control → Recorded shot names expose the same configuration. Program, Preview and AUX use the accepted title when a recorded interval becomes a timeline block, including the final take at Stop REC. Existing blocks retain their titles. Unlocked metadata editing remains available during ARM/REC and leaves clock, outputs and reference playback unchanged. Stale project/source/value guards and password protection apply.

Legacy projects decode without the optional field; Companion camera-name synchronization retains a custom default. This does not rename capture recordings. All six bilingual PDF references are updated; the project schema and Companion API remain unchanged. See the test report for final software evidence and physical acceptance scope.
