# KosaEdit 0.6.0 (8) - alternatywy, Companion, nawigacja / alternatives, Companion, navigation

2026-10-13

## PL

Dla każdego ujęcia Program można wybrać alternatywną kamerę w Inspector. Domyślne wyprzedzenie pytania wynosi 5 sekund; ustawienie należy do ujęcia. Przy ARM niemodalne okno pokazuje trasę M/E, typ przejścia, timecode, odliczanie oraz dwie kamery. Odpowiedź wybiera źródło na zaplanowany początek ujęcia, bez wcześniejszego CUT-a i bez edycji zapisanego projektu. Brak odpowiedzi, zamknięcie okna lub wybór kamery planowanej zachowuje podstawowe źródło. Równoczesne ujęcia różnych M/E mają osobne decyzje. Seek, rozbrojenie, nowy przebieg i zmiany harmonogramu unieważniają stare odpowiedzi; zmiana samych opisów zachowuje wybór.

Widok operatora i NEXT uwzględniają zaakceptowaną alternatywę. Po rozpoczęciu ujęcia stan fizycznego wyjścia potwierdza używaną kamerę. Filtrowanie kamer odbywa się przed ograniczeniem liczby wyświetlanych wyników, więc decyzja dotycząca wcześniejszego ujęcia nie ukrywa późniejszej zapowiedzi. Program i Preview muszą być udostępnione aplikacji dla MIX; sam CUT wymaga Program. Makra zachowują osobne zezwolenie i jednokrotne wykonanie.

Format `.kosaedit` schematu 1 oraz CSV zachowują alternatywę i wyprzedzenie pytania; stare projekty otrzymują wartości None/5 s. EDL zgłasza alternatywy jako nieobsługiwane, aby nie stracić ich po cichu. Usuwanie kamery sprawdza także jej użycie jako alternatywy. Usunięcie alternatywy pozostawia ujęcia innych kamer z ich planowanym źródłem.

Moduł **KosaEdit Control 0.1.0** jest gotowym pakietem do importu w Companion. Zawiera akcje, presety, zmienne i feedback ARM/DISARM/PAUSED, pracy zegara, REC przełączeń, nagrywania A/V, odczytu i podążania za LTC, połączenia z mikserem oraz kamer na Program/Preview/AUX. Jedna kamera może mieć kilka aktywnych tras. Utrata połączenia lub zatrzymana publikacja unieważnia wskaźniki; przyjęcie komendy nie zmienia ich optymistycznie. Numer kamery projektu jest oddzielony od fizycznego input ID. Moduł używa autoryzowanego `/api/feedback`; domyślnie odpytuje około pięciu razy na sekundę. Są to wskaźniki operatora, nie wyzwalanie cięć do klatki.

Pakiet jest w `output/companion/` oraz w aplikacji. **Show Companion module** w panelu sieciowym lub Settings otwiera go w Finderze. Import i konfigurację opisują `docs/companion-pl.md` i `docs/companion-en.md`. Testowano API base 1.12.1, module tools 2.4.0 i Node 22.23.3; manifest określa Companion 4.1.4 jako minimum. Instalacja użytkownika i jego konfiguracja Companion nie zostały zmienione.

Po kliknięciu ścieżek głównego timeline **lewo/prawo** przesuwają o klatkę, a **góra/dół** do poprzedniego/następnego początku aktywnego ujęcia. Równoczesne początki różnych tras są jedną pozycją. Whole setlist przechodzi między utworami z zachowaniem ich własnego TC, także przy powtarzających się adresach. Przytrzymanie klawisza nie gubi kroków wskutek opóźnienia odświeżania. Pola tekstowe, listy, selektory, inne okna i dialogi zachowują własne strzałki. Cue list zachowuje wybór wiersza; menu Timeline udostępnia cztery jawne akcje nawigacji. Follow LTC i REC przełączeń blokują seek. Ustawiona polityka seek przy ARM nadal obowiązuje.

### Weryfikacja i wydajność

Końcowy `Scripts/test.sh` zakończył się kodem 0: 777 kontroli, bez błędów. Obejmuje 149 testów Swift Testing, 54 Conductor, 50 AppStore, 41 obsługi strzałek i 31 okna wyboru, a także pozostałe regresje wymienione w `test-summary.json`. Razem z HTTP oraz modułem Companion i jego pakietem zaliczono 837 kontroli oprogramowania. Release 0.6.0 (8) skompilowano dla arm64/macOS 14; `codesign --verify --deep --strict` potwierdził poprawność podpisu. Kopie czterech PDF-ów i archiwum modułu w aplikacji są identyczne z plikami wyjściowymi.

Wyniki końcowego przebiegu i pakietu znajdują się w `docs/qa/2026-10-13-v0.6.0/`. Regresje obejmują silnik, zgodność dawnych projektów, serializację, kasowanie kamer, planowanie wyborów, nonce i terminy odpowiedzi, uprawnienia wyjść, widok operatora, natywną obsługę klawiatury, panel wyboru, istniejące moduły LTC/timeline/media/capture oraz układy paneli. Dodatkowo sprawdzono 43 przypadki rzeczywistego HTTP API, 16 testów modułu Companion i komunikację IPC jego finalnego pakietu. Testy natywne używają okien poza ekranem, oddzielnych preferencji i obojętnych adapterów sprzętu.

Indeks pytań jest przebudowywany przy zmianie harmonogramu, a odczytywany podczas publikacji stanu, poza pętlą zegara 5 ms. Pytanie nie zatrzymuje zegara. W syntetycznej próbie 25 tys. ujęć, przy zajętym wątku Main, P95 spóźnienia pętli wynosiło 1,848 ms, maksimum 1,981 ms. LTC 96 kHz / 512 próbek odczytał po 300 kolejnych słów we wszystkich pięciu obsługiwanych formatach; P95 dekodowania bloku wynosiło 0,006-0,012 ms. To pomiary oprogramowania na tym Macu, bez potwierdzenia dokładności fizycznego toru.

Podręczniki PL/EN mają po 16 stron, instrukcje Companion po 8. Wszystkie 48 stron wyrenderowano i sprawdzono; kontrola tekstu nie wykryła wyjścia poza marginesy. Aktualne cztery PDF-y są w `output/pdf/` i w aplikacji.

Przełączenia fizycznego ATEM, sprzętowy LTC z kartą audio i fizyczny Stream Deck wymagają próby na stanowisku. Odbiór powinien objąć brak odpowiedzi w oknie wyboru, jednoczesne M/E, zmianę decyzji przed MIX, zerwanie sieci i wygaszenie feedbacku, długie odtwarzanie oraz polityki seek. Gotowy pakiet jest lokalnym buildem rozwojowym z podpisem ad hoc.

## EN

Program shots now support an alternative camera and an advance prompt, defaulting to 5 seconds. The nonmodal window leaves the show clock running. An answer changes the source only at the scheduled take; no answer or closing the window keeps the planned camera. The saved shot remains unchanged. Concurrent M/E choices are independent. Stale answers are rejected after seek, disarm, a new pass or scheduling changes; description-only edits preserve accepted choices.

NEXT and operator cues reflect accepted alternatives, with physical output tally confirming the active camera. Camera filtering precedes result limits. MIX requires permission for both Program and Preview; CUT requires Program. Project/CSV serialization preserves alternatives and timing, old projects remain readable, EDL refuses unsupported alternatives, and camera deletion handles alternative references without deleting unrelated primary shots.

The importable **KosaEdit Control 0.1.0** Companion package supplies actions, presets, variables and observed feedback for automation, clocks, rehearsal recording, A/V recording, LTC, switcher connectivity and cameras on Program/Preview/AUX. Missing or frozen publications invalidate feedback. Project camera IDs remain distinct from physical input IDs. The package is bundled with KosaEdit and accessible using **Show Companion module**. It targets Companion 4.1.4+, with base 1.12.1 and tools 2.4.0 tested under Node 22.23.3. The user's Companion installation and configuration remain untouched.

After clicking the main timeline tracks, left/right move one frame and up/down navigate strictly to adjacent enabled shot starts. Simultaneous routes share one navigation position. Whole-setlist movement preserves per-song TC, including repeated addresses; held keys retain every step. Editable controls, other windows and dialogs retain native arrows. Cue list retains row selection, with explicit Timeline menu navigation available. Following LTC and switch-change recording block navigation; the armed seek policy remains in effect.

Final regression and package evidence is in `docs/qa/2026-10-13-v0.6.0/`. Native tests use never-visible windows and inert hardware. HTTP tests cover 43 cases; 16 Companion tests plus packaged IPC validate feedback and command delivery. A synthetic 25k-shot clock continued while Main was busy: loop-lateness P95 1.848 ms, maximum 1.981 ms. Each of the five LTC formats decoded 300 consecutive words at 96 kHz; block-decoding P95 was 0.006-0.012 ms. These measurements do not establish physical frame accuracy.

The final main suite completed successfully with 777 checks; HTTP and Companion bring the total to 837 software checks. The arm64/macOS 14 release build completed, deep strict signature verification passed, and all bundled PDF/module files match the final outputs byte for byte. `test-summary.json` and `final-package.json` contain counts and hashes.

Both 16-page manuals and both 8-page Companion guides were rendered and visually checked, with no text outside page bounds. All four PDFs are included in the app. Physical ATEM/LTC/Stream Deck acceptance remains required. This is a locally signed ad-hoc development build.
