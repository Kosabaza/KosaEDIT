# KosaEdit 0.8.4 (17)

14 października 2026 / 14 October 2026

## Polski

**Rozciąganie ujęć myszką:** większe, widoczne uchwyty oraz kursor poziomej zmiany rozmiaru. Prawa krawędź zmienia koniec i zachowuje początek; lewa zmienia początek i zachowuje koniec. Środek nadal przesuwa cały blok. Podgląd pokazuje długość w klatkach i TC oraz zachowuje właściwe zakotwiczenie. Krótkie bloki mają prawy uchwyt; przybliż `+`. Jeśli nadal są zbyt wąskie na lewy uchwyt, wydłuż je prawą krawędzią albo edytuj początek w Inspector. W widoku przeglądu całej realizacji również przybliż przed edycją krawędzi. Escape anuluje przeciąganie krawędzi.

Magnes i snap do rytmu pozostają. Przeciąganie nie przekracza granic utworu, kolizji na tym samym wyjściu ani minimum jednej klatki. Program/Preview/AUX pozostają niezależne. Wydłużenie samego utworu nadal wymaga jawnej długości w Inspector lub Add/Edit shot. Przy puszczeniu myszy ponownie sprawdzane są projekt, ujęcie, granice, aktualni sąsiedzi i blokada edycji. Jedna zatwierdzona zmiana to jeden Undo; odrzucony albo anulowany gest nie zapisuje częściowych zmian.

**Ostatnia ikona:** pakiet używa ostatniego zaakceptowanego PNG 3D, w wariancie zmniejszenia o około 10%. Build zawsze eksportuje ICNS z tego pliku i dołącza go do pakietu. Nie zmieniono zaakceptowanego projektu graficznego.

**Dzienniki zmian PL/EN:** osobne PDF-y opisują różnice 0.8.4 względem 0.8.3 oraz 0.8.3 względem 0.8.2. Są dołączone do aplikacji i dostępne w menu Documentation. Starsze podręczniki 0.8.3 i instrukcje Companion pozostają dostępne; dziennik opisuje uzupełnienia tej wersji.

Companion pozostaje 0.2.0 / API 0.5 / Feedback 1. Projekt zachowuje ten sam schemat. Zachowano stałe tempo odsłuchu, dokładną długość wpisywaną w klatkach oraz wszystkie ustawienia projektu.

## English

**Mouse shot trimming:** larger visible grips and a horizontal-resize cursor. The right edge changes the end while retaining the start; the left changes the start while retaining the end. The body still moves the entire block. Live preview shows frames and TC and retains the correct anchor. Short blocks show the right grip; zoom in with `+`. If they remain too narrow for a left grip, extend them with the right edge or edit the start in Inspector. Zoom in from the full-show overview before editing edges. Escape cancels edge dragging.

The magnet and beat snapping remain available. Dragging is limited by song boundaries, same-output collisions and the one-frame minimum. Program/Preview/AUX remain independent. Extending the song itself still requires an explicit duration in Inspector or Add/Edit shot. Releasing the mouse rechecks project, shot, bounds, current neighbours and the edit lock. One committed change creates one Undo; rejected or cancelled gestures do not leave partial edits.

**Latest icon:** the package uses the last approved 3D PNG in the version reduced by approximately 10%. Building always exports the ICNS from this master and includes it in the package. The approved design is retained.

**PL/EN changelogs:** separate PDFs compare 0.8.4 with 0.8.3 and 0.8.3 with 0.8.2. They are bundled and available in the Documentation menu. The existing 0.8.3 manuals and Companion guides remain available; the changelog describes this release's additions.

Companion remains 0.2.0 / API 0.5 / Feedback 1. The project schema is unchanged. Exact reference playback speed, typed frame duration and all project settings are retained.
