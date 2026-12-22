# KosaEdit 0.9.0 (19) — testy, dokumentacja i wydanie

14 października 2026 / 14 October 2026.

## Wynik

**2626 niezależnych kontroli programowych zaliczonych; 0 błędów w końcowych przebiegach.** Suma obejmuje poniższe 32 pozycje. Core zawiera 301 testów w 37 suite. Z ogólnego UI (369) odjęto 29 identycznych kontroli skrótów zawartych już w zestawie natywnej myszy oraz 18 tych samych kontroli OperatorView w zestawie monitorów. Pozostaje 322 niezależnych kontroli ogólnego UI. Nie sumuje się 12 osobno uruchomionych przypadków Core ripple, trzech opcjonalnych SKIP, benchmarków, fizycznych gestów CUA ani sprawdzeń PDF/pakietu.

| Zestaw | Zaliczono | Dowód |
| --- | ---: | --- |
| Core | 301 | [log](qa/2026-10-14-v0.9.0/core-final.log) |
| Conductor | 96 | [log](qa/2026-10-14-v0.9.0/capture-conductor-final.log) |
| AppStore | 178 | [log](qa/2026-10-14-v0.9.0/appstore-final.log) |
| Playback | 19 | [log](qa/2026-10-14-v0.9.0/playback-final.log) |
| Remote parser | 22 | [log](qa/2026-10-14-v0.9.0/remote-parser-final.log) |
| Remote encoder | 12 | [log](qa/2026-10-14-v0.9.0/remote-state-encoder-final.log) |
| Media inspection | 11 | [log](qa/2026-10-14-v0.9.0/media-final.log) |
| Capture recording | 19 | [log](qa/2026-10-14-v0.9.0/capture-recording-final.log) |
| Timeline render cache | 65 | [log](qa/2026-10-14-v0.9.0/timeline/cache.log) |
| Timeline host | 54 | [log](qa/2026-10-14-v0.9.0/timeline-host-final.log) |
| Waveform | 15 | [log](qa/2026-10-14-v0.9.0/waveform-final.log) |
| Capture preview | 10 | [log](qa/2026-10-14-v0.9.0/capture-preview-final.log) |
| Workspace | 114 | [log](qa/2026-10-14-v0.9.0/workspace-final.log) |
| Panel layout | 145 | [log](qa/2026-10-14-v0.9.0/panel-layout-final.log) |
| Workspace host | 343 | [log](qa/2026-10-14-v0.9.0/workspace-host-final.log) |
| Timeline keyboard | 144 | [log](qa/2026-10-14-v0.9.0/timeline-keyboard-final.log) |
| Camera choice | 31 | [log](qa/2026-10-14-v0.9.0/camera-choice-final.log) |
| User interface (unique subset) | 322 | [log](qa/2026-10-14-v0.9.0/user-interface-final.log) |
| Native mouse and commands | 261 | [log](qa/2026-10-14-v0.9.0/timeline/mouse-commands-final.log) |
| Cue title and quick editing | 54 | [log](qa/2026-10-14-v0.9.0/cue-quick-editor-final.log) |
| Source-name editor | 13 | [log](qa/2026-10-14-v0.9.0/source-name-editor-final.log) |
| Project configuration | 29 | [log](qa/2026-10-14-v0.9.0/project-configuration-v090.log) |
| Operator WebKit | 35 | [log](qa/2026-10-14-v0.9.0/operator-webkit-v090.log) |
| Operator DOM/network | 20 | [log](qa/2026-10-14-v0.9.0/operator-network-v090.log) |
| Reference audio | 33 | [log](qa/2026-10-14-v0.9.0/reference-audio-final.log) |
| Trusted media tools | 14 | [log](qa/2026-10-14-v0.9.0/trusted-media-tools-final.log) |
| Companion HTTP API | 65 | [log](qa/2026-10-14-v0.9.0/api-final.log) |
| Companion module | 25 | [log](qa/2026-10-14-v0.9.0/companion-module-final.log) |
| Audio output enumeration | 10 | [log](qa/2026-10-14-v0.9.0/audio-output-devices-final.log) |
| Monitor configuration | 19 | [log](qa/2026-10-14-v0.9.0/monitor-configuration-v090.log) |
| Monitor native layout | 116 | [log](qa/2026-10-14-v0.9.0/monitor-native-v090.log) |
| Timeline edit plan | 31 | [log](qa/2026-10-14-v0.9.0/timeline/edit-plan-final.log) |

[Maszynowy raport sumy i deduplikacji](qa/2026-10-14-v0.9.0/regression-summary.json).

## Najważniejsze zachowania

- Native mouse: przesunięcia pionowe między rzeczywistymi numerami kamer, krawędzie i korpus, wszystkie poziomy powiększenia, Camera lanes/Edit track/cała setlista, snap, kolizje, anulowanie, ARM i historia. Dotychczasowe 210 kontroli zachowano; dodano 22 kontroli kamery/snap i 29 skrótów.
- Klawiatura: Cmd-C/V/N oraz Q/W/Option-Q/W działają przy fokusie timeline. Natywne pola tekstowe i duży video preview zachowują własną edycję. Kopia ujęcia ma nowy UUID, wszystkie metadane i ochronę przed konfliktem czasu. Clipboard testów jest prywatny.
- Q/W: domyślny zakres wszystkich wyjść bieżącego utworu albo pojedynczego wyjścia; markery, długość utworu i bezpieczne krawędzie segmentu wideo są przeliczane atomowo. Kolejne utwory nie zmieniają absolutnego TC. Wycinanie środka pojedynczego reference video i globalne ripple osobnego audio są odrzucane z instrukcją alternatywy.
- Widoki: kolejka jednej kamery i wszystkich kamer, kolejność/widoczność sekcji, pola kart, presety, liczba ujęć i tekst. Rzeczywisty WebKit i DOM potwierdzają także zachowanie na tablecie, deadlines i kasowanie nieaktualnego tally. Compact operator pokazuje instrukcje przed długą listą wyjść.
- Capture: rzeczywiste testowe MOV dla H.264, HEVC i ProRes 422, odczyt obrazu/audio, kanały/stereo, limit czasu, dysku, zaniku sygnału, przeciążenie i finalizacja poprawnego prefiksu. Topologia wirtualna i monitoring statusu są odrębne od uprawnień sterowania i REC przełączeń.
- Ochrona: PBKDF2-HMAC-SHA256, losowa sól, verifier bez hasła wprost, praca poza MainActor. Poprawne/błędne hasło, zmiana/usunięcie, ponowne otwarcie, stary wynik async, blokada Undo i metadanych, import nazw Companion, brak niezamierzonego disarm oraz świeży feedback podczas zatrzymanego zegara.
- Szybki tekst: pełny natywny NSTextView/Cue field editor potwierdza Enter, Escape, utratę fokusu, Unicode, konflikt, blokadę i selektory Copy/Paste. Root native text editor ma też osiem sprawdzeń w ogólnym UI.

## Naprawy wykryte podczas sprawdzania

Dwukrotne uruchamianie natywnego edytora komórki Cue zamykało pole przed pisaniem. Pozostawiono jedno selectText, odrzucono callbacki innych pól i zapewniono anulowanie/fokus tabeli. Import nazw Companion otrzymał brakującą kontrolę hasła. Undo/Redo opisu jest zmianą metadanych i nie przeładowuje reference video ani Conductora; osobny test sprawdza identyfikator ładowania medium, próbkę zegara i liczbę aktualizacji.

W ośmiu początkowych testach Escape baseline poprzedzał świadomy ruch wskaźnika; różnica dotyczyła wyłącznie applicationSettings.playheadFrame. Końcowe porównanie nadal obejmuje cały projekt i liczbę Undo, z baseline bezpośrednio przed anulowaniem. Test nowego projektu miał niezapisany layout i otwierał potwierdzenie zapisu; fixture zapisuje konfigurację przed oznaczeniem jej jako czystą. Kompaktowy Inspector z szybkimi notatkami mieści się w 700 px; fixture zmniejszono do 520 px, zachowując test przewijania do ostatniej akcji. Natywne callbacki szybkie/tekstowe zweryfikowano bez zastępowania ich fikcyjnym NSTextView.

## Rzeczywista obsługa myszy i klawiatury

CUA w prywatnym pełnym oknie przy 25 px/s potwierdziło CAM1→CAM2 ze stałym startem100, długością200 i Program M/E1; Cmd-C/V przy frame600 tworzy nową kopię; Q przy frame200 daje długość100 i pozycję100, W przy150 daje długość50; przeciągnięcie końca blisko playhead220 przy wyłączonym magnesie sąsiadów zatrzymuje koniec dokładnie220. Każdy edit ma jeden Undo. Drugi prywatny host obserwowany przez SwiftUI pokazuje prawdziwy sheet Add shot po Cmd-N i Cancel bez dodania ujęcia. Dwuklik istniejącego ujęcia/nazwy, tekst zawierający J K L, Enter i Save dają zmianę nazwy tego samego UUID. [Szczegóły, logi i ograniczenie stałego indeksu loggera](qa/2026-10-14-v0.9.0/physical-input-verification.json).

To była realizacja testowa z adapterami inert i własnym schowkiem, bez miksera, urządzenia LTC, capture lub dźwięku na wyjściu. Widocznego działającego projektu użytkownika nie zmieniono ani nie restartowano.

## Płynność i dźwięk

Plan ripple + pełna sortowana walidacja 25 000 ujęć: **19,05 ms** średnio dla pięciu rzeczywistych editów. Usunięto kwadratowe wielokrotne skanowanie sąsiadów. Nie dodano nowych seeków, okresowych zmian tempa ani pracy hasła na wątku zegara.

Syntetyczny LTC 96 kHz / 512 próbek dekoduje 300 kolejnych słów dla każdego formatu. P95 bufora wynosi 0,006–0,012 ms. Przy 25 000 ujęć i zajętym Main lateness zegara P95 wynosi 1,809 ms, max8,315 ms podczas równoległej kompilacji. To benchmark kolejek i dekodera, nie pomiar FPS ekranu lub dokładności fizycznego interfejsu audio. [Pomiar](qa/2026-10-14-v0.9.0/clock-performance-final.log).

Read-only Sony FX6 sprawdza 30 s czterech kanałów po 1 440 000 próbek i miks, bez przerw timestampów, z dokładną zgodnością źródeł; rozmiar i data oryginału nie zmieniły się. 33 testy audio obejmują także konfigurację native playback/proxy. Nie przeprowadzono odsłuchu SSL 2+/MacBooka.

## Dokumentacja i pakiet

Pełne instrukcje: **PL 48 stron, EN 47 stron**; Companion: **PL/EN po 16 stron**; dzienniki zmian: **PL/EN po 6 stron** — łącznie **139 stron**. Podręczniki obejmują konfigurację, cały interfejs, 18 rozdziałów, osiem natywnych obrazów widoków, diagramy, spis treści z linkami i zakładki. Rozdział skrótów zawiera przykłady Q/W, schowka, JKL, focus i warunki pracy z ARM/LTC/REC/hasłem. Osobne przewodniki Companion mają 13 rozdziałów; dzienniki zmian porównują 0.9.0 z 0.8.5 i zachowują historię. Wszystkie strony są renderowane i wizualnie sprawdzane, a treść/marginesy/fonty/spisy/obrazy również programowo.

Pakiet **0.9.0 (19)** przeszedł **codesign deep/strict**; binarka **arm64**, minimum **macOS 14.0**. SHA-256: **bae084f72b28d54740f61b2c2578219109879c1d8db086f09df742cd4f386b02**. Lokalizacje mają po **1058 kluczy**, zgodnych w JSON, strings i pakiecie. Wszystkie sześć PDF-ów jest identycznych między output i pakietem. Master ikony oraz ICNS zachowały zaakceptowane hashe. [Pakiet](qa/2026-10-14-v0.9.0/package-content.json), [PDF](qa/2026-10-14-v0.9.0/documentation-qa.json), [changelogi](qa/2026-10-14-v0.9.0/changelog-pdf-qa.json) oraz [przegląd wizualny](qa/2026-10-14-v0.9.0/documentation-visual-review.md). Pakiet pozostaje arm64, macOS14+, z zaakceptowaną ikoną 3D. Schemat1, Companion0.2.0/API0.5/Feedback1 zachowane.

Hasło jest blokadą edycji aplikacji, **nie szyfrowaniem pliku**; token i projekt można odczytać, starsza wersja lub ręczne zmiany mogą ominąć ochronę. Testy rzeczywistego ATEM, LTC/capture, sesji Companion i odsłuchu trzeba wykonać w zestawie produkcyjnym. Zapisz obecną pracę przed ponownym uruchomieniem nowego build/KosaEdit.app.

## English

**2626 independent software checks passed, zero final failures.** Core301/37 suites, native mouse261, AppStore178 and the separate suites above. General UI369 includes29 command checks and18 operator checks counted elsewhere; its unique contribution is322. Three optional UI skips, benchmarks, physical CUA gestures, PDF/package checks and historical totals are excluded.

Production views and native text editors were tested with private preferences/inert adapters. Physical CUA verified camera movement retaining routing, typed shot Copy/Paste, Q/W, independent playhead snapping, actual new-shot sheet and inline title entry containing J K L. Fixed duplicate native edit activation, locked Companion name-import bypass and notes-history media reload. No production user show was changed or restarted.

All bilingual manuals/guides/changelogs include current configuration, diagrams and illustrated interface; keyboard workflows receive a dedicated practical chapter. Every final PDF page is rendered and inspected. See final package/documentation hashes in QA. Password protection guards editing rather than encrypting files; linked-media ripple limitations are documented. Physical ATEM/LTC/capture/Companion acceptance and audible SSL2+/MacBook playback remain required.
