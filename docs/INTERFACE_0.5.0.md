# KosaEdit 0.5.0 — układ i rozmiary / workspace sizing

## PL

Panelom nadano niezależne wymiary i obszary przewijania. Inspektor, dziennik zdarzeń i media referencyjne są osobnymi panelami. Dziewięć paneli można przestawiać pomiędzy czterema obszarami okna, zmieniać ich kolejność, zwijać i ukrywać. Ustawienia zawierają preferowane rozmiary liczbowe, dopasowanie do dostępnego miejsca, blokadę uchwytów, presety Editing/Live/Compact i nazwane układy użytkownika. Układ zapisuje się na tym Macu niezależnie od projektu; dotychczasowe preferencje są migrowane.

Przeciąganie korzysta z faktycznie wyświetlonych wymiarów i zapisuje razem oba sąsiednie rozmiary. Zapobiega to skokom po puszczeniu myszy oraz nieproporcjonalnemu ruchowi podziałów przy minimalnym rozmiarze timeline. Zawijane etykiety zastępują standardowe przyciski macOS, które skracały tekst w wąskich panelach. Długie nazwy urządzeń są wyświetlane również pod selektorem. Kontrolki edytora, realizatora i operatora mają układ dostosowany do szerokości. Zegar i natywny timeline zachowują osobne granice odświeżania.

### Sprawdzenie

- Pełna regresja: 109 testów KosaCore, 44 Conductor, 44 AppStore, 12 PlaybackState, 12 parsera OSC, 10 metadanych mediów, 7 nagrywania A/V, 35 cache timeline, 12 natywnego hosta timeline, 8 waveform, 9 capture preview.
- 75 kontroli modelu układu, w tym migracja, zapis presetów, stabilny podział miejsca i 901 kombinacji podglądu/zatwierdzenia wymiarów.
- 100 kontroli rzeczywistego WorkspaceView i okna ustawień: presety przy 1000×500 i 1600×800, dziewięć paneli w jednym obszarze, poziomo zwinięte panele oraz ustawienia 680×520 i 800×650.
- 145 kontroli dziewięciu rzeczywistych paneli przy szerokościach 160/180/240/500 punktów i wysokości 120 punktów. Badano szerokość dokumentu oraz dojście przewijania do końca.
- 35 testów HTTP/Companion w osobnym lokalnym serwerze i wirtualnym mikserze.
- 2000 próbek zegara nie opublikowało zmian globalnego AppStore; zmiana układu nie modyfikuje projektu ani nie rekonfiguruje Conductor.
- Syntetyczny LTC: pięć formatów, po 300 kolejnych słów bez błędu. P95 dekodowania bloku audio: 0,006 ms. P95 spóźnienia pętli zegara przy zajętym głównym wątku: 1,018 ms; maksimum 3,827 ms. To pomiar oprogramowania, nie fizycznego toru LTC/ATEM.
- Podręczniki PL/EN po 14 stron i instrukcje Companion PL/EN po 6 stron: wszystkie 40 stron wyrenderowano i sprawdzono wizualnie, bez przekroczeń marginesów. Pakiet zawiera aktualne PDF-y.

Surowe wyniki: `docs/qa/2026-10-12-v0.5.0/`. Obrazy paneli: `build/panel-layout-tests/`; układu: `build/workspace-host-tests/`; monitorów: `build/monitor-layout-tests/`. Okna testowe nie są pokazywane; sprzęt i sieć mają obojętne adaptery, a preferencje i projekty używają oddzielnych przestrzeni testowych. Test hosta układu używa zastępczego obszaru timeline, a test monitorów zastępczego renderera timeline. Sam timeline jest sprawdzany przez odrębne testy natywnego hosta i cache.

Nie uruchamiano komend na fizycznym ATEM, nie włączano urządzeń użytkownika i nie zamykano jego działających sesji. Automatyczna kontrola dostępu nie dopuściła nowej kopii Layout QA do sterowania GUI. Dodatkowe uruchomienie rozszerzonego testu hosta w sandboxie zatrzymało się podczas rejestracji NSApplication, przed wejściem do testów. Ostatni wariant kontrolek edytora 360/600 punktów ma potwierdzoną kompilację, ale nie końcowy wynik wykonania; nowe układy monitora są zweryfikowane kompilacją. Próba przeciągania myszką w aktywnym oknie pozostaje do ręcznego odbioru; automatyczne sprawdzenie obejmuje model i rzeczywisty układ natywnych widoków poza ekranem.

## EN

Nine panels now have independent dimensions and scrolling. Inspector, event log and reference media are separate panels. Panels support four docks, ordering, collapsing, hiding, numeric preferred sizes, fitting, resize locking, built-in presets and named user layouts. Preferences are local and independent of the show project; existing settings migrate.

Resize previews start from displayed geometry and commit both neighboring dimensions together. Long action labels wrap; selected device names remain available below compact selectors. Editor, Director and Operator controls adapt to smaller windows. Clock and native timeline observation remain independent.

All core, conductor, store, playback, parser, media, recording, timeline, waveform, preview and HTTP regression suites pass. The layout model passes 75 checks, including 901 preview/commit combinations. The actual workspace and settings pass 100 native layout checks. Nine real panels pass 145 sizing and scrolling checks at 160–500 pt widths. Synthetic LTC decodes 300 successive words at each tested rate; audio-block decoding P95 is 0.006 ms and clock-loop lateness P95 under a busy main thread is 1.018 ms (maximum 3.827 ms). These are software measurements.

Both 14-page manuals and both 6-page Companion guides were rendered and visually verified. Test namespaces and never-visible native windows preserve user sessions. Workspace and monitor host tests use explicit timeline placeholders; separate tests validate the actual native timeline. GUI automation was denied for the new Layout QA bundle. A later restricted AppKit registration blocked the expanded host runtime test; final narrow editor controls and monitor presentation are compile-verified. Physical hardware and live mouse interactions remain outside this offscreen test scope.
