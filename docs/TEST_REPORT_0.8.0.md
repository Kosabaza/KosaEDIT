# KosaEdit 0.8.0 (13) — Companion, odtwarzanie, edycja i projekty / test report

14 października 2026. **1742 kontrole programowe zaliczone, 0 błędów w końcowych przebiegach.** Pełny `zsh Scripts/test.sh` zakończył się kodem 0 i obejmuje 1639 kontroli. Dodatki obejmują HTTP, moduł Companion, jego spakowany artefakt oraz odczyt mediów i urządzeń. Są to testy Core i kontrole harnessów, w tym natywne niewidoczne okna; liczba nie oznacza 1742 pełnych scenariuszy realizacji. Powtórzenia z opracowywania zmian nie zwiększają sumy. Jedno opcjonalne kliknięcie checkboxa jest pominięte i nie wchodzi do zaliczonych kontroli.

Źródła końcowego wyniku: [test-summary.json](qa/2026-10-14-v0.8.0/test-summary.json) oraz [regressions-final.log](qa/2026-10-14-v0.8.0/regressions-final.log). Historyczny `regressions.log` nie służy do ustalania wyniku tej wersji.

## Co zmieniono i sprawdzono

- **Companion 0.2.0 / API 0.5:** dodatkowe sterowanie J/K/L, szybkością, ujęciami i markerami, odpowiedzią na aktualny wybór kamery, odsłuchem oraz zatrzymaniem istniejącego zapisu capture. Feedback pokazuje kierunek, gotowość mediów, faktyczne wyciszenie i oczekujący wybór. Nazwy kamer można pobrać ze zmiennych Companion, np. połączenia ATEM. Import rozwija wartości osobno, jest atomowy, zachowuje ID i routing oraz daje jeden Undo także przy ARM. Nierozwinięte zmienne, brakujące kamery i błędne nazwy odrzucają całość. Sync jest jawny; import przy connect/reconnect wymaga zaznaczenia opcji domyślnie wyłączonej. Testy obejmują autoryzację, świeżość feedbacku, odłączenie i bezpieczne odrzucanie starych decyzji.
- **Transport i video preview:** drabinka J/L to 1, 1,25, 1,5, 2, 3, 4, 6 i 8x. Przeciwny klawisz najpierw schodzi o jeden stopień w dotychczasowym kierunku; przy 1x odwraca kierunek. K pauzuje, także podczas oczekującego seek, a kolejny start wraca do 1x. Obraz dużego podglądu ma własny fokus J/K/L, bez przejmowania strzałek, pól tekstowych i innych okien. ARM pozostaje dozwolone, Follow LTC/holdover i REC przełączeń zachowują blokadę. Testy pokrywają kierunek, autorepeat, tempo i spóźnione potwierdzenia.
- **Synchronizacja odsłuchu:** mały drift koryguje szybkość samego AVPlayer, bez zmiany zegara realizacji. Większy drift uruchamia rzadsze seek z czasem na pracę dekodera i ograniczoną kolejką; jawne przewinięcia i rzeczywiste skoki TC nadal wyrównują pozycję. Reverse pozostaje wyciszone. Przy >2x i braku natywnego wsparcia kodeka działa wyciszony podgląd klatek; timeline zachowuje wybrane tempo. Faktyczne wyciszenie jest wspólne dla UI i feedbacku Companion. Odtwarzacz nadal zachowuje wszystkie ścieżki audio i miks 1/N; test dekodera nie zastępuje odsłuchu fizycznego wyjścia.
- **Workspace i Settings:** panele można łączyć w osobne okna z zakładkami albo podziałem pionowym/poziomym. Testy obejmują kolejność, przeciąganie, rozmiary, zamykanie/przywracanie grup, monitory, serializację i zgodność starszych układów. Przycisk ustawień panelu otwiera właściwą sekcję także z grupy lub osobnego okna; samo przejście do sekcji nie zmienia projektu.
- **Ujęcia i timeline:** dwuklik bloku otwiera edytor bez seek. Dwuklik pustej ścieżki ustawia kamerę, wyjście i czas nowego ujęcia. New shot, Quick add i Add after selected shot współpracują z wyborem dokładnej pozycji, wolnej luki albo zastąpienia zakresu z przycięciem/podziałem i jednym Undo. Until next cut / song end i Keep adding obsługują kolejne ujęcia. Testy sprawdzają kolizje, trasy, granice utworu, nieaktualne drafty, walidację makr i okna edytora. Przeciąganie głowicy przy krawędzi przewija oś także przy nieruchomej przytrzymanej myszy; puszczenie zatrzymuje przewijanie.
- **Save/Open:** wczytanie i zwykły zapis działają w tle, zapis jest atomowy, a nieaktualne lub anulowane odczyty nie zastępują bieżącego projektu. Zmiany powstałe podczas zapisu pozostają niezapisane. Przy zmianie projektu lub wyjściu aplikacja czeka na zaakceptowany zapis. Pasek projektu i tytuł okna jawnie pokazują plik, liczbę utworów/kamer/ujęć oraz wynik operacji; szczegóły zawierają ścieżkę i Finder. Stan Project loaded jest osobny od przygotowania reference media/proxy. Testy zachowują bezpieczne otwieranie zatrzymanego, rozbrojonego projektu i wcześniejsze ustawienia per projekt.

## Wyniki końcowe

| Zestaw / suite | Zaliczone / passed |
|---|---:|
| Swift Testing — 31 suites | 232 |
| Conductor | 89 |
| AppStore | 133 |
| Playback | 19 |
| Remote encoder | 12 |
| Remote parser | 22 |
| Media metadata | 10 |
| Capture recording | 7 |
| Timeline cache | 45 |
| Native timeline | 47 |
| Waveform | 8 |
| Capture preview | 9 |
| Workspace model | 114 |
| Panel layout | 145 |
| Workspace native host | 323 |
| Timeline keyboard | 110 |
| Camera prompt | 31 |
| User interface | 173 |
| Source name editor | 13 |
| Project configuration | 28 |
| Operator web view | 30 |
| Trusted media tools | 14 |
| Reference audio — wspólne / common | 25 |
| **Pełny test.sh / main suite** | **1639** |
| HTTP API | 65 |
| Companion module | 24 |
| Packaged Companion IPC | 1 |
| Dodatkowe FX6, tylko odczyt / additional read-only FX6 | 3 |
| Enumeracja wyjść audio / read-only audio outputs | 10 |
| **Razem / total** | **1742** |

[Companion API](qa/2026-10-14-v0.8.0/companion-api-final.log): 65/65. [Moduł i packaged IPC](qa/2026-10-14-v0.8.0/companion-module-final.log): 24/24 i 1/1, bez błędów i pominięć. Test IPC źródeł jest już jednym z 24 testów modułu; dodatkowy IPC sprawdza ten sam scenariusz na spakowanym artefakcie. Wyniki nie doliczają ponownie wcześniejszych kontroli Core, parsera ani przebiegów roboczych. Serwer testowy korzystał z prywatnego listenera loopback i adapterów inert.

[Reference audio z prawdziwym FX6](qa/2026-10-14-v0.8.0/reference-audio-final.log) zawiera 28 kontroli: 25 wspólnych policzono w głównym zestawie, a tylko trzy dodatkowe dodano do sumy. Cztery tony testowe pozostają obecne w miksie przy amplitudzie około 0,05, bez clippingu. Z pliku `testowy plik Sony FX6` zdekodowano po trzy sekundy każdego z czterech kanałów mono 48 kHz: 144 000 próbek na kanał, RMS 0,232058–0,232660. Rozmiar i data modyfikacji źródła pozostały bez zmian. Nie odtwarzano dźwięku. [Enumeracja wyjść audio](qa/2026-10-14-v0.8.0/audio-output-final.log) zaliczyła 10 kontroli i wykryła cztery wyjścia bez zmiany domyślnego wejścia, wyjścia lub wyjścia alertów macOS.

**Pominięcie UI:** opcjonalne natywne kliknięcie automatycznej długości ujęcia nie aktualizowało bindingu checkboxa w niewidocznym oknie SwiftUI. Ten SKIP nie zwiększa 173 zaliczonych kontroli UI ani sumy 1742. W tym przebiegu wykonano testy draftu oraz modelu/AppStore dla automatycznej długości. Obrazy dialogów i statusu projektu przejrzano; zapis: [interface-render-review.json](qa/2026-10-14-v0.8.0/interface-render-review.json).

## Oddzielny pomiar zegara

[clock-performance-final.log](qa/2026-10-14-v0.8.0/clock-performance-final.log) zakończył się poprawnie i nie zwiększa sumy kontroli. Syntetyczny LTC przy 96 kHz i buforze 512 próbek zdekodował po 300 kolejnych słów dla 24, 25, 29.97 NDF, 29.97 DF i 30 fps. p95 czasu dekodowania bufora wyniósł 0,006–0,011 ms. Zegar z 25 000 ujęć, interwałem 5 ms i Main zajętym przez 750 ms miał p95 spóźnienia 0,922 ms i maksimum 9,751 ms. Interwał publikowania aktualizacji miał p50 35,002 ms i p95 35,785 ms.

To pomiar syntetycznego zegara i dekodera z inert switcherem. Nie wyznacza ekranowego FPS, ciągłości fizycznego odsłuchu, latencji sieci ani reakcji rzeczywistego ATEM-a.

## Pakiet i dokumentacja

`build/KosaEdit.app`: **0.8.0 (13)**, Apple Silicon arm64, minimum macOS 14.0. [Kompilacja release](qa/2026-10-14-v0.8.0/release-compile.log) zakończyła się poprawnie w 51,45 s; [pakowanie](qa/2026-10-14-v0.8.0/release-build.log) użyło gotowego builda z kontrolnym przebiegiem SwiftPM 0,16 s. Nie znaleziono ostrzeżeń kompilatora. Podpis ad hoc przeszedł deep/strict verification. SHA-256 binarki: `fb6d11343d38a7bf83054b4b7f6699bc91bf5b337d2d83642daece5e7c314500`.

Zweryfikowano zgodność czterech dołączonych PDF-ów i modułu Companion 0.2.0 z plikami wyjściowymi, usunięcie starego modułu 0.1.0 z paczki, API 0.5 / Feedback 1 oraz **869 identycznych kluczy w każdym języku** i zgodność JSON z Localizable.strings. Dołączone FFmpeg/ffprobe mają architekturę arm64 i poprawne podpisy; paczka zawiera także licencję, źródła i opis ich budowania. [final-package.json](qa/2026-10-14-v0.8.0/final-package.json), [signature.log](qa/2026-10-14-v0.8.0/signature.log).

Manuale PL/EN mają po 27 stron, instrukcje Companion po 12: **78 stron**. Wszystkie wyrenderowano i przejrzano na kontaktówkach, a 20 istotnych stron dodatkowo w pełnym rozmiarze. Zero przekroczeń granic tekstu i znalezionych usterek układu. Po poprawce jednej tabeli 76 stron miało identyczny render; dwie zmienione obejrzano ponownie. [PDF QA](qa/2026-10-14-v0.8.0/pdf-qa-summary.json), [sumy PDF](qa/2026-10-14-v0.8.0/pdf-final-files.json), [opis przeglądu](qa/2026-10-14-v0.8.0/pdf-review.md).

Nie wykonano odsłuchu fizycznego wyjścia, realizacji z live ATEM/LTC/capture ani próby z produkcyjnym Companion i StreamDeckiem. Harnessy używały adapterów inert, prywatnych preferencji, niewidocznych okien i localhost. Dekodowanie FX6 obejmowało trzy sekundy każdego kanału, a nie konwersję całego materiału. Odbiór na sprzęcie i w sieci realizacji pozostaje osobną próbą operatora opisaną w manualu.

## English

**1742 software checks passed with no failures in the final runs.** The complete `Scripts/test.sh` exited 0 and accounts for 1639 checks. The table above adds 65 HTTP checks, 24 Companion module tests, one packaged-artifact IPC check, three additional actual-FX6 checks and ten read-only output-device checks. These are Core tests and harness/native-window checks, not 1742 complete production scenarios. Development reruns are excluded. Only [the final main-suite log](qa/2026-10-14-v0.8.0/regressions-final.log) and the linked final integration logs support this count.

Companion 0.2.0 / API 0.5 extends transport, signed speed, cue/marker seeking, current alternative-camera decisions, reference audio and stopping an existing capture recording. Camera names can be imported from Companion variables, including an ATEM connection. The batch import is atomic, retains routing and camera identity, allows one Undo while armed and rejects unresolved variables or invalid cameras/names. Explicit Sync is the default; connection/reconnection import requires an opt-in checkbox. Authentication, stale replies, offline feedback clearing and packaged IPC were exercised.

J/L uses 1x, 1.25x, 1.5x, 2x, 3x, 4x, 6x and 8x. The opposite key reduces one step in the current direction before reversing at 1x. K pauses immediately, including during a pending seek; the next J/L starts at 1x. Large video preview has its own visible J/K/L focus while preserving arrow keys, text fields, controls and other windows. ARM is retained; Follow LTC/holdover and rehearsal recording guards remain. Reference-player synchronization corrects small drift through player rate and limits automatic seeks while allowing explicit scrubs and actual TC jumps. Reverse and unsupported native fast playback remain muted, including effective-mute feedback.

Workspace groups support tabs and vertical/horizontal splits, resizing, ordering, detach/dock, closing/restoring, display fitting and project/layout persistence. Panel settings open the appropriate section. Double-clicking a shot opens its editor without seeking; empty-track double-click preselects camera/output/time. Placement supports exact position, a free gap or range replacement with trim/split and one Undo. Automatic duration, consecutive addition, collision validation and stale drafts are covered. Holding the dragged playhead at an edge continues scrolling until release.

Project reads and normal saves run in the background; atomic writes retain unsaved edits made during saving. Cancelled/stale reads preserve the current project. Replacement and quitting wait for an accepted save. File identity, song/camera/shot counts, progress, results and Finder details make the loaded project explicit. Reference-media/proxy preparation has separate status. Previously saved configuration and safe stopped/disarmed reopening remain covered.

**One optional UI interaction is skipped and excluded from the pass count:** the automatic-duration checkbox did not update its binding in an unordered SwiftUI window. Its draft, model and AppStore behavior were tested; UI still has 173 passing checks. Source-module IPC is included in the 24 module tests; the separately counted packaged IPC executes the same scenario against the packaged artifact. The actual-FX6 log repeats 25 common checks, so only its three additional checks are added. Four mono 48 kHz channels were decoded for three seconds each without playback or changing the original file. Generated four-tone media retained every channel in the normalized mix.

The separate synthetic benchmark decoded 300 consecutive LTC words at each of five rates. At 96 kHz/512 samples, decoder p95 was 0.006–0.011 ms. With 25,000 shots and Main blocked for 750 ms, 5 ms clock ticks had p95 lateness 0.922 ms and maximum 9.751 ms. The benchmark is excluded from the check count and measures neither screen FPS nor real network/switcher latency.

The **0.8.0 (13)** arm64 package targets macOS 14.0 and passed deep/strict ad-hoc verification. Release compilation took 51.45 s; packaging reused it with a 0.16 s cached build check. There were no compiler warnings. All four bundled PDFs, Companion 0.2.0, arm64 FFmpeg/ffprobe and their redistribution metadata were verified. Both languages have **869 matching keys** and matching JSON/Localizable.strings resources. All **78 PDF pages** were rendered and reviewed, including 20 full-page detail checks, with no layout defects.

Physical audio listening, live ATEM/LTC/capture, production Companion/StreamDeck and production-network acceptance were not performed. Tests used inert adapters, private preferences, invisible windows and loopback listeners. Read-only FX6 decoding covered three seconds per channel rather than conversion of the entire file. The manual documents the separate operator acceptance procedure.
