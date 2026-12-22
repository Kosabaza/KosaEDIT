# KosaEdit 0.7.3 (12) — klawiatura, ustawienia projektu i audio / test report

13 października 2026. **1349 kontroli zaliczonych, 0 błędów w końcowej serii.** Pełny `zsh Scripts/test.sh` zakończył się kodem 0. Liczby nie uwzględniają powtórzeń z czasu opracowywania zmian. Wyniki: [test-summary.json](qa/2026-10-13-v0.7.3/test-summary.json), [pełny log](qa/2026-10-13-v0.7.3/regressions.log).

## Co zmieniono i sprawdzono

- **Timeline i klawiatura:** kliknięcie ujęcia, ścieżki, etykiety kamery lub linijki od razu nadaje fokus; widoczna obwódka wskazuje aktywny timeline. Zaznaczenie ujęcia jest niezależne od głowicy i przetrwa automatyczną zmianę utworu. J/K/L i strzałki respektują pola tekstowe, kontrolki, okna wideo, Follow LTC oraz REC przełączeń. Każdy seek ma projectID i commandID; stare potwierdzenia nie cofają kursora. Testy obejmują szybkie osobne naciśnięcia, autorepeat, seek↔JKL, zmianę projektu, naturalne odtwarzanie wstecz oraz spóźnione zakończenie chwilowego przyspieszenia.
- **Nazwy kamer:** dwuklik, ołówek oraz Rename camera uruchamiają szybką edycję. Return zatwierdza, Escape anuluje; puste nazwy są odrzucane. Jeden commit daje jeden Undo/Redo także przy ARM. Edycja nazwy nie rekonfiguruje Conductor ani wyjść i zachowuje trwałe ID, przypisania, zaznaczenie oraz ułamkową fazę zegara.
- **Operator:** okno macOS i zwykły widok web pokazują jedną wybraną kamerę, jej aktualne wyjścia, opisy i następne ujęcia oraz markery. Usunięto bank pozostałych kamer i wspólne wskaźniki techniczne. Testy sprawdzają polski interfejs, skalę tekstu, małe okno, wybór usuniętej kamery, pusty projekt, web na 375/768/1024 px, uwierzytelnienie i bezpieczne wyświetlanie treści. Czternaście kontroli operatora macOS wchodzi w wynik User interface.
- **Projekt:** Save/⌘S zapisuje IP, token i porty, wybór LTC po UID i kanale, urządzenia oraz format capture, audio referencyjne, widoki i filtry, preferencje, układ paneli oraz geometrię okien, utwór i głowicę. Testy obejmują niezależne projekty A/B, ostatni znak przed debounce, brak urządzenia o zapisanym UID, ARM i Undo nazwy, odrzucenie nowszej konfiguracji bez częściowego wczytania oraz odzyskanie snapshotu mimo oczekującego zapisu. Wczytanie zatrzymuje zegar, rozbraja automatykę i nie uruchamia serwera, capture ani MIDI. Sam monitor LTC może wrócić na dostępne wejście przy istniejącej zgodzie macOS na mikrofon.
- **Narzędzia mediów:** wybór własnych FFmpeg/ffprobe jest zapisany per projekt. Tylko wcześniej zaakceptowane lokalne ścieżki są wykonywane. Ścieżki z innego Maca pozostają wskazówkami i zachowują się przy Save; wykonywanie korzysta z narzędzia dołączonego/domyślnego do ponownego Choose FFmpeg. Testy obejmują restart procesu, role narzędzi, symlinki i zmianę celu symlinka oraz brak sąsiadującego ffprobe.
- **Audio reference video:** panel i duży podgląd współdzielą jeden AVPlayer, wybór Audio output, Mute/Unmute i Volume 0–100%. Trwały UID wyjścia i głośność zapisują się z projektem. Wybór dotyczy odtwarzacza referencyjnego; domyślne wyjścia macOS i wejście LTC zachowują swój wybór. Niedostępne wskazane wyjście powoduje wyciszenie, a reverse pozostaje bez dźwięku. Proxy zachowuje wszystkie ścieżki PCM16, odtwarzacz włącza ścieżki audio i instaluje miks 1/N. Stare proxy ze zgubionym audio wymaga Recreate playback proxy, które tworzy nowy plik.

## Wyniki

| Zestaw | Zaliczone |
|---|---:|
| Swift Testing | 199 |
| Conductor | 89 |
| AppStore | 118 |
| Playback | 18 |
| Remote encoder | 12 |
| Remote parser | 19 |
| Media metadata | 10 |
| Capture recording | 7 |
| Timeline cache | 45 |
| Native timeline | 32 |
| Waveform | 8 |
| Capture preview | 9 |
| Workspace model | 95 |
| Panel layout | 145 |
| Workspace native host | 153 |
| Timeline keyboard | 94 |
| Camera prompt | 31 |
| User interface | 84 |
| Source name editor | 13 |
| Project configuration | 28 |
| Operator web view | 30 |
| Trusted media tools | 14 |
| Reference audio | 23 |
| HTTP API | 43 |
| Companion module | 16 |
| Packaged Companion IPC | 1 |
| Dodatkowe kontrole prawdziwego FX6, tylko odczyt | 3 |
| Enumeracja wyjść audio, tylko odczyt | 10 |
| **Razem** | **1349** |

Test audio z czterema różnymi tonami potwierdził zachowanie każdej ścieżki PCM i obecność każdego tonu w miksie przy amplitudzie około 0,05. Na `testowy plik Sony FX6` wykryto cztery mono PCM 48 kHz i zdekodowano po trzy sekundy każdego kanału (144 000 próbek; RMS około 0,232). Rozmiar i data modyfikacji oryginału pozostały bez zmian. Nie odtwarzano dźwięku przez głośniki. [reference-audio-final.log](qa/2026-10-13-v0.7.3/reference-audio-final.log) zawiera 26 kontroli; 23 wspólne kontrole są liczone w głównym zestawie, pozostałe trzy dodano osobno. Enumeracja pięciu dostępnych wyjść nie zmieniła domyślnego wejścia, wyjścia ani wyjścia alertów macOS.

Dodatkowo test ciągłości zegara z 25 000 ujęć przy obciążonym Main i syntetycznym LTC zakończył się poprawnie: wszystkie badane FPS zdekodowały 300 kolejnych słów. W tym przebiegu p95 opóźnienia ticka wyniosło 2,045 ms, maksimum 7,917 ms. Są to pomiary kontrolnego scenariusza, a nie FPS ekranu lub latencja rzeczywistego miksera. [clock-performance.log](qa/2026-10-13-v0.7.3/clock-performance.log).

## Gotowy pakiet i dokumentacja

`build/KosaEdit.app`: Apple Silicon arm64, minimum macOS 14.0, wersja 0.7.3 (12). Build release zakończony poprawnie; brak ostrzeżeń kompilacji. Podpis ad hoc przeszedł deep/strict verification. SHA-256 binarki: `80fabcbc287061541c47be8066f10499a28d323c7dc4be8ad8ed6a8f67583b04`. Dołączono zgodne z plikami źródłowymi PDF-y oraz moduł Companion 0.1.0. API pozostaje 0.4 / Feedback 1. Sprawdzono 791 kluczy w obu językach i zgodność JSON z Localizable.strings.

Instrukcje PL/EN mają po 24 strony, poradniki Companion po 9. Wszystkie 66 stron wyrenderowano i sprawdzono; po ostatniej zmianie dwie zmienione strony obejrzano ponownie, pozostałe 64 miały identyczny render. Zero przekroczeń granic tekstu i zero znalezionych usterek wizualnych. [final-package.json](qa/2026-10-13-v0.7.3/final-package.json), [PDF QA](qa/2026-10-13-v0.7.3/pdf-qa-summary.json) oraz [sumy PDF](qa/2026-10-13-v0.7.3/pdf-final-files.json).

Dotychczas uruchomiona aplikacja nie została zamknięta ani zrestartowana. Aby użyć zmian, zamknij ją i otwórz pakiet 0.7.3. W reference video wybierz Audio output, włącz Unmute reference audio i ustaw Volume; Save/⌘S zachowa wybór. Odsłuch fizycznego wyjścia, ATEM, generator LTC, capture i sieć realizacji wymagają próby na właściwym zestawie. Testy oprogramowania używały adapterów inert, prywatnych preferencji, niewidocznych okien i tymczasowego serwera na localhost; nie sterowały rzeczywistym mikserem.

## English

**1349 final checks passed with no failures.** The complete `Scripts/test.sh` run exited 0; the table counts each scenario once, including 43 HTTP checks, 16 Companion module tests, one packaged IPC test, three additional read-only FX6 checks and ten read-only output-device checks. Native operator checks are included in User interface.

Timeline focus is immediate and visible. Shot selection remains independent from transport; exact project/command acknowledgements prevent stale seek updates from moving the playhead backwards. J/K/L, arrows, text editing, automatic song changes, reverse playback and project replacement are covered. Quick camera renaming supports one Undo/Redo while armed without changing routing or clock phase. Operator displays concentrate on the selected camera.

Projects retain network credentials, stable device choices, reference audio routing/gain/mute, view options, preferences and workspace/window geometry. Saving captures the last edit before debounce. Recovery validates its snapshot before flushing another show's pending write. Projects reopen stopped and disarmed; active network, capture and MIDI services are not resumed. External media-tool choices are portable hints, while execution requires prior local selection on this Mac.

The reference panel and large preview share one player with output selection, volume and mute. ProRes proxies preserve every audio track as PCM16; playback enables tracks and installs a normalized 1/N mix. Unavailable selected outputs and reverse playback are muted. Recreate an older proxy if it lost audio tracks. Four separate audio channels in the actual Sony FX6 file were decoded for three seconds each without changing or playing the source. This verifies software decoding and mixing, not audible playback through physical hardware.

The arm64 release package, macOS 14 deployment target, deep/strict ad-hoc signature, bilingual resources and bundled artifacts passed verification. All 66 PDF pages were rendered and checked. Physical ATEM/LTC/capture/network acceptance and listening through the selected output remain operator tests. The previously running application was left in place; close it and open the new 0.7.3 package to use this build.
