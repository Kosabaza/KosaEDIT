# KosaEdit 0.9.1 (20)

14 października 2026. Zmiany względem 0.9.0 (19).

- **Q/W z reference video:** przycinanie z przesunięciem dotyczy ujęć i markerów. Utwór z przypisanym wideo zachowuje początek i długość; klip, jego pozycja, In/Out, ścieżki, metadane i proxy pozostają bez zmian. Dzięki temu wideo może odtworzyć się do dotychczasowego końca. Dotyczy to także legacy `videoPath`, niedostępnego pliku, MXF bez rozpoznanych metadanych oraz wideo z osobnym audio.
- **Szybki edytor przy ujęciu:** dwuklik korpusu lub krawędzi klocka otwiera małe okno w miejscu kliknięcia. Dostępne są nazwa ręczna lub z projektowej listy, opis, kamera, wyjście, TC początku i długość w klatkach. Enter zapisuje wszystkie pola jako jeden krok Undo; Escape, Cancel lub klik poza oknem odrzuca szkic. Shift+Enter dodaje wiersz opisu. Przycisk **Full editor…** przekazuje szkic do pełnego edytora.
- **Wszystkie widoki timeline:** szybka edycja działa w Camera lanes, Edit track, całej setliście i gęstym przeglądzie. W przeglądzie wybrane jest rzeczywiste ujęcie pod myszą. Częściowo widoczne długie ujęcie otwiera edytor przy kliknięciu w widoczną część.
- **Klawiatura w edytorze:** nazwa otrzymuje fokus po otwarciu. J/K/L, strzałki i Cmd-C/V w polach edytują tekst. Paleta nazw aktualizuje także aktywne pole, więc Enter zapisuje wybraną nazwę. Nieaktualny szkic po zmianie projektu/ujęcia, blokadzie albo zmianie FPS jest odrzucany.
- **Dokumentacja PL/EN:** podręczniki, przewodniki Companion i dzienniki zmian opisują nowe zachowanie, procedurę szybkiej edycji i skróty, z ilustracją edytora oraz diagramem Q/W.

Zakres **Selected output only** nadal pozostawia pozostałe wyjścia, markery, długość utworu i media bez zmian. Utwór bez reference video skraca się jak wcześniej; samodzielne reference audio zachowuje dotychczasowe ograniczenie globalnego ripple. Można użyć zakresu pojedynczego wyjścia albo Option-Q/Option-W. Kolejne utwory zachowują absolutne timecody. ARM, hasło, LTC-follow i REC nadal kontrolują możliwość montażu.

[Raport testów i ograniczenia](TEST_REPORT_0.9.1.md). Schemat projektu 1, Companion 0.2.0, API 0.5 i Feedback 1 pozostają zgodne. Zapisz pracę przed ponownym uruchomieniem nowego pakietu.

## English

Q/W ripple trims edit cues and markers while preserving a video-linked song’s start and duration. Reference-video placement, In/Out, metadata, proxy and legacy paths remain unchanged, including unavailable files and MXF with unknown metadata. Video with separate audio no longer blocks this edit. Later songs retain absolute timecodes.

Double-click a timeline shot’s body or edge to open an anchored quick editor for title/preset, notes, camera, output, start TC and duration. Enter commits one Undo; Escape, Cancel or an outside click discards the draft. Shift+Enter adds a notes line. Full editor transfers the draft without committing it first. Camera lanes, Edit track, whole-setlist, dense overview and partially clipped long shots are supported. Native text fields retain typing and text shortcuts; stale or locked drafts cannot overwrite current project data.

Route-only ripple and regular trim remain available. Audio-only song ripple retains its existing guard; songs without video retain their previous duration-shortening behavior. All six bilingual PDF references have been updated. See the linked test report for software evidence and physical acceptance still required.
