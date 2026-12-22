# KosaEdit 0.9.0 (19)

14 października 2026. Zmiany względem 0.8.5 (18).

- Widoki operatora i reżysera: projektowe sekcje, kolejność, presety, informacje kart, rozmiar tekstu i konfiguracja timeline. Widok jednej kamery i wszystkich nadchodzących kamer działa w aplikacji i na stronie operatora.
- Timeline: przeciąganie pionowe zmienia kamerę, poziome czas. Magnes do wskaźnika jest niezależny od magnesu sąsiadów. Q/W przycinają z przesunięciem, Option-Q/W bez przesunięcia. Zakres obejmuje bieżący utwór albo wybrane wyjście. Kolejne utwory zachowują absolutne timecody.
- Cmd-C/V kopiują całe ujęcia w tym samym projekcie; kolizje i pozycje poza utworem są odrzucane. Cmd-N dodaje ujęcie, Cmd-Shift-N tworzy projekt. Pola tekstowe zachowują natywne kopiowanie.
- Dwuklik nazwy/opisu ujęcia w Inspectorze, Edit shot i Cue list otwiera szybką edycję. Enter zapisuje, Escape anuluje. Tekstowy Undo/Redo nie przeładowuje reference video ani zegara.
- Capture: H.264, HEVC, ProRes 422; jakość, kanały źródła/stereo/mono, rozdzielczość kamery/USB, limity dysku/sygnału/czasu, diagnostyka i finalizacja odebranego fragmentu. Nagrywanie obrazu/dźwięku pozostaje niezależne od REC przełączeń.
- Wirtualny mikser: 1–4 M/E i 0–64 AUX. Wybór kafelków statusu pozostaje niezależny od zgód sterowania i monitorowania REC.
- Ochrona edycji hasłem: hasło nie jest zapisywane wprost, projekt otwiera się zablokowany, odtwarzanie i sterowanie pozostają dostępne. Blokada obejmuje także import nazw z Companion. Nie jest to szyfrowanie pliku; starsza aplikacja lub ręczna edycja pliku może ominąć ochronę.
- Większe przyciski minimalizacji i maksymalizacji/przywracania okna.
- Przepisane pełne podręczniki PL/EN, przewodniki Companion i dzienniki zmian. Spisy treści, zakładki PDF, diagramy, osiem obrazów rzeczywistych widoków oraz rozdział praktycznej pracy ze skrótami.

Q/W zachowują rozróżnienie ripple/regular trim opisane w [oficjalnej dokumentacji Adobe](https://helpx.adobe.com/ph_fil/premiere-pro/how-to/dynamic-trimming.html). W pojedynczym referencyjnym klipie wideo nie można globalnym ripple wyciąć środkowego fragmentu bez podziału medium; osobne audio utworu także nie obsługuje tego trybu. Aplikacja odrzuca taki edit z informacją; dostępny jest zakres pojedynczego wyjścia albo zwykły trim.

[Raport testów i ograniczenia](TEST_REPORT_0.9.0.md). Schemat projektu 1, Companion 0.2.0, API 0.5 i Feedback 1 pozostają zgodne. Przed uruchomieniem nowego pakietu zapisz pracę w działającej aplikacji.

## English

Project-owned Operator/Director layouts, vertical camera moves, playhead snapping, Q/W ripple and Option-Q/W regular trim, typed shot clipboard and new-shot Cmd-N. Native quick title/notes editing consumes Enter/Escape; metadata history retains media/clock identity. Capture recording adds codecs, audio layouts, input resolution, disk/signal/duration limits and diagnostics. Virtual topology is configurable independently from status display, output ownership and rehearsal monitoring. Password protection guards editing and Companion name imports; it does not encrypt the project file or stop operational transport. Main-window controls have larger targets. Full bilingual PDF references include linked contents, bookmarks, diagrams and actual demonstration UI screenshots.

See the test report for software results and physical acceptance still required. Later songs retain absolute timecodes after ripple. Interior removal from a single linked reference-video segment and song audio cannot be globally rippled; route-only and regular trim remain available.
